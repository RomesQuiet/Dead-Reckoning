shader_type spatial;
// The sea. The swells are src/sim/waves.gd's (world_gen.gd passes them every frame), the same ones ships ride.
// Only water at sea level near the camera is lifted: rivers, lakes and the far ring stay flat.
// Colour comes from how much water you look through (shallows turquoise, the deep navy), foam from the shore,
// from the tops of the swells and from patches the wind drags along; small ripples catch the sun.
render_mode blend_mix, cull_disabled, specular_schlick_ggx, depth_draw_always;

uniform vec4 water_color : source_color = vec4(0.04, 0.27, 0.47, 0.9);  // deep
uniform vec4 shallow_color : source_color = vec4(0.16, 0.66, 0.66, 0.35);  // over sand: you see the floor
uniform vec4 crest_color : source_color = vec4(0.28, 0.7, 0.76, 0.9);  // light through the top of a wave
uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 0.98);
uniform vec3 sky_color : source_color = vec3(0.62, 0.78, 0.93);  // what it mirrors at a low angle
uniform vec4 waves[4];  // (kx, kz, amplitude, phase)
uniform float pattern = 1.0;  // the fixed light patches that let you judge your speed (0 on the far ring)
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;  // what lies under the surface, bent by the ripples

varying vec3 at;  // world position
varying float lift;
varying float rough;  // how big the swell is right now (0..1)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// The slope of small ripples at p: two layers of noise drifting across each other.
vec2 ripples(vec2 p) {
	vec2 s = vec2(0.0);
	float e = 0.15;
	vec2 a = p * 0.55 + vec2(TIME * 0.35, TIME * 0.22);
	vec2 b = p * 1.7 - vec2(TIME * 0.5, -TIME * 0.31);
	s.x = (noise(a + vec2(e, 0.0)) - noise(a - vec2(e, 0.0))) * 0.9 + (noise(b + vec2(e, 0.0)) - noise(b - vec2(e, 0.0))) * 0.5;
	s.y = (noise(a + vec2(0.0, e)) - noise(a - vec2(0.0, e))) * 0.9 + (noise(b + vec2(0.0, e)) - noise(b - vec2(0.0, e))) * 0.5;
	return s;
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fade = abs(world.y + 0.4) < 0.3 ? 1.0 - smoothstep(150.0, 188.0, length(VERTEX.xz)) : 0.0;
	float h = 0.0;
	float full = 0.001;
	for (int i = 0; i < 4; i++) {
		h += waves[i].z * sin(waves[i].x * world.x + waves[i].y * world.z + waves[i].w);
		full += waves[i].z;
	}
	// Gerstner crests: the water also moves sideways toward the crests, so a big sea has sharp tops and wide troughs
	vec2 push = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		float a = waves[i].x * world.x + waves[i].y * world.z + waves[i].w;
		push += normalize(waves[i].xy) * waves[i].z * 0.9 * cos(a) * min(waves[i].z * 6.0, 1.0);
	}
	VERTEX.xz += push * fade;
	VERTEX.y += h * fade;
	lift = clamp(h / full, -1.0, 1.0) * fade * min(full * 2.0, 1.0);
	rough = clamp(full * 1.4, 0.0, 1.0) * fade;
	at = world + vec3(0.0, h * fade, 0.0);
}

void fragment() {
	// The swell's slope per pixel (smooth even between far-apart points), plus ripples that die with distance.
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(40.0, 260.0, dist);
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		slope += waves[i].xy * waves[i].z * cos(waves[i].x * at.x + waves[i].y * at.z + waves[i].w);
	}
	slope = slope * (1.0 - smoothstep(150.0, 188.0, dist)) + ripples(at.xz) * 0.35 * near;
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// How much water lies between your eye and what's under it.
	float d = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
#endif
	vec4 below = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float depth = max(VERTEX.z - below.z / below.w, 0.0);

	vec4 c = mix(shallow_color, water_color, 1.0 - exp(-depth * 0.22));
	c = mix(c, crest_color, smoothstep(0.25, 0.95, lift) * 0.65);  // the sun through the tops
	c.rgb *= 1.0 + min(lift, 0.0) * 0.22;  // troughs darker
	c.rgb *= 1.0 + (sin(at.x * 0.35) + sin(at.z * 0.28)) * 0.025 * pattern;

	// Foam: where the water meets anything, on breaking tops, and in drifting patches when it blows.
	float lace = noise(at.xz * 1.3 + vec2(TIME * 0.4, TIME * 0.15)) * 0.6 + noise(at.xz * 3.7 - vec2(TIME * 0.2)) * 0.4;
	float shore = (1.0 - smoothstep(0.02, 0.5, depth)) * smoothstep(0.25, 0.6, lace + 0.25 * sin(depth * 9.0 - TIME * 2.2));
	float top = smoothstep(0.55, 0.9, lift) * smoothstep(0.45, 0.7, lace) * rough;
	float streak = smoothstep(0.72, 0.9, noise(at.xz * 0.09 + vec2(TIME * 0.05, 0.0))) * smoothstep(0.55, 0.75, lace) * rough * 0.6;
	float foam = clamp(max(shore, max(top, streak)) * (1.0 - smoothstep(200.0, 500.0, dist)), 0.0, 1.0);

	// A low look mirrors the sky; straight down shows the water.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	c.rgb = mix(c.rgb, sky_color, fresnel * 0.65);

	// Refraction: the sea floor / hull below is seen through the water, bent by the slope, and absorbed with depth.
	vec2 bend = n.xz * 0.035 * clamp(depth * 0.4, 0.0, 1.0) * near;
	vec3 under = textureLod(screen_tex, clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999)), 0.0).rgb;
	float absorb = mix(shallow_color.a, water_color.a, 1.0 - exp(-depth * 0.22));
	vec3 seen = mix(under * mix(vec3(1.0), shallow_color.rgb * 1.6, 0.45), c.rgb, clamp(absorb, 0.0, 1.0));
	// Sun glitter: bright flecks where a ripple faces the sun (the sun's direction is the first directional light)
	float glint = 0.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	glint = pow(clamp(dot(reflect(-VIEW, NORMAL), normalize((VIEW_MATRIX * vec4(0.35, 0.8, 0.3, 0.0)).xyz)), 0.0, 1.0), 220.0) * near * 2.0;
#endif
	ALBEDO = mix(seen, foam_color, foam);
	EMISSION = vec3(1.0, 0.95, 0.8) * glint * (1.0 - foam);
	ALPHA = 1.0;
	ROUGHNESS = mix(0.12, 0.9, foam);
	SPECULAR = 0.6;
}
