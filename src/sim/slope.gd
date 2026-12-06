extends RefCounted
## How steep ground is for walkers (data/slopes.json): which slopes can be walked, how much a slope slows you going up
## (and speeds you going down), when you can't sprint uphill. Pure maths on a ground normal.

const Data := preload("res://src/sim/data.gd")
static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Data.load_json("res://data/slopes.json")
	return _cfg


## Degrees from flat of a surface with this normal (0 flat, 90 a wall).
static func angle(normal: Vector3) -> float:
	return rad_to_deg(acos(clampf(normal.normalized().y, -1.0, 1.0)))


## Godot's floor_max_angle for walkers, in radians.
static func max_walk_rad() -> float:
	return deg_to_rad(float(cfg().max_walk_deg))


## Too steep to stand on or walk over.
static func steep(normal: Vector3) -> bool:
	return angle(normal) > float(cfg().max_walk_deg) + 0.01


## +1 walking straight up the slope, -1 straight down, 0 across it (or on flat ground).
static func uphill(normal: Vector3, dir: Vector3) -> float:
	var down := Vector3(normal.x, 0.0, normal.z)  # the way the surface faces = downhill
	var heading := Vector3(dir.x, 0.0, dir.z)
	if down.length() < 0.001 or heading.length() < 0.001:
		return 0.0
	return -down.normalized().dot(heading.normalized())


## Speed multiplier on this ground heading `dir`: 1 on flat or across, down to uphill_min straight up the steepest
## walkable slope, up to downhill_max straight down it.
static func factor(normal: Vector3, dir: Vector3) -> float:
	var a := angle(normal)
	var from := float(cfg().slow_from_deg)
	if a <= from:
		return 1.0
	var t := clampf((a - from) / maxf(float(cfg().max_walk_deg) - from, 1.0), 0.0, 1.0)
	var u := uphill(normal, dir)
	return lerpf(1.0, float(cfg().uphill_min), t * u) if u > 0.0 else lerpf(1.0, float(cfg().downhill_max), t * -u)


## Sprinting is for the flat and the gentle: not up a slope steeper than sprint_max_deg.
static func can_sprint(normal: Vector3, dir: Vector3) -> bool:
	return not (angle(normal) > float(cfg().sprint_max_deg) and uphill(normal, dir) > 0.3)
