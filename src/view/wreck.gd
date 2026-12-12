extends Node3D
## A ship going down (developer, 2026-12-12: "sinking ships"). When any ship is sunk its looks are copied into a Wreck
## (the ship itself leaves the game as before: crew, cargo and word are unchanged): she takes on water, settles,
## lists to one side and goes down by the head or the stern, the sea round her pulled down and boiling with bubbles
## and foam, barrels, crates, planks and spars breaking loose and floating up. Bigger ships take longer.
## Wreck.sink(ship) from every place a ship is sunk (merchant_ship, navy_patrol, order_ship, traffic_boat, boat).

const WaterSim := preload("res://src/view/water_sim.gd")
const Floater := preload("res://src/view/floater.gd")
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


## Copies `ship`'s looks into a wreck that sinks where she lies. Returns the wreck (null if there was nothing to show).
static func sink(ship: Node3D, ship_length := 0.0) -> Node3D:
	if ship == null or not ship.is_inside_tree():
		return null
	var tree := ship.get_tree()
	var root: Node = tree.current_scene if tree.current_scene else tree.root
	if root == null:
		return null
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
		copy.material_override = g.material_override
		copy.cast_shadow = g.cast_shadow
		w.add_child(copy)
		copy.transform = inv * g.global_transform
	if w.get_child_count() == 0:
		w.queue_free()
		return null
	w._begin()
	return w


func _begin() -> void:
	add_to_group("wreck")
	var r := randf()
	duration = lerpf(18.0, 55.0, clampf(length / 70.0, 0.0, 1.0)) * randf_range(0.85, 1.15)
	_list = randf_range(0.25, 0.9) * (1.0 if r < 0.5 else -1.0)
	_trim = randf_range(0.15, 0.55) * (1.0 if randf() < 0.6 else -1.0)
	_start = transform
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
	# Slowly at first (water pouring in), faster at the end (she loses the last of her buoyancy and goes).
	var sunk := k * k * (3.0 - 2.0 * k)
	var down := pow(k, 1.6) * (length * 0.55 + 6.0)
	var lean := Basis.from_euler(Vector3(_trim * smoothstep(0.3, 1.0, k), 0.0, _list * smoothstep(0.0, 0.7, k)))
	transform = Transform3D(_start.basis * lean, _start.origin + Vector3(0.0, -down, 0.0))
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
		WaterSim.poke(p, clampf(length * 0.2, 2.0, 9.0), 0.0, 1.2)  # the sea closes over her: foam (the hollow is already filled)
		queue_free()
