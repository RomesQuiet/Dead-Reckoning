extends Node3D
## Getting from here to there on their own legs (developer, 2026-12-29: "rethink pirate boarding and NPCs coming off and
## on boats": nobody pops up any more). A way is a list of legs: {"on": a ship or null, "at": a place (the ship's own, so it
## holds while she sails and rolls), "how": "walk" | "run" | "jump" | "climb" | "swim"}. Over a deck they go round what stands on it;
## nobody jumps further than LEAP: between two ships they swing on a rope from a yard that is really there, or cross hand over hand along
## a line; from a ship to a shore too far off they jump into the water and swim (ADR-023). While on the way the body doesn't think or bump.
## Headless it is over at once unless a test sets `animate`.

const SELF := "res://src/view/transit.gd"
const WALK := 3.2  ## m/s
const RUN := 5.2
const CLIMB := 1.5
const SWIM := 2.0
const LINE := 1.9  ## hand over hand along a rope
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
var _yard := {}  ## the yard end the rope hangs from: a leg-like place on one of the two ships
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
	if who.has_meta("aloft"):  # up a mast: hand over hand down it, and then wherever it is
		var mast: Array = who.get_meta("aloft")
		who.remove_meta("aloft")
		if is_instance_valid(mast[0]) and not way.is_empty():
			way.push_front({"on": mast[0], "at": mast[1], "how": "climb"})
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
	if legs[_i].how == "ride" and legs[_i].has("until"):  # (till the boat is there, however long that takes)
		_t = 1.0 if not (legs[_i].until as Callable).is_valid() or (legs[_i].until as Callable).call() else 0.5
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
		_hang(at, place(_yard))
	elif legs[_i].how == "line":  # along a line from rail to rail: it hangs through under their weight
		at.y -= minf(0.05 * a.distance_to(b), 0.9) * 4.0 * _t * (1.0 - _t)
		_stretch_line(at, a, b)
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
		if legs[_i].how in ["jump", "swing", "line"]:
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
	var l: Dictionary = legs[_i]
	if l.how in ["walk", "run"] and not l.has("round"):
		_round(l)
	elif l.how == "jump" and typeof(l.get("on")) != TYPE_OBJECT:
		_no_flight(l)
	elif l.how == "jump":
		_clear(l)
	l = legs[_i]
	var far := place(_from).distance_to(place(l))
	if l.how == "jump" and far > LEAP and typeof(l.get("on")) == TYPE_OBJECT:
		_yard = _yard_between(place(_from), place(l), [from.get("on"), l.get("on")])
		l.how = "swing" if not _yard.is_empty() else "line"
	match str(l.how):
		"ride":  # sitting in a boat that moves: held at their seat
			_takes = maxf(float(legs[_i].get("seconds", 1.0)), 0.05)
			_from = legs[_i]
			_loop("sit_ground_idle")
		"swing":
			_takes = clampf(1.25 + far * 0.055, 1.4, 2.4)
			_loop("rope_swing")
		"line":
			_takes = maxf(far / LINE, 0.6)
			_loop("rope_swing")
		"swim":
			_takes = maxf(far / SWIM, 0.05)
			_loop("Swim_Fwd")
		"jump":
			_takes = clampf(0.62 + far * 0.075, 0.65, 1.15)
			_anim("jump_running", _takes)
		"climb":
			_takes = maxf(far / CLIMB, 0.4)
			_loop("climb_wall")
		_:
			_takes = maxf(far / (RUN if legs[_i].how == "run" else WALK), 0.05)
			_loop("move")


## Round what stands on her deck (masts, hatches, guns, the wheel): the places in between become legs of their own.
func _round(l: Dictionary) -> void:
	l["round"] = true
	var on: Variant = l.get("on")
	if typeof(on) != TYPE_OBJECT or not is_instance_valid(on):
		return
	var a: Vector3 = (on as Node3D).to_local(place(_from))
	var b: Vector3 = l.at
	var things: Array = []
	if on.get("deck") is Node3D and "_things" in on.deck:
		things = on.deck._things.duplicate()
		var mid: Vector3 = on.deck.toward(a, b)  # (up a ladder, not through the break of the deck)
		if mid != b:
			mid.y = on.deck.height(mid.x, mid.z)
			legs.insert(_i, {"on": on, "at": mid, "how": l.how})
			b = mid
			if legs.size() > 14:
				return
	else:
		var m := ShipModel.model_of(on)
		if m == null:
			return
		var off := (on as Node3D).to_local(m.global_position)
		for s: Vector4 in ShipModel.things_on_deck(m):
			things.append([s.x + off.x, s.z + off.z, s.w])
		for mast: Array in m.get_meta("masts", []):
			things.append([mast[0].x + off.x, mast[0].z + off.z, ShipModel.mast_radius(m)])
	var way := Vector2(b.x - a.x, b.z - a.z)
	if way.length() < 0.6:
		return
	var dir := way.normalized()
	var hits: Array = []
	for t: Array in things:
		var c := Vector2(t[0] - a.x, t[1] - a.z)
		var along := c.dot(dir)
		var beside := c.cross(dir)  # (+ = it lies on the left of the way)
		var room: float = float(t[2]) + 0.38
		if along > 0.3 and along < way.length() - 0.3 and absf(beside) < room:
			var by := dir.orthogonal() * (-room if beside > 0.0 else room)
			var p := Vector2(t[0], t[1]) + by
			if absf(t[0]) > 0.9 and absf(p.x) > absf(t[0]):  # (what stands by the rail is passed on the inside)
				p = Vector2(t[0], t[1]) - by
			hits.append([along, p])
	hits.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for k in mini(hits.size(), 4):
		legs.insert(_i + k, {"on": on, "at": Vector3(hits[k][1].x, lerpf(a.y, b.y, hits[k][0] / way.length()), hits[k][1].y), "how": l.how, "round": true})


## Ashore from a hull: only as far as legs carry. Further off = into the water beside her; they swim the rest.
func _no_flight(l: Dictionary) -> void:
	var a := place(_from)
	var far := Vector3(l.at.x - a.x, 0.0, l.at.z - a.z)
	if far.length() <= LEAP:
		return
	var at := a + far.normalized() * 3.0
	l.at = Vector3(at.x, minf(-1.2, a.y), at.z)
	legs.resize(_i + 1)


const ShipModel := preload("res://src/view/ship_model.gd")


## Something solid between here and there (a house, a pier, a mast of the world): another place along her rail.
func _clear(l: Dictionary) -> void:
	var on: Node3D = l.on if is_instance_valid(l.on) else null
	if on == null or not body.is_inside_tree():
		return
	var space := body.get_world_3d().direct_space_state
	var a := place(_from) + Vector3.UP * 1.1
	for shift: float in [0.0, 1.5, -1.5, 3.0, -3.0]:
		var at: Vector3 = l.at + Vector3(0.0, 0.0, shift)
		var b := on.to_global(at) + Vector3.UP * 1.1
		var q := PhysicsRayQueryParameters3D.create(a, b, 1)
		q.exclude = [body.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or on.is_ancestor_of(hit.collider) or hit.collider == on or _of_from(hit.collider):
			l.at = at
			return


func _of_from(c: Object) -> bool:
	var on: Variant = _from.get("on")
	return typeof(on) == TYPE_OBJECT and is_instance_valid(on) and (c == on or (on as Node).is_ancestor_of(c))


## The end of a yard, on one of the two ships, high over the gap: {} = none, nobody swings.
func _yard_between(a: Vector3, b: Vector3, ships: Array) -> Dictionary:
	var best := {}
	var near := INF
	var middle := (a + b) * 0.5
	for on: Variant in ships:
		if typeof(on) != TYPE_OBJECT or not is_instance_valid(on):
			continue
		var m := ShipModel.model_of(on)
		if m == null:
			continue
		var long := float(m.get_meta("length"))
		for mast: Array in m.get_meta("masts", []):
			var foot: Vector3 = m.global_transform * (mast[0] as Vector3)
			var side := signf((on as Node3D).to_local(middle).x)
			var top := foot + Vector3.UP * float(mast[1]) * 0.72 + (on as Node3D).global_basis.x.normalized() * side * long * 0.15
			var off := Vector2(top.x - middle.x, top.z - middle.z).length()
			if top.y - maxf(a.y, b.y) > 4.0 and off < near:
				near = off
				best = leg(top, "yard", on)
	return best if near < 14.0 else {}


## The line they go along, from rail to rail through their hands.
func _stretch_line(at: Vector3, a: Vector3, b: Vector3) -> void:
	_hang(at, b + Vector3.UP * 1.9 if _t < 0.5 else a + Vector3.UP * 1.9)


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
