shader_type spatial;
render_mode sss_mode_skin;
// Skin (src/bridge/PersonBridge.cs). Pictures of 18 real complexions; the fine relief (pores, creases) is worked out
// from the picture itself + a repeating pore map; stubble, cropped hair and lips are painted per point (COLOR).

uniform sampler2DArray heads : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray bodies : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D pores : filter_linear_mipmap, repeat_enable;
global uniform float wetness;
instance uniform vec4 skin : instance_index(0) = vec4(0.0, 0.0, 0.0, 0.0);      // which complexion, sunburnt (0..1), stubble (0..1), cropped hair (0..1)
instance uniform vec4 marks : instance_index(1) = vec4(0.0, 0.0, 0.0, 0.0);     // dirt, wet, flushed, freckles
instance uniform vec4 hair_tone : source_color, instance_index(2) = vec4(0.12, 0.08, 0.05, 1.0);
instance uniform vec4 tone : source_color, instance_index(3) = vec4(1.0);      // a last tint over the picture

varying vec3 rest;

void vertex() {
	rest = VERTEX;
}

float bump(vec2 uv, float layer, bool face, vec2 px) {
	return face ? texture(heads, vec3(uv, layer)).a : texture(bodies, vec3(uv, layer)).a;
}

float grain(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	bool face = UV.x < 1.5;
	vec2 uv = face ? UV : UV - 2.0;
	vec4 t = face ? texture(heads, vec3(uv, skin.x)) : texture(bodies, vec3(uv, skin.x));
	vec3 a = t.rgb * tone.rgb;
	float near = clamp(1.0 - length(VERTEX) / 9.0, 0.0, 1.0);
	// weather: brown on what the sun reaches, redder on the cheeks and nose
	float light = dot(a, vec3(0.3, 0.6, 0.1));
	a = mix(a, a * vec3(0.86, 0.66, 0.50), skin.y * 0.75);
	a = mix(a, a * vec3(1.10, 0.80, 0.76), marks.z * 0.8);
	if (face && marks.w > 0.01) {
		vec2 f = uv * vec2(230.0, 340.0);
		float spot = smoothstep(0.62, 0.30, length(fract(f) - 0.5 + (grain(f) - 0.5) * 0.4)) * step(0.62, grain(f + 7.0));
		a = mix(a, a * vec3(0.72, 0.52, 0.40), spot * marks.w * 0.6);
	}
	// what grows: a dark shadow under the skin, then short hairs
	vec2 g = uv * (face ? vec2(1024.0, 1536.0) : vec2(1024.0)) * 0.85;
	float hairs = mix(0.75, step(0.45, grain(g)) * 0.9 + 0.35, near);
	float beard = COLOR.r * skin.z;
	float crop = COLOR.g * skin.w;
	a = mix(a, hair_tone.rgb * 0.45 + a * 0.22, clamp(beard * 0.62 * hairs, 0.0, 0.85));
	a = mix(a, hair_tone.rgb * 0.55 + a * 0.13, clamp(crop * 0.98 * mix(0.92, hairs, 0.30), 0.0, 0.96));  // (roots: too thick to see skin as a speckle between them)
	a = mix(a, a * vec3(1.04, 0.80, 0.78), COLOR.b * 0.55);
	// dirt sits where a wash misses: neck, jaw, knuckles
	float grime = clamp((0.62 - t.a) * 3.0, 0.0, 1.0) * marks.x + marks.x * 0.18;
	a = mix(a, a * vec3(0.52, 0.42, 0.33), clamp(grime, 0.0, 0.7));
	// relief: the slope of the fine height, turned with the picture; the pores on top, near you only
	vec2 e = face ? vec2(1.0 / 1024.0, 1.0 / 1536.0) : vec2(1.0 / 1024.0);
	vec2 n = vec2(0.0);
	vec3 p = vec3(0.5, 0.5, 1.0);
	if (near > 0.0) {  // (past 9 m both count for nothing: five pictures not read)
		float dx = bump(uv + vec2(e.x, 0.0), skin.x, face, e) - bump(uv - vec2(e.x, 0.0), skin.x, face, e);
		float dy = bump(uv + vec2(0.0, e.y), skin.x, face, e) - bump(uv - vec2(0.0, e.y), skin.x, face, e);
		n = vec2(-dx, -dy) * 0.85 * near;
		p = texture(pores, uv * (face ? vec2(9.0, 13.5) : vec2(16.0))).xyz;
		n += (p.xy * 2.0 - 1.0) * vec2(1.0, 1.0) * 0.30 * near * (1.0 - COLOR.b);
	}
	NORMAL_MAP = vec3(n * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	float wet = clamp(max(marks.y, wetness * 0.7), 0.0, 1.0);
	ALBEDO = a * mix(1.0, 0.86, wet);
	ROUGHNESS = mix(mix(0.56, 0.40, COLOR.b) + (1.0 - p.z) * 0.10 * near + beard * 0.12 + crop * 0.2, 0.22, wet);
	SPECULAR = 0.42;
	SSS_STRENGTH = 0.32 * (1.0 - crop * 0.8);
	AO = mix(1.0, clamp(t.a * 1.5 + 0.25, 0.0, 1.0), 0.35 * near);
	AO_LIGHT_AFFECT = 0.2;
}
