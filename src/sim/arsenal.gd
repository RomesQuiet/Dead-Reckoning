extends RefCounted
## Every weapon there is, in every make (2026-12-27, developer: "a much wider range of weapons, and enhance their quality").
## data/items.json lists the plain ones and the makes ("tiers"); expand() adds "sabre+fine" and so on once, at load. What a
## trader has on the table changes by the day and by how rich the island is. Pure.

const ARMS := ["weapon", "gun", "thrown"]


static func expand(items: Dictionary) -> Dictionary:
	var out := items.duplicate(true)
	var list := {}
	for id: String in items.items:
		var it: Dictionary = items.items[id]
		list[id] = it.duplicate(true)
		if not it.kind in ["weapon", "gun"]:
			continue
		for tier: String in items.get("tiers", {}):
			var t: Dictionary = items.tiers[tier]
			var made: Dictionary = it.duplicate(true)
			made.name = str(t.name) % str(it.name).to_lower()
			made.base = id
			made.make = tier
			made.erase("common")
			made.damage = int(round(float(it.damage) * float(t.damage)))
			made.units = maxi(int(round(float(it.units) * float(t.price))), 1)
			if it.kind == "gun":
				made.tight = float(it.get("tight", 0.4)) * float(t.aim)
				made.loose = float(it.get("loose", 3.0)) * float(t.aim)
				made.reload = float(it.reload) * float(t.quick)
			else:
				made.swing = float(it.swing) * float(t.quick)
			list["%s+%s" % [id, tier]] = made
	out.items = list
	return out


## What a trader lays out today: every plain everyday thing, some of the arms, and seldom a better make. wealth = the island's.
static func on_offer(items: Dictionary, key: String, day: int, wealth: float) -> Array:
	var out: Array = []
	var some: Array = []
	for id: String in items.items:
		var it: Dictionary = items.items[id]
		if not it.kind in ARMS and it.kind != "ammo":
			continue
		if it.get("common", false) or it.kind == "ammo":
			out.append(id)
			continue
		var roll := posmod(hash([key, id, day / 3]), 100)
		var odds := 45
		if it.has("make"):
			odds = int(float({"rusty": 6, "fine": 5, "master": 2}[it.make]) * (1.0 if it.make == "rusty" else clampf(wealth / 2000.0, 0.4, 2.0)))
		if roll < odds:
			some.append([float(roll) / odds, id])
	some.sort()
	return out + some.slice(0, 13).map(func(s: Array) -> String: return s[1])  # (a table is only so big)


## The make of what somebody carries, by how strong they are.
static func make_for(rank: int, key: String) -> String:
	var roll := posmod(hash(key + "/make"), 100)
	if rank >= 4 and roll < 70:
		return "+master"
	if rank >= 3 and roll < 60 or rank >= 2 and roll < 25:
		return "+fine"
	return "+rusty" if rank == 0 and roll < 30 else ""
