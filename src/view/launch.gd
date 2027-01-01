extends Node3D
## A ship's boat under oars (ADR-023: a landing party slid in on a straight line from nowhere). She comes from her ship, or from out of
## your sight, gathers way, is rowed in, grounds, lies there while her people are ashore, and is rowed off again with them.

const Assets := preload("res://src/view/assets.gd")
const Waves := preload("res://src/sim/waves.gd")
const PULL := 2.4  ## m/s with two at the oars

var going := Vector2.INF  ## where she is being rowed to (INF = she lies still)
var speed := 0.0
var there := Callable()  ## called once when she gets there
var _oars: Array = []
var _stroke := 0.0


static func make(into: Node, at: Vector2, seed_ := 0) -> Node3D:
	var b: Node3D = load("res://src/view/launch.gd").new()
	b.name = "Launch"
	into.add_child(b, true)
	Assets.dress(b, "boat_fishing", seed_)
	var m := b.get_node_or_null("Model")
	if m:
		for s: Node in m.find_children("Sail*", "Node3D", false, false):  # (her sail is stowed: she is under oars)
			(s as Node3D).visible = false
	b.global_position = Vector3(at.x, -0.35, at.y)
	return b


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var wood: Material = preload("res://src/view/prop_maker.gd").material("wood")
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.5, 0.9]:
			var pin := Node3D.new()
			pin.position = Vector3(side * 1.0, 0.55, z)
			add_child(pin)
			var oar := MeshInstance3D.new()
			var rod := CylinderMesh.new()
			rod.top_radius = 0.025
			rod.bottom_radius = 0.03
			rod.height = 3.0
			rod.radial_segments = 6
			rod.rings = 1
			oar.mesh = rod
			oar.material_override = wood
			oar.rotation.z = side * PI * 0.42
			oar.position = Vector3(side * 0.75, -0.18, 0.0)
			pin.add_child(oar)
			_oars.append([pin, side])


func row_to(at: Vector2, then := Callable()) -> void:
	going = at
	there = then


## Rides along: somebody in her, held at their place until `until` says so (transit.gd "ride").
func seat(k: int) -> Vector3:
	return Vector3(0.45 if k % 2 else -0.45, 0.35, -1.1 + 0.95 * (k / 2))


func _physics_process(delta: float) -> void:
	var goal := going
	if goal == Vector2.INF:
		speed = move_toward(speed, 0.0, 1.0 * delta)
		if speed <= 0.0:
			return
		goal = Vector2(global_position.x, global_position.z) - Vector2(global_basis.z.x, global_basis.z.z)
	var to := Vector3(goal.x - global_position.x, 0.0, goal.y - global_position.z)
	var fwd := -global_basis.z
	var off := fwd.signed_angle_to(to, Vector3.UP) if to.length() > 0.05 else 0.0
	rotation.y += clampf(off, -0.55 * delta, 0.55 * delta)
	rotation.x = 0.0
	rotation.z = 0.0
	var want := PULL * clampf(1.2 - absf(off), 0.1, 1.0) * clampf(to.length() / 3.0, 0.25, 1.0) if going != Vector2.INF else 0.0
	speed = move_toward(speed, want, 0.9 * delta)
	var way := -global_basis.z * speed * delta
	global_position += Vector3(way.x, 0.0, way.z)
	global_position.y = -0.35 + clampf(Waves.surface_at(global_position.x, global_position.z, 3.0), -0.5, 0.5) if to.length() > 2.0 else global_position.y
	_stroke += delta * 2.6 * (1.0 if going != Vector2.INF else 0.0)
	for o: Array in _oars:
		(o[0] as Node3D).rotation = Vector3(0.0, sin(_stroke) * 0.55 * o[1], maxf(sin(_stroke + PI / 2.0), 0.0) * 0.22 * o[1])
	if going != Vector2.INF and to.length() < 1.3:
		going = Vector2.INF
		var then := there
		there = Callable()
		if then.is_valid():
			then.call()
