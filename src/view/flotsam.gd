extends RefCounted
## Cargo in the water (ADR-023, law 1): what a ship had in her hold when she broke up floats about in barrels and crates of a few units
## each, as far as it floats; the rest goes down with her. Haul it aboard from your boat (E), or swim up to it. What nobody takes is on
## the sea floor in the end (the order's Drowned). Kept in the save. Static.

const Floater := preload("res://src/view/floater.gd")
const ITEM_OF := {"timber": "wood", "iron": "scrap", "cloth": "canvas"}
const A_CRATE := 5  ## units in one
const AFLOAT := {"timber": 0.8, "cloth": 0.5, "food": 0.5, "iron": 0.15}  ## the share of it that comes up
const MOST := 12  ## crates from one ship
const LOOK := {"timber": "spar", "food": "barrel"}


static func _gen(tree: SceneTree) -> Node:
	return tree.get_first_node_in_group("world_gen")


## It goes to the bottom.
static func down(tree: SceneTree, good: String, units: float) -> void:
	var gen := _gen(tree)
	if gen and gen.get("order") and units > 0.0:
		gen.order.Overboard(0, good, units)


## Out of the hold of a ship that is breaking up at `at` (basis, long: how she lies). goods = {good: units}, all of it accounted for here.
static func spill(tree: SceneTree, at: Transform3D, long: float, goods: Dictionary) -> void:
	var made := 0
	for g: String in goods:
		var left := float(goods[g])
		var up := int(left * float(AFLOAT.get(g, 0.3)))
		while up > 0 and made < MOST:
			var n := mini(up, A_CRATE)
			var spot := at * Vector3(randf_range(-0.16, 0.16) * long, 0.0, randf_range(-0.45, 0.45) * long)
			spot.y = Floater.SEA + 0.5
			var f: Node = Floater.spawn(tree, str(LOOK.get(g, "crate")), spot, Vector3(randf_range(-1.5, 1.5), 1.5, randf_range(-1.5, 1.5)))
			if f == null:
				break
			f.good = g
			f.units = n
			up -= n
			left -= n
			made += 1
		down(tree, g, left)


## The nearest crate you can reach: over the rail of your boat, or an arm's length off in the water.
static func near(p: Node3D) -> RigidBody3D:
	var boat: Node3D = p.get("_boat")
	if boat == null and not p.swimming or boat != null and boat.ferry != "":
		return null
	var best: RigidBody3D = null
	var reach: float = boat.reach() * 0.6 + 5.0 if boat else 2.4
	var from: Vector3 = boat.global_position if boat else p.global_position
	for f: Node in p.get_tree().get_nodes_in_group("floater"):
		if f.good != "" and f.units > 0 and not f.is_in_group("piece") and not f.is_queued_for_deletion() and f.global_position.distance_to(from) < reach:
			best = f
			reach = f.global_position.distance_to(from)
	return best


static func prompt(p: Node3D) -> String:
	var f := near(p)
	if f == null:
		return ""
	return p.tr("Haul it in: %d %s") % [f.units, p.tr(str(p.get_node("/root/Errands").goods.get(f.good, {"name": "food"}).name)).to_lower()]


## E: into the hold (not paid for: whoever buys it asks no questions), or as much as it is worth into your bag when you swim.
static func haul(p: Node3D) -> bool:
	var f := near(p)
	if f == null:
		return false
	var boat: Node3D = p._boat
	var saves: Node = p.get_node("/root/SaveGame")
	var n := int(f.units)
	if boat:
		if f.good == "food":
			boat.stores += float(n)
		else:
			n = mini(n, boat.hold_free())
			if n <= 0:
				saves.say(p.tr("Your hold is full."))
				return true
			boat.cargo[f.good] = int(boat.cargo.get(f.good, 0)) + n
	elif ITEM_OF.has(f.good):
		p.bag[ITEM_OF[f.good]] = int(p.bag.get(ITEM_OF[f.good], 0)) + n
	else:
		p.bag["fish"] = int(p.bag.get("fish", 0)) + int(n / 0.7)
		down(p.get_tree(), "food", n - int(n / 0.7) * 0.7)
	f.units -= n
	saves.say(p.tr("Out of the water: %d %s.") % [n, f.good])
	if f.units <= 0:
		f.queue_free()
	return true


## Everything afloat, by good.
static func goods(tree: SceneTree) -> Dictionary:
	var out := {}
	for f: Node in tree.get_nodes_in_group("floater"):
		if f.good != "" and not f.is_queued_for_deletion():
			out[f.good] = float(out.get(f.good, 0.0)) + float(f.units)
	return out


static func save_state(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("floater").filter(func(f: Node) -> bool: return f.good != "" and f.units > 0 and not f.is_in_group("piece") and not f.is_queued_for_deletion()).map(func(f: Node3D) -> Array:
		return [f.kind, f.good, f.units, f.global_position.x, f.global_position.z])


static func load_state(tree: SceneTree, saved: Variant) -> void:
	for f: Node in tree.get_nodes_in_group("floater"):
		if not f.is_in_group("piece"):
			f.good = ""
			f.queue_free()
	for e: Variant in saved if saved is Array else []:
		if e is Array and e.size() == 5 and Floater.KINDS.has(e[0]) and AFLOAT.has(e[1]) and [2, 3, 4].all(func(i: int) -> bool: return e[i] is float or e[i] is int):
			var f: Node = Floater.spawn(tree, e[0], Vector3(float(e[3]), Floater.SEA + 0.3, float(e[4])))
			if f:
				f.good = e[1]
				f.units = clampi(int(e[2]), 1, 200)
