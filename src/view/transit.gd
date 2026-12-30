extends Node3D
## Getting from here to there on their own legs (developer, 2026-12-29: "rethink pirate boarding and NPCs coming off and
## on boats": nobody pops up any more). A way is a list of legs: {"on": a ship or null, "at": a place (the ship's own, so it
## holds while she sails and rolls), "how": "walk" | "jump" | "climb"}. While on the way the body doesn't think or bump.
## Headless it is over at once unless a test sets `animate`.

const SELF := "res://src/view/transit.gd"
const WALK := 3.2  ## m/s
const RUN := 5.2
const CLIMB := 1.5
const LEAP := 4.2  ## metres: further than this nobody jumps
static var animate := false  ## (tests)

var body: CharacterBody3D
var legs: Array = []
var done := Callable()
var wait := 0.0
var _i := -1
var _from := {}
var _t := 0.0
var _takes := 0.0
var _smooth := Node.PHYSICS_INTERPOLATION_MODE_INHERIT
var _rope: MeshInstance3D  ## what they swing on
var _thinks := true
var _shapes: Array = []  ## those switched off for the way


static func shown() -> bool:
	return animate or DisplayServer.get_name() != "headless"


## A leg to a place in the world, told in the terms of `on` (if any).
static func leg(at: Vector3, how: String, on: Node3D = null) -> Dictionary:
	return {"on": on, "at": on.to_local(at) if on else at, "how": how}


static func place(l: Dictionary) -> Vector3:
	var on: Variant = l.get("on")
	if typeof(on) == TYPE_OBJECT:  # (a freed one still counts: "!= null" calls it nothing)
		if not is_instance_valid(on):
			return l.get("last", Vector3.INF)
		l["last"] = (on as Node3D).get_global_transform_interpolated() * (l.at as Vector3)  # (the ship as she is drawn now)
		return l.last
	return l.at


## Sends them off, after `delay` seconds. `then` is called when they are there (or at once, where nobody is looking).
static func go(who: CharacterBody3D, way: Array, delay := 0.0, then := Callable()) -> void:
	stop(who)
	if not shown() or way.is_empty():
		if not way.is_empty():
			who.global_position = place(way[-1])
		if then.is_valid():
			then.call()
		return
	var t: Node3D = load(SELF).new()
	t.body = who
	t.legs = way
	t.done = then
	t.wait = delay
	who.set_meta("transit", t)
	who.get_parent().add_child(t)


static func moving(who: Node) -> bool:
	return who != null and who.has_meta("transit") and is_instance_valid(who.get_meta("transit"))


## Where they are: let them be (nothing is done, nothing called).
static func stop(who: Node) -> void:
	if moving(who):
		(who.get_meta("transit") as Node).call("_over", false)


## Grappling lines from rail to rail, as long as `under` lasts (the boarding deck).
static func lash(under: Node3D, a: Node3D, b: Node3D) -> void:
	var rope := preload("res://src/view/transit_lines.gd").new()
	rope.a = a
	rope.b = b
	under.add_child(rope)


func _ready() -> void:
	_thinks = body.is_physics_processing()
	_smooth = body.physics_interpolation_mode
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (moved with every drawn picture: 60 steps a second stuttered against the ship)
	if not body.is_in_group("player"):
		body.set_physics_process(false)
	for c: Node in body.get_children():
		if c is CollisionShape3D and not c.disabled:
			c.set_deferred("disabled", true)
			_shapes.append(c)


func _process(delta: float) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree() or body.get("knocked_out") == true:
		_over(false)
		return
	if wait > 0.0:
		wait -= delta
		return
	if _i < 0:
		var on: Variant = legs[0].get("on")
		if typeof(on) == TYPE_OBJECT and not is_instance_valid(on):  # (what they were making for is gone)
			_over(false)
			return
		_next(leg(body.global_position, "walk", on))
	_t = minf(_t + delta / _takes, 1.0)
	var a := place(_from)
	var b := place(legs[_i])
	if a == Vector3.INF or b == Vector3.INF:
		_over(true)
		return
	var at := a.lerp(b, _t)
	if legs[_i].how == "jump":  # they gather themselves first, then a leap as far as a person can leap
		var up := clampf((_t - 0.2) / 0.8, 0.0, 1.0)
		at = a.lerp(b, up)
		at.y += (0.45 + 0.09 * Vector2(b.x - a.x, b.z - a.z).length()) * 4.0 * up * (1.0 - up)
	elif legs[_i].how == "swing":  # too far for any legs: on a rope from the yards (2026-12-30: they flew)
		var way := smoothstep(0.0, 1.0, _t)
		at = a.lerp(b, way)
		at.y -= minf(0.5 + 0.05 * a.distance_to(b), 1.3) * 4.0 * way * (1.0 - way) * 0.6 - 0.35 * sin(PI * way)
		_hang(at, (a + b) * 0.5 + Vector3.UP * maxf(9.0, a.distance_to(b) * 0.9))
	body.global_position = at
	body.velocity = Vector3.ZERO
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if flat.length_squared() > 0.02:
		var yaw := atan2(-flat.x, -flat.z)
		if body.is_in_group("player"):
			body.get_node("Model").global_rotation.y = yaw
		else:
			body.global_rotation.y = yaw
		if legs[_i].how == "walk":
			var rig: Variant = body.get("_rig")
			if rig:
				rig.move(flat.normalized() * WALK, yaw)
		elif legs[_i].how == "run":
			var runner: Variant = body.get("_rig")
			if runner:
				runner.move(flat.normalized() * RUN, yaw)
	if _t >= 1.0:
		if legs[_i].how in ["jump", "swing"]:
			_let_go()
			_anim("jump_land", 0.35)
			preload("res://src/view/sfx.gd").play(body, "step_wood", 4.0, 0.8)
		if _i + 1 >= legs.size():
			_over(true)
		else:
			_next(legs[_i])


func _next(from: Dictionary) -> void:
	_from = from
	_i = 0 if _i < 0 else _i + 1
	_t = 0.0
	var far := place(_from).distance_to(place(legs[_i]))
	match str(legs[_i].how):
		"ride":  # sitting in a boat that moves: held at their seat
			_takes = maxf(float(legs[_i].seconds), 0.05)
			_from = legs[_i]
			_loop("sit_ground_idle")
		"jump" when far > LEAP and legs[_i].get("on") != null:
			legs[_i].how = "swing"
			_takes = clampf(1.25 + far * 0.055, 1.4, 2.4)
			_loop("rope_swing")
		"jump":
			_takes = clampf(0.62 + far * 0.075, 0.65, 1.15)
			_anim("jump_running", _takes)
		"climb":
			_takes = maxf(far / CLIMB, 0.4)
			_loop("climb_wall")
		_:
			_takes = maxf(far / (RUN if legs[_i].how == "run" else WALK), 0.05)
			_loop("move")


## The rope: from up in the rigging to their hands.
func _hang(at: Vector3, top: Vector3) -> void:
	if _rope == null:
		_rope = MeshInstance3D.new()
		var line := CylinderMesh.new()
		line.top_radius = 0.018
		line.bottom_radius = 0.018
		line.height = 1.0
		line.radial_segments = 5
		line.rings = 1
		var hemp := StandardMaterial3D.new()
		hemp.albedo_color = Color("#8d7650")
		hemp.roughness = 0.95
		line.material = hemp
		_rope.mesh = line
		add_child(_rope)
	var grip := at + Vector3.UP * 1.95
	var up := top - grip
	var y := up.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	_rope.global_transform = Transform3D(Basis(x, y * up.length(), x.cross(y)), grip + up * 0.5)
	var rig: Variant = body.get("_rig")
	if rig:
		rig.hands([grip + Vector3.UP * 0.12, grip - Vector3.UP * 0.1])


func _let_go() -> void:
	if _rope:
		_rope.queue_free()
		_rope = null
		var rig: Variant = body.get("_rig") if is_instance_valid(body) else null
		if rig:
			rig.hands()


func _anim(clip: String, seconds: float) -> void:
	var rig: Variant = body.get("_rig")
	if rig:
		rig.once(clip, seconds)


func _loop(clip: String) -> void:
	var rig: Variant = body.get("_rig")
	if rig:
		rig.loop(clip)


func _over(arrived: bool) -> void:
	_let_go()
	if is_instance_valid(body):
		body.remove_meta("transit")
		body.physics_interpolation_mode = _smooth
		body.reset_physics_interpolation()
		for c: CollisionShape3D in _shapes:
			if is_instance_valid(c):
				c.set_deferred("disabled", false)
		if not body.is_in_group("player"):
			body.set_physics_process(_thinks)
		if arrived:
			var rig: Variant = body.get("_rig")
			if rig:
				rig.move(Vector3.ZERO, body.global_rotation.y)
	set_process(false)
	queue_free()
	if arrived and done.is_valid():
		done.call()
