// Surf on a beach or a rocky shore (art pass, 2026-12-14; developer: "beach waves that soak into the sand, not a
// concrete wall in a tank"). Each stretch of shore has its own wave cycle (out of step with its neighbours): a thin
// sheet of water rushes up the slope with foam on its leading edge, slows, and drains back down more slowly; the sand
// it covered stays dark and loses its shine over a few seconds as the water soaks in (filtration), the highest reach
// of the last waves stays damp. Global `surf` = how big the waves running in are (world_gen.gd).
// Used by terrain.gdshader (sand) and rock.gdshader; the sea itself thins away to nothing at the edge (water.gdshader).

global uniform float surf;
// Near you the water on the beach is simulated (csharp/Sim/Shore.cs, drawn by the sea itself): there the sand only shows how wet it left it.
global uniform sampler2D shore_wet : repeat_enable, filter_linear;
global uniform vec4 ripple_area;
global uniform vec2 ripple_center;

float surf_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float surf_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(surf_hash(i), surf_hash(i + vec2(1, 0)), f.x), mix(surf_hash(i + vec2(0, 1)), surf_hash(i + vec2(1, 1)), f.x), f.y);
}

struct Surf {
	float film;   // 0..1: under the running sheet of water now
	float depth;  // its thickness (m)
	float damp;   // 0..1: how dark the sand is (wet, soaking in)
	float sheen;  // 0..1: still glassy (water just left)
	float foam;   // 0..1: foam on the leading edge and lace left behind
};

// (2026-12-17 rebuild, developer: "all those curved stripes... rebuild it so it looks like a beach and not a fish tank
// with margins") Each spot used to keep its own wave timing from ~20 m noise, so neighbouring patches were at different
// moments of a wave: separate curved bands of water. Now a wave is one line along the shore: its timing changes only
// over ~250 m of coast, it climbs the slope as a front (a height contour, so it follows the shoreline), with lobes and
// cusps from small noise; two sets of waves overlap (a big one and a small one), the run-up is quick and the backwash
// slow and thin, and the sheet is mostly clear: wet dark sand and a mirror shine, tinted only where it is deeper.

// One wave set: how high up the slope (0..1 of its reach) its water is at phase ph.
float surf_level(float ph) {
	float up = smoothstep(0.0, 0.22, ph);                     // the rush up
	float back = 1.0 - smoothstep(0.3, 0.95, ph);              // a pause at the top, then the long backwash
	return ph < 0.3 ? up : back * back * (3.0 - 2.0 * back);
}

Surf surf_at(vec3 p, float t) {
	Surf s;
	float along = surf_noise(p.xz * 0.004) * 2.0 + surf_noise(p.xz * 0.0011 + vec2(5.2, 1.3));  // slow along the coast
	float lobes = (surf_noise(p.xz * 0.28) - 0.5) * 0.16 + (surf_noise(p.xz * 0.9 + vec2(2.0, 9.0)) - 0.5) * 0.05;
	float base = -0.42;
	float best_edge = -1.0;
	float best_reach = 0.05;
	float since = 99.0;
	float drawdown = 0.0;
	for (int k = 0; k < 2; k++) {  // a big set and a small one, out of step
		float period = k == 0 ? 11.0 : 7.3;
		float reach = surf * (k == 0 ? 1.0 : 0.55) * (0.8 + 0.4 * surf_noise(p.xz * 0.006 + float(k) * 3.7));
		float ph = fract(t / period + along * (k == 0 ? 1.0 : 1.6) + float(k) * 0.37);
		float lvl = (p.y - base) / max(reach, 0.05) + lobes;   // 0 = sea .. 1 = top of this wave's run-up
		float edge = (surf_level(ph) - lvl) * reach;           // metres of water here (< 0: dry)
		if (edge > best_edge) { best_edge = edge; best_reach = reach; }
		// how long ago this height dried (the backwash uncovers it from the top down)
		float gone = lvl < 1.0 ? fract(ph - (0.3 + 0.65 * clamp(1.0 - lvl, 0.0, 1.0))) * period : 99.0;
		since = min(since, edge > 0.0 ? 0.0 : gone);
		drawdown = max(drawdown, (ph > 0.3 && edge > 0.0) ? 1.0 : 0.0);
	}
	s.depth = max(best_edge, 0.0);
	s.film = smoothstep(0.0, 0.012, best_edge);
	float soaked = exp(-since / 6.0);
	s.damp = max(max(s.film, soaked * 0.9), 0.0);
	s.sheen = max(s.film, exp(-since / 1.6));
	// foam: a lacy band on the leading edge going up, thin streaks pulled seaward in the backwash
	float lace = surf_noise(p.xz * 2.1 + vec2(t * 0.12, -t * 0.09)) * 0.6 + surf_noise(p.xz * 5.7 - vec2(t * 0.25, 0.0)) * 0.4;
	// (2026-12-26: it was a solid white band, like paint: thinner, torn into lace, half see-through)
	float fine = surf_noise(p.xz * 13.0 + vec2(t * 0.3, t * 0.2));
	float front = (1.0 - smoothstep(0.0, 0.020, abs(best_edge))) * smoothstep(0.40, 0.72, lace * 0.7 + fine * 0.45) * 0.72;
	float streaks = s.film * drawdown * smoothstep(0.62, 0.8, lace) * (1.0 - smoothstep(0.0, 0.05, s.depth)) * 0.6;
	s.foam = clamp(max(front, streaks), 0.0, 1.0) * smoothstep(0.05, 0.25, surf);
	if (ripple_area.w > 0.5) {
		vec2 d = abs(p.xz - ripple_center) / (ripple_area.x * ripple_area.y * 0.5);
		float real = 1.0 - smoothstep(0.78, 0.94, max(d.x, d.y));
		if (real > 0.0) {
			float wet = textureLod(shore_wet, p.xz / (ripple_area.x * ripple_area.y), 0.0).r;
			s.film *= 1.0 - real;
			s.depth *= 1.0 - real;
			s.foam *= 1.0 - real;
			s.damp = mix(s.damp, smoothstep(0.02, 0.6, wet), real);
			s.sheen = mix(s.sheen, smoothstep(0.72, 1.0, wet), real);
		}
	}
	return s;
}
