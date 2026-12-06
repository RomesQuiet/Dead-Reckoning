extends RefCounted
## The map's camera (ADR-006, M-A): where the chart is looking and how close, pure maths (no nodes).
## Zoom is "metres per screen pixel" (mpp): big = the whole sea, small = house level. The camera glides to its goal
## (`goal_*`), so wheel steps and key presses feel smooth; zooming at a point keeps that point under the pointer.
## Detail comes in bands by mpp (BANDS) and fades across each edge (`weight`).

const SEA_R := 50700.0  ## the sea's radius (boat.gd WORLD_RADIUS)
const MIN_MPP := 0.25  ## closest: a house is ~40 px wide
const BANDS := [60.0, 15.0, 3.0]  ## edges: sea | archipelago | island | street, in metres per pixel
const GLIDE := 14.0  ## how fast the camera catches up with its goal (per second)
const PAN_SPEED := 520.0  ## screen pixels per second with a key or stick held

var size := Vector2(800, 800)  ## the chart in pixels
var center := Vector2.ZERO  ## what the chart shows in its middle (world x, z)
var mpp := 130.0
var goal_center := Vector2.ZERO
var goal_mpp := 130.0


## The farthest out: the whole sea fits.
func max_mpp() -> float:
	return 2.0 * SEA_R * 1.03 / maxf(minf(size.x, size.y), 1.0)


func to_screen(p: Vector2) -> Vector2:
	return size / 2.0 + (p - center) / mpp


func to_world(s: Vector2) -> Vector2:
	return center + (s - size / 2.0) * mpp


## Screen pixels per world metre.
func scale() -> float:
	return 1.0 / mpp


## The part of the world on screen (for skipping what can't be seen).
func world_rect() -> Rect2:
	return Rect2(center - size * mpp / 2.0, size * mpp)


## Look at `at` from `m` metres per pixel at once (-1 keeps the zoom).
func snap(at: Vector2, m: float = -1.0) -> void:
	goal_mpp = clampf(m if m > 0.0 else goal_mpp, MIN_MPP, max_mpp())
	goal_center = _clamped(at)
	mpp = goal_mpp
	center = goal_center


## Fly to `at` (and to `m` if given).
func focus(at: Vector2, m: float = -1.0) -> void:
	if m > 0.0:
		goal_mpp = clampf(m, MIN_MPP, max_mpp())
	goal_center = _clamped(at)


## Zoom by `factor` (< 1 closer, > 1 farther) keeping the world point under screen point `s` where it is.
func zoom_at(s: Vector2, factor: float) -> void:
	var m := clampf(goal_mpp * factor, MIN_MPP, max_mpp())
	var world := goal_center + (s - size / 2.0) * goal_mpp
	goal_mpp = m
	goal_center = _clamped(world - (s - size / 2.0) * m)


## Drag the map by `d` screen pixels (it follows the pointer: no glide).
func drag(d: Vector2) -> void:
	goal_center = _clamped(goal_center - d * goal_mpp)
	center = goal_center
	mpp = goal_mpp


## A key or stick held: `dir` (-1..1 each way) for `delta` seconds; faster the further out you are (same pixels).
func pan(dir: Vector2, delta: float) -> void:
	goal_center = _clamped(goal_center + dir * PAN_SPEED * goal_mpp * delta)


## One step of the glide.
func step(delta: float) -> void:
	var k := 1.0 - exp(-GLIDE * delta)
	mpp = exp(lerpf(log(mpp), log(goal_mpp), k))
	center = center.lerp(goal_center, k)
	if absf(mpp / goal_mpp - 1.0) < 0.0005 and center.distance_to(goal_center) < 0.05 * mpp:
		mpp = goal_mpp
		center = goal_center


func settled() -> bool:
	return mpp == goal_mpp and center == goal_center


## 0 sea, 1 archipelago, 2 island, 3 street (by the zoom you are gliding through).
func band() -> int:
	var b := 0
	for edge: float in BANDS:
		if mpp <= edge:
			b += 1
	return b


## How much of a detail that appears below `edge` (m/px) to show: 0 well above it, 1 well below, fading between.
func weight(edge: float) -> float:
	return clampf(inverse_lerp(edge * 1.25, edge * 0.8, mpp), 0.0, 1.0)


func _clamped(p: Vector2) -> Vector2:
	return p.limit_length(SEA_R)
