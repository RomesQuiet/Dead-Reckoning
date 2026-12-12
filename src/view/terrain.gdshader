shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Ground: sand / grass / rock textures (CC0 ambientCG) blended by zone (UV.x: 0 sand, 1 grass, 2 rock), tinted by the
// biome's vertex colour. On top: patches of bare earth and pebbles, bare rock on steep ground, wet sand at the tide
// line, and two sizes of light and dark so the textures don't visibly repeat.
uniform sampler2D sand_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap; // grey noise, made in terrain_view.gd
uniform float tiles_per_m = 0.4;
uniform float near_cut = 0.0; // the rough far copies are not drawn this close: they poke above the real ground, with nothing to stand on
uniform vec3 boost = vec3(1.8, 3.0, 3.0); // 1 / each texture's mean brightness (sand, grass, rock): only the grain is used, the biome colour sets the hue
// Vertex colours: Compatibility hands them over as they look; Forward+ wants them converted from sRGB.
vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c, vec3(2.2));
#endif
}varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// (flat ground needs one look-up, not three; only slopes get the three-sided kind)
vec3 tri(sampler2D t, vec3 w, float scale) {
	if (abs(wnor.y) > 0.93) {
		return textureGrad(t, w.xz * scale, dFdx(w.xz * scale), dFdy(w.xz * scale)).rgb;
	}
	vec3 b = pow(abs(wnor), vec3(4.0));
	b /= b.x + b.y + b.z;
	return texture(t, w.zy * scale).rgb * b.x + texture(t, w.xz * scale).rgb * b.y + texture(t, w.xy * scale).rgb * b.z;
}

void fragment() {
	if (near_cut > 0.0 && distance(wpos.xz, CAMERA_POSITION_WORLD.xz) < near_cut) {
		discard;
	}
	float z = UV.x;
	float ws = clamp(1.0 - z, 0.0, 1.0);
	float wg = clamp(1.0 - abs(z - 1.0), 0.0, 1.0);
	float wr = clamp(z - 1.0, 0.0, 1.0);
	// only the textures this spot actually shows are read
	vec3 tex = vec3(0.0);
	if (ws > 0.0) {
		tex += tri(sand_tex, wpos, tiles_per_m) * boost.x * ws;
	}
	if (wg > 0.0) {
		tex += tri(grass_tex, wpos, tiles_per_m) * boost.y * wg;
	}
	if (wr > 0.0) {
		tex += tri(rock_tex, wpos, tiles_per_m * 0.6) * boost.z * wr;
	}
	float grain = dot(tex, vec3(0.333)); // texture as brightness only
	vec3 biome = vcol(COLOR.rgb) * 1.35;  // (Forward+: the converted colours are darker than the Compatibility ones the biomes were picked in)
	vec3 color = grain * biome;

	float wide = texture(noise_tex, wpos.xz * 0.0031).r; // ~300 m: whole meadows lighter or darker
	float patch = texture(noise_tex, wpos.xz * 0.017 + vec2(0.37, 0.11)).r; // ~60 m: bare earth
	float fine = texture(noise_tex, wpos.xz * 0.11).r; // a few metres: breaks up the repeating squares

	float earth = smoothstep(0.58, 0.72, patch + (fine - 0.5) * 0.3) * wg;
	if (earth > 0.01) {
		float pebble = dot(tri(gravel_tex, wpos, tiles_per_m * 0.8), vec3(0.333)) * 2.2;
		color = mix(color, pebble * mix(biome, vec3(0.30, 0.21, 0.13), 0.7), earth * 0.8);
	}

	float steep = (1.0 - smoothstep(0.68, 0.84, wnor.y + (fine - 0.5) * 0.12)) * (1.0 - ws);
	if (steep > 0.01) {
		float stone = dot(tri(rock_tex, wpos, tiles_per_m * 0.6), vec3(0.333)) * boost.z;
		color = mix(color, stone * mix(vec3(0.30, 0.27, 0.24), biome, 0.3), steep);
	}

	// Streets are the ground itself: UV.y = metres to the nearest street edge (< 0 = on it, 9 = none near).
	// The edge wanders (noise), the verge is trampled, the middle is packed earth with patches of cobbles and stains.
	if (UV.y < 3.5) {
		float jit = (texture(noise_tex, wpos.xz * 0.33).r - 0.5) * 1.5 + (fine - 0.5) * 0.7 + (patch - 0.5) * 0.8;
		float road = 1.0 - smoothstep(-0.3, 0.5, UV.y + jit);
		float worn = 1.0 - smoothstep(0.0, 2.4, UV.y + jit * 1.6);
		float cobble = smoothstep(0.46, 0.64, texture(noise_tex, wpos.xz * 0.05 + vec2(0.7, 0.2)).r + (fine - 0.5) * 0.25);
		float stain = smoothstep(0.55, 0.8, texture(noise_tex, wpos.xz * 0.09 + vec2(0.1, 0.6)).r);
		float g_earth = dot(tri(gravel_tex, wpos, tiles_per_m * 1.1), vec3(0.333)) * 2.2;
		float g_stone = dot(tri(rock_tex, wpos, tiles_per_m * 1.9), vec3(0.333)) * boost.z;
		vec3 earth_c = g_earth * mix(vec3(0.66, 0.54, 0.38), biome * 1.5, 0.15);
		vec3 stone_c = g_stone * vec3(0.5, 0.47, 0.43);
		vec3 roadcol = mix(earth_c, stone_c, cobble * 0.75) * (0.82 + 0.36 * fine) * (1.0 - 0.28 * stain);
		color = mix(color, color * 0.78 + earth_c * 0.2, worn * 0.5);
		color = mix(color, roadcol, road);
	}
	color *= mix(0.55, 1.0, smoothstep(-0.3, 0.55, wpos.y)) + 0.45 * (1.0 - step(-0.5, wpos.y)); // wet sand at the tide line
	color *= (0.84 + 0.32 * wide) * (0.9 + 0.2 * fine);
	// Under the sea: light focused by the moving surface makes bright wavering lines on the floor (caustics),
	// strongest a metre or two down and fading with depth.
	if (wpos.y < -0.55) {
		float d = -0.4 - wpos.y;
		vec2 cp = wpos.xz * 0.21;
		float c1 = texture(noise_tex, cp + vec2(TIME * 0.021, TIME * 0.013)).r;
		float c2 = texture(noise_tex, cp * 1.37 + vec2(-TIME * 0.017, TIME * 0.024) + vec2(0.31, 0.77)).r;
		float caust = pow(clamp(1.0 - abs(c1 - c2) * 5.0, 0.0, 1.0), 5.0);
		color *= 1.0 + caust * 0.9 * smoothstep(0.15, 1.2, d) * exp(-d * 0.11);
	}
	// sunlit rolling light and shade, a little saturation (the ground was the dull part of the picture)
	float lum = dot(color, vec3(0.3, 0.59, 0.11));
	color = mix(vec3(lum), color, 1.18);
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
