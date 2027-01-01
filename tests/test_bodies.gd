extends "res://tests/test_base.gd"
## The dead lie where they fell until somebody sees them, who carries the body all the way to a real grave by the town (kept in the
## save) and buries it. Only those who see a killing know who did it. Head counts: one fewer, once. All of it survives a reload.


func run() -> void:
	var world: Node = root.get_node("World")
	var errands: Node = root.get_node("Errands")
	var saves: Node = root.get_node("SaveGame")
	var gen: Node = main.get_node("Generated")
	var bodies: Node = errands.bodies
	await remove_npcs(["Brawler", "Mira"])
	await wait(10)
	var victim: Node = main.find_child("Brawler", true, false)
	var mira: Node = main.find_child("Mira", true, false)
	var mira_spot: Vector3 = mira.global_position
	mira.set_physics_process(false)
	mira.global_position = mira_spot + Vector3(0, 0, 400)  # nobody around
	# 1. A killing nobody sees puts nothing on you
	var spot: Vector3 = victim.global_position + Vector3(6, 0, 0)
	victim.global_position = spot
	player.global_position = spot + Vector3(1.2, 0.2, 0)
	var rep: Dictionary = player.reputation.duplicate()
	victim.give_up(player)
	rep = player.reputation.duplicate()
	check(errands.interact(player), "E next to somebody on their knees asks what to do")
	var box: Node = get_first_node_in_group("dialogue_box")
	check(box.is_open() and not victim.dead, "...and does nothing until you choose")
	var kill: int = box._choices.map(func(c: Dictionary) -> String: return c.text).find("Kill them.")
	box.choose(kill)
	await wait(5)
	check(kill >= 0 and victim.dead and not box.is_open(), "\"Kill them\" kills them")
	check(player.reputation == rep and not mira.memory.has("saw_me_kill"), "nobody saw: nobody knows it was you")
	check(errands.prompt(player).contains("dead"), "\"%s\"" % errands.prompt(player))
	player.global_position = spot + Vector3(30, 0.2, 0)
	world.clock.minutes += 3.0 * 1440.0
	await wait(150)
	check(victim.dead and not victim.gone and victim.visible, "days later the body is still there: you are about, and nobody found it")
	saves.save_game(saves.slot_dir + "dead.json")
	# 2. Somebody finds it, comes, lifts it and buries it
	mira.global_position = spot + Vector3(-8, 0.3, 0)
	mira.set("_home", mira.global_position)
	mira.set("_routine", [])
	mira.set_physics_process(true)
	var carried := false
	var high := 0.0
	for i in 60 * 90:
		await physics_frame
		if box.is_open():
			box.close()
		if mira.fetching == victim and mira.get("_holding") and mira.get("_dig_left") <= 0.0:
			carried = true
			high = victim.global_position.y - mira.global_position.y
		if victim.gone:
			break
	check(victim.gone and not victim.visible and mira.fetching == null, "who sees it walks up and buries it")
	check(bodies.graves.size() == 1 and bodies.graves[0].name == victim.real_name, "in a grave with their name (%s)" % str(bodies.graves))
	await wait(70)
	var stone: Array = get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n.get_meta("kind", "") == "grave")
	check(stone.size() == 1 and bodies.reads(stone[0]).contains(victim.real_name), "it stands there: \"%s\"" % (bodies.reads(stone[0]) if not stone.is_empty() else ""))
	saves.save_game(saves.slot_dir + "gone.json")
	saves.load_game(saves.slot_dir + "dead.json")
	await wait(2)
	check(victim.dead and not victim.gone and victim.visible and bodies.graves.is_empty(), "an older save has the body back where it was")
	saves.load_game(saves.slot_dir + "gone.json")
	await wait(2)
	check(victim.dead and victim.gone and not victim.visible and bodies.graves.size() == 1, "a reload doesn't bring the dead back, and keeps the grave")
	# 3. One of the crowd, killed in front of a witness
	gen.population.Finish()
	var row := 0
	while gen.population.Person(row).island == "" or gen._bg.has(row):
		row += 1
	var isle: String = gen.population.Person(row).island
	mira.global_position = spot + Vector3(-4, 0.3, 0)
	mira.set("_home", mira.global_position)
	var other: Node = gen._spawn(row, spot + Vector3(0, 0.3, 0))
	await wait(5)
	var heads: int = gen.population.CountOn(isle)
	var folk: int = gen._regions_by_name()[isle].population
	player.global_position = spot + Vector3(1.2, 0.2, 0)
	mira.set_physics_process(true)
	await wait(2)
	mira.look_at(Vector3(player.global_position.x, mira.global_position.y, player.global_position.z))  # (eyes are in front: ADR-012)
	other.kill()
	check(mira.memory.has("saw_me_kill"), "who sees you do it remembers")
	bodies.bury(other, spot)
	await wait(2)
	check(gen.population.CountOn(isle) == heads - 1 and not gen._bg.has(row) and int(gen._regions_by_name()[isle].population) == folk - 1, "one of the crowd is gone from the island, once (%d -> %d, %d -> %d)" % [heads, gen.population.CountOn(isle), folk, int(gen._regions_by_name()[isle].population)])
	saves.save_game(saves.slot_dir + "crowd.json")
	saves.load_game(saves.slot_dir + "crowd.json")
	gen.population.Finish()
	check(gen.population.Person(row).island == "", "...and stays gone after a reload")
	# 4. In a town: from the street to the graves outside it, on somebody's shoulder
	await _town(gen, bodies, box)


func _town(gen: Node, bodies: Node, box: Node) -> void:
	var isl: Dictionary = {}
	for i: Dictionary in gen.world.islands:
		if not i.get("towns", []).is_empty() and (isl.is_empty() or float(i.towns[0].radius) < float(isl.towns[0].radius)) and gen.population.Pick(i.name, 12, 7).size() >= 6:  # (a hamlet of a dozen has nobody to spare)
			isl = i
	var town: Dictionary = isl.towns[0]
	var mid := Vector3(town.pos[0], float(town.height) + 0.6, town.pos[1])
	player.global_position = mid
	player.set_physics_process(false)
	gen.terrain.stream_around(Vector2(mid.x, mid.z), 999)
	gen.stream_props(Vector2(mid.x, mid.z), 100000)
	await wait(5)
	var graves: Vector3 = bodies.yard(mid)
	check(graves != mid and gen.town_at(graves).is_empty() and gen.terrain.terrain.height(graves.x, graves.z) > 0.8, "the graves of %s lie outside it, on dry ground (%.0f m from the square)" % [town.get("name", "?"), graves.distance_to(mid)])
	var way := Vector3(graves.x - mid.x, 0, graves.z - mid.z).normalized()
	var from := Vector3(graves.x, 0, graves.z) - way * 40.0
	for k in 36:  # (open ground about 40 m off: not in somebody's house)
		var at := Vector3(graves.x, 0, graves.z) - way.rotated(Vector3.UP, (k / 4) * 0.12 * (1 if k % 2 else -1)) * (34.0 + 4.0 * (k % 4))
		if gen.terrain.terrain.height(at.x, at.z) > 0.8 and get_nodes_in_group("building").all(func(b: Node3D) -> bool: return Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length() > 13.0):
			from = at
			break
	var two: Array = []
	for row: int in gen.population.Pick(isl.name, 12, 7):
		if two.size() < 2 and not gen._bg.has(row):
			two.append(gen._spawn(row, Vector3(from.x, gen.terrain.terrain.height(from.x, from.z) + 0.3, from.z)))
	check(two.size() == 2, "two of its people")
	for k in two.size():
		var at := from + way.cross(Vector3.UP) * 4.0 * k
		at.y = gen.terrain.terrain.height(at.x, at.z) + 0.3
		two[k].set_physics_process(true)
		two[k].global_position = at
		two[k]._home = at
		two[k]._routine = []
	player.global_position = two[0].global_position + Vector3(0, 6, 0) - way * 15.0
	await wait(5)
	var kept: int = bodies.graves.size()
	var who: String = two[0].real_name
	two[0].kill("pirates")
	two[1].fetch(two[0])
	var on_shoulder := 0.0
	for i in 60 * 150:
		await physics_frame
		if box.is_open():
			box.close()
		if not is_instance_valid(two[0]) or two[0].gone:
			break
		if two[1].get("_holding") and two[1].get("_dig_left") <= 0.0:
			on_shoulder = maxf(on_shoulder, two[0].global_position.distance_to(from))
	check(bodies.graves.size() == kept + 1 and bodies.graves[-1].name == who and Vector2(bodies.graves[-1].x - graves.x, bodies.graves[-1].z - graves.z).length() < 1.0, "carried all the way (%.0f m) and buried among the others" % on_shoulder)
	check(on_shoulder > 25.0, "on somebody's own feet, not out of thin air")
	player.set_physics_process(true)
