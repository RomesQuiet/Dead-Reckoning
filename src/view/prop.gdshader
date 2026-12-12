shader_type spatial;
// Props (houses, docks, stalls, towers; src/view/island_builder.gd `_material`): world-space triplanar texture sampled at two
// scales (no visible tiling), a plain colour gets cloth-like variation, a cheap hemisphere ambient (undersides and
// creases darker, tops sun-bleached), a wet look in rain (global `wetness`, set by sky.gd), and a faint rim.
render_mode diffuse_toon, specular_disabled;

global uniform float wetness;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool textured = false;
uniform float tile = 0.3;
uniform vec4 tint : source_color = vec4(1.0);

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

vec3 triplanar(vec3 p, vec3 b, float s) {
	return texture(tex, p.zy * s).rgb * b.x + texture(tex, p.xz * s).rgb * b.y + texture(tex, p.xy * s).rgb * b.z;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 b = pow(abs(wn), vec3(4.0));
	b /= (b.x + b.y + b.z + 0.00001);
	vec3 c = tint.rgb;
	float macro = vnoise(wp.xz * 0.11 + wp.y * 0.07) * 0.6 + vnoise(wp.xz * 0.9 + wp.y * 0.5) * 0.4;  // broad patches of age and weather
	if (textured) {
		vec3 t = triplanar(wp, b, tile) * 0.6 + triplanar(wp + 3.7, b, tile * 0.19) * 0.4;  // two scales: no obvious repeat
		c *= t;
	} else {
		c *= 0.93 + 0.14 * vnoise(wp.xz * 3.0 + wp.y * 2.0);
	}
	c *= 0.82 + 0.32 * macro;
	float up = wn.y * 0.5 + 0.5;
	c *= mix(0.72, 1.0, up);                      // undersides and shaded faces: less sky on them
	c = mix(c, c * vec3(1.08, 1.04, 0.95), smoothstep(0.7, 1.0, wn.y) * 0.5);  // sun-bleached tops
	float wet = wetness * (0.5 + 0.5 * smoothstep(0.2, 1.0, wn.y));
	c = mix(c, c * vec3(0.6, 0.64, 0.7), wet * 0.7);
	ALBEDO = c;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * rim * 0.12;
}
