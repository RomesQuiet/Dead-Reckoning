extends RefCounted
## What lies in the chests of houses (ADR-023, laws 0, 1 and 3). Yours: player.stash {house: {item: n}}, each house its own; what you
## leave in a house whose rent ran out stays there a week for you, then it is the island's. Other people's: most of what they own is at home,
## not in their pocket. gen.chests {house: {"day", "shares": {person id: coins}}}: made up the first time a house or one of its people
## is looked into that day; the day after they have it in their hands again. Saved. Static.

const Books := preload("res://src/sim/books.gd")
const Save := preload("res://src/sim/save.gd")
const AT_HOME := 0.6  ## of their coins
const KEPT := 7.0 * 1440.0  ## game minutes your things wait in a house that is no longer yours
const BY_DOOR := 9.0


# ---------------------------------------------------------------- yours

static func of(p: Node, house: String) -> Dictionary:
	if not p.stash.has(house):
		p.stash[house] = {}
	return p.stash[house]


## May you open it as your own: your home, or things of yours still in it.
static func yours(p: Node, house: String) -> bool:
	return house != "" and (house == p.home or not p.stash.get(house, {}).is_empty())


## A new home: things of an older save that lay "at home" are in it.
static func moved_in(p: Node, house: String) -> void:
	p.stash_until.erase(house)
	for id: String in p.stash.get("", {}):
		of(p, house)[id] = int(of(p, house).get(id, 0)) + int(p.stash[""][id])
	p.stash.erase("")


static func rent_over(p: Node, house: String, now: float) -> bool:
	if p.stash.get(house, {}).is_empty():
		return false
	p.stash_until[house] = now + KEPT
	return true


## Once in a while: what you never fetched belongs to the house, and so to the island.
static func tick(p: Node, now: float) -> void:
	for house: String in p.stash_until.keys():
		if now < float(p.stash_until[house]) or house == p.home:
			continue
		p.stash_until.erase(house)
		var gen: Node = p.get_tree().get_first_node_in_group("world_gen")
		var prop: Array = gen.prop_called(house) if gen and gen.has_method("prop_called") else []
		var at := Vector3(prop[0].pos[0], 0.0, prop[0].pos[1]) if not prop.is_empty() else Vector3.ZERO
		for id: String in p.stash.get(house, {}):
			preload("res://src/view/matter.gd").left_item(p.get_tree(), at, id, int(p.stash[house][id]))
		p.stash.erase(house)


static func clean(data: Variant, home: String) -> Dictionary:
	var out := {}
	if not data is Dictionary:
		return out
	if data.values().any(func(v: Variant) -> bool: return v is float or v is int):  # (an older save: one chest for all houses)
		return {home: Save.counts(data)}
	for house: Variant in data:
		if house is String and not Save.counts(data[house]).is_empty():
			out[house] = Save.counts(data[house])
	return out


# ---------------------------------------------------------------- other people's

static func _day(gen: Node) -> int:
	return gen.get_node("/root/World").clock.day()


static func _lives(n: Node, at: Vector3) -> bool:
	return n._stats.get("home") is Array and Vector2(n._stats.home[0] - at.x, n._stats.home[1] - at.z).length() < BY_DOOR


## Those of a household put most of their coins into its chest (once a day). Returns the chest's page.
static func look(gen: Node, house: Node3D, people: Array) -> Dictionary:
	var page: Dictionary = gen.chests.get_or_add(str(house.name), {"day": _day(gen), "shares": {}})
	for n: Node3D in people:
		if n.dead or n.aboard or page.shares.has(n.id) or n.has_meta("purse_of"):
			continue
		var part := floorf(maxf(n.coins, 0.0) * AT_HOME)
		n.coins -= part
		page.shares[n.id] = part
	return page


## Before somebody's pocket is gone through: what they keep at home is at home.
static func pocket(npc: Node3D) -> void:
	var gen: Node = npc.get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.get("chests") == null or npc.has_meta("purse_of") or not npc._stats.get("home") is Array:
		return
	for page: Dictionary in gen.chests.values():
		if page.shares.has(npc.id):
			return
	var door: Dictionary = gen.house_near(Vector2(npc._stats.home[0], npc._stats.home[1]), BY_DOOR)
	if door.is_empty():
		return
	var page: Dictionary = gen.chests.get_or_add(str(door.name), {"day": _day(gen), "shares": {}})
	var part := floorf(maxf(npc.coins, 0.0) * AT_HOME)
	npc.coins -= part
	page.shares[npc.id] = part


## All that lies in it, taken.
static func empty(gen: Node, house: Node3D) -> int:
	var page: Dictionary = gen.chests.get(str(house.name), {})
	var got := 0
	for id: String in page.get("shares", {}):
		got += int(page.shares[id])
		page.shares[id] = 0.0
	return got


## With each new day they have it in their hands again; a dead one's share is the household's, or the island's.
static func morning(gen: Node) -> void:
	if gen.chests.is_empty():
		return
	var by_id := {}
	for n: Node in gen.get_tree().get_nodes_in_group("npc"):
		by_id[n.id] = n
	for house: String in gen.chests.keys():
		var page: Dictionary = gen.chests[house]
		if int(page.day) >= _day(gen):
			continue
		gen.chests.erase(house)
		var heirs: Array = page.shares.keys().filter(func(id: String) -> bool: return by_id.has(id) and not by_id[id].dead)
		for id: String in page.shares:
			if id in heirs:
				by_id[id].coins += float(page.shares[id])
			elif not heirs.is_empty():
				by_id[heirs[0]].coins += float(page.shares[id])
			else:
				var prop: Array = gen.prop_called(house)
				Books.give(gen._regions_by_name().get(gen.island_near(Vector3(prop[0].pos[0], 0.0, prop[0].pos[1])) if not prop.is_empty() else "", gen.ledger.values()[0]), float(page.shares[id]))


static func coins(gen: Node) -> float:
	var sum := 0.0
	for page: Dictionary in gen.chests.values():
		for id: String in page.shares:
			sum += float(page.shares[id])
	return sum


static func clean_pages(data: Variant) -> Dictionary:
	var out := {}
	for house: Variant in data if data is Dictionary else {}:
		if house is String and data[house] is Dictionary and data[house].get("shares") is Dictionary:
			var page := {"day": int(Save.number(data[house].get("day"), 0)), "shares": {}}
			for id: Variant in data[house].shares:
				if id is String:
					page.shares[id] = maxf(Save.number(data[house].shares[id], 0.0), 0.0)
			out[house] = page
	return out
