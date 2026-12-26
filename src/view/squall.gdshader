shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A squall seen from afar (src/view/hazards.gd): sheets of rain under a dark cloud. No edges: it thins to nothing where
// you look past its side, and toward the top and the sea. cloud = 1: the cloud over it.

uniform float cloud = 0.0;
global uniform vec4 sea_sky;

varying vec3 local;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float round_it = atan(local.x, local.z) * 12.0;
	vec3 grey = mix(sea_sky.rgb, vec3(dot(sea_sky.rgb, vec3(0.33))), 0.6);
	if (cloud > 0.5) {
		float puff = noise(vec2(round_it * 0.6, local.y * 0.09 + TIME * 0.02)) * 0.6 + noise(vec2(round_it * 1.7, local.y * 0.25 - TIME * 0.03)) * 0.4;
		ALBEDO = grey * mix(0.32, 0.62, smoothstep(-12.0, 14.0, local.y) * puff);
		ALPHA = smoothstep(0.12, 0.75, facing * (0.6 + 0.7 * puff)) * 0.8;
	} else {
		float up = local.y / 70.0 + 0.5;
		float sheets = noise(vec2(round_it * 0.9 - TIME * 0.12, up * 1.5 + TIME * 0.35));
		float lines = noise(vec2(round_it * 9.0 + up * 5.0, up * 7.0 + TIME * 2.6));
		ALBEDO = grey * 0.52;
		ALPHA = smoothstep(0.0, 0.8, facing) * (0.16 + 0.26 * sheets + 0.12 * lines) * smoothstep(1.02, 0.8, up) * smoothstep(-0.02, 0.10, up);
	}
}
