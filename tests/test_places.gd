extends "res://tests/test_base.gd"
## Every island has a history and landmarks that tell it (2026-12-26): the same for the same world, clear of towns and water, solid
## where drawn, found by walking up, told by E, kept in the save; birds that fit the place.

const Places := preload("res://src/sim/places.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var view: Node = gen.get_node("Places")
	await wait(60)
	var cfg := Places.cfg()
	var maker: GDScript = load("res://src/view/place_maker.gd")
	var broken: Array = []
	for k: String in cfg.kinds:
		if not maker.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == k):
			broken.append(k)
	for h: String in cfg.histories:
		for k: String in cfg.histories[h].kinds:
			if not cfg.kinds.has(k):
				broken.append(h + "/" + k)
	check(broken.is_empty(), "every landmark can be built (%s)" % ", ".join(broken))
	var ground: RefCounted = gen.terrain.terrain
	var tales := {}
	var all := 0
	var bad := 0
	var by_island: Array = []
	for i in mini(gen.world.islands.size(), 9):
		var isl: Dictionary = gen.world.islands[i]
		var a := Places.make(int(gen.world.seed), i, isl, ground, ["Thatcher", "Marlow"])
		by_island.append(a)
		tales[Places.history(isl, int(gen.world.seed))] = true
		all += a.size()
		for p: Dictionary in a:
			if p.pos.y < 0.6 or isl.towns.any(func(t: Dictionary) -> bool: return Vector2(t.pos[0], t.pos[1]).distance_to(Vector2(p.pos.x, p.pos.z)) < float(t.radius)) or str(p.text).contains("{") or str(p.name).contains("{"):
				bad += 1
	check(all >= 25 and bad == 0, "landmarks on dry land, clear of towns (%d on 9 islands, %d badly placed)" % [all, bad])
	check(tales.size() >= 4, "islands lived through different things (%s)" % ", ".join(tales.keys()))
	check(str(Places.make(int(gen.world.seed), 1, gen.world.islands[1], ground, ["Thatcher", "Marlow"])) == str(by_island[1]), "the same world has the same places")
	# walk up to one
	var mine: Array = []
	for i in by_island.size():
		if not by_island[i].is_empty():
			mine = [i, by_island[i][0]]
			break
	var p: Dictionary = mine[1]
	gen.terrain.stream_around(Vector2(p.pos.x, p.pos.z), 999)
	player.global_position = p.pos + Vector3(60, 30, 0)
	player.set_physics_process(false)
	for k in 400:
		await wait(1)
		if view.up.has(p.id) and view.up[p.id].body != null:
			break
	check(view.up.has(p.id) and view.up[p.id].body != null, "it stands there as you come near (%s, %s)" % [p.name, p.kind])
	check(not p.id in player.places, "not found yet from 60 m")
	player.global_position = p.pos + Vector3(float(view.up[p.id].reach), 1.0, 0)
	await wait(40)
	check(p.id in player.places and player.found_places.size() == 1, "found by walking up to it")
	check(root.get_node("Errands").prompt(player).contains("Look"), "E looks at it (%s)" % root.get_node("Errands").prompt(player))
	view.look(p)
	var box: Node = get_first_node_in_group("dialogue_box")
	check(box.visible and box._label.text.contains(str(p.name)), "and tells what it is")
	box.close()
	var state: Dictionary = player.save_state()
	player.places = []
	player.load_state(state)
	check(p.id in player.places, "the save remembers it")
	# solid where drawn
	var body: StaticBody3D = view.up[p.id].body
	var v: PackedVector3Array = (body.get_node("Look") as MeshInstance3D).mesh.get_faces()
	var off := 0
	for k in 60:
		var f := (k * 7919) % (v.size() / 3) * 3
		var mid := body.global_transform * ((v[f] + v[f + 1] + v[f + 2]) / 3.0)
		var n := (body.global_basis * (v[f + 1] - v[f]).cross(v[f + 2] - v[f])).normalized()
		if n.length() < 0.5:
			continue
		var hit := body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(mid + n * 0.03, mid - n * 0.03, 1))
		off += 1 if hit.is_empty() else 0
	check(off <= 2, "its stones are solid where you see them (%d of 60 off)" % off)
	# birds
	var birds: Node = gen.get_node("Birds")
	root.get_node("World").clock.minutes = 1440.0 + 12 * 60.0
	var town: Dictionary = gen.world.islands[0].towns[0]
	check(birds.kind_for(Vector3(town.pos[0], 5, town.pos[1]), 1) == "dove", "doves over a town")
	check(birds.kind_for(Vector3(gen.world.islands[0].pos[0] + float(gen.world.islands[0].radius) + 9000.0, 0, gen.world.islands[0].pos[1]), 0) == "", "none far out at sea")
	root.get_node("World").clock.minutes = 1440.0 + 23 * 60.0
	check(birds.kind_for(Vector3(town.pos[0], 5, town.pos[1]), 1) == "", "and none at night")
