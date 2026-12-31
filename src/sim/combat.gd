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


## How much slower people fight you at this level (data/combat.json fighting.ease): the first fights leave time to see and to learn.
static func ease_at(level: int) -> float:
	var row: Array = cfg().fighting.ease
	return float(row[maxi(level, 1) - 1]) if maxi(level, 1) <= row.size() else 1.0


static func rank(power: float) -> Dictionary:
	return cfg().ranks[rank_index(power)]


## Masters and legends: the only ones whose techniques may do what nature doesn't (ADR-023: "extreme power").
static func master(power: float) -> bool:
	return rank_index(power) >= int(cfg().master_rank)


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


# ---------------------------------------------------------------- techniques (ADR-010): a base move + twists

static func base(id: String) -> Dictionary:
	for style: String in cfg().styles:
		for b: Dictionary in cfg().styles[style].bases:
			if b.id == id:
				return b
	return {}


## Base moves of a style open at this mastery level.
static func open_bases(style: String, at: int) -> Array:
	return cfg().styles[style].bases.filter(func(b: Dictionary) -> bool: return at >= int(b.from))


static func twist_room(at: int) -> int:
	var rooms: Array = cfg().twist_room
	return int(rooms[clampi(at, 0, rooms.size() - 1)])


## The twists a base takes.
static func twists_for(id: String) -> Array:
	return cfg().twists.keys().filter(func(t: String) -> bool: return id in cfg().twists[t]["for"])


## A technique worked out: the base with its twists' numbers in it, its own name and its cost. {} = nothing there.
static func build(made: Dictionary) -> Dictionary:
	var out := base(str(made.get("base", ""))).duplicate(true)
	if out.is_empty():
		return {}
	var words: Array = []
	for t: String in made.get("twists", []):
		var twist: Dictionary = cfg().twists[t]
		words.append(str(twist.name))
		out.cost = float(out.cost) + float(twist.cost)
		for k: String in twist.get("add", {}):
			if out.has(k) or not k in ["reach", "radius", "seconds", "knockback"]:
				out[k] = float(out.get(k, 0.0)) + float(twist.add[k])
	for t: String in made.get("twists", []):
		for k: String in cfg().twists[t].get("x", {}):
			if out.has(k):
				out[k] = float(out[k]) * float(cfg().twists[t].x[k])
	out.cost = int(round(float(out.cost)))
	if not words.is_empty():
		out.name = " ".join(words) + " " + str(out.name)
	return out


## Techniques as saved, with anything impossible thrown out (unknown moves, more twists than there is room for).
static func clean_made(saved: Variant, xp: Dictionary) -> Dictionary:
	var out := {}
	for style: String in cfg().styles:
		var at := level(int(xp.get(style, 0)))
		var open := open_bases(style, at).map(func(b: Dictionary) -> String: return b.id)
		out[style] = [{"base": open[0], "twists": []}, {"base": open[1] if open.size() > 1 else "", "twists": []}]
		var list: Variant = saved.get(style) if saved is Dictionary else null
		if not list is Array:
			continue
		for i in mini(list.size(), 2):
			var m: Variant = list[i]
			if not m is Dictionary or not (m.get("base") in open or m.get("base") == ""):
				continue
			var good: Array = []
			for t: Variant in (m.twists if m.get("twists") is Array else []):
				if t is String and cfg().twists.has(t) and m.base in cfg().twists[t]["for"] and not t in good and good.size() < twist_room(at):
					good.append(t)
			out[style][i] = {"base": m.base, "twists": good}
	return out


## What a weapon is like in the hand (data/combat.json weapons), by the item's family.
static func family(item: Dictionary) -> Dictionary:
	return cfg().weapons.get(str(item.get("family", "fists")) if item.get("kind") == "weapon" else "fists", cfg().weapons.fists)


## How strong an ordinary person is: their trade, and what they are like (0.55..1.45 of it), always the same for them.
static func person_power(role: String, traits: Dictionary, key: String) -> float:
	if cfg().role_power.has(role):  # those who fight for a living: a green recruit to an old hand
		return float(cfg().role_power[role]) * (0.8 + 0.7 * pow(float(posmod(hash(key + "/hand"), 1000)) / 1000.0, 2.0))
	var bold := (float(traits.get("bravery", 0.5)) + float(traits.get("aggression", 0.5)) + float(posmod(hash(key + "/build"), 1000)) / 1000.0) / 3.0
	return float(cfg().trade_power.get(role, 1.0)) * (1.0 + float(cfg().spread) * (bold - 0.5) * 2.0)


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
## The numbers of the gun in an enemy's hand (their aim is a telegraph, not a ring).
static func npc_gun(weapon: String) -> Dictionary:
	var base: Dictionary = cfg().npc.gun
	var own: Dictionary = cfg().npc.guns.get(weapon.get_slice("+", 0), {})
	return base if own.is_empty() else base.merged(own, true)


## The techniques somebody of this rank and style knows: always the same for the same person.
static func moves_of(rank_: int, style: String, key: String) -> Array:
	var can: Array = cfg().npc.moves.keys().filter(func(m: String) -> bool: return style in cfg().npc.moves[m].styles)
	can.sort_custom(func(a: String, b: String) -> bool: return hash([key, a]) < hash([key, b]))
	return can.slice(0, int(cfg().npc.moves_by_rank[clampi(rank_, 0, 5)]))


static func npc_weapon(role: String, key: String) -> String:
	var list: Array = cfg().npc.weapons.get(role, [])
	return "" if list.is_empty() else str(list[posmod(hash(key), list.size())])
