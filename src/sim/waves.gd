extends RefCounted
## The sea's waves (developer, 2026-12-10: "real sea physics"; 2026-12-28: "readjust the calculations... specially with the wind").
## Eight added together, with real deep-water speeds (long waves travel faster). Seven are a wind sea: their LENGTH grows with the
## wind as well as their height (a breeze raises waves of 15 m, a fresh wind 55, a gale 130), so a rough sea is another sea and not
## the same one made bigger. The eighth is old swell from far off: it runs its own way, also when the wind has died. The water
## shader draws exactly this (it gets uniforms() every frame) and everything that floats rides exactly this (csharp/Sim/Sea.cs);
## over a shallow floor near you the long ones go over to the shore solver (csharp/Sim/Shore.cs).

const SEA_LEVEL := -0.4
const COUNT := 8
## [angle from the main swell (rad), length against the longest, height at a fresh wind (m, half crest-to-trough)]
const SET := [[0.0, 1.0, 0.335], [0.20, 0.79, 0.25], [-0.27, 0.62, 0.185], [0.50, 0.46, 0.125], [-0.58, 0.34, 0.085], [0.95, 0.25, 0.055], [-1.15, 0.18, 0.036]]
const OLD := [118.0, 0.11]  ## the old swell: its length and height
const LONG := 9.0  ## metres: waves at least this long are the shore solver's over a shallow floor

static var peak := 24.0  ## the length of the longest wind wave now (it grows and shrinks over minutes: follow())
static var old_way := 2.2  ## the way the old swell runs
static var longs := 0b10001111  ## a bit for each of the eight that is


## The length the wind sea tends to at this state: a wave some 25 to 40 times as long as it is high.
static func peak_for(st: float) -> float:
	return clampf(13.0 + 44.0 * pow(maxf(st, 0.0), 0.72), 13.0, 150.0)


static var state := 0.25  ## how rough: 0 flat .. 1 a fresh wind in open water (world_gen sets it)
static var locked_state := -1.0  ## tests: >= 0 holds the sea at this state
static var swell := 0.6  ## the way the main swell runs: it turns slowly to follow the wind HERE (follow() keeps the waves round you unbroken)
static var _fix: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]  ## phase corrections so a turning swell does not jump where you are
static var opposed := 0.0  ## -0.25..0.7: waves stand up steeper against a current, lie down with it
const TURN_RATE := 0.035  ## rad/s the swell can turn (2 degrees a second)


## The swell follows the wind where `ref` is (the player), turning slowly, and grows longer or shorter with the sea; round `ref` the
## waves never jump (the phases are corrected there; far away it is a slow change nobody sees). Against the current they stand steeper.
static func follow(ref: Vector2, wind: Vector2, current: Vector2, dt: float) -> void:
	var way := swell
	if wind.length() > 0.03:
		way += clampf(wrapf(wind.angle() - swell, -PI, PI), -TURN_RATE * dt, TURN_RATE * dt)
	var goal := peak_for(state / maxf(lee_here, 0.12) if locked_state < 0.0 else state)
	var long := peak * exp(clampf(log(goal / peak), -0.012 * dt, 0.012 * dt))  # (a sea grows from 25 to 55 m in a minute or so)
	if locked_state >= 0.0:
		long = goal
	if way != swell or long != peak:
		for i in SET.size():
			var before := Vector2.from_angle(swell + float(SET[i][0])).dot(ref) * TAU / (peak * float(SET[i][1]))
			var after := Vector2.from_angle(way + float(SET[i][0])).dot(ref) * TAU / (long * float(SET[i][1]))
			var t := now()
			before -= sqrt(9.81 * TAU / (peak * float(SET[i][1]))) * t
			after -= sqrt(9.81 * TAU / (long * float(SET[i][1]))) * t
			_fix[i] = fposmod(_fix[i] + before - after, TAU)
		swell = wrapf(way, -PI, PI)
		peak = long
		longs = 1 << 7
		for i in SET.size():
			longs |= int(peak * float(SET[i][1]) >= LONG) << i
	opposed = lerpf(opposed, clampf(-current.dot(Vector2.from_angle(swell)) * 0.3, -0.25, 0.7), clampf(dt * 0.5, 0.0, 1.0))


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Per wave: (kx, kz, amplitude, phase). height = sum of amplitude * sin(kx * x + kz * z + phase).
static func uniforms(t: float = now()) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for i in SET.size():
		var k := TAU / (peak * float(SET[i][1]))
		var dir := Vector2.from_angle(swell + float(SET[i][0]))
		out.append(Vector4(dir.x * k, dir.y * k, float(SET[i][2]) * state * (1.0 + opposed), fposmod(-sqrt(9.81 * k) * t + _fix[i], TAU)))
	var k := TAU / float(OLD[0])
	var dir := Vector2.from_angle(old_way)
	out.append(Vector4(dir.x * k, dir.y * k, float(OLD[1]) * (minf(state * 4.0, 1.0) if locked_state >= 0.0 else 1.0), fposmod(-sqrt(9.81 * k) * t, TAU)))
	return out


static var _cache_frame := -1
static var _cache: Array[Vector4] = []


## The swell at (x, z) right now, using one set of uniforms per frame (swimmers and people ask this many times a frame).
## `depth` = how deep the water is there: waves rear up over a shelf and lie down on a beach, exactly as the water
## shader draws them (shoal()). Swimmers, people, bodies and floating things ride it (2026-12-12: in every sea).
static func surface_at(x: float, z: float, depth := 60.0) -> float:
	_now()
	return _sea.Height(x, z, depth, lee(x, z))


# --- the shelter of the land (src/view/lee.gd fills these in; empty = open sea everywhere) ---
static var lee_new := {}  ## {corner: Vector2, swell: PackedFloat32Array 64 x 64, squares of 80 m}
static var lee_old := {}  ## the one before, which it fades out of
static var lee_mix := 1.0
static var lee_here := 1.0  ## how much of the swell reaches the place where you are (`state` is the sea THERE)


## How much bigger or smaller the swell stands at (x, z) than where you are.
static func lee(x: float, z: float) -> float:
	return 1.0 if lee_new.is_empty() else clampf(exposure(x, z) / lee_here, 0.0, 6.0)


## 0.08 in the lee of an island .. 1 open to the sea.
static func exposure(x: float, z: float) -> float:
	if lee_new.is_empty():
		return 1.0
	return lerpf(_lee(lee_old, x, z), _lee(lee_new, x, z), lee_mix) if lee_mix < 1.0 else _lee(lee_new, x, z)


static func _lee(map: Dictionary, x: float, z: float) -> float:
	if map.is_empty():
		return 1.0
	var gx: float = (x - map.corner.x) / 80.0
	var gz: float = (z - map.corner.y) / 80.0
	var edge := minf(minf(gx, gz), minf(64.0 - gx, 64.0 - gz)) / 64.0
	if edge <= 0.0:
		return 1.0
	var a: PackedFloat32Array = map.swell
	gx -= 0.5
	gz -= 0.5
	var x0 := clampi(floori(gx), 0, 62)
	var z0 := clampi(floori(gz), 0, 62)
	var fx := clampf(gx - x0, 0.0, 1.0)
	var fz := clampf(gz - z0, 0.0, 1.0)
	var i := z0 * 64 + x0
	return lerpf(1.0, lerpf(lerpf(a[i], a[i + 1], fx), lerpf(a[i + 64], a[i + 65], fx), fz), smoothstep(0.0, 0.06, edge))


## How the water itself moves at the surface here (m/s, x and z): forward under a crest, back in a trough. Zero on
## average, but it rocks a swimmer to and fro and a big sea throws them about (orbital motion of a real wave).
static func orbital(x: float, z: float, depth := 60.0) -> Vector2:
	_now()
	return _sea.Orbital(x, z, depth, lee(x, z))


## A hull on the water: (mean height, slope along her, slope across), from 27 points under it. depth = of the water there.
static func fit(at: Vector3, forward: Vector3, length: float, beam: float, depth := 60.0) -> Vector3:
	_now()
	return _sea.Fit(at, forward, length, beam, depth, lee(at.x, at.z))


## How much bigger (over a shelf) or smaller (on a beach) the swell is in water this deep. The water shader has the
## same formula (water.gdshader vertex()).
static func shoal(depth: float) -> float:
	return lerpf(0.25, 1.0, smoothstep(0.0, 3.0, depth)) * (1.0 + 0.55 * (1.0 - smoothstep(2.0, 12.0, depth)))


static var _sea: RefCounted = load("res://src/bridge/SeaBridge.cs").new()


static func _now() -> Array[Vector4]:
	var frame := Engine.get_process_frames()
	if frame != _cache_frame:
		_cache_frame = frame
		_cache = uniforms()
		_sea.Tell(PackedVector4Array(_cache), longs)
	return _cache


## Height of the sea above SEA_LEVEL at world (x, z), from a set of waves (tests).
static func height(x: float, z: float, waves: Array[Vector4]) -> float:
	var h := 0.0
	for w in waves:
		h += w.z * sin(w.x * x + w.y * z + w.w)
	return h
