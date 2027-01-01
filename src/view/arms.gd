extends RefCounted
## The arms of crews, Marine units and posts (ADR-023, law 1): what their people carry comes out of a stock, and goes back into it with them.
## What you take off them is gone from it; an empty one is filled again with the iron and timber of the island they lie at, for coins of
## their own; who can't pay goes with a club, a knife or bare hands. gen.arms = {key: {"iron": units, "timber": units, "day": when they last
## bought}}, saved. Keys: "c12" a crew, "u7" a Marine unit, "p_<post>" a guard post, "@<island>" straight out of an island's stores. Static.

const Combat := preload("res://src/sim/combat.gd")
const Shop := preload("res://src/sim/shop.gd")
const Books := preload("res://src/sim/books.gd")
const Market := preload("res://src/sim/market.gd")
const Save := preload("res://src/sim/save.gd")
const GOODS := ["iron", "timber", "cloth"]  ## (cloth: the uniforms of soldiers, on them or folded in the chest)
const UNIFORM := "navy_uniform"
const LESSER := ["club", "knife"]  ## for whom there is nothing better


static func _items(gen: Node) -> Dictionary:
	return gen.get_node("/root/Errands").items


## Stock of somebody, as it was when the world began: a weapon of their trade for each (written down the first time you meet them).
static func stock(gen: Node, key: String, role: String, people: int) -> Dictionary:
	if not gen.arms.has(key):
		var s := {"iron": 0.0, "timber": 0.0, "day": -1}
		var some := clampi(people, 1, 24)
		for k in some:
			var id := Combat.npc_weapon(role, key + str(k))
			if id != "":
				var m := Shop.matter(_items(gen), id)
				s[m[0]] = float(s.get(m[0], 0.0)) + float(m[1]) * maxf(people, 1) / some
		if key[0] in ["u", "p"]:
			s.cloth = float(Shop.matter(_items(gen), UNIFORM)[1]) * maxf(people, 1)
		gen.arms[key] = s
	return gen.arms[key]


## Puts a weapon in their hands out of `key`'s stock. Somebody with a weapon of their own (one of an island's people) keeps that.
static func issue(gen: Node, npc: Node3D, key: String, role: String, people := 1) -> void:
	if npc.has_meta("arms_of") or int(npc.get_meta("row", -1)) >= 0 and npc.weapon != "":
		return
	npc.weapon = ""
	npc.born_weapon = ""
	npc.set_meta("arms_ask", [key, role, people])
	var plain := Combat.npc_weapon(role, str(npc.real_name))
	if plain == "":
		return
	for id: String in [npc.made_well(plain), plain] + LESSER:
		if _take(gen, key, id, role, people):
			npc.weapon = id
			npc.born_weapon = id
			npc.set_meta("arms_of", key)
			return


static func _take(gen: Node, key: String, id: String, role: String, people: int) -> bool:
	var m := Shop.matter(_items(gen), id)
	var units := float(m[1])
	if key.begins_with("@"):
		var r: Dictionary = gen._regions_by_name().get(key.substr(1), {})
		if Books.stock(r, m[0]) < units * 2.0:
			return false
		Books.draw(r, m[0], units)
		return true
	var s := stock(gen, key, role, people)
	if float(s.get(m[0], 0.0)) < units:
		_buy(gen, key, s, str(m[0]), units)
	if float(s.get(m[0], 0.0)) < units:
		return false
	s[m[0]] = float(s[m[0]]) - units
	return true


## Once a day, for half a dozen of them if they can pay it: from the island they are at, paid out of their own purse (the Marines': the World Government's chest).
static func _buy(gen: Node, key: String, s: Dictionary, good: String, units: float) -> void:
	var day := int(gen.get_node("/root/World").clock.minutes / 1440.0)
	if int(s.get("day", -1)) == day or gen.order == null:
		return
	s.day = day
	var crew: Dictionary = gen.order.CrewInfo(int(key.substr(1))) if key.begins_with("c") else {}
	var unit: Dictionary = gen.order.UnitInfo(int(key.substr(1))) if key.begins_with("u") else {}
	var at := int(crew.get("island", unit.get("island", -1)))
	if key.begins_with("p_"):
		at = int(key.get_slice("_", key.get_slice_count("_") - 1))
	if at < 0 or at >= gen.world.islands.size() or key.begins_with("c") and int(crew.get("to", -1)) >= 0:  # (at sea there is nobody to buy from)
		return
	var r: Dictionary = gen.ledger.get(gen.world.islands[at].get("id", "gen_%d" % at), {})
	var each := units * Market.price(r, good) * 1.3
	var purse := float(crew.get("coins", 0)) if key.begins_with("c") else float(gen.order.Treasury)
	var n := mini(mini(6, int(purse * 0.5 / maxf(each, 0.01))), int(Books.stock(r, good) * 0.5 / units))
	if n < 1:
		return
	units *= n
	var cost := ceilf(each * n)
	if key.begins_with("c"):
		gen.order.GivePurse(int(key.substr(1)), -cost, "", 0.0)
	else:
		cost = gen.order.Spend(cost)
	Books.give(r, cost)
	s[good] = float(s.get(good, 0.0)) + Books.draw(r, good, units)


## The coat off a soldier's back: one fewer on his post's books, if there is one.
static func uniform(gen: Node, npc: Node3D) -> bool:
	var cloth := float(Shop.matter(_items(gen), UNIFORM)[1])
	if not npc.has_meta("arms_ask"):  # (one of the island's own soldiers: the island clothes them)
		return Books.draw_all(gen._regions_by_name().get(gen.island_near(npc.global_position), {}), "cloth", cloth)
	var s: Dictionary = gen.arms.get(str((npc.get_meta("arms_ask") as Array)[0]), {})
	if float(s.get("cloth", 0.0)) < cloth:
		return false
	s.cloth = float(s.cloth) - cloth
	return true


## They go back to where they came from: what they still carry goes into the stock.
static func back(gen: Node, npc: Node3D) -> void:
	if not npc.has_meta("arms_of"):
		return
	var key := str(npc.get_meta("arms_of"))
	npc.remove_meta("arms_of")
	_store(gen, key, npc.weapon)
	npc.weapon = ""
	npc.born_weapon = ""


static func _store(gen: Node, key: String, id: String) -> void:
	if id == "" or not _items(gen).items.has(id):
		return
	var m := Shop.matter(_items(gen), id)
	if key.begins_with("@"):
		Books.store(gen._regions_by_name().get(key.substr(1), {}), m[0], float(m[1]))
	elif gen.arms.has(key):
		gen.arms[key][m[0]] = float(gen.arms[key].get(m[0], 0.0)) + float(m[1])
	elif gen.order:
		gen.order.Overboard(0, m[0], float(m[1]))


## After a load: the stock has everything back, so whoever still stands about from before is given theirs again.
static func again(gen: Node) -> void:
	for n: Node in gen.get_tree().get_nodes_in_group("npc"):
		if n.has_meta("arms_ask") and not n.dead and not n.is_queued_for_deletion():
			var a: Array = n.get_meta("arms_ask")
			n.remove_meta("arms_of")
			issue(gen, n, a[0], a[1], a[2])


## What a dead one carried goes into the ground's island with them, or to the bottom.
static func with_the_dead(gen: Node, npc: Node3D, here: Dictionary) -> void:
	npc.remove_meta("arms_of")
	if npc.weapon == "" or not _items(gen).items.has(npc.weapon):
		return
	var m := Shop.matter(_items(gen), npc.weapon)
	npc.weapon = ""
	if here.is_empty() or npc.has_meta("sea"):
		if gen.order:
			gen.order.Overboard(0, m[0], float(m[1]))
	else:
		Books.store(here, m[0], float(m[1]))


## A crew is no more: its arms go ashore with those who live, or down with the ship (region {} = the sea).
static func ended(gen: Node, crew: int, region: Dictionary) -> void:
	var s: Dictionary = gen.arms.get("c%d" % crew, {})
	gen.arms.erase("c%d" % crew)
	for good: String in GOODS:
		if float(s.get(good, 0.0)) <= 0.0:
			continue
		if region.is_empty():
			gen.order.Overboard(0, good, float(s[good]))
		else:
			Books.store(region, good, float(s[good]))


## Once a day: crews the world has lost without you.
static func tidy(gen: Node) -> void:
	for key: String in gen.arms.keys():
		if key.begins_with("c") and gen.order.CrewInfo(int(key.substr(1))).is_empty():
			ended(gen, int(key.substr(1)), {})


## All of it, in stock and in hands: {good: units} (tests; for a sum over the whole world).
static func holds(gen: Node) -> Dictionary:
	var out := {}
	for key: String in gen.arms:
		for good: String in GOODS:
			out[good] = float(out.get(good, 0.0)) + float(gen.arms[key].get(good, 0.0))
	for n: Node in gen.get_tree().get_nodes_in_group("npc"):
		if n.has_meta("arms_of") and n.weapon != "" and not n.is_queued_for_deletion():
			var m := Shop.matter(_items(gen), n.weapon)
			out[m[0]] = float(out.get(m[0], 0.0)) + float(m[1])
	return out


## The save: bodies that stand for a crew or a unit are made anew after a load, so what they carry is written back into their stock.
static func save_state(gen: Node) -> Dictionary:
	var out: Dictionary = gen.arms.duplicate(true)
	for n: Node in gen.get_tree().get_nodes_in_group("npc"):
		if n.has_meta("arms_of") and n.weapon != "" and out.has(str(n.get_meta("arms_of"))):
			var m := Shop.matter(_items(gen), n.weapon)
			var s: Dictionary = out[str(n.get_meta("arms_of"))]
			s[m[0]] = float(s.get(m[0], 0.0)) + float(m[1])
	return out


static func clean(d: Variant) -> Dictionary:
	var out := {}
	for key: Variant in d if d is Dictionary else {}:
		if key is String and d[key] is Dictionary:
			out[key] = {"day": int(Save.number(d[key].get("day"), -1))}
			for good: String in GOODS:
				out[key][good] = clampf(Save.number(d[key].get(good), 0.0), 0.0, 1.0e6)
	return out
