extends "res://tests/test_base.gd"
## The sound system (2026-12-26): every family has its files, steps answer to the ground, places and weather to what is really
## there, rooms echo, water muffles, nothing is made for what is too far to hear.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var Sfx: GDScript = load("res://src/view/sfx.gd")
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var scape: Node = root.get_node("Music").scape
	await wait(60)
	var bad: Array = []
	for f: String in Sfx.FAMILIES:
		for k in int(Sfx.FAMILIES[f][0]):
			var file: String = Sfx.MADE + (f + ".ogg" if int(Sfx.FAMILIES[f][0]) == 1 else "%s_%d.ogg" % [f, k + 1])
			if not ResourceLoader.exists(file):
				bad.append(file)
	check(bad.is_empty(), "every sound has its files (%s)" % ", ".join(bad))
	var same := 0
	var was := ""
	for i in 60:
		var now: String = Sfx.take("step_wood")
		same += 1 if now == was else 0
		was = now
	check(same == 0, "never the same take twice in a row")
	check(AudioServer.get_bus_index("World") > 0 and AudioServer.get_bus_index("Music") > 0 and AudioServer.get_bus_index("Interface") > 0, "world, music and interface have their own channels")

	# steps
	Sfx.heard.clear()
	Input.action_press("move_forward")
	await wait(150)
	Input.action_release("move_forward")
	var steps: Array = Sfx.heard.keys().filter(func(k: String) -> bool: return k.begins_with("step_"))
	check(not steps.is_empty(), "walking is heard (%s)" % str(Sfx.heard))
	var ground: String = scape.ground_under(player, gen)
	check(ground in ["dirt", "grass", "sand", "stone", "wood", "water"], "here you walk on %s" % ground)
	var dock: Node3D = get_nodes_in_group("dock")[0]
	player.global_position = (dock.get_meta("from") as Vector3).lerp(dock.get_meta("to"), 0.5) + Vector3.UP * 0.3
	await wait(30)
	check(scape.ground_under(player, gen) == "wood", "a pier is wood (%s)" % scape.ground_under(player, gen))
	check(scape.level("surf") > -40.0, "by the water you hear it (%.0f dB)" % scape.level("surf"))

	# far off = not made
	Sfx.heard.clear()
	Sfx.play(player.global_position + Vector3(200, 0, 0), "step_wood")
	Sfx.play(player.global_position + Vector3(200, 0, 0), "crash")
	check(Sfx.heard.get("step_wood", 0) == 0 and Sfx.heard.get("crash", 0) == 1, "a step 200 m off isn't made, a hull breaking is")

	# the weather and a room
	world.wind_locked = true
	world.wind = Vector2(0.05, 0.0)
	scape._weather(player, gen)
	var still: float = scape.level("wind_low")
	world.wind = Vector2(1.1, 0.0)
	scape._weather(player, gen)
	check(scape.level("wind_low") > still + 6.0 and scape.level("wind_high") > -50.0, "a gale is louder than a breath of air (%.0f, %.0f dB)" % [still, scape.level("wind_low")])
	var outside: float = scape.level("wind_low")
	var house: Node3D = null
	for h: Node3D in get_nodes_in_group("building"):
		if h.has_meta("half") and (house == null or h.global_position.distance_to(player.global_position) < house.global_position.distance_to(player.global_position)):
			house = h
	player.global_position = house.global_position + Vector3.UP * 0.4
	await wait(30)
	scape._weather(player, gen)
	check(player.indoors != null and scape.level("wind_low") < outside - 6.0 and AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("World"), 1), "in a room it echoes and the wind stays outside")

	# a murmur only where there are people
	scape._people(player)
	var npcs: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.global_position.distance_to(player.global_position) < 45.0)
	check((scape.level("murmur") > -59.0) == (npcs.size() >= 4) or npcs.size() in [3, 4, 5, 6], "a street murmurs by who is in it (%d people, %.0f dB)" % [npcs.size(), scape.level("murmur")])

	# aboard: water along the hull, faster = louder
	player.global_position = boat.global_position + Vector3.UP
	player._toggle_boat()
	await wait(5)
	boat._speed = 1.0
	scape._ship(player, 0.01)
	var slow: float = scape.level("rush")
	boat._speed = 7.0
	scape._ship(player, 0.01)
	check(scape.level("rush") > slow + 6.0, "the faster she goes the louder the water (%.0f, %.0f dB)" % [slow, scape.level("rush")])
