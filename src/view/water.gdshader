shader_type spatial;
// The sea (developer, 2026-12-12: "real fluid physics"; 2026-12-28: "readjust the calculations... specially with the wind").
// What moves the mesh (src/view/sea_mesh.gd: fine round the camera, coarse at the edge):
//  1. the sea's eight waves (src/sim/waves.gd), the same ones ships and swimmers ride: how long they are follows the wind;
//  2. near you the simulated water (water_sim.gd -> ripple_tex): wakes, splashes, bodies, and over a shallow floor the long waves
//     themselves, which slow down there, rear up, break and run up the sand (csharp/Sim/Shore.cs).
// What only the light sees: the small waves the wind makes on them, from a film worked out once from a real wind spectrum
// (csharp/Sim/FineWaves.cs), laid over the sea twice; how steep they are follows the wind (Cox and Munk's measurements), so a
// gust is a dark rough patch that runs over the water. Its small copies hold the light right far away.
// Colour from how much water you look through; what it mirrors and what lies under it are light, not paint. Foam is a layer of lace
// that fills up where there is much of it: from the surf and the wakes (simulated, it drifts with the water), and whitecaps.
render_mode blend_mix, cull_disabled, specular_schlick_ggx, depth_draw_always;

uniform vec4 water_color : source_color = vec4(0.04, 0.165, 0.245, 1.0);  // what the open sea throws back
uniform vec4 coast_color : source_color = vec4(0.10, 0.29, 0.32, 1.0);  // near land: greener, a little sand in it
uniform vec4 crest_color : source_color = vec4(0.09, 0.40, 0.40, 0.9);  // light through the thin top of a wave
const vec3 SOAK = vec3(0.34, 0.075, 0.062);  // how fast a metre of water takes red, green and blue away
uniform vec3 foam_color : source_color = vec3(0.9, 0.94, 0.95);
global uniform vec4 sun_dir;  // sky.gd: toward the sun (xyz, world) and its brightness (w)
uniform vec4 waves[8];  // (kx, kz, amplitude, phase)
uniform bool far_ring = false;
uniform bool mirror = true;  // march the mirrored ray over the screen (Settings "post_fx")
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2DArray film : repeat_enable, filter_linear_mipmap_anisotropic;  // slope x, slope z, height, how the crests bunch up
uniform sampler2D lace_tex : repeat_enable, filter_linear_mipmap;  // R: how soon foam shows here, G: its bubbles
global uniform sampler2D ripple_tex : repeat_enable, filter_linear;  // water_sim.gd: height, slope x, slope z, foam (it wraps round)
global uniform sampler2D ripple_depth : repeat_enable, filter_linear;  // metres of water under each cell (below 0 = land)
global uniform vec4 ripple_area;  // (cell m, cells across, on, the shallows are simulated)
global uniform vec2 ripple_center;
global uniform float rain;
global uniform vec4 sea_way;  // the way the small waves run (x, z of the wind), the way they ran before, how far over
#include "res://src/view/air.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"
#include "res://src/view/lee.gdshaderinc"

const float TILE = 15.0;      // FineWaves.Tile
const float FRAMES = 32.0;
const float PERIOD = 6.4;

varying vec3 at;  // world position
varying vec2 here_xz;  // the same, in small exact numbers (it starts again every 960 m, a whole number of films)
varying vec2 tilt;  // the slope of the big waves
varying float lift;
varying float fold;  // < 1 where the surface bunches up (whitecaps)
varying vec3 lee;  // the shelter of the land: wind, swell (against yours), land close by
varying float inside;  // 0..1: in the square of simulated water

float rip_fade(vec2 xz) {
	if (ripple_area.z < 0.5) {
		return 0.0;
	}
	vec2 d = abs(xz - ripple_center) / (ripple_area.x * ripple_area.y * 0.5);
	return 1.0 - smoothstep(0.78, 0.94, max(d.x, d.y));
}

vec2 rip_uv(vec2 xz) {
	return xz / (ripple_area.x * ripple_area.y);
}

vec4 frame(vec2 uv, float t) {
	float f = fract(t / PERIOD) * FRAMES;
	float a = floor(f);
	return mix(texture(film, vec3(uv, a)), texture(film, vec3(uv, mod(a + 1.0, FRAMES))), f - a);
}

// The small waves at p, running the way w: slopes in the world, and how they bunch up.
vec3 small_waves(vec2 p, vec2 w, float near) {
	vec2 q = vec2(dot(p, w), dot(p, vec2(-w.y, w.x)));
	vec4 big = frame(q / TILE, TIME);
	vec3 o = vec3(w * big.x + vec2(-w.y, w.x) * big.y, big.w);
	if (near > 0.01) {  // the same waves a fifth the size, turned a little: they run slower, as short waves do
		vec2 v = vec2(w.x * 0.87 - w.y * 0.49, w.y * 0.87 + w.x * 0.49);
		vec2 r = vec2(dot(p, v), dot(p, vec2(-v.y, v.x)));
		vec4 fine = frame(r * 4.6 / TILE + 0.37, TIME * 2.1447);
		o.xy = o.xy * mix(1.0, 0.82, near) + (v * fine.x + vec2(-v.y, v.x) * fine.y) * 0.62 * near;
	}
	return o;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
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

// The nearest hulls (src/view/hull_water.gd): the rows of the way into her own space with her place in w; length, half beam, rail, speed.
uniform int hulls = 0;
uniform vec4 hull_x[6];
uniform vec4 hull_y[6];
uniform vec4 hull_z[6];
uniform vec4 hull_is[6];
varying vec3 real;  // where the water is drawn (the crests push it sideways: `at` is where it rests)
varying float parted;  // foam thrown up by a hull

vec3 in_hull(int k, vec3 p) {
	vec3 r = p - vec3(hull_x[k].w, hull_y[k].w, hull_z[k].w);
	return vec3(dot(hull_x[k].xyz, r), dot(hull_y[k].xyz, r), dot(hull_z[k].xyz, r));
}

// How wide she is, 0..1, at u = 0 the bow .. 1 the stern (Shipwright.Plan).
float hull_plan(float u) {
	return u < 0.45 ? max(pow(sin(clamp(u, 0.0, 0.45) / 0.45 * 1.5708), 0.75), 0.03) : 1.0 - 0.36 * pow(max(min(u, 1.0) - 0.55, 0.0) / 0.45, 2.0);
}

// Her share of that width at height y: she draws in towards the keel (Shipwright.Section).
float hull_low(float plan, float y, float length_) {
	float t = -y / (length_ * 0.09 * (0.42 + 0.58 * sqrt(plan)));
	float fine = 0.30 + 0.70 * pow(plan, 1.6);
	float w = mix(0.94, 0.70 + 0.24 * fine, clamp(t / 0.14, 0.0, 1.0));
	w = mix(w, 0.40 + 0.34 * fine, clamp((t - 0.14) / 0.41, 0.0, 1.0));
	return mix(w, 0.0, clamp((t - 0.55) / 0.40, 0.0, 1.0));
}

// What her way through the water does to it at p (her own space): x = how high, y = foam.
vec2 hull_wake(vec3 p, vec4 is) {
	float u = p.z / is.x + 0.5;
	float v = abs(is.w);
	float amp = min(v * v * 0.017, 0.16 + is.x * 0.016);
	float beyond = max(max(-u, u - 1.0), 0.0) * is.x;
	float d = length(vec2(max(abs(p.x) - is.y * hull_plan(u), 0.0), beyond));
	float a = (u - 0.05) / 0.10;
	float b = (u - 0.48) / 0.24;
	float c = (u - 1.04) / 0.09;
	float side = exp(-a * a) - 0.55 * exp(-b * b) + 0.5 * exp(-c * c);
	float h = side * exp(-d / (0.05 * is.x + 0.35));
	// the two arms, spreading as she goes
	float arm = (abs(p.x) - max(u, 0.0) * is.x * 0.30 - 0.1 * is.y) / (0.030 * is.x + 0.16 + max(u, 0.0) * 0.25);
	float go = step(0.0, u) * exp(-max(u, 0.0) * 1.15);
	h += 0.75 * exp(-arm * arm) * go;
	float foam_ = exp(-(arm + 0.4) * (arm + 0.4) * 1.6) * go + exp(-d * 3.2 / (0.4 + 0.02 * is.x)) * (0.35 + 0.65 * exp(-a * a * 0.5)) * step(0.0, u) * step(u, 1.0);
	float back = p.x / (is.y * (0.55 + max(u - 1.0, 0.0) * 0.35));  // the churned track behind her
	foam_ += 0.75 * exp(-back * back) * step(0.97, u) * exp(-max(u - 1.0, 0.0) * 0.8);
	return vec2(h * amp, foam_ * smoothstep(0.8, 4.0, v));
}

void vertex() {
	vec3 start = VERTEX;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = world;
	here_xz = start.xz + mod(MODEL_MATRIX[3].xz, 960.0);
	tilt = vec2(0.0);
	lift = 0.0;
	fold = 1.0;
	inside = 0.0;
	real = world;
	parted = 0.0;
	lee = lee_at(world.xz);
	lee.y = clamp(lee.y / lee_was_here, 0.0, 6.0);
	if (!far_ring) {
		float out_ = length(VERTEX.xz);
		float fade = 1.0 - smoothstep(150.0, 188.0, out_);
		inside = rip_fade(world.xz) * fade;
		vec4 r = inside > 0.0 ? textureLod(ripple_tex, rip_uv(world.xz), 0.0) : vec4(0.0);
		float depth = inside > 0.0 ? max(textureLod(ripple_depth, rip_uv(world.xz), 0.0).r, 0.0) : 60.0;
		// waves rear up over a shelf and lie down on a beach (Sea.Shoal); over a shallow floor near you the long ones are simulated
		float shoal = mix(0.25, 1.0, smoothstep(0.0, 3.0, depth)) * (1.0 + 0.55 * (1.0 - smoothstep(2.0, 12.0, depth))) * lee.y;
		// (the two answers fade over: sliding the DEPTH from shallow to 60 m went through 3 m on the way, where waves stand tallest: a jagged wall of
		// them round the square on every level beach, 2026-12-28)
		shoal = mix(lee.y * mix(1.0, 0.12, lee.z), shoal, inside);  // past the square round you nobody knows how deep it is: near land the sea stays low, or its crests stood on the beach
		float longs = mix(1.0, smoothstep(2.2, 5.0, depth), inside * ripple_area.w);
		float h = 0.0;
		float full = 0.001;
		vec2 push = vec2(0.0);
		float squeeze = 0.0;
		for (int i = 0; i < 8; i++) {
			float k = length(waves[i].xy) + 1e-5;
			float amp = waves[i].z * shoal * (k < 0.6982 ? longs : 1.0) * (1.0 - smoothstep(40.0, 90.0, out_ * k));  // (short ones only where the mesh is fine enough)
			float a = waves[i].x * world.x + waves[i].y * world.z + waves[i].w;
			float s = sin(a);
			float c = cos(a);
			h += amp * s;
			full += waves[i].z * shoal;
			tilt += waves[i].xy * amp * c;
			// the water also moves sideways toward the crests: a big sea has sharp tops and wide troughs
			float p = amp * 0.85 * min(waves[i].z * 6.0, 1.0);
			push += waves[i].xy / k * p * c;
			squeeze += p * k * s;
		}
		fold = 1.0 - squeeze;
		VERTEX.xz += push * fade;
		h = (h + r.r * inside) * fade;
		VERTEX.y += h;
		lift = clamp(h / full, -1.0, 1.0) * min(full * 2.0, 1.0);
		tilt *= fade;
		at.y += h;
		parted = 0.0;
		real = at + vec3(push.x, 0.0, push.y) * fade;
		for (int k = 0; k < hulls; k++) {
			vec4 is = hull_is[k];
			vec3 p = in_hull(k, real);
			if (abs(p.z) > is.x * 3.2 || abs(p.x) > is.x * 1.2) {
				continue;
			}
			vec2 w = hull_wake(p, is);
			vec2 g = vec2(hull_wake(p + vec3(0.15, 0.0, 0.0), is).x, hull_wake(p + vec3(0.0, 0.0, 0.15), is).x) - w.x;
			tilt += (hull_x[k].xz * g.x + hull_z[k].xz * g.y) / 0.15;
			float lift_ = w.x;
			parted = max(parted, w.y);
			// never over her rail: she shoulders a steep one aside
			float d = max(max(abs(p.x) - is.y, abs(p.z) - is.x * 0.5), 0.0);
			float over = p.y + lift_ - (is.z - 0.12 - 0.05 * is.z);
			lift_ -= max(over, 0.0) * (1.0 - smoothstep(0.1, 1.2 + is.y, d));
			VERTEX.y += lift_;
			at.y += lift_;
			real.y += lift_;
		}
	}
}

void fragment() {
	for (int k = 0; k < hulls; k++) {  // no sea inside a ship
		vec4 is = hull_is[k];
		vec3 p = in_hull(k, real);
		float u = p.z / is.x + 0.5;
		if (u > 0.012 && u < 0.992 && abs(p.x) < is.y * hull_plan(u) * hull_low(hull_plan(u), p.y, is.x) - 0.03) {
			discard;
		}
	}
	float dist = length(VERTEX);
	vec3 eye = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float near = 1.0 - smoothstep(25.0, 140.0, dist);
	// Where a gust lies on the water it is dark and rough, between them smooth and bright (cat's paws); they run with the wind
	float paw = textureLod(air_noise, (at.xz - air.xy) / 384.0, 0.0).r * 0.55 + textureLod(air_noise, (at.xz - air.xy) / 96.0, 0.0).g * 0.45;
	float gusty = mix(1.0, mix(0.35, 1.6, smoothstep(0.32, 0.68, paw)), mix(1.0, 0.3, smoothstep(150.0, 700.0, dist)));
	float blows = length(wind) * gusty * lee.x;  // 0..1.6: 12 m/s is 1
	float steep = 0.0025 + 0.052 * blows;  // the mean square slope of a sea in this wind (Cox and Munk 1954)

	vec3 small = small_waves(here_xz, sea_way.xy, near);
	if (sea_way.w > 0.0) {
		vec2 was = vec2(cos(sea_way.z), sin(sea_way.z));
		small = mix(small, small_waves(here_xz, was, near), sea_way.w);
	}
	vec4 here = inside > 0.0 ? textureLod(ripple_tex, rip_uv(at.xz), 0.0) * inside : vec4(0.0);
	vec2 slope = tilt + here.gb + small.xy * sqrt(steep) * mix(0.5, 0.8, near);
	if (rain > 0.01) {
		slope += rain_rings(here_xz) * 0.5 * rain * (1.0 - smoothstep(10.0, 45.0, dist));
	}
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// How much water lies between your eye and what's under it.
	vec4 below = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float depth = max(VERTEX.z - below.z / below.w, 0.0);

	if (eye.y < at.y - 0.02) {
		// Seen from under the water: past 48 degrees from straight up the surface is a mirror of the deep; inside that round window
		// lies the whole sky, bent by the waves.
		float up = abs(dot(NORMAL, VIEW));
		float window = smoothstep(0.62, 0.72, up);
		vec3 above = textureLod(screen_tex, clamp(SCREEN_UV + n.xz * 0.09, vec2(0.001), vec2(0.999)), 0.0).rgb;
		vec3 deep = vec3(0.015, 0.11, 0.14) * (0.5 + 0.7 * sun_dir.w) * (0.75 + 0.35 * small.z * sqrt(steep) * 4.0);
		ALBEDO = vec3(0.0);
		EMISSION = mix(deep, above * vec3(0.72, 0.95, 1.0), window) + vec3(0.6, 0.75, 0.75) * smoothstep(0.2, 1.0, here.a) * 0.25;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		ALPHA = 1.0;
	} else {
		vec3 look = normalize(at - eye);
		vec3 to_sun = normalize(sun_dir.xyz + vec3(0.0, 0.001, 0.0));
		vec4 c = mix(water_color, coast_color, lee.z * 0.55);
		// the sun through the thin tops of waves: on the side that leans toward you, strongest looking toward the sun
		float back = 0.25 + 0.75 * pow(clamp(dot(normalize(look.xz + vec2(1e-5)), normalize(to_sun.xz + vec2(1e-5))) * 0.5 + 0.5, 0.0, 1.0), 2.0);
		float lean = clamp(dot(slope, -normalize(look.xz + vec2(1e-5))) * -2.2 + 0.35, 0.0, 1.0);
		c = mix(c, crest_color, smoothstep(0.15, 1.0, lift) * lean * back * clamp(sun_dir.w, 0.15, 1.0) * 0.8);
		c.rgb *= 1.0 + min(lift, 0.0) * 0.25;  // troughs darker
		c.rgb *= mix(1.10, 0.88, smoothstep(0.32, 0.68, paw) * lee.x);
		c.rgb *= cloud_shade(at.xz, dist);

		// --- foam: how much of it there is, and which threads of the lace that fills
		float much = here.a * 0.95 / (0.55 + here.a) * 1.02;  // (it fills up, it never closes to a sheet)  // surf, wakes, churn: it drifts with the water
		float bunch = (1.0 - fold) * 1.5 + small.z * sqrt(steep) * 1.1;
		much = max(much, smoothstep(0.0, 0.42, bunch - mix(0.42, 0.20, smoothstep(0.5, 1.4, blows))) * smoothstep(0.45, 0.95, blows) * smoothstep(-0.2, 0.4, lift) * 0.95);  // whitecaps start in a fresh breeze
		much = max(much, min(parted, 1.0) * 0.92);  // thrown aside by a hull
		much = max(much, (1.0 - smoothstep(0.0, 0.16, depth)) * 0.42);  // where it meets anything
		float foam = 0.0;
		float net = 1.0;
		if (much > 0.01) {
			vec2 drift = here_xz - n.xz * 0.6;
			vec2 lace = texture(lace_tex, drift / 8.0).rg;
			net = lace.r * 0.62 + texture(lace_tex, drift / 2.0 + 0.31).r * 0.38;
			foam = smoothstep(1.02 - much, 1.30 - much * 0.95, net + much * 0.22);
			foam *= 1.0 - 0.6 * smoothstep(150.0, 600.0, dist);
		}

		// A low look mirrors the sky; straight down shows the water (Schlick's Fresnel for water, F0 = 0.02). Far off a pixel holds
		// hundreds of waves: you see mostly the sides that face you, so the sea stays darker than the sky up to the horizon.
		float blend = smoothstep(25.0, 220.0, dist);
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		ndv = min(mix(ndv, sqrt(ndv * ndv + steep * 0.9), blend), 1.0);
		float fresnel = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
		// What it mirrors is light of its own: the sky with its clouds comes from the engine's reflection (SPECULAR below), and where the
		// mirrored ray meets something drawn (a ship, a cliff, the town), that comes instead (`met`).
		vec3 mirrored = vec3(0.0);
		float met = 0.0;
		if (mirror && dist < 700.0 && fresnel > 0.035 && foam < 0.7) {
			vec2 smooth_ = tilt * 0.6 + here.gb * 0.4 + small.xy * sqrt(steep) * mix(0.07, 0.16, near);  // (ripples blur the image, they don't tear it)
			vec3 calm = normalize((VIEW_MATRIX * vec4(normalize(vec3(-smooth_.x, 1.0, -smooth_.y)), 0.0)).xyz);
			vec3 rd = reflect(normalize(VERTEX), calm);
			// straight across the screen: both ends once through the projection, then only sums
			vec4 p0 = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
			vec4 pd = PROJECTION_MATRIX * vec4(rd, 0.0);
			float stride = 0.7 + 0.018 * -VERTEX.z;
			float far_ = 0.0;
			bool hit = false;
			for (int i = 0; i < 18; i++) {
				float before = far_;
				far_ += stride;
				stride *= 1.36;
				vec4 cp = p0 + pd * far_;
				vec2 ruv = cp.xy / cp.w * 0.5 + 0.5;
				if (cp.w <= 0.0 || ruv.x < 0.0 || ruv.x > 1.0 || ruv.y < 0.0 || ruv.y > 1.0) {
					break;
				}
				float sz = texture(depth_tex, ruv).r;  // (reversed depth: more = nearer)
				float mine = cp.z / cp.w;
				if (sz > mine) {
					vec4 sv = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, sz, 1.0);
					if (sv.z / sv.w - (VERTEX.z + rd.z * far_) > stride * 1.9 + 0.5) {
						continue;  // it passes behind something close to you
					}
					hit = true;
					float lo = before;
					float hi = far_;
					for (int k = 0; k < 4; k++) {
						float m = (lo + hi) * 0.5;
						vec4 mp = p0 + pd * m;
						vec2 muv = mp.xy / mp.w * 0.5 + 0.5;
						if (texture(depth_tex, muv).r > mp.z / mp.w) {
							hi = m;
							ruv = muv;
						} else {
							lo = m;
						}
					}
					float edge = smoothstep(0.0, 0.08, min(ruv.x, 1.0 - ruv.x)) * smoothstep(0.0, 0.08, min(ruv.y, 1.0 - ruv.y));
					met = edge * (1.0 - smoothstep(400.0, 700.0, dist));
					vec2 wob = n.xz * vec2(0.010, 0.022) * near;  // the waves break the mirror image up, more up and down than sideways
					mirrored = textureLod(screen_tex, clamp(ruv + wob, vec2(0.001), vec2(0.999)), 2.0 + 1.6 * clamp(blows, 0.0, 1.0)).rgb;
					break;
				}
			}
			// The sky beside a mirrored hill comes from the same blurred picture: else the hill's image ended in torn, hard-edged flakes.
			if (!hit && pd.w > 0.0) {
				vec2 suv = clamp(pd.xy / pd.w * 0.5 + 0.5, vec2(0.01), vec2(0.99));  // (past the edge of the screen the sky goes on much the same)
				vec4 sv = INV_PROJECTION_MATRIX * vec4(suv * 2.0 - 1.0, max(texture(depth_tex, suv).r, 1e-7), 1.0);
				if (sv.z / sv.w < VERTEX.z) {  // sky or a hill behind the water, never somebody in front of it
					met = smoothstep(0.0, 0.25, pd.w) * (1.0 - smoothstep(400.0, 700.0, dist));
					mirrored = textureLod(screen_tex, suv, 2.0 + 1.6 * clamp(blows, 0.0, 1.0)).rgb;
				}
			}
		}
		c.rgb *= 1.0 - clamp(fresnel, 0.0, 0.9);  // what is mirrored doesn't go in

		// The floor or a hull below is seen through the water, bent by the slope, and loses its light on the way up, red first.
		vec3 clear = exp(-depth * SOAK) * (1.0 - smoothstep(4.0, 18.0, depth));  // (deep water hides its floor)
		vec3 through = vec3(0.0);
		if (clear.g > 0.01) {
			vec2 bend = n.xz * 0.035 * clamp(depth * 0.4, 0.0, 1.0) * near;
			through = textureLod(screen_tex, clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999)), 0.0).rgb * clear * (1.0 - clamp(fresnel, 0.0, 0.95));  // it is lit already: it goes out as it is
		}
		// water with air beaten into it (under and round the foam) is pale green
		float airy = clamp(much * 0.55, 0.0, 0.6) * (1.0 - foam);
		vec3 seen = mix(c.rgb, vec3(0.20, 0.46, 0.46) * (1.0 - fresnel), airy) * (1.0 - exp(-depth * mix(0.17, 1.2, airy)));
		ALBEDO = mix(seen, foam_color * (0.62 + 0.38 * net) * mix(0.8, 1.0, foam), foam * 0.93);
		EMISSION = min((mirrored * met * clamp(fresnel * 1.15, 0.0, 0.85) + through * (1.0 - airy)) * (1.0 - foam * 0.93), vec3(3.0));  // (a pixel of pure sun would bloom into a white ball)
		ALPHA = smoothstep(0.0, mix(0.22, 0.05, inside * ripple_area.w), depth);  // the edge thins away to nothing: no hard line on the sand
		if (inside > 0.5) {  // over sand that stands higher than the water here there is none (the far, coarse mesh cuts through a beach)
			float floor_ = textureLod(ripple_depth, rip_uv(at.xz), 0.0).r;
			ALPHA *= floor_ < 0.0 ? smoothstep(-0.05, 0.01, at.y + 0.4 + floor_) : 1.0;
		}
		// The waves too small for this pixel make the water rough instead: a clear mirror close by, a wide path of light under the sun far off
		float lost = 0.0012 + steep * mix(0.10, 0.62, smoothstep(6.0, 260.0, dist));
		ROUGHNESS = mix(clamp(sqrt(sqrt(2.0 * lost)) * 0.62, 0.10, 0.5), 0.95, foam);
		SPECULAR = mix(0.42, 0.36, blend) * (1.0 - met) * (1.0 - foam);
	}
}
