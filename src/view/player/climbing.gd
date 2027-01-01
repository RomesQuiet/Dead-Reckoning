extends RefCounted
## Climbing (developer, 2026-12-10: "a climbing mechanic like Assassin's Creed's"): walls, towers, cliffs and ship
## sides. Jump at a wall, sprint into one, or push into it in mid-air to grab it. Move with the movement keys, round
## corners included; Jump = a leap up or aside (with "back": kick off); dive = let go. At the top you pull yourself
## over; low things you vault. It costs stamina, and worn out you fall. A wall that moves (a ship) carries you.

const Pose := preload("res://src/view/player/climb_pose.gd")
const Vault := preload("res://src/view/vault.gd")

const MASK := 5  ## the world and boats
const SPEED := 2.2
const LEAP_SPEED := 6.5
const LEAP_TIME := 0.28
const HANG_COST := 1.2  ## stamina per second
const MOVE_COST := 3.0
const LEAP_COST := 9.0
const CHEST := 1.0  ## the height of the grip above your feet
const OUT := 0.45  ## how far from the wall your middle hangs
const STEEP := 0.743  ## a surface whose normal points up less than this can't be walked (42 degrees, data/slopes.json): it can be climbed

var p: CharacterBody3D  ## the player
var active := false  ## on a wall or pulling over its top
var up_mast := false  ## ...or up a ship's mast
var _mast_model: Node3D = null
var _mast_foot := Vector3.ZERO
var _mast_top := 0.0
var _mast_height := 0.0
var _out := Vector3.BACK  ## from the wall toward you (flat)
var _n := Vector3.BACK  ## the same as the rock really leans (eased from hold to hold)
var _anchor: Node3D = null  ## what you hold
var _local := Vector3.ZERO
var _set_at := Vector3.ZERO
var _cooldown := 0.0
var _leap_left := 0.0
var _flying := 0.0
var _leap := Vector2.ZERO
var _over := 0.0  ## 0..1 while pulling over the top
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _over_time := 0.5
var _pose: SkeletonModifier3D = null
var vault := Vault.new()  ## over something low at a run


func _init(player: CharacterBody3D) -> void:
	p = player


## True while climbing has the body (the player does nothing else that frame).
func tick(delta: float) -> bool:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if vault.tick(p, delta):
		if p._rig:
			p._rig.move(p.velocity, p._model.global_rotation.y, true)
		if not vault.active:
			_cooldown = 0.15
		return true
	if _flying > 0.0:  # kicked off: you keep the speed of the kick for a moment
		_flying -= delta
		p.velocity += p.get_gravity() * p.gravity_scale * delta
		p.move_and_slide()
		if _flying <= 0.0 or p.is_on_floor() or p.is_on_wall():
			_flying = 0.0
		return true
	if not active:
		return _try_start()
	if p.global_position.distance_to(_set_at) > 1.5:  # moved by something else (a load, a respawn, a blow)
		stop()
		return false
	if _over > 0.0:
		_pull_over(delta)
	else:
		_climb(delta)
	return true


## Jump beside a mast: up you go. True while you're on one. `deck` = the mast of your own ship (you can't leap off
## her from the helm side of things: you come down to the deck).
var _mast_in := 1.0


func mast(delta: float, own: bool) -> bool:
	if not up_mast:
		if not Input.is_action_just_pressed("jump") or _cooldown > 0.0 or p.stamina <= 5.0:
			return false
		for ship: Node3D in p.get_tree().get_nodes_in_group("boat" if own else "hull"):
			var model := ship.get_node_or_null("Model/Model") as Node3D  # (your boat dresses its own "Model")
			if model == null:
				model = ship.get_node_or_null("Model") as Node3D
			if model == null:
				model = ship.get_node_or_null("Hull0/Model") as Node3D
			if model == null or not model.has_meta("masts"):
				continue
			for m: Array in model.get_meta("masts"):
				var foot: Vector3 = model.global_transform * (m[0] as Vector3)
				if Vector2(foot.x - p.global_position.x, foot.z - p.global_position.z).length() < 1.2 and absf(foot.y - p.global_position.y) < 2.5:
					up_mast = true
					_mast_model = model
					_mast_foot = m[0]
					_mast_top = m[1]
					_mast_height = 0.3
					_mast_in = 0.0
					return true
		return false
	if not is_instance_valid(_mast_model):
		stop()
		return false
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var climb := -input.y
	if Input.is_action_pressed("dive"):
		climb = -2.5  # slide down
	if Input.is_action_just_pressed("jump") and not own:  # a leap off, into the sea or onto them
		var away := Basis(Vector3.UP, p._yaw) * Vector3.FORWARD
		stop(0.5)
		p.velocity = away * 6.0 + Vector3.UP * 3.0
		_flying = 0.4
		return true
	_mast_height = clampf(_mast_height + climb * SPEED * delta, 0.0, _mast_top)
	p.spend_stamina((MOVE_COST if absf(climb) > 0.2 else 0.0) * delta)  # (the rigging lets you rest)
	var foot := _mast_foot + Vector3(0, _mast_height, 0.4)
	_mast_in = move_toward(_mast_in, 1.0, delta / 0.35)
	p.global_position = p.global_position.lerp(_mast_model.global_transform * foot, _mast_in * _mast_in)  # (a step and a pull, then you are on it)
	p.velocity = Vector3.ZERO
	var toward: Vector3 = -_mast_model.global_basis.z
	_out = -Vector3(toward.x, 0.0, toward.z).normalized()
	p._face(-_out, 1.0)
	_animate(delta, absf(climb) > 0.2)
	if (_mast_height <= 0.0 and climb < 0.0) or p.stamina <= 0.0:
		stop(0.5)
		p.velocity = _out * 1.5  # (off it, and a step back)
	return true


func stop(cooldown := 0.4) -> void:
	vault.active = false
	up_mast = false
	active = false
	_over = 0.0
	_leap_left = 0.0
	_anchor = null
	_cooldown = cooldown
	if p._model:
		p._model.rotation.x = 0.0
	if _pose:
		_pose.active = false


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK, [p.get_rid()])
	return p.get_world_3d().direct_space_state.intersect_ray(q)


## Can you stand on what was hit? Of a mountain not only that one spot counts: ground you would slide off again is still climbed.
func _stands(hit: Dictionary) -> bool:
	if hit.normal.y < STEEP:
		return false
	if not str(hit.collider.name).begins_with("Chunk_"):
		return true
	var gen := p.get_tree().get_first_node_in_group("world_gen")
	return gen == null or p._rise(gen.terrain.terrain, Vector2(hit.position.x, hit.position.z)).length() < tan(p.floor_max_angle) * 0.97


## A climbable face straight ahead of `from` along `dir` ({} = none).
func _face_at(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var hit := _ray(from, from + dir * reach)
	return hit if not hit.is_empty() and hit.normal.y > -STEEP and hit.normal.y < 0.97 and not _stands(hit) else {}


## Up along the face you hang on (straight up on a wall, leaning back with a slope).
func _up() -> Vector3:
	return (Vector3.UP - _n * _n.y).normalized()


func _try_start() -> bool:
	if _cooldown > 0.0 or p.stamina <= 5.0 or p.blocking or p.stunned_left > 0.0:
		return false
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var steer := Basis(Vector3.UP, p._yaw) * Vector3(input.x, 0.0, input.y)
	var jump := Input.is_action_just_pressed("jump")
	var airborne: bool = not p.is_on_floor() and not p.swimming and steer.length_squared() > 0.1
	var running: bool = p.is_on_floor() and Input.is_action_pressed("sprint") and steer.length_squared() > 0.1
	if not (jump or airborne or running):
		return false
	var dir: Vector3 = steer.normalized() if steer.length_squared() > 0.1 else -p._model.global_basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var feet := p.global_position
	if running and p.stealth.carrying == null and vault.start(p, dir, p.sprint_speed):
		p.spend_stamina(3.0)
		p._face(dir, 1.0)
		if p._rig:
			p._rig.once("jump_running", vault._time)
		return true
	var reach := 0.9 if jump else 0.65
	var hit := _face_at(feet + Vector3.UP * CHEST, dir, reach)
	if hit.is_empty() and (jump or airborne):  # a slope that leans back is further from your hands than from your feet
		hit = _face_at(feet + Vector3.UP * CHEST, dir, 1.35)
		if not hit.is_empty() and (not str(hit.collider.name).begins_with("Chunk_") or hit.normal.y < 0.3):
			hit = {}
	if hit.is_empty():
		hit = _face_at(feet + Vector3.UP * 0.55, dir, reach)
		if hit.is_empty() or airborne:
			return false
		if _vault(hit):  # something low: over it
			return true
		if not str(hit.collider.name).begins_with("Chunk_"):
			return false  # (a mountainside that starts gently is climbed all the same)
	var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
	if dir.dot(-n) < 0.5:
		return false  # brushing along it
	if hit.normal.y < 0.3 and _face_at(feet + Vector3.UP * 1.9, -n, reach + 0.4).is_empty() and _vault(hit):
		return true
	active = true
	_out = n
	_n = _lean(hit)
	p.swimming = false
	p.velocity = Vector3.ZERO
	_hold(hit)
	if running:  # a run up the wall
		_leap = Vector2(0, 1)
		_leap_left = LEAP_TIME
	return true


## The top of what `hit` struck, if you can get onto it from here: pull yourself up there.
func _vault(hit: Dictionary) -> bool:
	var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
	var over: Vector3 = hit.position - n * 0.35
	var top := _ray(Vector3(over.x, p.global_position.y + 2.3, over.z), Vector3(over.x, p.global_position.y + 0.4, over.z))
	if top.is_empty() or not _stands(top) or not _room(top.position):
		return false
	active = true
	_out = n
	_start_over(top.position, 0.35)
	return true


## Is there room to stand at `at`?
func _room(at: Vector3) -> bool:
	return _ray(at + Vector3.UP * 0.15, at + Vector3.UP * 1.75).is_empty()


## How the face leans where it was hit (only mountains lean: a wall's bevelled edges threw you off it; an overhang counts as upright).
func _lean(hit: Dictionary) -> Vector3:
	return hit.normal if hit.normal.y > 0.0 and str(hit.collider.name).begins_with("Chunk_") else Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()


## Put the body against the face that was hit and remember what it hangs from. The body leans with the rock.
func _hold(hit: Dictionary) -> void:
	var lean := _lean(hit)
	_n = lean if absf(lean.y) < 0.02 or lean.dot(_n) < 0.5 else _n.lerp(lean, 0.25).normalized()  # (rock is all edges: eased)
	_out = Vector3(_n.x, 0.0, _n.z).normalized()
	_anchor = hit.collider as Node3D
	_place(hit.position + _n * OUT - _up() * CHEST)
	p._face(-_out, 1.0)
	p._model.rotation.x = -asin(clampf(_n.y, 0.0, 0.95))


func _place(at: Vector3) -> void:
	p.global_position = at
	_set_at = at
	if _anchor:
		_local = _anchor.to_local(at)


func _climb(delta: float) -> void:
	if is_instance_valid(_anchor):
		_place(_anchor.to_global(_local))
	else:
		stop()
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move := Vector2(input.x, -input.y)  # (x along the wall, y up)
	if Input.is_action_just_pressed("dive"):
		stop(0.6)
		p.velocity = _out * 1.0
		return
	if Input.is_action_just_pressed("jump"):
		if move.y < -0.4:  # kick off, away from the wall
			var away := _out
			stop(0.25)
			p.velocity = away * 5.5 + Vector3.UP * 5.0
			p._face(away, 1.0)
			_flying = 0.3
			return
		if p.stamina >= LEAP_COST and _leap_left <= 0.0:
			p.spend_stamina(LEAP_COST)
			_leap = move.normalized() if move.length() > 0.3 else Vector2(0, 1)
			_leap_left = LEAP_TIME
	var speed := SPEED
	if _leap_left > 0.0:
		_leap_left -= delta
		move = _leap
		speed = LEAP_SPEED
	var moving := move.length() > 0.2
	p.spend_stamina((MOVE_COST if moving else HANG_COST) * delta)
	if p.stamina <= 0.0:
		p.tired_left = 0.6
		stop(1.5)
		return
	_animate(delta, moving)
	if not moving:
		return
	var right := Vector3.UP.cross(_out).normalized()
	var up := _up()
	var chest := p.global_position + up * CHEST
	var step := speed * delta
	var side := signf(move.x) if absf(move.x) > 0.2 else 0.0
	if side != 0.0:  # an inside corner: the next wall is in your way
		var corner := _face_at(chest, right * side, 0.7)
		if not corner.is_empty():
			_hold(corner)
			return
	var next := chest + right * move.x * step + up * move.y * step
	if move.y > 0.2 and not _ray(chest, chest + up * 0.75).is_empty() and _try_top(next + _out * 1.1):  # something juts out above (a balcony, an eave): out round its edge and up
		return
	if move.y > 0.2 and _face_at(next + up * 0.9 + _n * 0.2, -_n, 1.5).is_empty():
		if _try_top(next):
			return
	var hit := _face_at(next + _n * 0.5, -_n, 1.9)
	if not hit.is_empty():
		_hold(hit)
	elif move.y > 0.2 and _step_onto(next):
		return
	elif side != 0.0:  # an outside corner: round it
		var round_it := _face_at(next - _out * 0.45 + right * side * 0.3, -right * side, 1.2)
		if not round_it.is_empty():
			_hold(round_it)
	if move.y < -0.2:
		var floor_hit := _ray(p.global_position + Vector3.UP * 0.4, p.global_position + Vector3.DOWN * 0.15)
		var water: float = p.water_surface(p.global_position)
		if (not floor_hit.is_empty() and _stands(floor_hit)) or p.global_position.y < water - 1.3:
			stop()


## The wall ends above: is there a top to stand on?
func _try_top(next: Vector3) -> bool:
	for deep: float in [0.45, 0.9]:
		var over := next - _out * (OUT + deep)
		var top := _ray(Vector3(over.x, next.y + 1.7, over.z), Vector3(over.x, next.y - 0.4, over.z))
		if not top.is_empty() and _stands(top) and _room(top.position):
			_start_over(top.position, 0.55)
			return true
	return false


## The rock ahead has flattened into ground you can walk on: up onto it.
func _step_onto(next: Vector3) -> bool:
	var hit := _ray(next + _n * 0.5, next - _n * 1.4)
	if hit.is_empty() or not str(hit.collider.name).begins_with("Chunk_") or not _stands(hit) or not _room(hit.position):
		return false
	_start_over(hit.position, 0.45)
	return true


func _start_over(top: Vector3, seconds: float) -> void:
	_from = p.global_position
	_to = top + Vector3.UP * 0.05
	_over_time = seconds
	_over = 0.001
	_leap_left = 0.0
	_anchor = null
	_set_at = _from
	p.velocity = Vector3.ZERO
	p._face(-_out, 1.0)
	p._model.rotation.x = 0.0


func _pull_over(delta: float) -> void:
	_over = minf(_over + delta / _over_time, 1.0)
	var up := ease(minf(_over * 1.5, 1.0), 0.6)  # up first, then forward
	var along := ease(clampf((_over - 0.4) / 0.6, 0.0, 1.0), -1.6)
	_place(Vector3(lerpf(_from.x, _to.x, along), lerpf(_from.y, _to.y, up), lerpf(_from.z, _to.z, along)))
	_animate(delta, true)
	if _over >= 1.0:
		stop(0.2)
		p.velocity = Vector3.ZERO
		_aboard()


## Up a ship's side and over the rail: that's boarding her.
func _aboard() -> void:
	var under := _ray(p.global_position + Vector3.UP * 0.5, p.global_position + Vector3.DOWN * 1.0)
	var n: Node = under.get("collider")
	while n and not n.is_in_group("boardable"):
		n = n.get_parent()
	if n:
		p.get_node("/root/Naval").board_by_force(p, n)


func _animate(delta: float, moving: bool) -> void:
	if p._rig:
		p._rig.move(Vector3.ZERO, p._model.global_rotation.y, true)
		p._rig.loop("Unarmed_Idle")
	if _pose == null:
		if p._rig == null:
			return
		_pose = Pose.new()
		p._rig.body.Bones.add_child(_pose)
	_pose.active = true
	_pose.into = -_n if _over <= 0.0 and not up_mast else -_out
	_pose.up = _up() if _over <= 0.0 and not up_mast else Vector3.UP
	_pose.leap = 1.0 if _leap_left > 0.0 else 0.0
	_pose.over = _over
	if moving and _leap_left <= 0.0 and _over <= 0.0:
		_pose.phase += delta * 5.0
