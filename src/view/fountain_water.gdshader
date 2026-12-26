shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// A fountain's water (2026-12-17, developer: "refine the fountain with real water"): you see the stone floor through it,
// bent by its moving surface; rings run out from where the falling water lands (`land` metres from the middle), with
// foam there; the sky is mirrored in it (black albedo + smooth + specular: the engine's Fresnel reflection).

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float land = 1.15;  // where the falling water hits it (metres from the middle)
uniform vec3 deep : source_color = vec3(0.55, 0.78, 0.76);

varying vec3 lp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// the surface's height here (the rings and a restless chop)
float h(vec2 p) {
	float r = length(p);
	float d = r - land;
	float rings = sin(d * 34.0 - TIME * 9.0) * exp(-abs(d) * 2.2) * 0.012;
	float chop = (vnoise(p * 7.0 + vec2(TIME * 0.7, -TIME * 0.5)) - 0.5) * 0.006 + (vnoise(p * 15.0 - TIME * 1.3) - 0.5) * 0.003;
	return rings + chop;
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 p = lp.xz;
	float e = 0.01;
	vec3 n = normalize(vec3(-(h(p + vec2(e, 0.0)) - h(p - vec2(e, 0.0))) / (2.0 * e), 1.0, -(h(p + vec2(0.0, e)) - h(p - vec2(0.0, e))) / (2.0 * e)));
	vec3 wn = normalize(mat3(MODEL_MATRIX) * n);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float facing = abs(dot(NORMAL, VIEW));
	vec3 behind = textureLod(screen, SCREEN_UV + n.xz * 0.05, 0.0).rgb;
	float fres = pow(1.0 - facing, 5.0) * 0.96 + 0.04;
	float d = abs(length(p) - land);
	float lace = vnoise(p * 23.0 + vec2(TIME * 1.7, -TIME * 1.1)) * 0.6 + vnoise(p * 51.0 - TIME * 2.3) * 0.4;  // bubbles, never a painted ring
	float foam = smoothstep(0.34, 0.0, d) * smoothstep(0.52, 0.82, lace + 0.16 * smoothstep(0.12, 0.0, d)) * 0.8;
	ALBEDO = vec3(0.92) * foam;
	EMISSION = behind * deep * (1.0 - fres) * (1.0 - foam);
	ROUGHNESS = mix(0.04, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
