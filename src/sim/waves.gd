extends RefCounted
## The sea's waves (developer, 2026-12-10: "real sea physics"): four swells added together, with real deep-water
## speeds (long waves travel faster). The water shader draws exactly this (it gets uniforms() every frame) and ships
## ride exactly this (height()), so a hull is always on the water you see. Purely visual: the physics world, swimming
## and docks stay on the flat SEA_LEVEL.

const SEA_LEVEL := -0.4
## [angle from the main swell (rad), wavelength (m), height at a fresh wind (m, half crest-to-trough)]
const SET := [[0.0, 71.0, 0.42], [0.55, 41.0, 0.22], [-0.8, 23.0, 0.11], [1.7, 13.0, 0.05]]

static var state := 0.25  ## how rough: 0 flat .. 1 a fresh wind in open water (world_gen sets it)
static var swell := 0.6  ## the way the main swell runs (fixed for a world: a turning swell would jump far from the origin)


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Per wave: (kx, kz, amplitude, phase). height = sum of amplitude * sin(kx * x + kz * z + phase).
static func uniforms(t: float = now()) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for w: Array in SET:
		var k := TAU / float(w[1])
		var dir := Vector2.from_angle(swell + float(w[0]))
		out.append(Vector4(dir.x * k, dir.y * k, float(w[2]) * state, fposmod(-sqrt(9.81 * k) * t, TAU)))
	return out


## Height of the sea above SEA_LEVEL at world (x, z).
static func height(x: float, z: float, waves: Array[Vector4]) -> float:
	var h := 0.0
	for w in waves:
		h += w.z * sin(w.x * x + w.y * z + w.w)
	return h
