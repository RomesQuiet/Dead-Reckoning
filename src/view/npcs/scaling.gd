extends RefCounted
## People climb too (developer, 2026-12-30): whoever chases, follows, obeys or runs for their life goes up a wall or a cliff where
## no way on foot leads there, and climbs down again where that is the way home. The climb is worked out first, hold by hold up
## the real surface (so it leans back with a slope, goes round a ledge, and nobody starts what has no top), then climbed.

const Pose := preload("res://src/view/player/climb_pose.gd")
const Weapons := preload("res://src/view/weapons.gd")
const MASK := 1
const OUT := 0.45      ## how far from the wall their middle hangs
const CHEST := 1.0
const STEP := 0.5      ## metres from hold to hold
const HIGHEST := 14.0
const WORTH := 1.7     ## lower than that isn't climbed
const SPEED := 1.55    ## m/s up; in a hurry x1.3
const STEEP := 0.743
const EAGER := ["attack_player", "fight_foe", "follow", "flee", "obey", "run_errand", "search"]

var active := false
var goal := Vector3.INF   ## where they were last on their way to (character._toward)
var goal_at := -10.0
var _body: CharacterBody3D
var _wait := 0.0
var _way: Array = []      ## [where the body is, the face's normal there, over the edge?]
var _i := 0
var _pose: SkeletonModifier3D
var _down := false
var _edge := Vector3.INF  ## walking to where they climb down
var _edge_way: Array = []
var _edge_left := 0.0
var _speed := SPEED


func _init(body: CharacterBody3D) -> void:
	_body = body
	_wait = randf()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK, [_body.get_rid()])
	return _body.get_world_3d().direct_space_state.intersect_ray(q)


## What the walk should be instead (INF = as you were). Called for people on their feet who are on their way somewhere.
func steer(delta: float, move: Vector3) -> Vector3:
	if _edge.is_finite():
		_edge_left -= delta
		var to := Vector3(_edge.x - _body.global_position.x, 0.0, _edge.z - _body.global_position.z)
		if to.length() < 0.3:
			_edge = Vector3.INF
			_begin(_edge_way, true)
			return Vector3.ZERO
		if _edge_left > 0.0:
			return to.normalized() * minf(2.0, to.length() * 4.0 + 0.4)
		_edge = Vector3.INF
	_wait -= delta
	if _wait > 0.0:
		return Vector3.INF
	_wait = 0.5
	var now: float = _body.memory_clock()
	var at := _body.global_position
	var to := goal if now - goal_at < 1.0 else Vector3.INF
	var after: Variant = _body._player() if _body.action == "attack_player" else (_body.foe if _body.action == "fight_foe" else null)
	if is_instance_valid(after):
		to = after.global_position
	var eager: bool = _body.action in EAGER
	if not to.is_finite():
		return Vector3.INF
	var flat := Vector3(to.x - at.x, 0.0, to.z - at.z)
	var lost: bool = now < _body._give_up_until or flat.length() < 3.0
	if eager and _body.action != "flee" and to.y - at.y > WORTH and (lost or flat.length() < 16.0):
		_up_to(at, flat, to.y)
	elif _body.action == "flee" and move.length() > 2.0:  # cornered: up and over
		var way := plan(at, move.normalized(), 1.1, 6.0)
		if not way.is_empty():
			_begin(way, false)
	elif to.y - at.y < -WORTH and lost or (to.y - at.y < -WORTH and _on_a_building(at)):
		_look_down(at, flat, to.y)
	return Vector3.INF


func _on_a_building(at: Vector3) -> bool:
	var under := _ray(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.5)
	return not under.is_empty() and not str(under.collider.name).begins_with("Chunk_") and not under.collider.is_in_group("walkable")


func _up_to(at: Vector3, flat: Vector3, height: float) -> void:
	var dir := flat.normalized() if flat.length() > 0.4 else -_body.global_basis.z
	for turn: float in [0.0, 0.7, -0.7]:
		var way := plan(at, dir.rotated(Vector3.UP, turn), 1.3, HIGHEST)
		if way.is_empty():
			continue
		var top: Vector3 = way[-1][0]
		if top.y < height + 2.5 and Vector2(top.x - at.x - flat.x, top.z - at.z - flat.z).length() < flat.length() + 1.0:
			_begin(way, false)
			return
	# the wall is further on: straight to it, if it can be climbed
	var hit := _ray(at + Vector3.UP * CHEST, at + Vector3.UP * CHEST + dir * minf(flat.length() + 1.0, 10.0))
	if hit.is_empty() or hit.normal.y > STEEP or not str(hit.collider.name) or _ray(at + Vector3.UP * 0.4 + dir, at + Vector3.DOWN * 2.0 + dir).is_empty():
		return
	var foot := _ray(hit.position + hit.normal * 0.6 + Vector3.UP * 0.2, hit.position + hit.normal * 0.6 + Vector3.DOWN * 3.0)
	if foot.is_empty() or absf(foot.position.y - at.y) > 1.5:
		return
	var there := plan(foot.position, dir, 1.6, HIGHEST)
	if not there.is_empty() and (there[-1][0] as Vector3).y < height + 2.5:
		_edge = foot.position
		_edge_way = there
		_edge_left = 4.0
		_down = false


## The nearest edge on the side they want to go to, and the climb down from it.
func _look_down(at: Vector3, flat: Vector3, height: float) -> void:
	_wait = 1.5
	var dir := flat.normalized() if flat.length() > 0.4 else Vector3.FORWARD
	for turn: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, PI]:
		var d := dir.rotated(Vector3.UP, turn)
		var last := at
		for k in range(1, 20):
			var p := last + d * 0.4
			if not _ray(last + Vector3.UP * 0.7, p + Vector3.UP * 0.7).is_empty():
				break
			var under := _ray(p + Vector3.UP * 0.7, p + Vector3.DOWN * (HIGHEST + 1.0))
			if under.is_empty():
				break
			if under.position.y > last.y - 1.2:
				last = Vector3(p.x, under.position.y, p.z)
				continue
			if under.normal.y < STEEP or under.position.y < height - 2.5 or under.position.y < _body._surface_here() - 0.9:
				break
			var foot: Vector3 = under.position + d * 0.5
			var way := plan(foot, -d, 2.0, HIGHEST)
			if way.is_empty() or absf((way[-1][0] as Vector3).y - last.y) > 1.0:
				break
			way.reverse()
			_edge = way[0][0]
			_edge_way = way
			_edge_left = 6.0
			_down = true
			return


## Hold by hold up from `foot`, looking `dir`: [[body place, normal, over the edge], ...] with the top last; [] = it can't be climbed.
func plan(foot: Vector3, dir: Vector3, reach: float, highest: float) -> Array:
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	var way: Array = []
	var p := foot + Vector3.UP * CHEST
	for k in 60:
		var hit := _ray(p, p + dir * reach)
		var climbs: bool = not hit.is_empty() and hit.normal.y < STEEP and hit.normal.y > -0.35
		if climbs and k == 0 and dir.dot(-Vector3(hit.normal.x, 0, hit.normal.z).normalized()) < 0.5:
			return []
		if not climbs:
			if way.size() < 2 or (not hit.is_empty() and hit.normal.y <= -0.35):
				return []
			for deep: float in [0.7, 1.1, 1.6]:
				var top := _ray(p + dir * deep + Vector3.UP * 1.0, p + dir * deep + Vector3.DOWN * 1.2)
				if not top.is_empty() and top.normal.y > STEEP and _ray(top.position + Vector3.UP * 0.15, top.position + Vector3.UP * 1.75).is_empty():
					if top.position.y - foot.y < WORTH:
						return []
					way.append([top.position + Vector3.UP * 0.04, way[-1][1], true])
					return way
			return []
		var n: Vector3 = hit.normal
		var up := (Vector3.UP - n * n.y).normalized()
		way.append([hit.position + n * OUT - up * CHEST, n, false])
		if hit.position.y - foot.y > highest:
			return []
		var next: Vector3 = hit.position + n * 0.6 + up * STEP
		if not _ray(p, next).is_empty():
			return []  # something juts out above
		p = next
		reach = 1.7
		dir = -Vector3(n.x, 0.0, n.z).normalized() if Vector2(n.x, n.z).length() > 0.2 else dir
	return []


func _begin(way: Array, down: bool) -> void:
	if way.size() < 2:
		return
	_down = down and (way[0][0] as Vector3).y > (way[-1][0] as Vector3).y
	_way = way
	_i = 0
	active = true
	_speed = SPEED * (1.3 if _body.action in ["attack_player", "fight_foe", "flee"] else 1.0)
	_body.velocity = Vector3.ZERO
	Weapons.hold(_body._rig, "")
	if _pose == null and _body._rig and is_instance_valid(_body._rig.body):
		_pose = Pose.new()
		_body._rig.body.Bones.add_child(_pose)


func stop() -> void:
	active = false
	_edge = Vector3.INF
	_way = []
	_wait = 1.0
	if is_instance_valid(_pose):
		_pose.active = false
	_body._draw_weapon()


## One step of the climb; true while it lasts.
func tick(delta: float) -> bool:
	if not active:
		return false
	if _body.knocked_out or _body._stagger_left > 0.0:  # hit: they lose their hold
		var n: Vector3 = _way[mini(_i, _way.size() - 1)][1]
		stop()
		_body.velocity = Vector3(n.x, 0.0, n.z) * 1.2
		return false
	var hold: Array = _way[_i]
	var over: bool = hold[2] or (_down and _i == 1)
	var to: Vector3 = (hold[0] as Vector3) - _body.global_position
	var step := (_speed * (1.15 if _down else 1.0) if not over else 2.2) * delta
	if over and not _down and to.y > 0.05:  # up first, then onto it
		to.x *= 0.25
		to.z *= 0.25
	_body.global_position += to.limit_length(step)
	_body.velocity = Vector3.ZERO
	var n: Vector3 = hold[1]
	var into := -Vector3(n.x, 0.0, n.z).normalized()
	_body._face(into)
	if _body._rig:
		_body._rig.move(Vector3.ZERO, atan2(-into.x, -into.z), true)
		_body._rig.loop("Unarmed_Idle")
	if is_instance_valid(_pose):
		_pose.active = true
		var up := (Vector3.UP - n * n.y).normalized()
		_pose.into = _pose.into.slerp(-n, minf(delta * 8.0, 1.0)).normalized() if _i > 0 and _pose.into.dot(-n) > -0.9 else -n
		_pose.up = (_pose.up as Vector3).lerp(up, minf(delta * 8.0, 1.0)).normalized()
		_pose.over = move_toward(_pose.over, 1.0 if over else 0.0, delta * 2.5)
		_pose.phase += minf(step, to.length()) * 2.6 * (-1.0 if _down else 1.0)  # (the hands go as fast as they do: none slides on the stone)
	if to.length() <= step + 0.02:
		_i += 1
		if _i >= _way.size():
			stop()
	return active
