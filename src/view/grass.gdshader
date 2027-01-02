shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Grass and wild flowers (src/view/grass_view.gd; photographs since 2026-12-25, tools/props/branches.py): crossed cards
// wearing one of eight pictures of real clumps (4 x 2; the instance colour's alpha says which). The instance colour is
// the ground's own green, so a meadow and the soil under it belong together; roots melt into the ground, sunlight shines
// through the blades, and the wind rolls over the field in waves you can see (global `wind`).
// UV.y: 0 root, 1 tip. far = 1: the bigger clumps of the far ring. own_colour = 1: flowers keep their colours.

#include "res://src/view/air.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"
global uniform float wetness;
uniform sampler2D blade_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float fade_end = 56.0;
uniform float fade_start_ratio = 0.7;
uniform float far = 0.0;
uniform float give_way = 0.0;  // > 0: nearer than this, real blades grow instead
uniform float own_colour = 0.0;
const vec3 SOIL = vec3(0.120, 0.094, 0.052);  // terrain.gdshader: the mean of its GRASS photo x LIFT
const float SOIL_TINT = 0.6;                   // ... and how much the biome tints it (SOIL_TINT there)
const float BLADE = 1.15;                      // a blade catches more light than soil (BLADE there, for the far fields)

vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));  // (4x smoothing reads past a triangle's edge: below 0 = a broken pixel, a white ball in the glow)
#endif
}

varying float tipness;
varying float wave;
varying flat vec2 cell;
varying vec3 land;

varying flat float sunned;  // (clouds)

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	sunned = cloud_shade(root.xz, distance(root, CAMERA_POSITION_WORLD));
	vec3 w = mat3(MODEL_MATRIX) * VERTEX;  // from its own root (whole places in the world go in 8 mm steps far out)
	float d = distance(root.xz, CAMERA_POSITION_WORLD.xz);
	float shrink = 1.0 - smoothstep(fade_end * fade_start_ratio, fade_end, d);
	if (far > 0.5) {
		shrink *= smoothstep(fade_end * 0.18, fade_end * 0.3, d);  // the far ring hands over to the real blades
	}
	if (give_way > 0.0) {
		shrink *= smoothstep(give_way - 9.0, give_way - 1.0, d + fract(root.x * 1.7 + root.z * 2.3) * 5.0 - 2.5);  // (nearer, blades.gdshader grows there)
	}
	// gusts roll over the field and bend it down before them (air.gdshaderinc)
	float force = clamp(length(wind), 0.0, 1.2);
	vec2 dir = force > 0.001 ? wind / max(length(wind), 0.001) : vec2(1.0, 0.0);
	float g = gust_at(root.xz);
	float press = force * force * g + 0.1 * force;
	wave = clamp(press, 0.0, 1.0);
	vec2 seed = fract(root.xz * vec2(0.37, 0.41));
	float bend = UV.y * UV.y;
	vec2 push = dir * (0.02 + 0.30 * press) + vec2(tremble(seed, 0.8), tremble(seed + 0.5, 0.9)) * (0.01 + 0.10 * press);
	w.xz += push * bend * (0.4 + 0.6 * shrink);
	w.y -= length(push) * bend * 0.35;
	w.y *= shrink;
	VERTEX = inverse(mat3(MODEL_MATRIX)) * w;
	tipness = UV.y;
	float which = floor(COLOR.a * 8.0);
	cell = vec2(mod(which, 4.0), floor(which / 4.0));
	land = vcol(COLOR.rgb);
}

void fragment() {
	vec2 uv = (cell + vec2(clamp(UV.x, 0.004, 0.996), 1.0 - clamp(UV.y, 0.004, 0.992))) * vec2(0.25, 0.5);
	vec4 t = texture(blade_tex, uv);
	float d = length(VERTEX);
	if (t.a * (1.0 + clamp(d * 0.035, 0.0, 1.3)) < 0.44) {  // (thin blades would vanish out of the smaller pictures)
		discard;
	}
	vec3 lum = vec3(0.2126, 0.7152, 0.0722);
	float l = dot(t.rgb, lum);
	// the soil under it, worked out the way terrain.gdshader does (mean colour of its grass photo, tinted by the biome)
	float ll = dot(land, lum);
	float pl = dot(SOIL, lum) * clamp(ll * 4.9, 0.5, 2.2);
	vec3 hue = land / max(ll, 0.02) * pl;
	hue.b = min(hue.b, max(hue.r, hue.g));
	vec3 ground = mix(SOIL * (pl / dot(SOIL, lum)), hue, SOIL_TINT);
	// the photo's own light and dark, squeezed a little, in a colour between its own and the land's
	float shade = pow(clamp(l / 0.095, 0.35, 4.0), 0.55);
	vec3 own = t.rgb / max(l, 0.004) * pl;
	vec3 blade = mix(own, hue, 0.55) * shade * BLADE;
	vec3 c = mix(blade, mix(blade, t.rgb * 1.25, 0.85), own_colour);
	c = mix(ground * 0.8, c, smoothstep(0.02, 0.38, tipness));  // the roots melt into the soil
	c *= 0.92 + wave * 0.16;                             // the bent-over part of a wave catches the light
	c *= mix(1.0, 0.7, wetness);
	ALBEDO = clamp(c * sunned, 0.0, 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);  // lit like the ground it grows from
	BACKLIGHT = c * sunned * vec3(1.0, 1.05, 0.55) * 0.9;  // the low sun shines through a field
	ROUGHNESS = mix(0.72, 0.3, wetness);
	SPECULAR = 0.06;  // (more, and a meadow seen at a slant went white with sky)
	AO = mix(0.72, 1.0, smoothstep(0.0, 0.5, tipness));
	AO_LIGHT_AFFECT = 0.15;
}
