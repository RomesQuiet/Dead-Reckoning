shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// A waterfall seen from afar (terrain_view._waterfall): a curved sheet of white water streaming down in ropes and gaps,
// thin at its edges, glassy and green-blue where it is thick near the lip, churned white where it lands, lit by the sun
// with light shining through it (2026-12-14: it was a flat white panel: falls read as stairs). Close up the GPU
// particles take over (terrain_view swaps them). UV = metres (across, down the fall), UV2 = 0..1 (across, down).
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void fragment() {
	float down = UV.y;
	float s1 = texture(noise_tex, vec2(UV.x * 0.11, down * 0.012 - TIME * 0.32)).r;
	float s2 = texture(noise_tex, vec2(UV.x * 0.37 + 0.3, down * 0.035 - TIME * 0.85)).r;
	float s3 = texture(noise_tex, vec2(UV.x * 0.9 + 0.6, down * 0.08 - TIME * 1.6)).r;
	float ropes = smoothstep(0.3, 0.8, s1 * 0.55 + s2 * 0.45 + s3 * 0.2);
	float sides = smoothstep(0.0, 0.2 + 0.1 * s2, UV2.x) * smoothstep(1.0, 0.8 - 0.1 * s1, UV2.x);  // ragged edges
	float lip = 1.0 - smoothstep(0.0, 0.25, UV2.y);   // smooth, glassy water as it pours over
	float foot = smoothstep(0.7, 1.0, UV2.y);         // churned white where it lands
	vec3 glassy = vec3(0.45, 0.62, 0.62);
	vec3 white = vec3(0.92, 0.95, 0.98);
	vec3 c = mix(white, glassy, lip * (1.0 - ropes) * 0.4);
	c *= 0.82 + 0.18 * ropes;
	ALBEDO = c;
	ROUGHNESS = mix(0.25, 0.8, ropes);
	SPECULAR = 0.5;
	BACKLIGHT = c * 0.6;
	ALPHA = clamp((0.06 + 0.8 * ropes + 0.35 * foot + 0.1 * lip) * sides, 0.0, 0.95);  // (2026-12-16) gaps see-through: 0.3 everywhere read as a dark slab on the hill
}
