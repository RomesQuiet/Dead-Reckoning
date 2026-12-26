shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Window glass (2026-12-17, developer: "make the glass real glass"): you see the room behind it, bent a little by the
// old glass's waves (it was poured, not floated), tinted faintly green; the sky and the street are mirrored in it, more
// the flatter you look across it (the engine's own Fresnel reflection: black albedo, smooth, specular 0.5).
// Reading the screen puts it in the transparent pass, after everything solid is drawn.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.86, 0.93, 0.9);
uniform float waves = 0.012;  // how far the old glass bends what's behind it (screen share)

varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = VERTEX + mod(MODEL_MATRIX[3].xyz, 16.0);  // (small exact numbers)
}

void fragment() {
	vec2 q = vec2(wp.x + wp.z, wp.y) * 9.0;
	vec2 bend = vec2(vnoise(q) - 0.5, vnoise(q + 17.3) - 0.5) * waves * min(1.0, 1.6 / max(length(VERTEX), 0.1));  // (a bend in the glass looks smaller the further off it is)
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	vec3 behind = textureLod(screen, SCREEN_UV + bend * facing, 0.0).rgb;
	float fres = pow(1.0 - facing, 5.0) * 0.96 + 0.04;
	ALBEDO = vec3(0.0);
	EMISSION = behind * tint * (1.0 - fres) * 0.92;  // what comes through (the light is already in it)
	ROUGHNESS = 0.03 + vnoise(q * 0.3) * 0.03;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
