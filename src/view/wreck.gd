extends Node3D
## A ship going down (developer, 2026-12-12: "sinking ships"). When any ship is sunk its looks are copied into a Wreck
## (the ship itself leaves the game as before: crew, cargo and word are unchanged): she takes on water, settles,
## lists to one side and goes down by the head or the stern, the sea round her pulled down and boiling with bubbles
## and foam, barrels, crates, planks and spars breaking loose and floating up. Bigger ships take longer.
## Wreck.sink(ship) from every place a ship is sunk (merchant_ship, navy_patrol, order_ship, traffic_boat, boat).

const WaterSim := preload("res://src/view/water_sim.gd")
const Floater := preload("res://src/view/floater.gd")
const Pose := preload("res://src/view/wreck_pose.gd")
const ShipModel := preload("res://src/view/ship_model.gd")
const SEA := -0.4

var length := 20.0
var time := 0.0
var duration := 30.0  ## seconds from the last shot to gone
var _list := 0.0  ## how far she rolls over (rad, + or -)
var _trim := 0.0  ## bow down (+) or stern down (-) at the end (rad)
var _start := Transform3D.IDENTITY
var _bubbles: CPUParticles3D = null
var _loose := 0  ## pieces still to come up
var _dip := 0.0  ## how deep a hollow she holds in the sea now (m): deepened as she goes, filled in when she's under
var riders: Array = []  ## [person, where they stand on her]: carried down until the water takes them
var _was := Transform3D.IDENTITY


## Copies `ship`'s looks into a wreck that sinks where she lies. Returns the wreck (null if there was nothing to show).
## cargo = {good: units} that was in her hold: it comes up or goes down (flotsam.gd).
static func sink(ship: Node3D, ship_length := 0.0, cargo := {}) -> Node3D:
	if ship == null or not ship.is_inside_tree():
		return null
	var tree := ship.get_tree()
	load("res://src/view/flotsam.gd").spill(tree, ship.global_transform.orthonormalized(), ship_length if ship_length > 0.0 else (float(ship.hit_radius()) / 0.45 if ship.has_method("hit_radius") else 20.0), cargo)
	var root: Node = tree.current_scene if tree.current_scene else tree.root
	if root == null:
		return null
	load("res://src/view/happenings.gd").tell("sunk", ship.global_position, str(ship.entry.get("name", "a ship")).capitalize() if "entry" in ship else "a ship", ship.get("_you_shot") == true)
	var w: Node3D = load("res://src/view/wreck.gd").new()
	w.name = "Wreck%d" % (randi() % 100000)
	if ship_length <= 0.0:
		ship_length = float(ship.hit_radius()) / 0.45 if ship.has_method("hit_radius") else 20.0
	w.length = clampf(ship_length, 5.0, 80.0)
	root.add_child(w)
	w.global_transform = Transform3D(ship.global_basis.orthonormalized(), Vector3(ship.global_position.x, SEA, ship.global_position.z))
	# Only what you see: every mesh under the ship, where it is now (scripts, colliders, crew and flags stay behind).
	var inv := w.global_transform.affine_inverse()
	for m: Node in ship.find_children("*", "GeometryInstance3D", true, false):
		var g := m as GeometryInstance3D
		if not g.is_visible_in_tree() or g is CPUParticles3D or g is GPUParticles3D or g is Label3D:
			continue
		var copy: GeometryInstance3D = null
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			var mi := MeshInstance3D.new()
			mi.mesh = (g as MeshInstance3D).mesh
			mi.skeleton = NodePath()
			for s in mi.mesh.get_surface_count():
				var sm := (g as MeshInstance3D).get_surface_override_material(s)
				if sm:
					mi.set_surface_override_material(s, sm)
			copy = mi
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			var mm := MultiMeshInstance3D.new()
			mm.multimesh = (g as MultiMeshInstance3D).multimesh
			copy = mm
		if copy == null:
			continue
		copy.visibility_range_begin = g.visibility_range_begin
		copy.visibility_range_end = g.visibility_range_end
		for k: String in ["sail_tone", "sail_two", "worn"]:
			var v: Variant = g.get_instance_shader_parameter(k)
			if v != null:
				copy.set_instance_shader_parameter(k, v)
		copy.material_override = g.material_override
		copy.cast_shadow = g.cast_shadow
		w.add_child(copy)
		copy.transform = inv * g.global_transform
	if w.get_child_count() == 0:
		w.queue_free()
		return null
	w._begin()
	var gen := tree.get_first_node_in_group("world_gen")
	if gen and gen.has_node("Wrecks"):  # (she will be found there: wrecks.gd)
		w._floor = gen.get_node("Wrecks").floor_under(ship, ship.global_position.x, ship.global_position.z)
		w._remember(gen.get_node("Wrecks"), ship)
	w._take_people(ship)
	return w


## What is left of her when she has gone down: noted once she lies there.
func _remember(wrecks: Node, ship: Node3D) -> void:
	var before: int = wrecks.list.size()
	wrecks.note(ship, global_rotation.y, _list, _trim)
	if wrecks.list.size() > before or wrecks.list.size() == wrecks.MOST:
		var w: Dictionary = wrecks.list.back()
		w.x = global_position.x
		w.z = global_position.z
		wrecks.list.erase(w)
		_note = w


var _note := {}
var _floor := 1000.0


func _begin() -> void:
	add_to_group("wreck")
	var r := randf()
	duration = lerpf(18.0, 55.0, clampf(length / 70.0, 0.0, 1.0)) * randf_range(0.85, 1.15)
	_list = randf_range(0.25, 0.9) * (1.0 if r < 0.5 else -1.0)
	_trim = randf_range(0.15, 0.55) * (1.0 if randf() < 0.6 else -1.0)
	_start = transform
	_was = global_transform
	_loose = clampi(int(length / 3.0), 3, 18)
	if DisplayServer.get_name() != "headless":
		_bubbles = CPUParticles3D.new()
		_bubbles.amount = 60
		_bubbles.lifetime = 1.2
		_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_bubbles.emission_box_extents = Vector3(length * 0.15, 0.1, length * 0.4)
		_bubbles.direction = Vector3.UP
		_bubbles.spread = 25.0
		_bubbles.initial_velocity_min = 0.6
		_bubbles.initial_velocity_max = 2.2
		_bubbles.gravity = Vector3(0, -3.0, 0)
		_bubbles.scale_amount_min = 0.5
		_bubbles.scale_amount_max = 1.6
		var q := QuadMesh.new()
		q.size = Vector2(0.25, 0.25)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_color = Color(0.92, 0.97, 1.0, 0.8)
		q.material = m
		_bubbles.mesh = q
		_bubbles.local_coords = false
		get_parent().add_child(_bubbles)
		_bubbles.global_position = Vector3(global_position.x, SEA + 0.1, global_position.z)


## How far she has gone (0 afloat .. 1 under).
func progress() -> float:
	return clampf(time / duration, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	time += delta
	var k := progress()
	var sunk := k * k * (3.0 - 2.0 * k)
	var pose := Pose.pose(k, length, _list, _trim, _start.origin, _start.basis)
	pose.origin.y = maxf(pose.origin.y, -maxf(_floor - length * 0.05, 0.4))  # (no further than the sea floor)
	transform = Transform3D(_start.basis * pose.basis, _start.origin + pose.origin)
	_carry()
	# The sea round her: pulled down where she goes, boiling with foam.
	var p := global_position
	var want := 0.0 if k >= 0.98 else clampf(length * 0.012, 0.1, 0.6) * (0.4 + sunk)
	var fwd := -global_basis.z
	for s in [-0.35, 0.0, 0.35]:
		var at: Vector3 = p + fwd * length * float(s)
		WaterSim.poke(at, clampf(length * 0.12, 1.5, 6.0), -(want - _dip) / 1.7, 0.05 * delta * 60.0 if k < 0.98 else 0.0)
	_dip = want
	if _bubbles:
		_bubbles.emitting = k > 0.05 and k < 1.0
	# Pieces break loose and come up.
	while _loose > 0 and randf() < delta * 1.6 * (0.4 + sunk):
		_loose -= 1
		var kinds := ["barrel", "crate", "plank", "plank", "spar", "barrel"]
		var off := Vector3(randf_range(-0.3, 0.3) * length * 0.3, 0.0, randf_range(-0.45, 0.45) * length)
		var at := Vector3(p.x, SEA + 0.4, p.z) + global_basis * off
		at.y = SEA + 0.4
		Floater.spawn(get_tree(), kinds[randi() % kinds.size()], at, Vector3(randf_range(-1, 1), 1.5, randf_range(-1, 1)))
	if k >= 1.0:
		if _bubbles:
			_bubbles.emitting = false
			get_tree().create_timer(2.0).timeout.connect(_bubbles.queue_free)
		var gen := get_tree().get_first_node_in_group("world_gen")
		if not _note.is_empty() and gen and gen.has_node("Wrecks"):
			gen.get_node("Wrecks").list.append(_note)
		WaterSim.poke(p, clampf(length * 0.2, 2.0, 9.0), 0.0, 1.2)  # the sea closes over her: foam (the hollow is already filled)
		queue_free()


## Everyone on her deck stays on it (developer, 2026-12-13): her crew, whoever is fighting there, and you.
func _take_people(ship: Node3D) -> void:
	var tree := get_tree()
	var people: Array = []
	var gen := tree.get_first_node_in_group("world_gen")
	var life: Node = gen.get_node_or_null("ShipLife") if gen else null
	if life and life.crews.has(ship):
		people = life.everybody(ship)
	var model := ShipModel.model_of(ship)
	var deck := 0.0
	var half := Vector2(length * 0.15, length * 0.45)
	if model:
		var c: Dictionary = ShipModel.CLASSES[model.get_meta("kind")]
		deck = float(c.deck)
		half = Vector2(length * float(c.beam) * 0.45, length * 0.48)
	else:
		for n: Node3D in people:  # (nothing to stand on: in the water at once)
			_leave(n)
		return
	for n: Node3D in people:
		load("res://src/view/transit.gd").stop(n)
		n.set_physics_process(false)
		n.set_meta("on_ship", true)
	var inv := global_transform.affine_inverse()
	for n: Node3D in people:
		var at := inv * n.global_position
		riders.append([n, Vector3(clampf(at.x, -half.x, half.x), deck + 0.05, clampf(at.z, -half.y, half.y))])
	var body := StaticBody3D.new()  # something for you to stand on as she goes
	body.name = "Deck"
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(half.x * 2.0, 0.4, half.y * 2.0)
	shape.shape = box
	shape.position.y = deck - 0.2
	body.add_child(shape)
	add_child(body)


## Off her: the living swim and are nobody's crew any more (ship_life.gd), the dead and the bound are the sea's.
func _leave(n: Node3D) -> void:
	if n.knocked_out:
		n.remove_meta("on_ship")
		n.set_physics_process(false)
		get_node("/root/Errands").bodies.let_fall(n)
	else:
		get_tree().get_first_node_in_group("world_gen").get_node("ShipLife").adrift(n)


## The crew go down with the deck and swim when the water reaches them; you are carried while you stand on her.
func _carry() -> void:
	var moved := global_transform * _was.affine_inverse()
	_was = global_transform
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player and player.get("_boat") == null and has_node("Deck"):
		var on := global_transform.affine_inverse() * player.global_position
		var box := (get_node("Deck").get_child(0) as CollisionShape3D)
		var size: Vector3 = (box.shape as BoxShape3D).size
		if absf(on.x) < size.x / 2.0 and absf(on.z) < size.z / 2.0 and absf(on.y - box.position.y - 0.2) < 1.2 and player.global_position.y > SEA - 1.0:
			player.global_position = moved * player.global_position
	for r: Array in riders.duplicate():
		var n: Variant = r[0]
		if not is_instance_valid(n):
			riders.erase(r)
			continue
		var at: Vector3 = global_transform * (r[1] as Vector3)
		n.global_position = at
		if at.y < SEA - 1.0 or time >= duration:  # the deck is under: they're on their own (they float)
			riders.erase(r)
			_leave(n)
