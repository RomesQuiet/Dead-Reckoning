extends Node3D
## Fire that burns something (ADR-023, law 5): a flame on a thing of wood, cloth or straw eats it (Force.hit "fire"), passes to
## what stands within reach of it, the way the wind blows, burns whoever stands in it, and dies in the rain or when there is
## nothing left. At most MOST at once; looked at twice a second. Lit by a broken lantern, a blast, a hot ball, a raider's torch.
## Child "Fires" of breakage.gd; anything may call light().

const Strength := preload("res://src/sim/strength.gd")
const Reach := preload("res://src/view/reach.gd")
const Force := preload("res://src/view/force.gd")
const Campfire := preload("res://src/view/campfire.gd")
const Sfx := preload("res://src/view/sfx.gd")

const MOST := 12
const STEP := 0.5
const SPREAD := 1.9  ## metres it leaps, a metre more down the wind

signal burnt(node_name: String)

var keeper: Node3D
var burning: Array = []  ## {body, at (its middle), heat 0..1, flame, age, by, limit (s, 0 = until it is eaten)}
var _wait := 0.0
var _hop := 0.0


func _ready() -> void:
	name = "Fires"


## Sets `body` alight (false = it doesn't burn, it is wet, or enough burns already).
func light(body: Node3D, by := "", heat := 0.35) -> bool:
	if not is_instance_valid(body) or not body.is_inside_tree() or burning.size() >= MOST or rain() > 0.25 or on_fire(body):
		return false
	var t := Force.what(body, body.global_position)
	if t.is_empty() or not t.what in ["thing", "door", "house", "yard"]:
		return false
	var wood := burns(t)
	if wood <= 0.0:
		return false
	var box: AABB = keeper.bounds(body)
	var at: Vector3 = body.global_transform * (box.get_center() if t.what != "house" else Vector3(0.0, box.end.y, 0.0))
	if t.what == "door":
		at = body.to_global(Vector3(0.7, 1.0, 0.0))
	var flame := Campfire.light(self, at - Vector3.UP * 0.3, clampf(box.size.length() * 0.5, 0.7, 2.4))
	flame.add_to_group("sound_spot")
	flame.set_meta("sound", "fire")
	burning.append({"body": body, "at": at, "heat": heat, "flame": flame, "size": flame.scale.x, "age": 0.0, "by": by, "wood": wood, "house": t.what == "house"})
	Sfx.play(at, "sail", -4.0, 0.6)
	return true


## How well something burns: by its matter; of a house what counts are its boards, its thatch and what stands in it.
func burns(t: Dictionary) -> float:
	if t.what == "house":
		return {"wood": 1.0, "thatch": 2.0}.get(str(t.top.get_meta("walls", "stone")), 0.0) if not t.top.has_meta("ruin") else 0.0
	return Strength.burns(str(t.matter))


func on_fire(body: Node3D) -> bool:
	return burning.any(func(f: Dictionary) -> bool: return is_instance_valid(f.body) and f.body == body)


## Fire falls at a place: whatever burns within `reach` may catch.
func catch_near(at: Vector3, reach: float, by := "") -> bool:
	for b: Node3D in around(at, reach):
		if light(b, by):
			return true
	return false


func around(at: Vector3, reach: float) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = reach
	q.shape = ball
	q.transform.origin = at
	q.collision_mask = Reach.WORLD | Reach.DOOR
	var out: Array = []
	for r: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, 24):
		if is_instance_valid(r.collider) and not str(r.collider.name).begins_with("Chunk_") and not r.collider in out:
			out.append(r.collider)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	return out


func rain() -> float:
	var sky: Variant = keeper.gen.get("sky") if keeper and keeper.gen else null
	return float(sky.rain_now) if is_instance_valid(sky) else 0.0


func _physics_process(delta: float) -> void:
	if burning.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = STEP
	burn(STEP)


## One step of all fires (tests call it with their own seconds).
func burn(seconds: float) -> void:
	var wet := rain()
	_hop -= seconds
	var hops := _hop <= 0.0
	if hops:
		_hop = 3.0
	for f: Dictionary in burning.duplicate():
		f.age += seconds
		if not is_instance_valid(f.body) or not f.body.is_inside_tree() or f.body.is_queued_for_deletion():
			_out(f, true)
			continue
		f.heat = clampf(float(f.heat) + seconds * (0.05 if wet < 0.1 else -0.25 * wet), 0.0, 1.0)
		if f.heat <= 0.02 or f.age > 600.0:
			_out(f, false)
			continue
		if is_instance_valid(f.flame):
			f.flame.scale = Vector3.ONE * float(f.size) * lerpf(0.55, 1.25, float(f.heat))
		_scorch(f, seconds)
		var joules := Strength.fire(float(f.heat), seconds) * float(f.wood)
		if f.house:  # (a house of boards or thatch: a quarter of an hour of it and she is down)
			keeper.gen.struck(Force._top(f.body), joules * 4500.0 / Strength.SHOT_J, f.by == "player", f.at, Vector3.DOWN, "fire", str(f.by))
		else:
			Force.hit(f.body, f.at, Vector3.UP, joules, str(f.by), "fire")
		if hops and f.heat > 0.5 and burning.size() < MOST and randf() < 0.45:
			_leap(f)


func _leap(f: Dictionary) -> void:
	var world := get_node_or_null("/root/World")
	var wind: Vector2 = world.wind if world else Vector2.ZERO
	var down := Vector3(wind.x, 0.0, wind.y).limit_length(8.0) / 8.0
	for b: Node3D in around(f.at + down, SPREAD + float(f.size) * 0.4):
		if b != f.body and light(b, str(f.by), 0.15):
			return


## Whoever stands in it.
func _scorch(f: Dictionary, seconds: float) -> void:
	var r := 0.55 + 0.4 * float(f.size)
	for n: Node3D in get_tree().get_nodes_in_group("npc") + get_tree().get_nodes_in_group("player"):
		if n.global_position.distance_squared_to(f.at) > 25.0 or n.get("dead") == true or not n.visible:
			continue
		if (n.global_position + Vector3.UP * 0.8).distance_to(f.at) < r and randf() < seconds * 1.6:
			keeper._hurt_person(n, 4.0 + 5.0 * float(f.heat), f.at, str(f.by))
			if n.has_method("scare") and not n.get("knocked_out"):
				n.scare(f.flame, 4.0)


func _out(f: Dictionary, eaten: bool) -> void:
	burning.erase(f)
	if is_instance_valid(f.flame):
		f.flame.queue_free()
	if eaten:
		burnt.emit(str(f.by))


func put_out(at: Vector3, reach: float) -> int:
	var n := 0
	for f: Dictionary in burning.duplicate():
		if (f.at as Vector3).distance_to(at) < reach:
			_out(f, false)
			n += 1
	return n
