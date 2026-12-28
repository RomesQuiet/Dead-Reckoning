extends "res://tests/test_base.gd"
## Navigation challenges: reefs + squalls from the seed; fewer of them the better the navigator (your own
## experience + a navigator you hire); reefs tear the hull, squalls shove and batter the boat.

const Navigation := preload("res://src/sim/navigation.gd")


func _count(seed: int, skill: float, islands: Array) -> int:
	var n := 0
	for cx in range(-40, 40):
		for cz in range(-40, 40):
			n += 1 if not Navigation.hazard(seed, cx, cz, skill, islands).is_empty() else 0
	return n


func _hire(box: Node, who: Node) -> void:
	box.open(who)
	box.choose(box._choices.map(func(c: Dictionary) -> String: return c.get("action", "")).find("hire"))


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var islands: Array = gen.world.islands
	var seed: int = world.world_seed

	# --- Rules.
	check(JSON.stringify(Navigation.hazard(seed, 12, -7, 0.0, [])) == JSON.stringify(Navigation.hazard(seed, 12, -7, 0.0, [])), "same seed, same cell = same danger")
	var none := _count(seed, 0.0, islands)
	var half := _count(seed, 0.5, islands)
	var master := _count(seed, 0.9, islands)
	check(none > 100 and half < none and master < half, "the better the navigator, the fewer dangers (%d -> %d -> %d)" % [none, half, master])
	var nested := true
	for cx in range(-40, 40):
		for cz in range(-40, 40):
			if not Navigation.hazard(seed, cx, cz, 0.9, islands).is_empty() and Navigation.hazard(seed, cx, cz, 0.0, islands).is_empty():
				nested = false
	check(nested, "a skilled crew never meets a danger an unskilled one wouldn't (the same spots just disappear)")
	var near_start := Navigation.near(seed, Vector2.ZERO, 340.0, 0.0, islands)
	check(near_start.is_empty(), "the sea around the start is calm: your first sail is easy")
	var in_island := false
	for isl: Dictionary in islands:
		in_island = in_island or not Navigation.near(seed, Vector2(isl.pos[0], isl.pos[1]), float(isl.radius), 0.0, islands).is_empty()
	check(not in_island, "no reefs or squalls on top of islands")
	check(Navigation.own_skill(0.0) == 0.0 and Navigation.own_skill(60000.0) > 0.45 and Navigation.own_skill(60000.0) <= Navigation.OWN_CAP, "sailing makes you better, up to a point")
	check(Navigation.skill(0.0, 0.8) > 0.79 and Navigation.skill(30000.0, 0.8) > Navigation.skill(0.0, 0.8) and Navigation.skill(1e9, 1.0) <= Navigation.SKILL_CAP, "a navigator and your own experience both count (never perfect)")
	var squall := {}
	for cx in range(-40, 40):
		for cz in range(-40, 40):
			var h := Navigation.hazard(seed, cx, cz, 0.0, islands)
			if squall.is_empty() and not h.is_empty() and h.kind == "squall":
				squall = h
	var up_at := -1.0
	var down_at := -1.0
	for m in range(0, 1440, 10):
		if Navigation.active(squall, m):
			up_at = m
		else:
			down_at = m
	check(up_at >= 0.0 and down_at >= 0.0, "squalls come and go over the day")
	var t := up_at
	var middle: Dictionary = Navigation.squall_effect(squall, squall.pos, t)
	var edge: Dictionary = Navigation.squall_effect(squall, squall.pos + Vector2(squall.radius * 0.8, 0), t)
	check(not middle.is_empty() and middle.damage > edge.damage and Navigation.squall_effect(squall, squall.pos + Vector2(squall.radius * 1.2, 0), t).is_empty(), "a squall is worst at its heart and nothing outside it")

	# --- In the world: a reef tears the hull.
	var hz: Node3D = gen.hazards
	hz.cheat_skill = 0.0
	var reef := {}
	var squall_in_world := {}
	for cx in range(-40, 40):
		for cz in range(-40, 40):
			var h := Navigation.hazard(seed, cx, cz, 0.0, islands)
			if not h.is_empty() and h.pos.length() > 600.0 and h.pos.length() < 3000.0:
				if reef.is_empty() and h.kind == "reef":
					reef = h
				if squall_in_world.is_empty() and h.kind == "squall":
					squall_in_world = h
	var spot: Vector2 = reef.pos + Vector2(-14, 0)
	player.global_position = Vector3(spot.x, 0.5, spot.y)
	hz.rebuild(spot)
	await wait(5)
	check(hz.hazard_count() >= 1 and hz.get_node_or_null("Reef_%d_%d" % [reef.cell.x, reef.cell.y]) != null, "the reef near you is built (%d dangers in sight)" % hz.hazard_count())
	boat.global_position = Vector3(spot.x, boat.global_position.y, spot.y)
	boat.rotation.y = -PI / 2  # bow toward +X: straight at the reef
	boat.moored = false
	boat.driver = player
	world.wind_locked = true
	world.wind = Vector2(1, 0)
	boat.trim = 0.4
	boat.cheat_speed = 3.0  # a slow bump is harmless (damage starts above 4 m/s); hit it properly
	var hull_before: float = boat.hull
	Input.action_press("move_forward")
	await wait(480)
	Input.action_release("move_forward")
	boat.driver = null
	boat.cheat_speed = 1.0
	check(boat.hull < hull_before and boat.global_position.x < reef.pos.x + reef.radius, "sailing into the reef tears the hull (%d -> %d) and stops the boat" % [hull_before, boat.hull])
	check(player.sailed > 5.0, "you gain sailing experience as you go (%.0f m)" % player.sailed)

	# --- A squall shoves the boat and batters it.
	var sq: Vector2 = squall_in_world.pos
	world.clock.minutes = 0.0
	while not Navigation.active(squall_in_world, world.clock.minutes):
		world.clock.minutes += 10.0
	player.global_position = Vector3(sq.x, 0.5, sq.y)
	hz.rebuild(sq)
	await wait(5)
	boat.global_position = Vector3(sq.x, boat.global_position.y, sq.y)
	boat.hull = 100.0
	var start := Vector2(boat.global_position.x, boat.global_position.z)
	await wait(180)
	var pushed := Vector2(boat.global_position.x, boat.global_position.z).distance_to(start)
	check(pushed > 3.0 and boat.hull < 100.0, "a squall shoves the boat (%.1f m) and batters the hull (%d)" % [pushed, boat.hull])

	# --- Hire a navigator: fewer dangers, saved with you.
	var nav: Node = null
	for n: Node in gen._people:
		if n.navigation > 0.0:
			nav = n
	check(nav != null and nav.navigation >= 0.5, "every world has a navigator (skill %.2f%s)" % [nav.navigation if nav else 0.0, ", " + nav.role if nav else ""])
	hz.cheat_skill = -1.0
	player.sailed = 0.0
	player.navigator_skill = 0.0
	var skill_before: float = hz.current_skill()
	var box: Node = get_first_node_in_group("dialogue_box")
	player.global_position = nav.global_position + Vector3(2, 0.5, 0)
	nav.set_physics_process(false)
	nav.visible = true
	player.coins = 10
	box.open(nav)
	check(box._choices.any(func(c: Dictionary) -> bool: return c.get("action", "") == "hire"), "a navigator offers to join your crew")
	box.close()
	_hire(box, nav)
	var full := int(round(6000 * preload("res://src/sim/traits.gd").price_factor(nav.traits) / 10.0)) * 10  # greedy ones ask more
	check(not nav.aboard and nav._bubble.text.contains("%d coins" % full), "a stranger pays full price, by their greed (%d): \"%s\"" % [full, nav._bubble.text])
	nav.memory.remember("saved_me", "player", 20)
	_hire(box, nav)
	var liked := int(round(3000 * preload("res://src/sim/traits.gd").price_factor(nav.traits) / 10.0)) * 10
	check(not nav.aboard and nav._bubble.text.contains("%d coins" % liked), "...someone they like pays less (%d): \"%s\"" % [liked, nav._bubble.text])
	player.coins = 10000
	_hire(box, nav)
	check(nav.following and nav.visible, "they come with you, they don't vanish")
	nav.join_crew()
	check(nav.aboard and not nav.visible and nav.island == "" and player.coins == 10000 - liked and player.crew.has(nav.id) and is_equal_approx(player.navigator_skill, nav.navigation), "paid %d coins: they join your crew and leave the island (skill %.2f)" % [liked, nav.navigation])
	check(hz.current_skill() > skill_before + 0.4, "your navigation skill jumps (%.2f -> %.2f), so the sea gets safer" % [skill_before, hz.current_skill()])
	check(not nav.can_talk() and not player.talk_candidates().has(nav), "they're aboard, not standing around to chat")
	var saves: Node = root.get_node("SaveGame")
	saves.save_game()
	player.crew.clear()
	player.navigator_skill = 0.0
	nav._set_aboard(false)
	saves.load_game()
	await wait(2)
	var again: Node = gen.get_node(str(nav.name))
	check(again.aboard and player.crew.has(again.id) and player.navigator_skill > 0.4 and again.island == "", "crew and navigator skill survive save/load")
