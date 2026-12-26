extends MeshInstance3D
## The air a blade cuts: a thin streak behind its outer third, there for a moment (2026-12-26: it was wide white sheets
## hanging about the fight). SwingTrail.run(held, seconds): `held` = the weapon in the hand (weapons.gd "Held"). Looks only.

const LAST := 0.085  ## seconds a piece of the streak lives
const FASTEST := 4.0  ## m/s of the tip below which there is nothing to see

var _held: Node3D
var _tip := Vector3(0, 0.8, 0)  ## the blade's point, in the weapon's own space
var _left := 0.0
var _row: Array = []  ## [age, inner point, tip, strength], newest first (world)


static func run(held: Node3D, seconds: float) -> void:
	if held == null or not held.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var t: Node = held.get_node_or_null("Trail")
	if t == null:
		t = (load("res://src/view/swing_trail.gd") as GDScript).new()
		t.name = "Trail"
		t._held = held
		t._tip = _point(held)
		held.add_child(t)
	t._left = seconds
	t._row.clear()


## Where the blade ends: it runs up +Y out of the fist (weapons.gd).
static func _point(held: Node3D) -> Vector3:
	var top := 0.25
	var into := held.global_transform.affine_inverse()
	for m: MeshInstance3D in held.find_children("*", "MeshInstance3D", true, false):
		var box := (into * m.global_transform) * m.get_aabb()
		top = maxf(top, box.end.y)
	return Vector3(0, minf(top, 1.3), 0)


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = ImmediateMesh.new()
	extra_cull_margin = 3.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	material_override = m


func _process(delta: float) -> void:
	var im := mesh as ImmediateMesh
	im.clear_surfaces()
	if _left <= 0.0 and _row.is_empty():
		return
	_left -= delta
	for r: Array in _row:
		r[0] += delta
	while not _row.is_empty() and _row[-1][0] > LAST:
		_row.pop_back()
	if _left > 0.0 and is_instance_valid(_held):
		var tip := _held.global_transform * _tip
		var speed := 0.0 if _row.is_empty() else (tip - (_row[0][2] as Vector3)).length() / maxf(delta, 0.001)
		_row.push_front([0.0, _held.global_transform * (_tip * 0.62), tip, clampf((speed - FASTEST) / 9.0, 0.0, 1.0)])
	if _row.size() < 2:
		return
	var at: Vector3 = _row[0][2]
	global_transform = Transform3D(Basis.IDENTITY, at)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for r: Array in _row:
		var a: float = 0.30 * float(r[3]) * (1.0 - float(r[0]) / LAST)
		im.surface_set_color(Color(0.9, 0.93, 1.0, 0.0))
		im.surface_add_vertex(r[1] - at)
		im.surface_set_color(Color(0.95, 0.97, 1.0, a))
		im.surface_add_vertex(r[2] - at)
	im.surface_end()
