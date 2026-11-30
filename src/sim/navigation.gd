extends RefCounted
## Navigation challenges at sea: reefs (solid rocks that tear a hull) and squalls (storm cells that come and go,
## shoving the boat and battering it). Seeded per 120 m cell of the infinite sea: same seed = same dangers.
## The better the navigator, the FEWER dangers there are: a cell's roll is fixed, a danger exists only if the roll
## is under rate(skill), so a skilled crew simply never runs into the worst spots (the same ones vanish as skill grows).
## Skill = your own sailing experience (metres sailed) combined with the best navigator on your crew.
## Pure rules: src/view/hazards.gd draws them, boat.gd feels them.

const Terrain := preload("res://src/sim/terrain.gd")

const CELL := 120.0
const BASE_RATE := 0.07  ## share of cells holding a danger with no skill at all
const REDUCTION := 0.85  ## a perfect navigator removes this share of them
const SAFE_START := 350.0  ## the sea around the start island is calm: your first sail is easy
const OWN_CAP := 0.5  ## experience alone never makes you better than half a navigator
const OWN_SCALE := 15000.0  ## metres sailed for ~63% of that cap
const SKILL_CAP := 0.92
const SQUALL_PUSH := 7.0  ## m/s at a squall's heart
const SQUALL_DAMAGE := 1.5  ## hull per second at its heart
const SQUALL_SLOW := 0.4  ## share of speed lost at its heart


## Your own skill from distance sailed (m).
static func own_skill(sailed: float) -> float:
	return OWN_CAP * (1.0 - exp(-maxf(sailed, 0.0) / OWN_SCALE))


## Combined: a navigator's skill and your own both count (the better of two heads, never above SKILL_CAP).
static func skill(sailed: float, navigator: float) -> float:
	return minf(1.0 - (1.0 - own_skill(sailed)) * (1.0 - clampf(navigator, 0.0, 1.0)), SKILL_CAP)


static func rate(skill_value: float) -> float:
	return BASE_RATE * (1.0 - REDUCTION * clampf(skill_value, 0.0, 1.0))


## The danger in one cell, or {} if none (at this skill). islands = [{"pos": [x, z], "radius"}...] to keep clear of.
static func hazard(world_seed: int, cx: int, cz: int, skill_value: float, islands: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, cx, cz, 31])
	var roll := rng.randf()  # fixed per cell: the same cells keep their danger or lose it as skill changes
	var kind := "reef" if rng.randf() < 0.7 else "squall"
	var pos := Vector2((cx + rng.randf_range(0.2, 0.8)) * CELL, (cz + rng.randf_range(0.2, 0.8)) * CELL)
	var radius := rng.randf_range(3.0, 6.0) if kind == "reef" else rng.randf_range(40.0, 90.0)
	var h := {"kind": kind, "pos": pos, "radius": radius, "seed": rng.randi(), "cell": Vector2i(cx, cz),
		"dir": Vector2.from_angle(rng.randf() * TAU)}
	if roll >= rate(skill_value) or pos.length() < SAFE_START:
		return {}
	for isl: Dictionary in islands:
		if pos.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * Terrain.BOUND + 60.0 + radius:
			return {}
	return h


## Every danger within `radius` of a point.
static func near(world_seed: int, point: Vector2, radius: float, skill_value: float, islands: Array) -> Array:
	var out: Array = []
	var c0 := Vector2i(floori((point.x - radius) / CELL), floori((point.y - radius) / CELL))
	var c1 := Vector2i(floori((point.x + radius) / CELL), floori((point.y + radius) / CELL))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var h := hazard(world_seed, cx, cz, skill_value, islands)
			if not h.is_empty() and h.pos.distance_to(point) <= radius + h.radius:
				out.append(h)
	return out


## Squalls come and go: each is up for half of a 6-10 hour cycle (reefs are always there).
static func active(h: Dictionary, minutes: float) -> bool:
	if h.kind == "reef":
		return true
	var cycle := 360.0 + float(h.seed % 240)
	return fmod(minutes / cycle + float(h.seed % 100) / 100.0, 1.0) < 0.5


## What a squall does to a boat at `point`: {"push": Vector2 m/s, "damage": hull/s, "slow": 0..1 share of speed lost}.
static func squall_effect(h: Dictionary, point: Vector2, minutes: float) -> Dictionary:
	if h.kind != "squall" or not active(h, minutes):
		return {}
	var d: float = point.distance_to(h.pos)
	if d >= h.radius:
		return {}
	var t: float = 1.0 - d / h.radius
	return {"push": h.dir * SQUALL_PUSH * t, "damage": SQUALL_DAMAGE * t, "slow": SQUALL_SLOW * t}
