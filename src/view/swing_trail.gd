extends MeshInstance3D
## A blade's swing leaves a fading streak of light (2026-12-16, developer: "enhance the animations, specially combat").
## SwingTrail.run(held, seconds): `held` = the weapon node in the hand (weapons.gd "Held"); the streak runs from the
## grip to the farthest point of the blade, for `seconds`, then fades out. Looks only.

const KEEP := 14  ## samples in the streak (one per frame)

var _held: Node3D
var _reach := Vector3.ZERO  ## the blade's tip, in the hand's space
var _left := 0.0
var _base: Array[Vector3] = []
var _tip: Array[Vector3] = []


static func run(held: Node3D, seconds: float) -> void:
	if held == null or not held.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var t: Node = held.get_node_or_null("Trail")
	if t == null:
		t = (load("res://src/view/swing_trail.gd") as GDScript).new()
		t.name = "Trail"
		held.add_child(t)
		t._held = held
		t._reach = _far_point(held)
	t._left = seconds
	t._base.clear()
	t._tip.clear()


static func _far_point(held: Node3D) -> Vector3:
	var far := Vector3(0, 0, 0.6)
	for m: MeshInstance3D in held.find_children("*", "MeshInstance3D", true, false):
		var end: Vector3 = held.global_transform.affine_inverse() * (m.global_transform * m.get_aabb().get_center())
		if end.length() > far.length():
			far = end * 1.15
	return far


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material_override = m
	global_transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	var im := mesh as ImmediateMesh
	im.clear_surfaces()
	if _left <= 0.0 and _base.is_empty():
		return
	_left -= delta
	if _left > 0.0:
		_base.push_front(_held.global_transform * (_reach * 0.35))
		_tip.push_front(_held.global_transform * _reach)
	if _base.size() > KEEP or (_left <= 0.0 and not _base.is_empty()):
		_base.pop_back()
		_tip.pop_back()
	if _base.size() < 2:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _base.size():
		var a := 0.55 * (1.0 - float(i) / float(_base.size()))
		im.surface_set_color(Color(0.85, 0.9, 1.0, a * 0.3))
		im.surface_add_vertex(_base[i])
		im.surface_set_color(Color(1.0, 1.0, 1.0, a))
		im.surface_add_vertex(_tip[i])
	im.surface_end()
