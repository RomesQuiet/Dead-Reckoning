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
	var mates: Node = errands.mates
	await wait(40)
	check(folk[0].visible and folk[0].global_position.distance_to(boat.global_position) < 5.0 and folk[0]._rig != null, "your hand stands on deck as themselves")
	check(player.talk_candidates() == [folk[0]], "and is who you can talk to at sea")
	var box0: Node = get_first_node_in_group("dialogue_box")
	box0.open(folk[0])
	var texts: Array = box0._choices.map(func(c: Dictionary) -> String: return c.text)
	print("at sea: ", texts)
	check("How are you holding up?" in texts and "I have a job for you aboard." in texts and not "Leave my crew." in texts, "ship's business to talk about")
	box0.close()
	check(mates.heard(folk[0], "Man the guns!").get("ok", false) and mates.book(folk[0].id).post == "guns" and mates.heard(folk[0], "nice weather").is_empty(), "an order in plain words gives a post")
	for post: String in mates.rules.posts:
		mates.order(folk[0], post)
		mates.tick(player)
		check(mates.posted(post) == 1 and boat.deck.clamp_to_deck(mates._posts[folk[0]][0]).distance_to(mates._posts[folk[0]][0]) < 0.3, "post \"%s\": a place on the deck %s" % [post, mates._posts[folk[0]][0]])

	# food at sea, wages
	player.stores = 1.0
	mates.eat(720.0)
	check(is_equal_approx(player.stores, 0.5), "half a day, half a ration")
	player.bag = {}
	mates.order(folk[0], "")
	mates.tick(player)
	var mood: float = mates.mood(folk[0])
	mates.eat(1440.0)
	mates.eat(1440.0)
	check(player.stores == 0.0 and mates.mood(folk[0]) < mood - 5.0, "hungry, they hold it against you (%.0f -> %.0f)" % [mood, mates.mood(folk[0])])
	mates.order(folk[0], "fish") if mates.mood(folk[0]) > -12.0 else mates.book(folk[0].id).set("post", "fish")
	mates.tick(player)
	mates.eat(720.0)
	check(player.stores > 0.0, "a line over the side feeds one and more")
	var pay: int = mates.wage(folk[0])
	player.coins = 10000
	mates.book(folk[0].id).at -= 1440.0
	mates.pay_day(player)
	check(player.coins == 10000 - pay and pay >= 200, "a day's pay (%d)" % pay)
	player.coins = 0
	mates.book(folk[0].id).at -= 1440.0
	mates.pay_day(player)
	check(mates.owed() == pay and mates.how(folk[0]).contains(str(pay)), "no money: you owe it, and they say so")
	mates.book(folk[0].id).owed = 0
	mates.book(folk[0].id).post = "guns"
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
	var hired: Dictionary = box.hire(nav)
	check(hired.ok and nav.following and not nav.aboard and is_equal_approx(player.navigator_skill, 0.8), "a hired navigator walks with you")
	errands._leave_crew(nav, "Bye.", "left")
	check(player.navigator_skill == 0.0, "gone, and the skill with them")
	box.hire(nav)
	nav.kill("nobody")
	check(player.navigator_skill == 0.0 and not nav.id in player.crew, "dead: the same")
	player.crew.append_array(["x1", "x2"])
	folk[3].navigation = 0.5
	check(not box.hire(folk[3]).ok, "a full boat takes no navigator either")
	player.crew = [folk[0].id, folk[1].id]

	# given in aboard another ship: they come home with you, as hurt as they are
	folk[0]._set_aboard(false)
	folk[0].health.current = 7
	folk[0].give_up(null)
	check(folk[0].given_up, "one of yours has given in")
	errands.crew_carried([folk[0]])
	check(folk[0].aboard and not folk[0].out_of_it() and folk[0].health.current == 7 and folk[0].id in player.crew, "helped back aboard, and no healthier for it")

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
