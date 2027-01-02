shader_type spatial;
render_mode depth_draw_opaque;
// Rocks (src/view/rock_maker.gd, art pass 2026-12-14): the ground's own PBR stone (ground_* arrays) mapped from three
// sides in world space, so a rock and the cliff beside it are the same stone. Per instance (MultiMesh custom data):
// rgb = the biome's rock colour, a = which stone layer / 16. Moss and lichen grow on the tops in green biomes, earth
// stains the foot, cracks and hollows (vertex colour R) are darker.

uniform sampler2DArray albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray nrao_tex : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform float wetness;
const float MOSS = 8.0;
#include "res://src/view/climate.gdshaderinc"
#include "res://src/view/surf.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"

vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));  // (4x smoothing reads past a triangle's edge: below 0 = a broken pixel, a white ball in the glow)
#endif
}

varying vec3 wpos;
varying vec3 lpos;  // counted from the stone itself (from the middle of the sea it goes in 8 mm steps far out)
varying vec3 wnor;
varying float foot;
varying vec4 inst;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lpos = mat3(MODEL_MATRIX) * VERTEX + mod(MODEL_MATRIX[3].xyz, 64.0);
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	foot = VERTEX.y;
	inst = INSTANCE_CUSTOM;
}

void tri(float layer, float span, vec3 p, vec3 n, float detail, out vec3 alb, out vec3 nor, out float rough, out float ao) {
	vec3 b = pow(abs(n), vec3(5.0));
	b /= b.x + b.y + b.z;
	float s = 1.0 / span;
	vec2 ux = vec2(p.z, -p.y) * s;
	vec2 uy = p.xz * s;
	vec2 uz = vec2(p.x, -p.y) * s;
	vec4 tx = texture(nrao_tex, vec3(ux, layer));
	vec4 ty = texture(nrao_tex, vec3(uy, layer));
	vec4 tz = texture(nrao_tex, vec3(uz, layer));
	alb = texture(albedo_tex, vec3(ux, layer)).rgb * b.x + texture(albedo_tex, vec3(uy, layer)).rgb * b.y + texture(albedo_tex, vec3(uz, layer)).rgb * b.z;
	vec2 nx = (tx.rg * 2.0 - 1.0) * detail;
	vec2 ny = (ty.rg * 2.0 - 1.0) * detail;
	vec2 nz = (tz.rg * 2.0 - 1.0) * detail;
	nor = normalize(vec3(n.x, n.y + nx.y, n.z + nx.x) * b.x + vec3(n.x + ny.x, n.y, n.z - ny.y) * b.y + vec3(n.x + nz.x, n.y + nz.y, n.z) * b.z);
	rough = tx.b * b.x + ty.b * b.y + tz.b * b.z;
	ao = tx.a * b.x + ty.a * b.y + tz.a * b.z;
}

void fragment() {
	vec3 n = normalize(wnor);
	float dist = distance(wpos, CAMERA_POSITION_WORLD);
	float detail = 1.0 - smoothstep(40.0, 160.0, dist);
	float layer = floor(inst.a * 16.0 + 0.5);
	vec3 alb; vec3 nor; float rough; float ao;
	tri(layer, layer > 6.5 ? 5.0 : 3.0, lpos, n, detail * 1.2, alb, nor, rough, ao);
	vec3 tint = vcol(inst.rgb) * 1.35;
	float tl = dot(tint, vec3(0.299, 0.587, 0.114));
	float al = dot(alb, vec3(0.299, 0.587, 0.114));
	vec3 hue = tint / max(tl, 0.02) * al;
	hue.b = min(hue.b, max(hue.r, hue.g));  // (2026-12-16) stone is never bluer than red or green: cool tints made navy cliffs
	alb = mix(alb, hue, 0.3);  // (2026-12-16) the same strength as the ground's rock (terrain.gdshader: 0.3 above the rock line): same stone, same look
	// moss / lichen on the tops, more in green biomes (the tint is greener there than the stone)
	float lush = clamp((tint.g - max(tint.r, tint.b)) * 5.0 + 0.45, 0.0, 1.0);
	float top = smoothstep(0.35, 0.85, n.y);
	float patchy = smoothstep(0.35, 0.75, texture(albedo_tex, vec3(lpos.xz * 0.21 + COLOR.g * 7.0, MOSS)).a + COLOR.g * 0.3 - 0.15);
	float moss = top * patchy * lush * 0.85;
	if (moss > 0.02) {
		vec3 ma; vec3 mn; float mr; float mao;
		tri(MOSS, 1.6, lpos, n, detail, ma, mn, mr, mao);
		alb = mix(alb, ma * vec3(0.9, 1.0, 0.75), moss);
		nor = normalize(mix(nor, mn, moss));
		rough = mix(rough, mr, moss);
	}
	// earth at the foot, darker cracks
	alb = mix(alb, alb * vec3(0.55, 0.48, 0.4), (1.0 - smoothstep(0.0, 0.35, foot)) * 0.7);
	alb *= mix(0.45, 1.0, COLOR.r);
	float lying = climate.x * smoothstep(0.45, 0.7, n.y + (patchy - 0.5) * 0.3) * smoothstep(1.6, 3.0, wpos.y);
	alb = mix(alb, vec3(0.74, 0.77, 0.82), lying);
	rough = mix(rough, 0.6, lying);
	float wet = clamp(wetness * 0.8 + (1.0 - smoothstep(-0.6, -0.3, wpos.y)), 0.0, 1.0);  // rain, and below the sea
	if (wpos.y < 2.8 && wpos.y > -0.6) {  // the surf washes over the foot of a rock and runs off it
		Surf s = surf_at(wpos + vec3(0.0, -0.25, 0.0), TIME);
		wet = max(wet, max(s.damp * 0.8, s.sheen));
		alb = mix(alb, vec3(0.9, 0.93, 0.94), s.foam * 0.85);
	}
	alb *= mix(1.0, 0.55, wet);
	ALBEDO = alb * cloud_shade(wpos.xz, length(VERTEX)) * mix(1.0, ao, 0.35);
	float dived = 1.0 - smoothstep(-0.75, -0.45, wpos.y);  // under the water a wet stone has no shine: only stone in air has
	ROUGHNESS = mix(mix(mix(0.7, 1.0, rough), 0.22, wet), 0.9, dived);
	SPECULAR = 0.35 * (1.0 - dived);  // (= the ground's: the same stone takes the light the same way)
	AO = mix(1.0, ao * COLOR.r, 0.85);
	AO_LIGHT_AFFECT = 0.7;
	NORMAL = normalize((VIEW_MATRIX * vec4(nor, 0.0)).xyz);
}
