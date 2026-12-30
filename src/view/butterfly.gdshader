shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Two wings that beat, each to its own time (src/view/ambience_view.gd). COLOR = the wings' colour.
uniform sampler2D wing : source_color, filter_linear_mipmap;
void vertex() {
	float own = fract(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.61 + COLOR.r * 7.0);
	float beat = sin(TIME * (17.0 + own * 6.0) + own * 40.0);
	VERTEX.y += abs(VERTEX.x) * (0.25 + beat * 1.1);
}
void fragment() {
	vec4 t = texture(wing, UV);
	ALBEDO = COLOR.rgb * t.rgb;
	ALPHA = t.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	BACKLIGHT = COLOR.rgb * 0.4;
	ROUGHNESS = 0.8;
}
