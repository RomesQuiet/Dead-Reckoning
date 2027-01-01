extends "res://tests/test_base.gd"
## The scenery and the laws together: a town's monument stops you, is remembered and travelled to, and gives way to enough force; people
## and squads stand on rolling town ground, not in the air or under it.


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")
	super()


func run() -> void:
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var errands: Node = root.get_node("Errands")
	var ground: RefCounted = gen.terrain.terrain
	player.god = true
	player.guide.over = true
	var marks: Array = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "landmark")
	check(not marks.is_empty(), "towns have monuments (%d)" % marks.size())
	if marks.is_empty():
		return
	var m: Dictionary = marks[0]
	var at := Vector3(m.pos[0], float(m.y), m.pos[1])
	check(absf(ground.height(at.x, at.z) - at.y) < 1.0, "it stands on the ground (%.2f m off)" % (ground.height(at.x, at.z) - at.y))
	gen.terrain.stand_on(Vector2(at.x, at.z))
	gen.stream_props(Vector2(at.x, at.z), 100000)
	player.global_position = at + Vector3(float(m.radius) + 3.0, 1.5, 0.0)
	await wait(20)
	var node: Node3D = gen.get_node_or_null(str(m.name))
	check(node != null, "and is built")
	var space := node.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(14, 0.4, 0), at + Vector3(0, 0.4, 0), 1))
	check(not hit.is_empty() and hit.collider == node, "it stops you")
	errands.known.look(main.get_node("HUD/MapScreen"))
	check(errands.known.spots.has("feature:" + str(m.name)), "you were there: it is on your list")
	var Force: GDScript = load("res://src/view/force.gd")
	check(Force.what(node, at).what == "tower", "a blow knows what it is")
	Force.hit(node, at + Vector3.UP * 2.0, Vector3.LEFT, 9e9, "player", "cannon")
	for k in 120:
		await wait(1)
		if gen.get_node_or_null(str(m.name)) != node:
			break
	var heap: Node = gen.get_node_or_null(str(m.name))
	check(heap != node and heap != null and heap.get_meta("what", "") == "rubble", "enough force brings it down to rubble")

	# everybody's day, on ground that isn't level
	var off := 0
	var asked := 0
	for p: Dictionary in gen.world.people:
		var w: Dictionary = errands.known.whereabouts(str(p.id))
		if w.is_empty() or w.at_sea or w.with_you:
			continue
		asked += 1
		var g: float = ground.height(w.pos.x, w.pos.z)
		if g > 0.5 and absf(w.pos.y - g) > 2.0:
			off += 1
	check(asked > 5 and off == 0, "whoever you look for is on the ground (%d of %d are not)" % [off, asked])
