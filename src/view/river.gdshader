shader_type spatial;
// A river's surface (developer, 2026-12-12: "real water flow"): the streaks, ripples and foam run DOWNSTREAM at the speed
// the water really moves (terrain.gd flow_at: faster down a steep bed, in mid-channel, over a fall). UV.x = 0..1 across,
// UV.y = metres along the course, COLOR.r = that stretch's speed / 6, COLOR.g = share of bank (0 mid, 1 edge).
render_mode blend_mix, cull_disabled, depth_draw_always, specular_schlick_ggx;

uniform vec4 deep_color : source_color = vec4(0.05, 0.3, 0.42, 0.85);
uniform vec4 shallow_color : source_color = vec4(0.2, 0.55, 0.52, 0.55);
uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 0.98);
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying float speed;
varying float edge;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	speed = COLOR.r * 6.0;
	edge = COLOR.g;
}

void fragment() {
	float v = max(speed, 0.2);
	// the pattern is sampled in (across, along - speed * time): everything drifts downstream at the water's own speed
	vec2 q = vec2(UV.x * 7.0, UV.y * 0.9 - TIME * v * 0.9);
	float lines = noise(q * vec2(1.0, 0.45)) * 0.55 + noise(q * vec2(2.7, 1.3) + 5.0) * 0.45;
	float streak = smoothstep(0.55, 0.85, lines);
	vec2 slope = vec2(noise(q + vec2(0.2, 0.0)) - noise(q - vec2(0.2, 0.0)), noise(q + vec2(0.0, 0.2)) - noise(q - vec2(0.0, 0.2)));
	vec3 n = normalize(vec3(-slope.x * 0.5, 1.0, -slope.y * 0.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float d = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
#endif
	vec4 below = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float depth = max(VERTEX.z - below.z / below.w, 0.0);
	vec4 c = mix(shallow_color, deep_color, 1.0 - exp(-depth * 0.5));
	float whitewater = smoothstep(2.0, 5.0, speed) * smoothstep(0.45, 0.8, lines) + (1.0 - smoothstep(0.02, 0.35, depth)) * 0.6 * smoothstep(0.4, 0.7, lines);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	c.rgb = mix(c.rgb, vec3(0.62, 0.78, 0.93), fresnel * 0.5);
	c.rgb += streak * 0.07;
	ALBEDO = mix(c.rgb, foam_color, clamp(whitewater, 0.0, 1.0));
	ALPHA = mix(c.a, 1.0, clamp(whitewater + fresnel * 0.3, 0.0, 1.0));
	ROUGHNESS = mix(0.1, 0.8, clamp(whitewater, 0.0, 1.0));
	SPECULAR = 0.6;
}
