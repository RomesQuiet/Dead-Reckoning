shader_type spatial;
// Ship wood (src/view/ship_model.gd): vertex colour = the livery, planks wrapped on from three sides, a wet dark
// band where the sea reaches, grime in the corners, and a faint rim so hulls don't go flat in shade.
render_mode cull_disabled, diffuse_toon, specular_disabled;

uniform sampler2D planks : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 0.35;
instance uniform float deck_wet = 0.0;  // a sea came over the rail (water_life.gd): the decks are soaked, drying off
global uniform float wetness;  // rain (sky.gd)

// Vertex colours: Compatibility hands them over as they look; Forward+ wants them converted from sRGB.
vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c, vec3(2.2));
#endif
}
varying vec3 lp;
varying vec3 ln;
varying float wy;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 b = pow(abs(ln), vec3(4.0));
	b /= (b.x + b.y + b.z + 0.00001);
	vec3 t = texture(planks, lp.zy * tile).rgb * b.x + texture(planks, lp.zx * tile).rgb * b.y + texture(planks, lp.xy * tile).rgb * b.z;
	vec3 base = vcol(COLOR.rgb);
	float wet = 1.0 - smoothstep(-0.7, 0.6, wy);
	float grime = vnoise(lp.zy * 0.9) * 0.6 + vnoise(lp.zy * 4.0 + lp.x) * 0.4;
	float streak = vnoise(vec2(lp.z * 2.5, lp.y * 0.25));
	vec3 c = base * t * (1.0 - 0.22 * grime) * (1.0 - 0.12 * streak);
	c = mix(c, c * vec3(0.5, 0.58, 0.55), wet * 0.8);
	c *= 1.0 - 0.38 * max(wetness, deck_wet) * smoothstep(0.4, 0.9, ln.y);  // wet decks and tops go dark
	ALBEDO = c;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * rim * 0.18;
}
