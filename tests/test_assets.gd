extends "res://tests/test_base.gd"
## 3D asset slots (src/view/assets.gd + data/assets.json): a missing model keeps the blockout, a real one replaces
## it. Diversity: every biome's plants exist, islands get a culture that fits their land, towns use its colours.

const Assets := preload("res://src/view/assets.gd")
const FloraView := preload("res://src/view/flora_view.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Data := preload("res://src/sim/data.gd")


func run() -> void:
	# People detail: realistic Quaternius people (head grafted on, shared animations), or cheap KayKit ones.
	var Rig = load("res://src/view/rig.gd")
	var settings := root.get_node("Settings")
	for detail in ["high", "low"]:
		settings.values.people_detail = detail
		var holder := Node3D.new()
		holder.name = "Person_%s" % detail
		var at := Node3D.new()
		holder.add_child(at)
		root.add_child(holder)
		var rig = Rig.attach(at, "res://assets/models/quaternius/outfits/Female_Peasant.gltf")
		var meshes := at.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.visible)
		var head := meshes.any(func(m: MeshInstance3D) -> bool: return m.mesh.get_faces().size() / 3 < 9000 and m.skin and m.mesh.get_faces().size() / 3 > 1000 and m.get_parent() is Skeleton3D and m.name.begins_with("Super"))
		if detail == "high":
			check(rig != null and head and rig.player.has_animation(rig._name("Unarmed_Idle")), "high detail: a realistic person with a head (only the head of the base body) and animations")
		else:
			check(rig != null and not meshes.any(func(m: MeshInstance3D) -> bool: return m.name.begins_with("Female")), "low detail: the same person drawn as a simple KayKit model")
		holder.queue_free()
	settings.values.people_detail = "high"
	var node := Node3D.new()
	root.add_child(node)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	node.add_child(box)
	Assets.slot("tree")  # (loads data/assets.json)
	Assets._slots["test_missing"] = {"files": ["res://assets/models/nope.glb"]}
	check(Assets.dress(node, "test_missing", 1) == null and box.visible, "a slot whose file is missing keeps the blockout (the game never breaks)")
	Assets._slots["test_real"] = {"files": ["res://assets/models/kaykit/Rogue.glb"], "scale": 2.0}
	var model := Assets.dress(node, "test_real", 1)
	check(model != null and not box.visible and absf(model.scale.x - 2.0) < 0.001, "a real model replaces the blockout, fitted by the slot's scale")
	check(Assets.mesh("test_real") is Mesh, "...and its mesh can feed a MultiMesh (plants)")
	node.queue_free()
	var config: Dictionary = Data.load_json("res://data/worldgen.json")
	var missing: Array = []
	for b: String in config.biomes:
		for kind: String in config.biomes[b].flora:
			if not FloraView.KINDS.has(kind):
				missing.append("%s/%s" % [b, kind])
	check(missing.is_empty() and config.biomes.size() >= 12, "%d biomes, and every plant they grow is drawn (missing: %s)" % [config.biomes.size(), str(missing)])
	var world := WorldGen.generate(424242, config)
	var kinds := {}
	var fits := true
	for isl: Dictionary in world.islands:
		kinds[isl.culture] = true
		var fit: Array = config.cultures.keys().filter(func(k: String) -> bool: return not k.begins_with("_") and isl.biome in config.cultures[k].biomes)
		fits = fits and (fit.is_empty() or isl.culture in fit)
	check(fits and kinds.size() >= 3, "islands get a culture that fits their land (%d different in one world: %s)" % [kinds.size(), ", ".join(kinds.keys())])
	var first: Dictionary = world.islands[0]
	var house: Dictionary = world.props.filter(func(p: Dictionary) -> bool: return p.type == "house" and String(p.name).begins_with("GenHouse0_"))[0]
	check(house.color in config.cultures[first.culture].walls and house.roof in config.cultures[first.culture].roofs, "a town is built in its culture's colours (%s)" % config.cultures[first.culture].name)
	# Decorations (barrels, crates by houses): solid, and outside the walls (never in the room or the doorway).
	var builder: Node = preload("res://src/view/island_builder.gd").new()
	root.add_child(builder)
	var houses: Array = []
	for k in 8:
		houses.append({"type": "house", "name": "DecoTest%d" % k, "pos": [k * 30.0, 500.0], "y": 0.0, "size": [8, 4, 8], "rot": 0, "color": "#b08a64", "roof": "#b5523b"})
	builder.build(houses)
	var decos: Array = builder.find_children("Deco_*", "StaticBody3D", true, false).filter(func(d: Node) -> bool: return String(d.get_parent().name).begins_with("DecoTest"))
	var outside := decos.all(func(d: Node3D) -> bool: return absf(d.position.x) > 4.0 and d.find_children("*", "CollisionShape3D", false, false).size() == 1)
	check(decos.size() > 0 and outside, "houses get barrels and crates beside them: solid, outside the walls (%d placed)" % decos.size())
	builder.queue_free()
