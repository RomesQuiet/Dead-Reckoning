extends RefCounted
## Combat rules (ADR-008), pure: power ranks, the power curve, mastery levels and points, what enemies carry.
## Numbers: data/combat.json.

const Data := preload("res://src/sim/data.gd")

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Data.load_json("res://data/combat.json")
	return _cfg


## How much harder a hit lands: power against power. The offset keeps the first few points from doubling your damage.
static func fight_factor(attacker: float, target: float) -> float:
	var offset := float(cfg().power.offset)
	return clampf(pow((maxf(attacker, 0.0) + offset) / (maxf(target, 0.0) + offset), float(cfg().power.exponent)), 0.1, 10.0)


static func rank_index(power: float) -> int:
	var best := 0
	for i in cfg().ranks.size():
		if power >= float(cfg().ranks[i].from):
			best = i
	return best


static func rank(power: float) -> Dictionary:
	return cfg().ranks[rank_index(power)]


# ---------------------------------------------------------------- mastery

static func level(xp: int) -> int:
	var n := 0
	for need: float in cfg().mastery.levels:
		if xp >= int(need):
			n += 1
	return n


## [xp into this level, xp this level needs]; [0, 0] at the top.
static func progress(xp: int) -> Array:
	var levels: Array = cfg().mastery.levels
	var n := level(xp)
	if n >= levels.size():
		return [0, 0]
	var from := int(levels[n - 1]) if n > 0 else 0
	return [xp - from, int(levels[n]) - from]


static func perk(id: String) -> Dictionary:
	for style: String in cfg().styles:
		for p: Dictionary in cfg().styles[style].perks:
			if p.id == id:
				return p
	return {}


static func style_of_perk(id: String) -> String:
	for style: String in cfg().styles:
		for p: Dictionary in cfg().styles[style].perks:
			if p.id == id:
				return style
	return ""


## A style's two abilities, in key order (the perks with a cost).
static func abilities(style: String) -> Array:
	return cfg().styles[style].perks.filter(func(p: Dictionary) -> bool: return p.has("cost"))


## Points of this style not spent yet: one per mastery level.
static func points(style: String, xp: int, perks: Dictionary) -> int:
	var spent := 0
	for p: Dictionary in cfg().styles[style].perks:
		spent += int(perks.get(p.id, 0))
	return level(xp) - spent


static func can_buy(id: String, xp: Dictionary, perks: Dictionary) -> bool:
	var style := style_of_perk(id)
	return style != "" and int(perks.get(id, 0)) < int(perk(id).ranks) and points(style, int(xp.get(style, 0)), perks) > 0


## A saved mastery + perks, with anything impossible thrown out (unknown names, more ranks than points).
static func clean(saved_xp: Variant, saved_perks: Variant) -> Array:
	var xp := {}
	for style: String in cfg().styles:
		var v: Variant = saved_xp.get(style) if saved_xp is Dictionary else null
		xp[style] = clampi(int(v), 0, 100000) if v is float or v is int else 0
	var perks := {}
	if saved_perks is Dictionary:
		for id: Variant in saved_perks:
			var n: Variant = saved_perks[id]
			if id is String and (n is float or n is int):
				for i in int(n):
					if can_buy(id, xp, perks):
						perks[id] = int(perks.get(id, 0)) + 1
	return [xp, perks]


# ---------------------------------------------------------------- enemies

## What someone of this role carries ("" = fists), always the same for the same person (`key`).
static func npc_weapon(role: String, key: String) -> String:
	var list: Array = cfg().npc.weapons.get(role, [])
	return "" if list.is_empty() else str(list[posmod(hash(key), list.size())])
