extends RefCounted
## Over something low at a run, without losing your pace (2026-12-28, developer: "NPC and player mechanics"): a fence, a barrel, a
## low wall, a bench. The same for you (player/climbing.gd) and for anyone who runs for their life or after somebody (npcs/
## character.gd). It only answers where there is a far side to land on; a thing that is wide on top you climb onto instead.

const MASK := 5  ## the world and boats
const LOW := 0.35
const HIGH := 1.25  ## (above that it is a wall: climbing)
const DEEP := 1.5   ## how thick it may be

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _top := 0.0
var _done := 0.0
var _time := 0.5
var _way := Vector3.ZERO
var active := false


static func _ray(body: CharacterBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK, [body.get_rid()])
	return body.get_world_3d().direct_space_state.intersect_ray(q)


## Starts one if something low stands in the way `dir` (flat) and there is room behind it.
func start(body: CharacterBody3D, dir: Vector3, speed: float) -> bool:
	dir = Vector3(dir.x, 0, dir.z).normalized()
	var feet := body.global_position
	var reach := 0.75 + speed * 0.06
	var hit := _ray(body, feet + Vector3.UP * LOW, feet + Vector3.UP * LOW + dir * reach)
	if hit.is_empty() or absf(hit.normal.y) > 0.6 or dir.dot(-Vector3(hit.normal.x, 0, hit.normal.z).normalized()) < 0.55:
		return false
	if not _ray(body, feet + Vector3.UP * (HIGH + 0.15), feet + Vector3.UP * (HIGH + 0.15) + dir * (reach + DEEP + 0.9)).is_empty():
		return false  # too high, or something behind it
	var at: Vector3 = hit.position
	var top := LOW
	var far := 0.0
	for k in range(1, 9):  # over the top and down the other side
		var p := at + dir * (0.1 + k * 0.2)
		var down := _ray(body, Vector3(p.x, feet.y + HIGH + 0.1, p.z), Vector3(p.x, feet.y - 1.3, p.z))
		if down.is_empty():
			return false  # nothing to land on
		var h: float = down.position.y - feet.y
		if h > 0.3:
			top = maxf(top, h)
			far = 0.0
		else:
			far += 0.2
			if far >= 0.6 and down.normal.y > 0.72:
				if not _ray(body, down.position + Vector3.UP * 0.2, down.position + Vector3.UP * 1.7).is_empty():
					return false
				_from = feet
				_to = down.position + Vector3.UP * 0.03
				_top = top
				_way = dir * maxf(speed, 3.5)
				_time = clampf(Vector2(_to.x - _from.x, _to.z - _from.z).length() / maxf(speed, 4.0), 0.38, 0.7)
				_done = 0.0
				active = true
				return true
	return false


## Carries the body along; true while it lasts.
func tick(body: CharacterBody3D, delta: float) -> bool:
	if not active:
		return false
	_done = minf(_done + delta / _time, 1.0)
	var at := _from.lerp(_to, _done)
	at.y += (_top + 0.12 + maxf(_from.y - _to.y, 0.0) * 0.5) * 4.0 * _done * (1.0 - _done) * 0.92
	body.global_position = at
	body.velocity = _way
	if _done >= 1.0:
		active = false
	return true
