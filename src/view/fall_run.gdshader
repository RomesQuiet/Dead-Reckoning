shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// A waterfall (terrain_view._run_sheet): white water lying on its own course, from the river above the lip to the river below
// the foot, streaming down in ropes with glassy gaps between them, churned white where it lands (2026-12-28: only
// particles were left close up, and they fell into the rock: bare stone between the lip and the pool).
// UV = metres (across, down the run), UV2.x = 0..1 across, COLOR = (how steep 0..1, 0 at both ends, how near the foot 0..1).
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
const float V = 6.0;  // m/s, the same everywhere: with a speed for each place the streaks would be torn apart

varying vec3 up_n;

void vertex() {
	float middle = sin(clamp(UV2.x, 0.0, 1.0) * PI);
	float h = sin(UV.y * 0.9 - TIME * V * 0.9 + UV.x * 0.8) * 0.6 + sin(UV.y * 1.7 - TIME * V * 1.7 - UV.x * 1.7) * 0.4;
	VERTEX += NORMAL * h * 0.12 * middle * (0.3 + 0.7 * COLOR.r);
	up_n = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float steep = COLOR.r;
	float churn = COLOR.b;
	float s1 = texture(noise_tex, vec2(UV.x * 0.11, (UV.y - TIME * V * 0.8) * 0.020)).r;
	float s2 = texture(noise_tex, vec2(UV.x * 0.37 + 0.3, (UV.y - TIME * V) * 0.045)).r;
	float s3 = texture(noise_tex, vec2(UV.x * 1.1 + 0.6, (UV.y - TIME * V * 1.25) * 0.11)).r;
	float ropes = smoothstep(0.34, 0.70, s1 * 0.45 + s2 * 0.35 + s3 * 0.25);
	ropes = max(ropes, churn * smoothstep(0.25, 0.55, s2 * 0.5 + s3 * 0.5));
	float sides = smoothstep(0.0, 0.10 + 0.12 * s2, UV2.x) * smoothstep(1.0, 0.90 - 0.12 * s1, UV2.x);  // ragged edges
	vec3 c = mix(vec3(0.40, 0.58, 0.61), vec3(0.92, 0.95, 0.98), clamp(ropes + 0.2 * steep, 0.0, 1.0));
	NORMAL = normalize(up_n + vec3((s3 - 0.5) * 0.5, (s2 - 0.5) * 0.5, 0.0));
	ALBEDO = c;
	ROUGHNESS = mix(0.2, 0.8, ropes);
	SPECULAR = 0.5;
	BACKLIGHT = c * 0.5;
	ALPHA = clamp((0.58 + 0.38 * ropes) * sides * COLOR.g, 0.0, 0.96);
}
