extends "res://tests/test_base.gd"
## Phase 1.7 C3: everyone on every island is data (src/bridge/PopulationBridge.cs); the ones near you get a body,
## standing on open ground; their state goes back into the population when you leave and comes back with them.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	await wait(30)
	var pop: RefCounted = gen.population
	check(pop.Count > 3000 and pop.Count <= gen.POPULATION_MAX + 100, "the islands have thousands of people as data (%d)" % pop.Count)
	# Walk into the first island's town in the middle of the day: bodies appear around you.
	world.clock.minutes = 1440.0 + 10.0 * 60.0
	var isl: Dictionary = gen.world.islands[1]
	var town: Dictionary = isl.towns[0]
	var at := Vector2(town.pos[0], town.pos[1])
	gen.terrain.stream_around(at, 999)
	player.global_position = Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) + 1.0, at.y)
	gen.live()  # their routine for this hour (and a background tick)
	pop.Finish()
	for k in 14:  # 7 s: two more bodies each half second
		await _quiet(30)
	var bodies: Array = gen._bg.values()
	check(bodies.size() >= 6 and bodies.size() <= 16, "walking into town, the many get bodies near you (%d)" % bodies.size())
	await _quiet(60)
	bodies = gen._bg.values()  # (some have made room for others meanwhile)
	for k in 40:  # (whoever has just come in is still on the last 30 cm of a step down)
		if bodies.all(func(n: Variant) -> bool: return is_instance_valid(n) and (n.is_on_floor() or not n.is_physics_processing())):
			break
		await wait(1)
	bodies = bodies.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	var grounded := bodies.filter(func(n: Node3D) -> bool: return n.is_on_floor() or not n.is_physics_processing())
	check(grounded.size() == bodies.size(), "...every one standing on the ground (physics: %d of %d)" % [grounded.size(), bodies.size()])
	var closest := 999.0
	for a: Node3D in bodies:
		for b: Node3D in get_nodes_in_group("npc"):
			if a != b:
				closest = minf(closest, a.global_position.distance_to(b.global_position))
	check(closest > 0.7, "...nobody inside anybody (closest %.2f m)" % closest)
	var indoors := bodies.filter(func(n: Node3D) -> bool: return root.get_node("Errands").house_at(n.global_position) != null)
	check(indoors.size() <= 1, "...and they appear in the open, not in walls (%d indoors)" % indoors.size())
	# Nobody appears or vanishes before your eyes, and they follow the way you look (2026-12-25). In the biggest town.
	var big: Dictionary = town
	for i: Dictionary in gen.world.islands:
		for t: Dictionary in i.towns:
			if int(t.get("houses", 0)) > int(big.get("houses", 0)):
				big = t
	gen.terrain.stream_around(Vector2(big.pos[0], big.pos[1]), 999)
	gen.stream_props(Vector2(big.pos[0], big.pos[1]), 100000)
	player.global_position = Vector3(big.pos[0], float(big.height) + 1.0, big.pos[1])
	for k in 14:
		await _quiet(30)
	var cam := root.get_camera_3d()
	var had: Array = gen._bg.keys()
	var ahead_of := func() -> int: return gen._bg.values().filter(func(n: Node3D) -> bool: return cam.is_position_in_frustum(n.global_position + Vector3.UP)).size()
	var in_view := func(n: Node3D) -> bool:
		var head := n.global_position + Vector3.UP * 1.1
		return cam.is_position_in_frustum(head) and cam.global_position.distance_to(head) < 50.0 and n.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, head, 1)).is_empty()
	var popped := 0
	var newcomers := 0
	var looked := cam.global_basis.z
	player.look_toward(cam.global_position + cam.global_basis.z * 30.0)  # turn round
	await wait(20)
	var on_turning: int = ahead_of.call()
	for k in 1500:  # 25 s
		await wait(1)
		paused = false
		for r: int in gen._bg:
			if not r in had:
				had.append(r)
				newcomers += 1
				if in_view.call(gen._bg[r]):
					popped += 1
	check(cam.global_basis.z.dot(looked) < 0.0 and newcomers > 0 and popped == 0, "nobody appears where you could see it (%d newcomers after you turned round, %d seen)" % [newcomers, popped])
	check(ahead_of.call() >= maxi(on_turning, 1) and gen._bg.size() <= root.get_node("Settings").CROWDS.many, "...and they are where you look (%d ahead of you, %d when you turned)" % [ahead_of.call(), on_turning])
	bodies = gen._bg.values()
	# Business in town: at this hour some of them are on the square, and it costs neither them nor their island a working hour.
	var out: Array = bodies.filter(func(n: Node3D) -> bool: return n.on_errand)
	var middle := Vector2(big.pos[0], big.pos[1])
	check(out.size() >= 2 and out.all(func(n: Node3D) -> bool: return n.doing in ["work", "stroll"] and Vector2(n._home.x, n._home.z).distance_to(middle) < 90.0), "some have business in town (%d of %d), and their working day goes on" % [out.size(), bodies.size()])
	var trip: Array = gen._errands([7, 3], "farmer", middle, 45)
	check(trip == gen._errands([7, 3], "farmer", middle, 45) and gen._errands([7, 3], "farmer", middle, 100).size() == 6 and gen._errands([7, 3], "soldier", middle, 100).is_empty(), "...the same person at the same thing if you come back, and a soldier stays at his post")
	# Meet one: walk away (their body goes, they keep remembering you), come back (they're themselves again).
	var one: Node3D = bodies[0]
	var row: int = one.get_meta("row")
	var other_row: int = bodies[1].get_meta("row")  # (ADR-003) one you never deal with
	var was_known: bool = pop.IsKnown(other_row)
	one.memory.remember("helped_me", "player", 30.0)
	one.talked()  # you've met them
	var one_id: String = one.id
	var one_name: String = one.display_name
	one.last_seen_minutes = world.clock.minutes
	one.last_seen_pos = one.global_position
	one.coins = 4321.0
	player.global_position = Vector3(at.x + 900.0, 3.0, at.y + 900.0)
	for k in 4:
		await _quiet(30)
	check(not gen._bg.has(row), "walk away and their body goes")
	pop.Finish()
	var other_knows_you: bool = pop.Person(other_row).state.memory.any(func(e: Dictionary) -> bool: return e.about == "player")  # (they may have seen you do something)
	check(pop.IsKnown(row) and pop.IsKnown(other_row) == (was_known or other_knows_you), "the one you dealt with is known for good; the stranger is known only if they remember you, else folded back into the crowd (ADR-003) (%s; %s, remembers you %s -> %s)" % [pop.IsKnown(row), was_known, other_knows_you, pop.IsKnown(other_row)])
	check(world.met_people.has(one_id) and world.met_people[one_id].name == one_name, "...and the map still shows where you last saw them (%s)" % world.met_people.get(one_id, {}).get("name", "?"))
	pop.Finish()  # (never read the many while their tick runs)
	var kept: Dictionary = pop.Person(row).state
	check(kept.memory.any(func(e: Dictionary) -> bool: return e.about == "player" and e.event == "helped_me") and absf(kept.coins - 4321.0) < 1500.0, "...but they still remember you, and their purse is theirs (%d: they've lived a little since)" % kept.coins)
	var again: Node3D = gen._spawn(row, Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) + 0.5, at.y))
	check(again != null and again.memory.has_about("helped_me", "player") and again.coins == kept.coins, "come back and they're the same person (they remember you, same purse)")
	# Time passes for everyone, on their own thread.
	var far: Array = range(0, pop.Count, 97).filter(func(i: int) -> bool: return not gen._bg.has(i))  # people with no body
	var before: Array = far.map(func(i: int) -> String: return JSON.stringify(pop.Person(i).state))
	world.clock.minutes = 2.0 * 1440.0 + 12.5 * 60.0  # the next day, lunchtime
	gen.live()
	var started: bool = pop.Busy
	pop.Finish()
	var changed := 0
	for k in far.size():
		changed += 1 if JSON.stringify(pop.Person(far[k]).state) != before[k] else 0
	check(changed > far.size() / 2, "...their lives go on without a body: %d of %d changed by lunchtime (meals, work, diary; tick on its own thread: %s)" % [changed, far.size(), started])
	# Saved: the one who remembers you survives a load.
	var saves: Node = root.get_node("SaveGame")
	var crowd_before: Dictionary = pop.CrowdState()
	var stranger := -1
	for i in range(0, pop.Count, 13):
		if stranger < 0 and not pop.IsKnown(i) and not gen._bg.has(i):
			stranger = i
	saves.save_game()
	gen.load_population({})
	check(not pop.Person(row).state.memory.any(func(e: Dictionary) -> bool: return e.about == "player") if gen.population == pop else true, "(a fresh population forgets)")
	saves.load_game()
	var loaded: Dictionary = gen.population.Person(row).state
	check(loaded.memory.any(func(e: Dictionary) -> bool: return e.about == "player"), "after a save + load, the people who remember you still do")
	var crowd_after: Dictionary = gen.population.CrowdState()
	var isl_name: String = crowd_before.islands.keys()[0]
	check(absf(float(crowd_after.islands[isl_name].purse) - float(crowd_before.islands[isl_name].purse)) < 1.0 and crowd_after.roles.size() >= crowd_before.roles.size() * 0.95,  # (a tick right after loading moves a few again: famines move people fast)
		"a save keeps each island's crowd (purse %d -> %d) and every stranger whose job changed (%d -> %d)" % [crowd_before.islands[isl_name].purse, crowd_after.islands[isl_name].purse, crowd_before.roles.size(), crowd_after.roles.size()])
	check(gen.population.Person(stranger).state.life_log.size() > 0, "a stranger has a diary too, told from their island's days")


## Waits with no conversation open and the background tick done (so bodies can come and go).
func _quiet(frames: int) -> void:
	for k in frames / 10:
		get_first_node_in_group("dialogue_box").close()
		await wait(10)
