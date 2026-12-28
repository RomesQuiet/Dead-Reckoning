extends "res://tests/test_base.gd"
## 2026-12-28 (developer: "review the crew mechanics"): room by ship, only those aboard work her, the navigator's skill goes with the navigator,
## the fallen are carried home, nobody is lost in a save.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var errands: Node = root.get_node("Errands")
	var naval: Node = root.get_node("Naval")
	var saves: Node = root.get_node("SaveGame")
	var gen: Node = main.get_node("Generated")
	await wait(40)
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.navigation <= 0.0 and n.faction == "" and not n.dialogue.is_empty() and not str(n.name).begins_with("Start") and n.island == gen.world.islands[0].name)
	check(folk.size() >= 5, "people to ask (%d)" % folk.size())

	# room
	check(errands.crew_size == 4, "a small boat has room for four")
	player.ship_class = "frigate"
	check(errands.crew_size == 12, "a frigate for twelve")
	player.ship_class = "boat"

	# only those aboard work the ship
	for n: Node3D in folk.slice(0, 2):
		n.set_physics_process(true)
		errands.sign_on(n)
	folk[0].global_position = boat.global_position + Vector3(3, 1, 0)
	folk[1].global_position = boat.global_position + Vector3(300, 1, 0)
	player.global_position = boat.global_position + Vector3(0, 1, 0)
	player._toggle_boat(boat)
	check(folk[0].aboard and not folk[1].aboard and player.hands() == 1, "one is aboard, one missed the boat: one pair of hands (%d)" % player.hands())
	check(saves.message.contains(folk[1].real_name), "and you are told who is not aboard (\"%s\")" % saves.message)
	await wait(20)
	check(boat.deck._gunners.size() == 1 and boat.deck._gunners[0].get_meta("mate", "") == folk[0].id, "it is your own hand who stands at the gun")
	folk[0]._set_aboard(false)
	player.hands_at = -1
	check(player.hands() == 0 and not player.order_broadside(), "nobody aboard: nobody fires")
	folk[0].join_crew()
	player.hands_at = -1

	# the navigator's skill goes with them
	var nav: Node3D = folk[2]
	nav.navigation = 0.8
	player.coins = 1000000
	nav.memory.remember("saved_me", "player", 40)
	var box: Node = get_first_node_in_group("dialogue_box")
	check(box.hire(nav).ok and nav.following and nav.visible and is_equal_approx(player.navigator_skill, 0.8), "a hired navigator walks with you")
	errands._leave_crew(nav, "Bye.", "left")
	check(player.navigator_skill == 0.0, "gone, and the skill with them")
	box.hire(nav)
	nav.knocked_out = true
	nav.kill("nobody")
	check(player.navigator_skill == 0.0 and not nav.id in player.crew, "dead: the same")
	player.crew.append_array(["x1", "x2"])
	folk[3].navigation = 0.5
	check(not box.hire(folk[3]).ok, "a full boat takes no navigator either")
	player.crew = [folk[0].id, folk[1].id]

	# struck down aboard another ship: carried home
	folk[0]._set_aboard(false)
	folk[0].knocked_out = true
	errands.crew_carried([folk[0]])
	check(folk[0].aboard and not folk[0].knocked_out and folk[0].health.current < folk[0].health.maximum and folk[0].id in player.crew, "the fallen are carried back aboard, hurt")

	# one who waits ashore is still yours after a save
	folk[1].following = false
	saves.save_game()
	saves.load_game()
	await wait(20)
	check(player.crew.size() == 2 and errands.crew_mates().size() == 2, "both are there after a save and a load (%d of %d)" % [errands.crew_mates().size(), player.crew.size()])

	# the list
	var pause: Node = root.get_node("Pause")
	pause.toggle() if pause.has_method("toggle") else null
	pause._page("character")
	await process_frame
	var words := ""
	for l: Node in pause.find_children("*", "Label", true, false):
		words += l.text + "\n"
	check(words.contains("2 / 4") and folk[0].real_name in words and folk[1].real_name in words, "the Character page lists them")
	paused = false
