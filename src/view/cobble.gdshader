shader_type spatial;
render_mode diffuse_burley;
// Real paving stones near you (dressing_view.gd): each one a body of its own standing out of the ground. The photo is that of the
// street's own paving, seen soft, with the grain of rock on it. Stone doesn't shine (developer, 2026-12-31).
uniform sampler2DArray albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray nrao_tex : repeat_enable, filter_linear_mipmap_anisotropic;
#include "res://src/view/clouds.gdshaderinc"
global uniform float wetness;
uniform float gone = 24.0;  // metres: where they have sunk back into the painted street
varying flat float sunned;
varying vec2 at;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(w.xz, CAMERA_POSITION_WORLD.xz);
	VERTEX.y -= smoothstep(gone - 9.0, gone, d) * 0.12;
	sunned = cloud_shade(w.xz, d);
	at = UV;  // (metres from the corner of the square)
}

void fragment() {
	vec3 own = textureLod(albedo_tex, vec3(UV2, COLOR.a * 40.0), 4.0).rgb;  // the street's colour where this stone lies
	vec4 grain = texture(albedo_tex, vec3(at * 0.62 + COLOR.b * 7.0, 5.0));
	float l = dot(grain.rgb, vec3(0.3, 0.55, 0.15));
	vec4 t = texture(nrao_tex, vec3(at * 0.62 + COLOR.b * 7.0, 5.0));
	vec3 c = own * COLOR.r * 1.6 * mix(1.0, clamp(l / 0.16, 0.55, 1.6), 0.55);
	ALBEDO = c * mix(0.35, 1.0, COLOR.g) * sunned * mix(1.0, 0.82, wetness);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	AO = COLOR.g * mix(1.0, t.a, 0.6);
	AO_LIGHT_AFFECT = 0.6;
	vec2 tn = (t.rg * 2.0 - 1.0) * 1.1;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tn.x, 0.0, tn.y, 0.0)).xyz);
}
