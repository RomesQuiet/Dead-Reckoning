shader_type spatial;
render_mode cull_disabled;
// Clothes (src/bridge/PersonBridge.cs). One surface for everything a person wears: the folds come from the garment's own
// picture (baked from the cloth simulation), the weave from a set of real fabrics, the colour from the dye per point.

uniform sampler2DArray folds : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray fabric : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float fabric_metres[16];
global uniform float wetness;
instance uniform vec4 marks : instance_index(1) = vec4(0.0, 0.0, 0.0, 0.0);     // dirt, wet, worn, -

varying flat vec4 kind;  // fold picture, fabric, metres of picture, slot
varying float high;
varying vec3 dye;

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	kind = CUSTOM0 * 255.0;
	high = VERTEX.y;
	dye = lin(COLOR.rgb);
}

void fragment() {
	int fold = int(kind.x + 0.5), cloth = int(kind.y + 0.5);
	float metres = kind.z / 60.0;
	vec3 f = texture(folds, vec3(UV, float(fold))).rgb;
	vec2 n = f.xy * 2.0 - 1.0;
	float open = f.b;
	vec3 a = dye;
	float rough = 0.9, spec = 0.35, metal = 0.0, fuzz = 0.0;
	float near = clamp(1.0 - length(VERTEX) / 14.0, 0.0, 1.0);
	if (cloth < 16) {
		vec2 q = UV * metres / fabric_metres[cloth];
		vec4 w = texture(fabric, vec3(q, float(cloth)));
		n += vec2(w.x * 2.0 - 1.0, 1.0 - w.y * 2.0) * mix(0.15, 0.75, near);
		a *= mix(1.0, w.z * 1.7 + 0.12, 0.62);
		rough = mix(0.72, 1.0, w.a);
		bool hide = cloth == 4 || cloth == 5;
		if (hide) { rough = clamp(w.a * 0.95, 0.34, 0.9); spec = 0.5; }
		fuzz = cloth == 1 || cloth == 6 || cloth == 7 ? 0.45 : (hide ? 0.0 : 0.15);
	} else if (cloth == 200) {  // brass, iron
		metal = 1.0; rough = 0.34 + marks.x * 0.25; spec = 0.5;
	} else {
		rough = 0.45;
	}
	// wear: rubbed light on the ridges, dark in the creases, mud toward the feet
	float ridge = clamp((open - 0.72) * 3.0, 0.0, 1.0);
	a = mix(a, a * 1.22 + 0.015, ridge * marks.z * 0.5 * (1.0 - metal));
	a *= mix(0.62, 1.0, smoothstep(0.15, 0.85, open));
	float mud = marks.x * (smoothstep(0.55, 0.0, high) * 0.75 + (1.0 - open) * 0.35 + 0.08);
	a = mix(a, vec3(0.105, 0.075, 0.05), clamp(mud, 0.0, 0.75) * (1.0 - metal * 0.6));
	float wet = clamp(max(marks.y, wetness * 0.8), 0.0, 1.0) * (1.0 - metal);
	a *= mix(1.0, 0.58, wet);
	rough = mix(rough, 0.42, wet * 0.8);
	if (!FRONT_FACING) {
		a *= 0.72;  // the lining
		open = max(open, 0.75);
		n *= -1.0;
	}
	NORMAL_MAP = vec3(clamp(n, vec2(-0.95), vec2(0.95)) * 0.5 + 0.5, 1.0);
	// wool and velvet catch a little light at the edge, tinted by their own dye
	a += dye * fuzz * 0.35 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * (1.0 - wet);
	ALBEDO = a;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	AO = mix(0.35, 1.0, open);
	AO_LIGHT_AFFECT = 0.25;
}
