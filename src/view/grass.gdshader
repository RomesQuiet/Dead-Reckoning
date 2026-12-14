shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Grass (src/view/grass_view.gd, remade in the art pass 2026-12-14): every blade is a photo cut-out (blades.png from
// tools/art_bake.gd, one blade per strip: UV.x across the picture), bent in two places. The instance colour is the
// biome's grass colour (taken half: the photo keeps its own greens), roots are dark (no light reaches them), sunlight
// shines through the blades, and the wind rolls over the field in waves you can see (global `wind`).
// UV.y: 0 root, 1 tip. far = 1: the cheap clumps of the far ring (wider cards, no per-blade bend).

global uniform vec2 wind;
global uniform float wetness;
uniform sampler2D blade_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float fade_end = 56.0;
uniform float fade_start_ratio = 0.7;
uniform float far = 0.0;

vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c, vec3(2.2));
#endif
}

varying float tipness;
varying float wave;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(w.xz, CAMERA_POSITION_WORLD.xz);
	float shrink = 1.0 - smoothstep(fade_end * fade_start_ratio, fade_end, d);
	if (far > 0.5) {
		shrink *= smoothstep(fade_end * 0.18, fade_end * 0.3, d);  // the far ring hands over to the real blades
	}
	float force = clamp(length(wind), 0.0, 1.2);
	vec2 dir = force > 0.001 ? wind / max(length(wind), 0.001) : vec2(1.0, 0.0);
	// waves of wind rolling across the field, and a quick shiver
	float roll = sin(dot(root.xz, dir) * 0.18 - TIME * (1.4 + force * 1.6)) * 0.5 + 0.5;
	roll = roll * roll;
	wave = roll;
	float shiver = sin(TIME * 4.1 + root.x * 1.7 + root.z * 1.3) * 0.5 + sin(TIME * 6.7 + root.z * 2.3) * 0.3;
	float bend = UV.y * UV.y;
	vec2 push = dir * (0.05 + 0.35 * force * roll) + vec2(shiver * 0.04, shiver * 0.025) * (0.5 + force);
	w.xz += push * bend * (0.4 + 0.6 * shrink);
	w.y -= length(push) * bend * 0.25;
	w.y = mix(root.y, w.y, shrink);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	tipness = UV.y;
}

void fragment() {
	vec4 t = texture(blade_tex, vec2(UV.x, 1.0 - UV.y));
	if (t.a < 0.5) {
		discard;
	}
	vec3 biome = vcol(COLOR.rgb);
	float l = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	vec3 c = mix(t.rgb, biome * l / max(dot(biome, vec3(0.299, 0.587, 0.114)), 0.02), 0.5);
	c *= mix(0.35, 1.05, smoothstep(0.0, 0.7, tipness));  // dark roots
	c *= 1.0 + wave * 0.12;                              // the bent-over part of a wave catches the light
	c *= mix(1.0, 0.7, wetness);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);  // lit like the ground it grows from
	BACKLIGHT = c * 0.6;
	ROUGHNESS = mix(0.6, 0.3, wetness);
	SPECULAR = 0.25;
}
