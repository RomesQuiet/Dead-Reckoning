shader_type spatial;
// The sea (developer, 2026-12-12: "real fluid physics"). Three layers, all moving the real mesh (src/view/sea_mesh.gd:
// fine round the camera, coarse at the edge):
//  1. the swells: src/sim/waves.gd's four Gerstner waves (world_gen passes them every frame), the same ones ships and
//     swimmers ride; they pile up and break in shallow water (shoaling) and lie down on a beach;
//  2. the chop: six short waves round the swell's way, grown by the sea state (looks only, a few cm .. 25 cm);
//  3. the simulated water near you (water_sim.gd -> global ripple_tex): wakes, splashes, bodies, rain rings, foam.
// Colour from how much water you look through; foam from the shore, breakers, folded crests (where the Gerstner surface
// bunches up = whitecaps), the simulation's churn and wind streaks; small ripples and raindrop rings catch the light.
render_mode blend_mix, cull_disabled, specular_schlick_ggx, depth_draw_always;

// (2026-12-13, developer: "the water doesn't look natural": the open ocean was lagoon-cyan and blotched with foam.
//  Deep water is a dark navy now, the colour comes mostly from mirrored sky (Fresnel), cyan only over sand and in the
//  thin backlit tops of waves, and foam only where a sea really breaks.)
// (2026-12-26, developer: "unrealistic, doesn't react to the world": what you see down there was lit a second time by the
//  sea itself, so shallows went black at dusk; now it only loses light on its way up through the water, red first. The
//  wind darkens the sea in patches that run over it, land shelters it, clouds shade it, rocks and hulls make it white.)
uniform vec4 water_color : source_color = vec4(0.04, 0.165, 0.245, 1.0);  // what the open sea throws back
uniform vec4 coast_color : source_color = vec4(0.10, 0.29, 0.32, 1.0);  // near land: greener, a little sand in it
uniform vec4 crest_color : source_color = vec4(0.09, 0.40, 0.40, 0.9);  // light through the thin top of a wave
const vec3 SOAK = vec3(0.34, 0.075, 0.062);  // how fast a metre of water takes red, green and blue away
uniform vec3 foam_color : source_color = vec3(0.9, 0.94, 0.95);
global uniform vec4 sea_sky;  // sky.gd: what it mirrors at a low angle (follows the hour and the weather)
global uniform vec4 sun_dir;  // sky.gd: toward the sun (xyz, world) and its brightness (w)
uniform vec4 waves[4];  // (kx, kz, amplitude, phase)
uniform float pattern = 1.0;  // the fixed light patches that let you judge your speed (0 on the far ring)
uniform float chop = 1.0;  // how much short chop rides on the swell (0 on the far ring)
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;  // what lies under the surface, bent by the ripples
global uniform sampler2D ripple_tex;  // water_sim.gd: R height, G slope x, B slope z, A foam (storage order, wraps)
global uniform sampler2D ripple_depth;  // R: metres of water under each cell (0 = dry)
global uniform vec4 ripple_area;  // (cell m, cells across, on, -)
global uniform vec2 ripple_center;
global uniform float rain;
#include "res://src/view/air.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"
#include "res://src/view/lee.gdshaderinc"

varying vec3 at;  // world position
varying vec2 here_xz;  // the same, in small exact numbers (it starts again every 1024 m): for the fine patterns
varying float lift;
varying float rough;  // how big the swell is right now (0..1)
varying float fold;  // < 1 where the surface bunches up (whitecaps)
varying float breaking;  // 0..1: a wave breaking in the shallows
varying float shallow;  // 0..1: water under 1.5 m deep (near you only)
varying vec3 lee;  // the shelter of the land: wind, swell (against yours), land close by

const int CHOP = 6;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// --- the simulated water near you ---
int wrap_cell(int c, int n) {
	return c - n * int(floor(float(c) / float(n)));
}

vec4 rip_cell(ivec2 c) {
	int n = int(ripple_area.y);
	return texelFetch(ripple_tex, ivec2(wrap_cell(c.x, n), wrap_cell(c.y, n)), 0);
}

float rip_fade(vec2 xz) {
	if (ripple_area.z < 0.5) {
		return 0.0;
	}
	vec2 d = abs(xz - ripple_center) / (ripple_area.x * ripple_area.y * 0.5);
	return 1.0 - smoothstep(0.78, 0.94, max(d.x, d.y));
}

float rip_depth(vec2 xz) {
	vec2 g = xz / ripple_area.x - 0.5;
	ivec2 i = ivec2(floor(g));
	int n = int(ripple_area.y);
	vec2 f = g - floor(g);
	float a = texelFetch(ripple_depth, ivec2(wrap_cell(i.x, n), wrap_cell(i.y, n)), 0).r;
	float b = texelFetch(ripple_depth, ivec2(wrap_cell(i.x + 1, n), wrap_cell(i.y, n)), 0).r;
	float c = texelFetch(ripple_depth, ivec2(wrap_cell(i.x, n), wrap_cell(i.y + 1, n)), 0).r;
	float d = texelFetch(ripple_depth, ivec2(wrap_cell(i.x + 1, n), wrap_cell(i.y + 1, n)), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec4 rip(vec2 xz) {
	vec2 g = xz / ripple_area.x - 0.5;
	vec2 fl = floor(g);
	ivec2 i = ivec2(fl);
	vec2 f = g - fl;
	return mix(mix(rip_cell(i), rip_cell(i + ivec2(1, 0)), f.x), mix(rip_cell(i + ivec2(0, 1)), rip_cell(i + ivec2(1, 1)), f.x), f.y);
}

// --- the chop: (kx, kz, amplitude, angular speed) of short wave i, spread round the swell's way ---
vec4 chop_wave(int i) {
	float base = atan(waves[0].y, waves[0].x + 1e-6);
	float lam = 8.0 * pow(0.68, float(i));
	float ang = base + sin(float(i) * 2.4 + 0.7) * 1.15;
	float k = 6.2831853 / lam;
	return vec4(cos(ang) * k, sin(ang) * k, lam * 0.011 * chop, sqrt(9.81 * k));
}

// Small ripples: two layers of noise drifting across each other (their slope).
vec2 ripples(vec2 p) {
	vec2 s = vec2(0.0);
	float e = 0.12;
	vec2 c = p * 5.3 + vec2(TIME * 1.1, TIME * 0.7);
	s += vec2(noise(c + vec2(e, 0.0)) - noise(c - vec2(e, 0.0)), noise(c + vec2(0.0, e)) - noise(c - vec2(0.0, e))) * 0.55;
	vec2 a = p * 0.55 + vec2(TIME * 0.35, TIME * 0.22);
	vec2 b = p * 1.7 - vec2(TIME * 0.5, -TIME * 0.31);
	s.x = (noise(a + vec2(e, 0.0)) - noise(a - vec2(e, 0.0))) * 0.9 + (noise(b + vec2(e, 0.0)) - noise(b - vec2(e, 0.0))) * 0.5;
	s.y = (noise(a + vec2(0.0, e)) - noise(a - vec2(0.0, e))) * 0.9 + (noise(b + vec2(0.0, e)) - noise(b - vec2(0.0, e))) * 0.5;
	return s;
}

// Raindrop rings: each 0.7 m cell gets a drop at its own moment; the ring spreads and fades (slope of the surface).
vec2 rain_rings(vec2 p) {
	vec2 s = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p / 0.7 + float(layer) * vec2(0.37, 0.71);
		vec2 c = floor(q);
		float r0 = hash(c + float(layer) * 13.1);
		vec2 centre = c + 0.25 + 0.5 * vec2(r0, hash(c + 5.7));
		float life = fract(TIME * 1.3 + r0 * 7.0);
		vec2 d = q - centre;
		float dist = length(d);
		float wave = sin((dist - life * 0.55) * 40.0) * smoothstep(0.12, 0.0, abs(dist - life * 0.55)) * (1.0 - life);
		s += d / max(dist, 0.001) * wave * step(hash(c + 2.3), rain * 0.9);
	}
	return s;
}

void vertex() {
	vec3 start = VERTEX;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fade = abs(world.y + 0.4) < 0.3 ? 1.0 - smoothstep(150.0, 188.0, length(VERTEX.xz)) : 0.0;
	// How deep the water is here (only known near you): waves rear up over a shelf and lie down on the beach.
	float rf = rip_fade(world.xz) * fade;
	vec4 r = rf > 0.0 ? rip(world.xz) : vec4(0.0);
	float depth = rf > 0.0 ? mix(60.0, rip_depth(world.xz), rf) : 60.0;
	float shoal = mix(0.25, 1.0, smoothstep(0.0, 3.0, depth)) * (1.0 + 0.55 * (1.0 - smoothstep(2.0, 12.0, depth)));
	shallow = 1.0 - smoothstep(0.3, 1.5, depth);
	lee = lee_at(world.xz);
	lee.y = clamp(lee.y / lee_was_here, 0.0, 6.0);
	shoal *= lee.y;
	float ruffled = 0.35 + 0.65 * lee.x;
	float h = 0.0;
	float full = 0.001;
	vec2 push = vec2(0.0);
	float squeeze = 0.0;
	for (int i = 0; i < 4; i++) {
		float a = waves[i].x * world.x + waves[i].y * world.z + waves[i].w;
		float amp = waves[i].z * shoal;
		h += amp * sin(a);
		full += amp;
		// Gerstner crests: the water also moves sideways toward the crests, so a big sea has sharp tops and wide troughs
		float p = amp * 0.9 * min(waves[i].z * 6.0, 1.0);
		vec2 dir = normalize(waves[i].xy + vec2(1e-6, 0.0));
		push += dir * p * cos(a);
		squeeze += p * length(waves[i].xy) * sin(a);
	}
	for (int i = 0; i < CHOP; i++) {
		vec4 c = chop_wave(i);
		float a = c.x * world.x + c.y * world.z - c.w * TIME + float(i) * 1.7;
		float k = length(c.xy);
		float amp = c.z * min(shoal, 1.0) * ruffled;
		h += amp * sin(a);
		float q = min(0.55 / (k * max(c.z, 1e-4) * float(CHOP)), 1.0);
		push += (c.xy / k) * q * amp * cos(a);
		squeeze += q * amp * k * sin(a);
	}
	fold = 1.0 - squeeze;
	// A wave breaks when it is about as tall as the water is deep.
	breaking = smoothstep(0.55, 1.0, full * 2.0 / max(depth * 0.78, 0.05)) * smoothstep(0.35, 0.95, h / full) * (1.0 - step(depth, 0.02));  // (only the crest itself falls over)
	VERTEX.xz += push * fade;
	VERTEX.y += (h + r.r * rf) * fade;
	lift = clamp(h / full, -1.0, 1.0) * fade * min(full * 2.0, 1.0);
	rough = clamp(full * 1.4, 0.0, 1.0) * fade;
	at = world + vec3(0.0, (h + r.r * rf) * fade, 0.0);
	here_xz = start.xz + mod(MODEL_MATRIX[3].xz, 1024.0);
}

void fragment() {
	float dist = length(VERTEX);
	// Where a gust lies on the water it is dark and rough, between them it is smooth and bright (cat's paws); they run with
	// the wind, broken up by the land.
	float paw = textureLod(air_noise, (at.xz - air.xy) / 384.0, 0.0).r * 0.55 + textureLod(air_noise, (at.xz - air.xy) / 96.0, 0.0).g * 0.45;
	float gusty = mix(1.0, mix(0.30, 1.75, smoothstep(0.32, 0.68, paw)), mix(1.0, 0.22, smoothstep(120.0, 500.0, dist)));
	float wind_now = length(wind) * gusty * lee.x;
	float near = 1.0 - smoothstep(40.0, 260.0, dist);
	float edge = 1.0 - smoothstep(150.0, 188.0, length(at.xz - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz));
	// The slope per pixel: swells + chop (smooth even between far-apart vertices), the simulation, ripples, rain.
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		slope += waves[i].xy * waves[i].z * lee.y * cos(waves[i].x * at.x + waves[i].y * at.z + waves[i].w);
	}
	for (int i = 0; i < CHOP; i++) {
		vec4 c = chop_wave(i);
		slope += c.xy * c.z * (0.35 + 0.65 * lee.x) * cos(c.x * at.x + c.y * at.z - c.w * TIME + float(i) * 1.7) * near;
	}
	slope *= edge;
	float rf = rip_fade(at.xz);
	vec4 here = vec4(0.0);
	if (rf > 0.0) {
		here = rip(at.xz);  // (height, slope x, slope z, foam: the slopes were worked out per cell by the simulation)
		slope += here.gb * rf * 1.6;
	}
	slope += ripples(here_xz) * (0.10 + 0.55 * clamp(wind_now, 0.0, 1.2)) * near;
	if (rain > 0.01) {
		slope += rain_rings(here_xz) * 0.5 * rain * (1.0 - smoothstep(10.0, 45.0, dist));
	}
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

	vec3 eye = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (eye.y < at.y - 0.02) {
		// Seen from under the water: the bright window to the sky above you, bent by the waves; dark blue-green elsewhere.
		vec2 bend = n.xz * 0.06;
		vec3 above = textureLod(screen_tex, clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999)), 0.0).rgb;
		float window = smoothstep(0.55, 0.85, abs(dot(NORMAL, VIEW)));
		ALBEDO = mix(vec3(0.02, 0.16, 0.2), above * vec3(0.7, 0.95, 1.0), window);
		ROUGHNESS = 0.2;
		SPECULAR = 0.2;
		ALPHA = 1.0;
	} else {
		vec4 c = mix(water_color, coast_color, lee.z * 0.55);
		// the sun through the thin tops of waves: strongest looking toward the sun, as in a real sea
		vec3 to_sun = normalize(sun_dir.xyz + vec3(0.0, 0.001, 0.0));
		vec3 eye_dir = normalize(at - eye);
		float back = 0.35 + 0.65 * pow(clamp(dot(normalize(eye_dir.xz + vec2(1e-5)), normalize(to_sun.xz + vec2(1e-5))) * 0.5 + 0.5, 0.0, 1.0), 2.0);
		c = mix(c, crest_color, smoothstep(0.35, 1.0, lift) * 0.55 * back * clamp(sun_dir.w, 0.2, 1.0));
		c.rgb *= 1.0 + min(lift, 0.0) * 0.25;  // troughs darker
		c.rgb *= mix(1.12, 0.86, smoothstep(0.32, 0.68, paw) * lee.x);
		c.rgb *= cloud_shade(at.xz, dist);

		// Foam: where the water meets anything, breakers, folded crests (whitecaps), the simulation's churn, wind streaks.
		// `lace` is a fine bubbly texture (three scales), so foam reads as streaks and lace, never as flat white blots.
		float lace = noise(here_xz * 2.1 + vec2(TIME * 0.4, TIME * 0.15)) * 0.5 + noise(here_xz * 5.3 - vec2(TIME * 0.2)) * 0.3 + noise(here_xz * 13.0 + vec2(TIME * 0.1, -TIME * 0.3)) * 0.2;
		float shore = (1.0 - smoothstep(0.02, 0.5, depth)) * smoothstep(0.3, 0.62, lace + 0.25 * sin(depth * 9.0 - TIME * 2.2));
		// water running up the beach and back: thin lines of lace that travel in with each wave (it was three quarters foam everywhere under 1.5 m)
		float line = pow(0.5 + 0.5 * sin(TIME * 0.9 - shallow * 9.0 + noise(here_xz * 0.35) * 3.0), 5.0);
		float swash = smoothstep(0.25, 0.7, shallow) * line * smoothstep(0.45, 0.72, lace) * 0.7;
		float sea_up = smoothstep(0.35, 1.0, rough);  // whitecaps start in a fresh breeze, not in a light one
		float caps = smoothstep(0.05, -0.35, fold) * smoothstep(0.5, 0.75, lace) * sea_up;
		float top = smoothstep(0.8, 1.0, lift) * smoothstep(0.6, 0.8, lace) * sea_up * 0.45;
		vec2 wd = normalize(waves[0].xy + vec2(1e-6, 0.0));  // wind streaks lie along the way the sea runs
		vec2 sp = vec2(dot(here_xz, wd), dot(here_xz, vec2(-wd.y, wd.x)));
		float streak = smoothstep(0.8, 0.93, noise(sp * vec2(0.05, 0.16) + vec2(TIME * 0.05, 0.0))) * smoothstep(0.6, 0.8, lace) * sea_up * 0.35;
		float churn = smoothstep(0.12, 1.1, here.a * rf) * smoothstep(0.42, 0.78, lace + min(here.a, 1.0) * 0.12);
		float breaker = breaking * smoothstep(0.34, 0.68, lace + 0.16 * breaking);
		float foam = clamp(max(max(shore, swash), max(max(caps, top), max(streak, max(churn, breaker)))) * (1.0 - smoothstep(200.0, 500.0, dist)), 0.0, 1.0);

		// A low look mirrors the sky; straight down shows the water (Schlick's Fresnel for water, F0 = 0.02).
		// Far off a pixel holds hundreds of waves: you see mostly the sides that face you, so the sea stays darker than the
		// sky right up to the horizon (2026-12-25: the flat far ring mirrored like a pane and left a pale band).
		float choppy = mix(0.09, 0.26, clamp(wind_now, 0.0, 1.0));
		float blend = smoothstep(25.0, 170.0, dist);
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		ndv = mix(ndv, sqrt(ndv * ndv + choppy * choppy), blend);
		float fresnel = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
		// What it mirrors is light of its own, not paint (2026-12-26): the sky with its clouds comes from the engine's own
		// reflection (SPECULAR below), and where the mirrored ray meets something drawn, that comes instead (`met`).
		vec3 mirrored = vec3(0.0);
		float met = 0.0;
		// Screen-space reflection (2026-12-14, developer: "improve reflections"): march the mirrored ray across the depth
		// buffer; where it meets something drawn (a ship, a cliff, a house, the town), the water mirrors that instead of sky.
		if (dist < 700.0) {
			vec3 calm = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x * 0.45, 1.0, -slope.y * 0.45)), 0.0)).xyz);  // (ripples blur the image, they don't tear it)
			vec3 rd = reflect(normalize(VERTEX), calm);
			vec3 rp = VERTEX;
			float stride = 0.6 + 0.015 * -VERTEX.z;
			vec3 was = rp;
			for (int i = 0; i < 22; i++) {
				was = rp;
				rp += rd * stride;
				stride *= 1.28;
				vec4 cp = PROJECTION_MATRIX * vec4(rp, 1.0);
				vec2 ruv = cp.xy / cp.w * 0.5 + 0.5;
				if (ruv.x < 0.0 || ruv.x > 1.0 || ruv.y < 0.0 || ruv.y > 1.0 || cp.w <= 0.0) {
					break;
				}
				float sd = texture(depth_tex, ruv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
				vec4 sv = INV_PROJECTION_MATRIX * vec4(vec3(ruv, sd) * 2.0 - 1.0, 1.0);
#else
				vec4 sv = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, sd, 1.0);
#endif
				float sz = sv.z / sv.w;
				if (rp.z < sz && sz - rp.z < stride * 2.5 + 0.5) {
					float edge = smoothstep(0.0, 0.08, min(ruv.x, 1.0 - ruv.x)) * smoothstep(0.0, 0.08, min(ruv.y, 1.0 - ruv.y));
					vec3 lo = was;  // between the last step and this one: where exactly
					vec3 hi = rp;
					for (int k = 0; k < 5; k++) {
						vec3 m = (lo + hi) * 0.5;
						vec4 mp = PROJECTION_MATRIX * vec4(m, 1.0);
						vec2 muv = mp.xy / mp.w * 0.5 + 0.5;
						vec4 mv = INV_PROJECTION_MATRIX * vec4(muv * 2.0 - 1.0, texture(depth_tex, muv).r, 1.0);
						if (m.z < mv.z / mv.w) {
							hi = m;
							ruv = muv;
						} else {
							lo = m;
						}
					}
					vec2 wob = n.xz * vec2(0.010, 0.022) * near;  // the waves break the mirror image up, more up and down than sideways
					met = edge * (1.0 - smoothstep(400.0, 700.0, dist));
					mirrored = textureLod(screen_tex, clamp(ruv + wob, vec2(0.001), vec2(0.999)), 0.8 + 1.6 * clamp(wind_now, 0.0, 1.0)).rgb;
					break;
				}
			}
		}
		c.rgb *= 1.0 - clamp(fresnel, 0.0, 0.9);  // what is mirrored doesn't go in

		// Refraction: the sea floor / hull below is seen through the water, bent by the slope, and loses its light with depth.
		vec2 bend = n.xz * 0.035 * clamp(depth * 0.4, 0.0, 1.0) * near;
		vec3 under = textureLod(screen_tex, clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999)), 0.0).rgb;
		vec3 clear = exp(-depth * SOAK) * (1.0 - smoothstep(10.0, 60.0, depth));  // (deep water hides its floor: the edge of an island's shelf drew a line across the far sea)
		vec3 through = under * clear * (1.0 - clamp(fresnel, 0.0, 0.95));  // it is lit already: it goes out as it is
		vec3 seen = c.rgb * (1.0 - exp(-depth * 0.17));
		// Sun glitter: bright flecks where a ripple faces the sun
		float glint = 0.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		// the sun's own image, broken into flecks by ripples too small to draw (smooth water showed it as one white blot)
		vec2 crisp = (vec2(noise(here_xz * 9.0 + vec2(TIME * 1.9, 0.0)), noise(here_xz * 9.0 + vec2(7.3, -TIME * 1.7))) - 0.5) * 0.34 + (vec2(noise(here_xz * 23.0 - TIME * 2.3), noise(here_xz * 23.0 + vec2(3.1, TIME * 2.9))) - 0.5) * 0.30;
		vec3 fleck = normalize((VIEW_MATRIX * vec4(normalize(n + vec3(crisp.x, 0.0, crisp.y)), 0.0)).xyz);
		glint = pow(clamp(dot(reflect(-VIEW, fleck), normalize((VIEW_MATRIX * vec4(to_sun, 0.0)).xyz)), 0.0, 1.0), 420.0) * near * 2.6 * sun_dir.w * step(0.0, to_sun.y);
		// ... and far off the long path of light under the sun: how many of those hundreds of waves tilt just right
		vec3 half_way = normalize(to_sun - eye_dir);
		vec2 tilt = half_way.xz / max(half_way.y, 0.05);
		float sparkle = 0.45 + 1.1 * smoothstep(0.35, 0.8, noise(here_xz * vec2(0.35, 0.35) / (1.0 + dist * 0.006) + vec2(TIME * 0.9, -TIME * 0.6)));
		sparkle = mix(sparkle, 0.95, smoothstep(120.0, 500.0, dist));  // (from high up the flecks run together: they lay there as blots)
		glint += exp(-dot(tilt, tilt) / (2.0 * choppy * choppy)) * sparkle * blend * 0.55 * sun_dir.w * smoothstep(0.0, 0.05, to_sun.y);
#endif
		ALBEDO = mix(seen, foam_color, foam * 0.92);
		EMISSION = (vec3(1.0, 0.95, 0.8) * glint + mirrored * met * clamp(fresnel * 1.15, 0.0, 0.85) + through) * (1.0 - foam * 0.92);
		ALPHA = smoothstep(0.0, 0.22, depth);  // the edge thins away to nothing: the sand's own surf sheet (surf.gdshaderinc) takes over, no hard line
		ROUGHNESS = mix(mix(0.06, 0.18, clamp(wind_now, 0.0, 1.0)) + 0.16 * blend, 0.9, foam);  // (far off a pixel holds hundreds of waves: a blurred sky)
		SPECULAR = mix(0.42, 0.36, blend) * (1.0 - met) * (1.0 - foam);
	}
}
