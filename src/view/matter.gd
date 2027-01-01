extends RefCounted
## Where stuff goes that is used up or lost at a spot (ADR-023, law 1): on land the island's people gather it, at sea it lies on the
## bottom. And an item as what it is made of. Static.

const Shop := preload("res://src/sim/shop.gd")
const Books := preload("res://src/sim/books.gd")


static func _gen(tree: SceneTree) -> Node:
	return tree.get_first_node_in_group("world_gen")


## The books of the island a place is on ({} = the sea, or no world).
static func region(tree: SceneTree, at: Vector3) -> Dictionary:
	var gen := _gen(tree)
	if gen == null or not gen.has_method("island_on"):
		return {}
	var isl: String = gen.island_on(at)
	return gen._regions_by_name().get(isl, {}) if isl != "" else {}


static func left(tree: SceneTree, at: Vector3, good: String, units: float) -> void:
	if units <= 0.0 or good == "":
		return
	var r := region(tree, at)
	var gen := _gen(tree)
	if not r.is_empty():
		Books.store(r, good, units)
	elif gen and gen.get("order"):
		gen.order.Overboard(0, good, units)


## `n` of an item end here (broken, burst, sunk).
static func left_item(tree: SceneTree, at: Vector3, id: String, n := 1) -> void:
	var items: Dictionary = tree.root.get_node("Errands").items
	var it: Dictionary = items.items.get(id, {})
	if it.has("good") or it.get("kind", "") == "food":
		var m := Shop.matter(items, id)
		left(tree, at, str(m[0]), float(m[1]) * n / float(it.get("pack", 1)))
