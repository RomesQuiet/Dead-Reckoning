extends RefCounted
## The light that runs along a blade (or a fist) as a blow begins: gold = you can parry it, red = get out of the way
## (2026-12-26: the whole person used to be painted yellow or red). Looks only.

const GOLD := Color(1.0, 0.82, 0.36)
const RED := Color(1.0, 0.16, 0.07)
static var _mat := {}


static func at(on: Node3D, color: Color, tip := Vector3.ZERO, seconds := 0.30) -> void:
	if on == null or not on.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if not _mat.has(color):
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/view/glint.gdshader")  # (a file: made ready behind the loading screen; it was built in the middle of the first blow, 35 ms)
		m.set_shader_parameter("tint", color)
		_mat[color] = m
	var q := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55) * (1.35 if color == RED else 1.0)
	q.mesh = quad
	q.material_override = _mat[color]
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(q)
	q.position = tip
	q.set_instance_shader_parameter("life", 0.0)
	var t := q.create_tween()
	t.tween_method(func(v: float) -> void: q.set_instance_shader_parameter("life", v), 0.0, 1.0, seconds)
	t.tween_callback(q.queue_free)
