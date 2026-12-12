extends RefCounted
## The sea's waves (developer, 2026-12-10: "real sea physics"): four swells added together, with real deep-water
## speeds (long waves travel faster). The water shader draws exactly this (it gets uniforms() every frame) and ships
## ride exactly this (height()), so a hull is always on the water you see; swimmers and floating things ride it too.

const SEA_LEVEL := -0.4
## [angle from the main swell (rad), wavelength (m), height at a fresh wind (m, half crest-to-trough)]
const SET := [[0.0, 71.0, 0.42], [0.55, 41.0, 0.22], [-0.8, 23.0, 0.11], [1.7, 13.0, 0.05]]

static var state := 0.25  ## how rough: 0 flat .. 1 a fresh wind in open water (world_gen sets it)
static var locked_state := -1.0  ## tests: >= 0 holds the sea at this state
static var swell := 0.6  ## the way the main swell runs: it turns slowly to follow the wind HERE (follow() keeps the waves round you unbroken)
static var _fix: Array[float] = [0.0, 0.0, 0.0, 0.0]  ## phase corrections so a turning swell does not jump where you are
static var opposed := 0.0  ## -0.25..0.7: waves stand up steeper against a current, lie down with it
const TURN_RATE := 0.035  ## rad/s the swell can turn (2 degrees a second)


## The swell follows the wind where `ref` is (the player), turning slowly; round `ref` the waves never jump (the phases
## are corrected there; far away it is a slow change nobody sees). Against the current they stand steeper.
static func follow(ref: Vector2, wind: Vector2, current: Vector2, dt: float) -> void:
	if wind.length() > 0.03:
		var diff := wrapf(wind.angle() - swell, -PI, PI)
		var step := clampf(diff, -TURN_RATE * dt, TURN_RATE * dt)
		if step != 0.0:
			for i in SET.size():
				var k := TAU / float(SET[i][1])
				var before := Vector2.from_angle(swell + float(SET[i][0])).dot(ref) * k
				var after := Vector2.from_angle(swell + step + float(SET[i][0])).dot(ref) * k
				_fix[i] = fposmod(_fix[i] + before - after, TAU)
			swell = wrapf(swell + step, -PI, PI)
	opposed = lerpf(opposed, clampf(-current.dot(Vector2.from_angle(swell)) * 0.3, -0.25, 0.7), clampf(dt * 0.5, 0.0, 1.0))


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Per wave: (kx, kz, amplitude, phase). height = sum of amplitude * sin(kx * x + kz * z + phase).
static func uniforms(t: float = now()) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for w: Array in SET:
		var k := TAU / float(w[1])
		var dir := Vector2.from_angle(swell + float(w[0]))
		out.append(Vector4(dir.x * k, dir.y * k, float(w[2]) * state * (1.0 + opposed), fposmod(-sqrt(9.81 * k) * t + _fix[out.size()], TAU)))
	return out


static var _cache_frame := -1
static var _cache: Array[Vector4] = []


## The swell at (x, z) right now, using one set of uniforms per frame (swimmers and people ask this many times a frame).
## `depth` = how deep the water is there: waves rear up over a shelf and lie down on a beach, exactly as the water
## shader draws them (shoal()). Swimmers, people, bodies and floating things ride it (2026-12-12: in every sea).
static func surface_at(x: float, z: float, depth := 60.0) -> float:
	return height(x, z, _now()) * shoal(depth)


## How the water itself moves at the surface here (m/s, x and z): forward under a crest, back in a trough. Zero on
## average, but it rocks a swimmer to and fro and a big sea throws them about (orbital motion of a real wave).
static func orbital(x: float, z: float, depth := 60.0) -> Vector2:
	var out := Vector2.ZERO
	for w in _now():
		var k := Vector2(w.x, w.y).length()
		if k <= 0.0:
			continue
		out += Vector2(w.x, w.y) / k * w.z * sqrt(9.81 * k) * sin(w.x * x + w.y * z + w.w)
	return out * shoal(depth)


## How much bigger (over a shelf) or smaller (on a beach) the swell is in water this deep. The water shader has the
## same formula (water.gdshader vertex()).
static func shoal(depth: float) -> float:
	return lerpf(0.25, 1.0, smoothstep(0.0, 3.0, depth)) * (1.0 + 0.55 * (1.0 - smoothstep(2.0, 12.0, depth)))


static func _now() -> Array[Vector4]:
	var frame := Engine.get_process_frames()
	if frame != _cache_frame:
		_cache_frame = frame
		_cache = uniforms()
	return _cache


## Height of the sea above SEA_LEVEL at world (x, z).
static func height(x: float, z: float, waves: Array[Vector4]) -> float:
	var h := 0.0
	for w in waves:
		h += w.z * sin(w.x * x + w.y * z + w.w)
	return h