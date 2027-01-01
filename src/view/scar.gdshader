shader_type spatial;
// What a blow leaves on a thing (breakage.gd): look 0 = a dent or a cut, 1 = a hole with splintered edges, 2 = scorched,
// 3 = torn-up earth, 4 = a dug hole. Its edge is broken, never a neat circle.
render_mode depth_draw_never, cull_disabled, shadows_disabled;

instance uniform float look = 0.0;
instance uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float ragged = noise(vec2(a * 2.6 + seed, seed)) * 0.30 + noise(vec2(a * 9.0 + seed * 3.0, r * 3.0)) * 0.16;
	float d = r + ragged;
	float grain = noise(p * 11.0 + seed);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	if (look < 0.5) {
		ALBEDO = vec3(0.07, 0.055, 0.045) * (0.7 + grain);
		ALPHA = (1.0 - smoothstep(0.45, 0.95, d)) * 0.62;
	} else if (look < 1.5) {
		float hole = 1.0 - smoothstep(0.42, 0.50, d);
		float torn = 1.0 - smoothstep(0.72, 1.0, d);
		ALBEDO = mix(vec3(0.42, 0.33, 0.22) * (0.6 + grain * 0.7), vec3(0.006, 0.005, 0.005), hole);
		ALPHA = max(hole, torn * 0.8);
	} else if (look < 2.5) {
		ALBEDO = vec3(0.018, 0.016, 0.015) * (0.6 + grain);
		ALPHA = (1.0 - smoothstep(0.15, 0.95, d)) * 0.75;
	} else {
		float deep = 1.0 - smoothstep(0.25, look < 3.5 ? 0.75 : 0.68, d);
		vec3 earth = vec3(0.10, 0.072, 0.048) * (0.55 + grain * 0.8);
		ALBEDO = mix(earth, vec3(0.016, 0.012, 0.009), deep * (look < 3.5 ? 0.55 : 0.92));
		ALPHA = 1.0 - smoothstep(0.62, 1.0, d);
	}
}
