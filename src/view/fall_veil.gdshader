shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// A waterfall seen from afar (terrain_view._waterfall): white water streaming down in ropes and gaps, thicker at the
// lip and foot. Close up the GPU particles take over (terrain_view swaps them). UV = metres (across, down the fall),
// UV2.x = 0..1 across.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void fragment() {
	float down = UV.y;
	float s1 = texture(noise_tex, vec2(UV.x * 0.11, down * 0.012 - TIME * 0.32)).r;
	float s2 = texture(noise_tex, vec2(UV.x * 0.37 + 0.3, down * 0.035 - TIME * 0.85)).r;
	float ropes = smoothstep(0.32, 0.78, s1 * 0.65 + s2 * 0.55);
	float sides = smoothstep(0.0, 0.14, UV2.x) * smoothstep(1.0, 0.86, UV2.x);
	float foam_foot = smoothstep(0.75, 1.0, UV2.y);  // churned white where it lands
	ALBEDO = vec3(0.88, 0.94, 1.0) * (0.78 + 0.22 * ropes + 0.1 * foam_foot);
	ALPHA = clamp((0.35 + 0.55 * ropes + 0.3 * foam_foot) * sides, 0.0, 0.95);
}
