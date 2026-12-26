shader_type spatial;
// A small open fire (campfire.gd): three crossed sheets, tongues that climb and tear off, no picture needed.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;

instance uniform float seed = 0.0;
varying float far_;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float up = 1.0 - UV.y;
	VERTEX.x += (noise(vec2(TIME * 1.7 + seed, up * 1.5)) - 0.5) * 0.35 * up * up;
	VERTEX.z += (noise(vec2(TIME * 1.4 + seed + 9.0, up * 1.5)) - 0.5) * 0.3 * up * up;
}

void fragment() {
	float up = 1.0 - UV.y;
	float side = abs(UV.x - 0.5) * 2.0;
	float n = noise(vec2(UV.x * 4.5 + seed, up * 3.2 - TIME * 2.3)) * 0.62 + noise(vec2(UV.x * 10.0 - seed, up * 7.0 - TIME * 3.9)) * 0.38;
	float body = 1.0 - side * (0.95 + 0.9 * up) - up * 0.95;
	float f = smoothstep(0.02, 0.42, body + (n - 0.42) * 0.95) * smoothstep(0.0, 0.07, up);
	vec3 hot = mix(vec3(0.85, 0.16, 0.02), vec3(1.0, 0.62, 0.16), smoothstep(0.2, 0.75, f));
	hot = mix(hot, vec3(1.0, 0.86, 0.5), smoothstep(0.75, 1.0, f) * (1.0 - up));
	ALBEDO = hot * f * 1.7;
	ALPHA = f;
}
