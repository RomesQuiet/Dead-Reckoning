extends RefCounted
## The sea's weather (developer, 2026-12-12: "realistic wind with many directions", "real ocean currents"). Pure and seeded:
## the same (seed, place, minute) always gives the same wind and current, everywhere in the 200 km sea.
##
## WIND (a Vector2 "blows to", length 0..1 = how hard): it differs from place to place. A prevailing belt turns with
## the latitude (z), big weather systems (tens of km across) turn it further and drift with the hours, smaller eddies
## (a few km) and gusts (a few hundred m, a few seconds) ride on top. So the wind at one island is not the wind at the
## next, a ship sailing between them feels it change, and a lull or a stiff breeze is something a route can use.
##
## CURRENT (a Vector2, metres per second): the stream function of a few big sine gyres and eddies, and a velocity is its
## curl, so the water goes round in loops (never piling up or draining away somewhere): warm-looking rivers in the sea,
## 60-120 km across, slow eddies inside them. A slow tide swings it a little.

const WIND_FLOOR := 0.06
## [wavelength (m), amplitude (rad of wind turn)] for the weather systems
const SYSTEMS := [[64000.0, 0.95], [27000.0, 0.7], [9500.0, 0.42], [3300.0, 0.2]]
## [wavelength (m), stream amplitude (m2/s)] gyres and eddies; speed ~ amplitude * 2 pi / wavelength
const GYRES := [[110000.0, 20000.0], [64000.0, 12000.0], [26000.0, 4200.0], [11000.0, 1500.0]]
const MAX_CURRENT := 2.6  ## m/s: a ship's top speed is 14


static var _hcache := {}


static func _h(seed_: int, k: int) -> float:
	var key := seed_ * 1000 + k
	if not _hcache.has(key):
		_hcache[key] = float(posmod(hash([seed_, k]), 100000)) / 100000.0
	return _hcache[key]


## A smooth value in -1..1 that wanders in space and time (two crossing travelling waves).
static func _wave(seed_: int, k: int, p: Vector2, minutes: float, wavelength: float, drift_hours: float) -> float:
	var a := _h(seed_, k * 3) * TAU
	var b := _h(seed_, k * 3 + 1) * TAU
	var c := _h(seed_, k * 3 + 2) * TAU
	var kk := TAU / wavelength
	var d1 := Vector2.from_angle(a)
	var d2 := Vector2.from_angle(a + 1.3 + b * 0.25)
	var w := TAU / (drift_hours * 60.0)
	return 0.5 * (sin(kk * d1.dot(p) + w * minutes + c) + sin(kk * 0.83 * d2.dot(p) - w * 0.7 * minutes + b))


## 0..1: how deep inside a storm the sea is at p. Storms are big slow systems (50 km across, a day or two) that cover
## about a tenth of the sea at any time; each one drives a gale and a huge sea (developer, 2026-12-12: storms in the open ocean).
static func storm_at(seed_: int, p: Vector2, minutes: float) -> float:
	var s := _wave(seed_, 30, p, minutes, 52000.0, 30.0) * 0.7 + _wave(seed_, 31, p, minutes, 21000.0, 14.0) * 0.3
	return smoothstep(0.42, 0.8, s)


## The wind with its gusts (what sails, flags and cloth feel).
static func wind_at(seed_: int, p: Vector2, minutes: float) -> Vector2:
	return _wind(seed_, p, minutes, true)


## The wind without gusts: what the SEA answers to (a swell is built by hours of wind, not by a gust).
static func mean_wind_at(seed_: int, p: Vector2, minutes: float) -> Vector2:
	return _wind(seed_, p, minutes, false)


## A gust in -1..1: two slow, unrelated pulses (about 40 and 65 real seconds) so lulls and puffs come irregularly and
## build up over several seconds (2026-12-13, developer: "slow and then in a second fast": they used to cycle every 5 s).
static func gust_at(seed_: int, p: Vector2, minutes: float) -> float:
	var a := _wave(seed_, 22, p, minutes * 3.0, 900.0, 2.0)
	var b := _wave(seed_, 23, p, minutes * 1.85, 1500.0, 2.0)
	return clampf(a * 0.6 + b * 0.4, -1.0, 1.0)


static func _wind(seed_: int, p: Vector2, minutes: float, gusty: bool) -> Vector2:
	# the belt: one prevailing direction that turns with latitude (like trades and westerlies)
	var belt := _h(seed_, 1) * TAU + sin(p.y / 38000.0 + _h(seed_, 2) * TAU) * 1.1
	var turn := 0.0
	for i in SYSTEMS.size():
		turn += float(SYSTEMS[i][1]) * _wave(seed_, 10 + i, p, minutes, float(SYSTEMS[i][0]), 14.0 / (1.0 + i))
	var angle := belt + turn
	# how hard: calm patches and stiff bands, a daily rhythm, and gusts
	var big := _wave(seed_, 20, p, minutes, 42000.0, 9.0)
	var mid := _wave(seed_, 21, p, minutes, 8000.0, 3.0)
	var day := sin(minutes / 1440.0 * TAU + _h(seed_, 3) * TAU)
	var strength := 0.56 + 0.3 * big + 0.1 * mid + 0.05 * day
	# a storm is a gale: blended in smoothly (a hard threshold here made the wind jump from light to gale in one step)
	var st := storm_at(seed_, p, minutes)
	strength = lerpf(strength, maxf(strength, 0.78 + 0.22 * st), smoothstep(0.0, 0.45, st))
	if gusty:
		var gust := gust_at(seed_, p, minutes)
		strength *= 1.0 + 0.12 * gust * clampf(strength + 0.2, 0.0, 1.0)
		angle += 0.06 * gust  # gusts also shift a few degrees
	return Vector2.from_angle(angle) * clampf(strength, WIND_FLOOR, 1.0)


## The current at p: curl of the stream function. dpsi/dx and dpsi/dz are taken analytically.
static func current_at(seed_: int, p: Vector2, minutes: float) -> Vector2:
	var vx := 0.0
	var vz := 0.0
	for i in GYRES.size():
		var wl := float(GYRES[i][0])
		var amp := float(GYRES[i][1])
		var k := TAU / wl
		var a := _h(seed_, 40 + i * 3) * TAU
		var b := _h(seed_, 41 + i * 3) * TAU
		var c := _h(seed_, 42 + i * 3) * TAU
		var d1 := Vector2.from_angle(a)
		var d2 := Vector2.from_angle(a + 1.1 + b * 0.3)
		var w := TAU / (48.0 * 60.0 * (1.0 + i))
		var arg1 := k * d1.dot(p) + w * minutes + c
		var arg2 := k * 0.9 * d2.dot(p) - w * minutes + b
		# psi = amp * (sin(arg1) + sin(arg2)) / 2 ; v = (dpsi/dz, -dpsi/dx)
		var g1 := amp * 0.5 * cos(arg1) * k
		var g2 := amp * 0.5 * cos(arg2) * k * 0.9
		vx += g1 * d1.y + g2 * d2.y
		vz -= g1 * d1.x + g2 * d2.x
	var cur := Vector2(vx, vz)
	var tide := 0.12 * sin(minutes / 745.0 * TAU)  # a slow tide that swings the whole flow a little
	cur *= 1.0 + tide
	if cur.length() > MAX_CURRENT:
		cur = cur.normalized() * MAX_CURRENT
	return cur
