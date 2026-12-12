extends "res://tests/test_base.gd"
## ADR-003 level 3, in the game: notables follow you to the island you were seen on (news on the boards there),
## and act on their goal when you meet: repay = a gift, revenge = they come for you; the AI is told why they came.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var pop: RefCounted = gen.population
	await wait(20)
	var isl: Dictionary = gen.world.islands[1]
	var other: Dictionary = gen.world.islands[2]
	for o: Dictionary in gen.world.islands.slice(2):  # the busiest other island (islands can be near-deserted islets now)
		if int(o.towns[0].houses) > int(other.towns[0].houses):
			other = o
	var at := Vector2(isl.towns[0].pos[0], isl.towns[0].pos[1])
	gen.terrain.stream_around(at, 999)
	player.global_position = Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) + 1.0, at.y)
	pop.Finish()
	var hunter := -1
	var friend := -1
	for i in range(0, pop.Count, 7):
		var info: Dictionary = pop.Person(i)
		if info.island == other.name and not pop.IsKnown(i) and info.role != "trader":
			if hunter < 0:
				hunter = i
			elif friend < 0:
				friend = i
	pop.MakeNotable(hunter, "revenge")
	pop.MakeNotable(friend, "repay")
	gen.live()  # (starts the clock for live())
	world.clock.minutes += 10.0
	gen.live()  # you're seen here...
	pop.Finish()
	for k in 300:  # (the sea is 100 km wide now: word and ship each take up to ~25 days at 4 km/day) word sails to them, then they sail here: both at ship speed (half-days)
		world.clock.minutes += 720.0
		gen.live()
		pop.Finish()
		if pop.Person(hunter).island == isl.name:
			break
	world.clock.minutes += 10.0
	gen.live()  # (their news goes up on the boards)
	pop.Finish()
	var region: Dictionary = gen.ledger.values().filter(func(r: Dictionary) -> bool: return r.name == isl.name)[0]
	var hunter_name: String = pop.Person(hunter).name
	check(pop.Person(hunter).island == isl.name and region.news.any(func(n: Dictionary) -> bool: return n.kind == "notable" and String(n.text).contains(hunter_name)),
		"a notable sails to the island you were seen on, and it's news there (\"%s\")" % hunter_name)
	var coins0: int = player.coins
	var f: Node3D = gen._spawn(friend, player.global_position + Vector3(3, 0, 0))
	check(f != null and player.coins > coins0 and f.get_meta("goal") == "", "the one you saved finds you and repays you (+%d coins), goal done" % (player.coins - coins0))
	var h: Node3D = gen._spawn(hunter, player.global_position + Vector3(-4, 0, 0))
	check(h != null and h.memory.has_about("came_for_revenge", "player") and h.memory.opinion_of("player") < 0.0, "the one who wants revenge comes for you")
	check(get_first_node_in_group("dialogue_box")._goal_note(h).contains("pay them back"), "...and the AI is told why they came, so what they say matches")
	var saved: Dictionary = pop.CrowdState().seen
	check(saved.island == isl.name and float(saved.at) > 0.0, "a save keeps where you were seen and when (so notables carry on after a load)")
