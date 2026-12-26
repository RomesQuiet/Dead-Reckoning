shader_type spatial;
render_mode depth_draw_opaque;
// Trunks and branches (src/view/tree_maker.gd, art pass 2026-12-14): real bark (surface_* arrays, layer `layer`), UVs in
// metres round and along the wood, moss on the side facing up and toward the wet, swaying with the leaves
// (wind.gdshaderinc).

#include "res://src/view/wind.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"

uniform sampler2DArray albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray nrao_tex : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float layer = 9.0;
uniform float span = 1.2;
uniform vec3 tint : source_color = vec3(1.0);
uniform float height_scale = 10.0;
uniform float moss = 0.3;
global uniform float wetness;

varying vec3 wn;
varying float foot;

varying flat float sunned;  // (clouds)

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	sunned = cloud_shade(root.xz, distance(root, CAMERA_POSITION_WORLD));
	VERTEX += inverse(mat3(MODEL_MATRIX)) * wind_offset(root, VERTEX, COLOR, height_scale);  // (only the push goes through the world: whole places there go in 8 mm steps far out)
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	foot = VERTEX.y;
}

void fragment() {
	vec2 uv = UV / span;
	vec4 a = texture(albedo_tex, vec3(uv, layer));
	vec4 t = texture(nrao_tex, vec3(uv, layer));
	vec3 c = a.rgb * tint;
	float m = smoothstep(0.1, 0.7, wn.y + (a.a - 0.5) * 0.6) * moss;
	c = mix(c, c * vec3(0.5, 0.75, 0.3), m);
	c *= mix(0.75, 1.0, smoothstep(0.0, 0.6, foot));
	c *= mix(1.0, 0.6, wetness);
	ALBEDO = c * sunned;
	NORMAL_MAP = vec3(t.rg, 1.0);
	NORMAL_MAP_DEPTH = 1.4;
	ROUGHNESS = mix(mix(0.75, 1.0, t.b), 0.35, wetness);
	AO = t.a;
	SPECULAR = 0.3;
}
