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
		var s := Shader.new()
		s.code = "shader_type spatial; render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec4 tint : source_color; instance uniform float life = 1.0;
void vertex() { float z = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz); MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]); VERTEX *= (0.7 + 0.12 * z); VERTEX.z += 0.25; }
void fragment() { vec2 p = (UV - 0.5) * 2.0; float a = life * 1.5708; p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p; float r = length(p); float star = 0.012 / (abs(p.x * p.y) * 6.0 + 0.012) * (1.0 - smoothstep(0.1, 1.0, r)) + exp(-r * r * 26.0); float k = sin(clamp(life, 0.0, 1.0) * PI); ALBEDO = tint.rgb * star * k * 3.0 * (1.0 - smoothstep(0.55, 0.95, r)); }"
		var m := ShaderMaterial.new()
		m.shader = s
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
