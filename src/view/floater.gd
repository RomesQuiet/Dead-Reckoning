extends RigidBody3D
## Something that floats (developer, 2026-12-12: "floating objects"): a barrel, a crate, a plank, a broken spar. A real
## rigid body: the water holds it up at four points under it (each pushed up by the water it displaces, as deep as it
## sits), so it bobs, tips and rolls on the swell and the ripples, drifts with the current and the wind, is pushed by a
## ship's wake and by you swimming into it, and settles as deep as its wood is light (`density` vs water).
## Made by Flotsam.spawn (wrecks, smashed boats); group "floater" and "water_body" (water_sim.gd: it makes ripples too).

const Waves := preload("res://src/sim/waves.gd")
const WaterSim := preload("res://src/view/water_sim.gd")
const SLEEP_RANGE := 160.0  ## beyond this from you it stops (frozen, hidden) until you come back
const LIFE := 900.0  ## seconds before it drifts out of the story (when you are not near)
const SEA := -0.4

var kind := "barrel"
var good := ""  ## what is in it, or what it is worth ("" = nothing): flotsam.gd, breakage.gd
var units := 0
var size := 1.0  ## its biggest dimension (m)
var density := 0.55  ## x water's: how deep it floats
var extent := Vector3.ONE * 0.5  ## half its box
var _born := 0.0
var _under := 0.0  ## 0..1 how much of it is in the water (last step)


func _ready() -> void:
	add_to_group("floater")
	add_to_group("water_body")
	collision_layer = 1 << 4  # layer 5: floating things
	collision_mask = 1 | 2 | 4 | 8 | 16  # the world, you, boats, people, each other
	_born = Time.get_ticks_msec() / 1000.0
	continuous_cd = false
	can_sleep = false
	gravity_scale = 1.0


## How much of it is under the water now (0..1): water_sim.gd sizes its hollow by this.
func submerged() -> float:
	return _under


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var far := player != null and player.global_position.distance_to(global_position) > SLEEP_RANGE
	if far != freeze:
		freeze = far
		visible = not far
	if far:
		if Time.get_ticks_msec() / 1000.0 - _born > LIFE:
			lose()
		return


## Gone under for good: what is in it lies on the sea floor.
func lose() -> void:
	if good != "" and units > 0 and not is_queued_for_deletion():
		load("res://src/view/flotsam.gd").down(get_tree(), good, float(units))
	queue_free()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var at := state.transform.origin
	var level := WaterSim.level_at(at)
	if at.y > level + 6.0 + size:
		_under = 0.0
		return
	var sea := absf(level - SEA) < 0.01
	var gen := get_tree().get_first_node_in_group("world_gen")
	var depth := 60.0
	if sea and gen and gen.get("terrain") and gen.terrain.terrain:
		depth = clampf(SEA - gen.terrain.terrain.height_fast(at.x, at.z), 0.0, 60.0)
	var g := 9.81
	var lift_each := mass * g / density / 4.0  # fully under, the four points lift its whole volume of water
	var under := 0.0
	var b := state.transform.basis
	for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var local := Vector3(c.x * extent.x, 0.0, c.y * extent.z)
		var p := at + b * local
		var surface := level + WaterSim.height_at(p)
		if sea:
			surface += Waves.surface_at(p.x, p.z, depth)
		var bottom := p.y - extent.y
		var wet := clampf((surface - bottom) / (2.0 * extent.y), 0.0, 1.0)
		if wet <= 0.0:
			continue
		under += wet / 4.0
		state.apply_force(Vector3.UP * lift_each * wet, p - at)
	_under = under
	if under <= 0.0:
		state.linear_velocity *= 1.0 - minf(0.05 * state.step, 1.0)
		return
	# The water drags it along with itself: the current or a river, the waves' to-and-fro, a wake's push, the wind on it.
	var flow: Vector2 = load("res://src/view/player/player.gd").water_flow(at)
	var world := get_node_or_null("/root/World")
	if world:
		flow += world.wind_at(Vector2(at.x, at.z)) * 0.02 * (1.0 - under)
	var water_v := Vector3(flow.x, WaterSim.live.bridge.Rise(at.x, at.z) if WaterSim.live and WaterSim.live.bridge else 0.0, flow.y)
	state.apply_central_force((water_v - state.linear_velocity) * mass * 1.6 * under)
	state.angular_velocity *= 1.0 - minf(1.8 * under * state.step, 1.0)


# --- Flotsam: things come loose (a wreck, a smashed boat) ---

const KINDS := {
	"barrel": {"box": Vector3(0.32, 0.45, 0.32), "density": 0.45, "color": Color(0.42, 0.28, 0.16)},
	"crate": {"box": Vector3(0.45, 0.4, 0.45), "density": 0.6, "color": Color(0.55, 0.42, 0.25)},
	"plank": {"box": Vector3(0.15, 0.05, 1.6), "density": 0.5, "color": Color(0.48, 0.34, 0.2)},
	"spar": {"box": Vector3(0.14, 0.14, 3.2), "density": 0.55, "color": Color(0.4, 0.29, 0.18)},
}
const MAX_FLOATING := 70  ## more than this and the oldest drift away


## A floating thing of `kind` at `at` (a world position), given a shove.
static func spawn(tree: SceneTree, kind: String, at: Vector3, shove := Vector3.ZERO) -> RigidBody3D:
	var root: Node = tree.current_scene if tree.current_scene else tree.root
	if root == null or not KINDS.has(kind):
		return null
	var holder := root.get_node_or_null("Flotsam")
	if holder == null:
		holder = Node3D.new()
		holder.name = "Flotsam"
		root.add_child(holder)
	if holder.get_child_count() >= MAX_FLOATING:
		var me := tree.get_first_node_in_group("player") as Node3D
		var far: Node3D = holder.get_child(0)  # (the one furthest from you: never one before your eyes)
		for o: Node3D in holder.get_children():
			if me and not o.is_queued_for_deletion() and (far.is_queued_for_deletion() or o.global_position.distance_squared_to(me.global_position) > far.global_position.distance_squared_to(me.global_position)):
				far = o
		far.lose()
	var spec: Dictionary = KINDS[kind]
	var box: Vector3 = spec.box
	var f: RigidBody3D = load("res://src/view/floater.gd").new()
	f.name = "%s%d" % [kind.capitalize(), randi() % 100000]
	f.kind = kind
	f.extent = box
	f.size = maxf(box.x, maxf(box.y, box.z)) * 2.0
	f.density = float(spec.density)
	f.mass = maxf(box.x * box.y * box.z * 8.0 * 1000.0 * f.density, 2.0)
	var shape := CollisionShape3D.new()
	var mesh := MeshInstance3D.new()
	if kind == "barrel":
		var cyl := CylinderShape3D.new()
		cyl.radius = box.x
		cyl.height = box.y * 2.0
		shape.shape = cyl
		var cm := CylinderMesh.new()
		cm.top_radius = box.x * 0.9
		cm.bottom_radius = box.x * 0.9
		cm.height = box.y * 2.0
		cm.radial_segments = 12
		mesh.mesh = cm
	else:
		var bs := BoxShape3D.new()
		bs.size = box * 2.0
		shape.shape = bs
		var bm := BoxMesh.new()
		bm.size = box * 2.0
		mesh.mesh = bm
	const Props := preload("res://src/view/props.gd")
	if kind == "barrel" and Props.has("barrel_a"):
		var real := Props.size("barrel_a")
		mesh.mesh = Props.mesh("barrel_a")
		mesh.scale = Vector3(box.x * 2.0 / real.x, box.y * 2.0 / real.y, box.z * 2.0 / real.z)
		mesh.position.y = -box.y
	else:
		mesh.material_override = preload("res://src/view/prop_maker.gd").material("wood")
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(shape)
	f.add_child(mesh)
	holder.add_child(f)
	f.global_position = at
	f.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU) if kind == "barrel" else Vector3(0.0, randf() * TAU, 0.0)
	f.linear_velocity = shove
	f.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	return f
