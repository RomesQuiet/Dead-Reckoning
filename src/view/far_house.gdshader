shader_type spatial;
render_mode depth_draw_opaque;
// A whole house in one piece, from 50 m on (src/view/far_house.gd). Every point says what it is made of:
// COLOR = its tint, CUSTOM0 = picture (surface_* layer; -1 = plain colour, -2 = a window), how much it is tinted, metal.
// The look of prop.gdshader without what you can't see out there (relief, streaks up close).

global uniform float wetness;
#include "res://src/view/climate.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"
uniform sampler2DArray albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float lit = 0.0;  // the windows at night (sky.gd)

varying flat vec4 made;
varying vec3 wp;
varying vec3 wn;
varying float foot;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

varying flat float sunned;  // (clouds)

void vertex() {
	sunned = cloud_shade(MODEL_MATRIX[3].xz, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	made = vec4(floor(CUSTOM0.x * 255.0 + 0.5) - 2.0, CUSTOM0.yz * (255.0 / 127.0), 0.0);  // (packed in bytes: FarHouseBridge.cs)
	mat3 turn = mat3(MODEL_MATRIX);
	wp = turn * VERTEX + vec3(mod(MODEL_MATRIX[3].x, 512.0), MODEL_MATRIX[3].y, mod(MODEL_MATRIX[3].z, 512.0));
	wn = normalize(turn * NORMAL);
	foot = VERTEX.y;
	VERTEX = VERTEX * 1.0;  // (says that this shader places its own points: the depth pass then uses it too. With the engine's shared one the two
	// differed by a hair on the Low preset, and whole walls lost against themselves: black, torn houses, 2026-12-27)
}

void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	vec3 c = tint;
	float rough = 0.88;
	float spec = 0.4;
	if (made.x > -0.5) {
		vec3 pic = texture(albedo_tex, vec3(UV, made.x)).rgb;
		c = mix(pic, pic * tint * 1.65, made.y);
	} else if (made.x < -1.5) {
		rough = 0.06;
		spec = 0.6;
		EMISSION = vec3(1.0, 0.57, 0.12) * lit * step(0.35, hash(floor(wp.xz * 0.37) + floor(wp.y * 0.4)));
	}
	float macro = vnoise(wp.xz * 0.11 + wp.y * 0.07) * 0.6 + vnoise(wp.xz * 0.9 + wp.y * 0.5) * 0.4;
	c *= 0.86 + 0.26 * macro;
	float up = wn.y * 0.5 + 0.5;
	c *= mix(0.8, 1.0, up);
	if (made.x > -1.5) {
		float roofed = step(0.25, wn.y) * (1.0 - step(0.97, wn.y));
		c = weathered(c, wn, foot, macro, vnoise(wp.xz * 2.7 + wp.y * 1.9), roofed, 0.0, rough);
	}
	float wet = wetness * (0.55 + 0.45 * smoothstep(0.2, 1.0, wn.y));
	ALBEDO = mix(c, c * vec3(0.58, 0.62, 0.68), wet * 0.7) * sunned;
	METALLIC = made.z;
	ROUGHNESS = mix(rough, 0.2, wet);
	SPECULAR = spec;
}
