extends RefCounted
## ADR-004 R1: levels from experience, stat points, and what each stat does (data/progression.json). Pure.

const Data := preload("res://src/sim/data.gd")
static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Data.load_json("res://data/progression.json")
	return _cfg


## XP needed to go from level-1 to `level`.
static func need(level: int) -> int:
	return int(round(float(cfg().level_base) * pow(float(cfg().level_growth), level - 2)))


static func level_for(xp: int) -> int:
	var level := 1
	var left := xp
	while left >= need(level + 1):
		left -= need(level + 1)
		level += 1
	return level


## XP into the current level, and the size of it: for "Lv 3  120/210".
static func progress(xp: int) -> Vector2i:
	var left := xp
	var level := 1
	while left >= need(level + 1):
		left -= need(level + 1)
		level += 1
	return Vector2i(left, need(level + 1))


## The level shown over someone of this power (developer, 2026-12-13): see npc_levels in the data.
static func level_of_power(power: float) -> int:
	var rows: Array = cfg().npc_levels
	if power <= float(rows[0][0]):
		return int(rows[0][1])
	for i in range(1, rows.size()):
		if power <= float(rows[i][0]):
			var t := (log(power) - log(float(rows[i - 1][0]))) / (log(float(rows[i][0])) - log(float(rows[i - 1][0])))
			return int(round(lerpf(float(rows[i - 1][1]), float(rows[i][1]), t)))
	return int(rows[rows.size() - 1][1])


## What beating somebody of `theirs` level is worth to one of `yours`: times the "defeat" experience.
static func worth(theirs: int, yours: int) -> float:
	return theirs * clampf(float(theirs) / maxf(yours, 1.0), 0.2, 2.0)


## Damage, health, dodge, sailing and price effects of the stats.
static func damage_mult(stats: Dictionary) -> float:
	return 1.0 + float(cfg().effects.strength) * int(stats.get("strength", 0))


static func extra_health(stats: Dictionary) -> int:
	return int(cfg().effects.toughness) * int(stats.get("toughness", 0))


static func dodge_mult(stats: Dictionary) -> float:
	return maxf(1.0 - float(cfg().effects.agility) * int(stats.get("agility", 0)), 0.3)


static func sail_mult(stats: Dictionary) -> float:
	return 1.0 + float(cfg().effects.seamanship) * int(stats.get("seamanship", 0))


static func price_discount(stats: Dictionary) -> float:
	return minf(float(cfg().effects.charisma) * int(stats.get("charisma", 0)), 0.3)
