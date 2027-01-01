extends "res://tests/test_base.gd"
## Every island has ways of its own (src/sim/customs.gd): they show in clothes, words, evenings and the square, you can learn them,
## and they are the same each time.

const Customs := preload("res://src/sim/customs.gd")
const Looks := preload("res://src/view/people/looks.gd")
const Acts := preload("res://src/view/talk_acts.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var Talk := load("res://src/view/talk.gd")
	var world: Node = root.get_node("World")
	var seen := {}
	var greets := {}
	for isl: Dictionary in gen.world.islands:
		var w: Dictionary = gen.ways_of(str(isl.name))
		seen[[w.greet, w.dish, w.token.say, w.feast.name, w.saying]] = true
		greets[w.greet] = true
		for kind: String in Customs.cfg().lines:
			for l: String in Customs.cfg().lines[kind]:
				if Customs.fill(l, w, 3).contains("{"):
					check(false, "a hole in \"%s\"" % Customs.fill(l, w, 3))
	var n: int = gen.world.islands.size()
	check(seen.size() == n, "%d islands, %d ways of living" % [n, seen.size()])
	check(greets.size() >= mini(n / 3, 8), "%d different greetings" % greets.size())
	var a: Dictionary = gen.ways_of(str(gen.world.islands[1].name))
	Customs._made.clear()
	check(gen.ways_of(str(gen.world.islands[1].name)) == a, "the same island, the same ways")
	# clothes: most wear the island's own thing; two islands don't look alike, and nobody loses their trousers
	var wears := func(w: Dictionary, piece: String) -> int:
		var c := 0
		for k in 100:
			var look := Looks.person("Someone %d" % k, {"role": ["fisher", "farmer", "weaver", "trader"][k % 4], "female": k % 2 == 1, "culture": w.culture, "ways": w})
			c += int(look.shape.wears.any(func(x: Dictionary) -> bool: return x.piece == piece))
			if Looks.piece_at(look, "legs").is_empty() or Looks.piece_at(look, "top").is_empty():
				check(false, "somebody is half dressed")
		return c
	var many: int = wears.call(a, a.token.piece)
	check(many >= 48, "%d in a hundred wear %s" % [many, a.token.say])
	check(Looks.person("A Marine", {"role": "soldier", "ways": a}) == Looks.person("A Marine", {"role": "soldier"}), "a uniform stays a uniform")
	# feasts: they come round, and the square is dressed for one
	var here: Dictionary = gen.ways_of(gen.island_on(player.global_position))
	var today := int(world.clock.minutes / 1440.0)
	var day := today + Customs.days_to(here, today)
	check(Customs.days_to(here, day) == 0 and Customs.days_to(here, day + int(here.feast.every)) == 0 and Customs.days_to(here, day + 1) > 0, "%s comes every %d days" % [here.feast.name, here.feast.every])
	world.clock.minutes = day * 1440.0 + 17.0 * 60.0
	var feast: Node = gen.get_node("Feast")
	for k in 600:  # (the square's ground has to be there first)
		feast.look(player.global_position)
		if feast._up != null:
			break
		await wait(1)
	check(Customs.feasting(here, world.clock.minutes) and feast._up != null and feast._up.get_child_count() >= feast.POLES, "poles and pennants on the square")
	var called := 0
	var asked := 0
	for x: Node3D in get_nodes_in_group("npc"):
		if x.island == here.island and x._stats.get("stroll", false) and not x.role in gen.KEEP_THEIR_POST and x.role != "soldier" and x.global_position.distance_to(player.global_position) < 90.0:
			asked += 1
			var home: Vector3 = x._home
			x._update_routine()
			called += int(x.on_errand and Vector2(x._home.x - gen.world.islands[0].towns[0].pos[0], x._home.z - gen.world.islands[0].towns[0].pos[1]).length() < 10.0)
			x._home = home
	check(asked > 3 and called >= asked / 2, "people come to the square (%d of %d)" % [called, asked])
	var inside := 0
	for p: Node in feast._up.get_children():
		if p is StaticBody3D:
			await physics_frame
			var q := PhysicsPointQueryParameters3D.new()
			q.position = p.global_position
			q.exclude = [p.get_rid()]
			q.collision_mask = 1
			inside += root.get_world_3d().direct_space_state.intersect_point(q).size()
	check(inside == 0, "no pole stands in a stall or a wall (%d)" % inside)
	world.clock.minutes += 1440.0
	feast.look(player.global_position)
	check(feast._up == null, "taken down the day after")
	# words: they greet their way, you learn it, and it pleases them once a day
	var folk: Array = []
	for k in 600:  # (people wake one a frame, once their ground is there)
		folk = get_nodes_in_group("npc").filter(func(x: Node3D) -> bool: return x.is_physics_processing() and not Talk.ways(x).is_empty() and x.can_talk())
		if not folk.is_empty():
			break
		await wait(1)
	check(not folk.is_empty(), "there is somebody to talk to")
	var who: Node3D = folk[0]
	var w: Dictionary = Talk.ways(who)
	var said := {}
	for k in 80:
		said[Talk.line(who, "hello")] = true
	check(said.keys().any(func(s: String) -> bool: return s.contains(w.greet)), "some greet you with \"%s\"" % w.greet)
	var box: Node = get_first_node_in_group("dialogue_box")
	Talk._customs(box, who)
	check(w.island in player.ways_known and str(box.last_line).contains(w.greet), "they tell you their ways: %s" % box.last_line)
	var before: float = who.memory.opinion_of("player")
	Talk.greeted(who, Customs.greets(w.greet + "!", w))
	var after: float = who.memory.opinion_of("player")
	Talk.greeted(who, 1)
	check(after > before and is_equal_approx(who.memory.opinion_of("player"), after), "greeted their way: liked, once a day (%.1f -> %.1f)" % [before, after])
	check(Customs.greets("What do you want?", w) == 0, "other words are no greeting")
	check(player.save_state().ways_known == player.ways_known, "and it is saved")
	# asked to be led somewhere: a place by name, a person, their own door; never just anywhere
	check(Acts.place_in("take me to your leader's cave") == "" and Acts.place_in("show me something worth seeing") == "sight", "an unknown place is not a sight")
	check(Acts.lead(who, "", "take me to the moon").line.contains("don't know"), "they say so")
	who.memory.remember("walked_with_me", "player", 60.0)
	check(Acts.named(who, "show me your house").has("home"), "their own door")
	var other: Node3D = folk[1]
	check(Acts.named(who, "bring me to %s" % other.real_name).get("name", "") == other.real_name, "somebody by name")
