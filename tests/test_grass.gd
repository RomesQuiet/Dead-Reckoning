extends "res://tests/test_base.gd"
## Grass (src/view/grass_view.gd) grows on open ground, never through a house or a street.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(10)
	var gen: Node = main.get_node("Generated")
	var grass: Node = gen.get_node("Grass")
	var house: Dictionary = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "house")[0]
	var street: Dictionary = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "path" and p.has("from"))[0]
	check(grass.is_blocked(Vector2(house.pos[0], house.pos[1])), "nothing grows through a house floor")
	check(grass.is_blocked((Vector2(street.from[0], street.from[1]) + Vector2(street.to[0], street.to[1])) / 2.0), "nothing grows in a street")
	var most := 0
	var inside := 0
	var buried := 0
	var terrain: RefCounted = gen.get_node("Terrain").terrain
	for x in range(-8, 9, 2):
		for z in range(-8, 9, 2):
			grass.grow(Vector2i(x, z))
			var holder: Node = grass.get_node_or_null("Grass_%d_%d" % [x, z])
			if holder == null or holder.get_child_count() == 0:
				continue
			var mmi: MultiMeshInstance3D = holder.get_child(0)
			most = maxi(most, mmi.multimesh.instance_count)
			if DisplayServer.get_name() == "headless":
				continue  # (the dummy renderer can't read MultiMesh transforms back)
			for i in mmi.multimesh.instance_count:
				var at: Vector3 = mmi.position + mmi.multimesh.get_instance_transform(i).origin
				inside += int(grass.is_blocked(Vector2(at.x, at.z)))
				buried += int(absf(at.y - terrain.height(at.x, at.z)) > 0.4)
	check(most > 100, "open ground is thick with grass (%d tufts in the fullest cell)" % most)
	check(inside == 0 and buried == 0, "no tuft in a blocked spot or off the ground (%d, %d)" % [inside, buried])
