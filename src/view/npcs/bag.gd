extends RefCounted
## What somebody has on them besides their purse and the weapon in their hand (law 6, ADR-023): `bag` = {item: how many} on the
## character, the same things as in yours. Nobody's bag is made of nothing: the first time it matters (they are hurt, hungry, in a
## fight, searched) it is filled out of the stores of the island they are on (open), and when a stranger goes back into the crowd, or a
## landing party is gone, everything in it goes back into those stores (close): exact opposites. Whoever knows you keeps theirs, saved.
## Static; `n` is always a character. Numbers: data/own_will.json.

const Data := preload("res://src/sim/data.gd")
const Books := preload("res://src/sim/books.gd")
const Shop := preload("res://src/sim/shop.gd")


static func cfg() -> Dictionary:
	return Data.shared("res://data/own_will.json")


static func items(n: Node) -> Dictionary:
	return n.get_node("/root/Errands").items


## What one of `id` is made of: [good, units] ([] = nothing the stores know: a letter, a parcel).
static func matter(all: Dictionary, id: String) -> Array:
	var it: Dictionary = all.items.get(id, {})
	if it.get("kind", "") != "food" and not it.has("good"):
		return []
	var m := Shop.matter(all, id)
	return [m[0], float(m[1]) / float(it.get("pack", 1))]


static func count(n: Node, id: String) -> int:
	return int(n.bag.get(id, 0))


static func add(n: Node, id: String, k := 1) -> void:
	if k > 0:
		n.bag[id] = int(n.bag.get(id, 0)) + k


## Takes one out. False = they have none.
static func use(n: Node, id: String, k := 1) -> bool:
	if count(n, id) < k:
		return false
	n.bag[id] = int(n.bag[id]) - k
	if int(n.bag[id]) <= 0:
		n.bag.erase(id)
	return true


static func _region(n: Node, island: String) -> Dictionary:
	var gen := n.get_tree().get_first_node_in_group("world_gen") if n.is_inside_tree() else null
	if gen == null or gen.world.is_empty():
		return {}
	return n.get_node("/root/Errands")._region_named(island)


## What somebody like this has on them, always the same for the same person: {item: how many}. Pure.
static func usual(role: String, gun: bool, key: String) -> Dictionary:
	var out := {}
	var rows: Dictionary = cfg().bag
	for kind: String in ["any", role] + (["gun"] if gun else []):
		for id: String in rows.get(kind, {}):
			if float(posmod(hash([key, kind, id]), 1000)) / 1000.0 < float(rows[kind][id][1]):
				out[id] = maxi(int(out.get(id, 0)), int(rows[kind][id][0]))
	return out


## It matters now what they have: their pockets are filled (once), out of their island's stores. What those can't give they haven't got.
static func open(n: Node) -> void:
	if n.bag_from != "" or not n.is_inside_tree():
		return
	var gen := n.get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.world.is_empty():
		return
	var island: String = n.island if n.island != "" and not n.has_meta("purse_of") else gen.island_near(n.global_position)
	var region := _region(n, island)
	n.bag_from = island if island != "" else "-"
	if region.is_empty():
		return
	var all := items(n)
	var role: String = "captain" if n.has_meta("captain") or n.role in ["captain", "officer"] else n.role
	var want := usual(role, n.has_gun(), str(n.name))
	for id: String in want:
		var m := matter(all, id)
		var k := mini(int(want[id]), int(Books.stock(region, m[0]) * 0.1 / float(m[1])))  # (never more than a tenth of what there is)
		if k > 0:
			Books.draw(region, m[0], float(m[1]) * k)
			add(n, id, k)


## Back into the crowd, off with their ship, into the ground: what they had goes where it came from.
static func close(n: Node) -> void:
	if n.bag_from == "":
		return
	for e: Array in matters(n):
		var region := _region(n, n.bag_from)
		if not region.is_empty():
			Books.store(region, e[0], e[1])
	n.bag = {}
	n.bag_from = ""


## Everything in it, by good: [[good, units]].
static func matters(n: Node) -> Array:
	var out: Array = []
	var all := items(n)
	for id: String in n.bag:
		var m := matter(all, id)
		if not m.is_empty():
			out.append([m[0], float(m[1]) * int(n.bag[id])])
	return out


## Saving: a body that is made anew after a load has its things booked back into the saved stores, not into the ones of now.
static func into_saved(regions: Dictionary, people: Array) -> void:
	var by := {}
	for r: Dictionary in regions.values():
		by[r.name] = r
	for n: Node in people:
		if n.bag_from != "" and by.has(n.bag_from):
			for e: Array in matters(n):
				Books.store(by[n.bag_from], e[0], e[1])


## The thing they would see to a wound with ("" = nothing): a bandage, else something to eat.
static func cure(n: Node) -> String:
	if count(n, "bandage") > 0:
		return "bandage"
	return food(n)


static func food(n: Node) -> String:
	for id: String in ["fish", "meal", "feast"]:
		if count(n, id) > 0:
			return id
	return ""


## A weapon comes into their hands: the better one is the one they wear, the other goes into the bag.
static func arm(n: Node, id: String) -> void:
	var all: Dictionary = items(n).items
	if not all.has(id):
		return
	var blade: bool = all[id].kind == "weapon"
	var now: Dictionary = all.get(n.weapon, {})
	if all[id].kind != "thrown" and (n.weapon == "" or blade and now.get("kind") == "weapon" and float(all[id].damage) > float(now.damage) + 1.0):
		if n.weapon != "":
			add(n, n.weapon)
		n.weapon = id
		n._draw_weapon()
	else:
		add(n, id)


## Nothing in their hand, or a gun with nothing to put in it: the best they have in the bag instead.
static func rearm(n: Node) -> bool:
	var all: Dictionary = items(n).items
	var best := ""
	for id: String in n.bag:
		if all.get(id, {}).get("kind", "") == "weapon" and (best == "" or float(all[id].damage) > float(all[best].damage)):
			best = id
	if best == "":
		return false
	use(n, best)
	if n.weapon != "":
		add(n, n.weapon)
	n.weapon = best
	n._draw_weapon()
	return true


## All of it into somebody else's bag (you, or whoever goes through their pockets). What it was, for the words.
static func empty_into(n: Node, bag: Dictionary) -> Array:
	open(n)
	var out: Array = []
	var all: Dictionary = items(n).items
	for id: String in n.bag.keys():
		if not all.has(id):
			continue
		var k := int(n.bag[id])
		bag[id] = int(bag.get(id, 0)) + k
		out.append(n.tr(str(all[id].name)).to_lower() + (" x%d" % k if k > 1 else ""))
		n.bag.erase(id)
	return out


## Out of a save, checked.
static func clean(n: Node, d: Variant) -> Dictionary:
	var out := {}
	var all: Dictionary = items(n).items
	for id: Variant in d if d is Dictionary else {}:
		if id is String and all.has(id) and (d[id] is float or d[id] is int) and int(d[id]) > 0:
			out[id] = mini(int(d[id]), 999)
	return out
