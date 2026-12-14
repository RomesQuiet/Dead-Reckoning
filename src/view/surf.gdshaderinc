// Surf on a beach or a rocky shore (art pass, 2026-12-14; developer: "beach waves that soak into the sand, not a
// concrete wall in a tank"). Each stretch of shore has its own wave cycle (out of step with its neighbours): a thin
// sheet of water rushes up the slope with foam on its leading edge, slows, and drains back down more slowly; the sand
// it covered stays dark and loses its shine over a few seconds as the water soaks in (filtration), the highest reach
// of the last waves stays damp. Global `surf` = how big the waves running in are (world_gen.gd).
// Used by terrain.gdshader (sand) and rock.gdshader; the sea itself thins away to nothing at the edge (water.gdshader).

global uniform float surf;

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

Surf surf_at(vec3 p, float t) {
	Surf s;
	float n1 = surf_noise(p.xz * 0.045);
	float n2 = surf_noise(p.xz * 0.11 + vec2(3.1, 7.7));
	float period = 8.0 + 4.0 * n2;
	float ph = fract(t / period + n1 * 2.3 + surf_noise(p.xz * 0.012) * 1.7);
	float reach = surf * (0.55 + 0.7 * n1);                  // how far up (metres of height) this wave climbs
	float base = -0.42;
	float lvl = (p.y - base) / max(reach, 0.05);             // 0 = sea level .. 1 = the top of the run-up
	// the sheet's height through the cycle: up fast (first 28%), back down slowly
	float up = smoothstep(0.0, 0.28, ph);
	float down = 1.0 - smoothstep(0.28, 1.0, ph);
	float level = ph < 0.28 ? up : down;
	float edge = (level - lvl) * reach;                        // metres of water over this spot (< 0: dry)
	s.film = smoothstep(-0.005, 0.02, edge) * step(lvl, 1.05);
	s.depth = max(edge, 0.0);
	// when did the water leave this height? (receding: level = 1 - smoothstep(0.28, 1, ph))
	float left = 0.28 + 0.72 * clamp(1.0 - lvl, 0.0, 1.0);     // the phase at which it uncovered this spot (about)
	float since = fract(ph - left) * period;
	float soaked = exp(-since / 7.0);
	float covered_lately = step(lvl, 1.0);
	s.damp = max(covered_lately * mix(0.55, 1.0, soaked), smoothstep(1.6, 1.0, lvl) * 0.5);
	s.damp = max(s.damp, s.film);
	s.sheen = covered_lately * exp(-since / 1.3) * (1.0 - s.film) + s.film;
	// foam: a frothy band right at the leading edge, lace and bubbles left on the sheet as it thins
	float lace = surf_noise(p.xz * 2.3 + vec2(t * 0.15, -t * 0.1)) * 0.6 + surf_noise(p.xz * 6.1 - vec2(t * 0.3, 0.0)) * 0.4;
	float front = (1.0 - smoothstep(0.0, 0.05 + 0.04 * n2, abs(edge))) * step(lvl, 1.05);
	float trail = s.film * smoothstep(0.55, 0.75, lace) * (1.0 - smoothstep(0.0, 0.12, s.depth)) * 0.8;
	float marks = covered_lately * exp(-since / 2.5) * smoothstep(0.62, 0.8, lace) * 0.5;  // bubbles popping on the wet sand
	s.foam = clamp(max(front * smoothstep(0.35, 0.6, lace + 0.3), max(trail, marks)), 0.0, 1.0) * smoothstep(0.05, 0.25, surf);
	return s;
}
