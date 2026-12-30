shader_type spatial;
render_mode cull_disabled, depth_draw_never, blend_mix;
global uniform vec4 sea_sky : source_color;
// The sheet of water spilling over a fountain bowl's lip (2026-12-17): thin streaks running down it, clearer at the
// lip, breaking into white at the bottom where it falls into the basin. UV.x round the lip, UV.y down the fall.

uniform vec3 color : source_color = vec3(0.82, 0.9, 0.95);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float streak = vnoise(vec2(UV.x * 140.0, UV.y * 3.0 - TIME * 4.5)) * 0.6 + vnoise(vec2(UV.x * 380.0, UV.y * 7.0 - TIME * 6.0)) * 0.4;
	float broken = smoothstep(0.55, 1.0, UV.y);  // it breaks up as it falls
	float gaps = smoothstep(0.25 + broken * 0.35, 0.6 + broken * 0.2, streak);
	float white = smoothstep(0.75, 1.0, UV.y) * 0.8 + streak * 0.15;
	ALBEDO = mix(color, vec3(0.97), white);
	ALPHA = gaps * mix(0.55, 0.85, white) * smoothstep(1.0, 0.92, UV.y);
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	EMISSION = ALBEDO * 0.16 * dot(sea_sky.rgb, vec3(0.333));  // (only as bright as the sky: it glowed at night)
}
