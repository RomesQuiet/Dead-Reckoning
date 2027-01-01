extends "res://tests/test_base.gd"
## Cheat console (backtick key, debug builds): jump to any island, add coins, set time, join factions, shake the
## world... so the developer can see and test everything without playing through it.


func run() -> void:
	var c: Node = main.get_node("HUD/CheatConsole")
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	await wait(10)
	var pause_event := InputEventAction.new()
	pause_event.action = "console"
	pause_event.pressed = true
	c._input(pause_event)
	check(c.visible and paused, "the backtick key opens the console and pauses the world")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	c._input(esc)
	check(not c.visible and not paused, "Esc closes it")

	# Read-only commands don't mark the game.
	world.cheated = false
	var help: String = c.run("help; places; factions")
	check(help.contains("tp <place") and help.contains("navy") and not world.cheated, "help, places and factions just show things")
	var places: Array = gen.get_tree().get_first_node_in_group("map_screen").places
	check(c.run("places").split("\n").size() == places.size(), "places lists every island (%d)" % places.size())

	# Teleport.
	c.run("tp 3")
	var target: Dictionary = places[3]
	check(world.cheated and Vector2(player.global_position.x, player.global_position.z).distance_to(target.arrive) < 200.0 and target.id in world.visited, "tp 3 takes you to %s and discovers it" % target.name)
	await wait(30)
	check(player.is_on_floor() or player.global_position.y > -1.0, "...and you land on the ground (y=%.1f)" % player.global_position.y)
	var before: Vector3 = player.global_position
	c.run("tp next")
	check(player.global_position.distance_to(before) > 50.0, "tp next goes to the next island")
	var first_word: String = str(places[4].name).get_slice(" ", 0).to_lower()
	c.run("tp " + first_word)
	# (you come by ship since ADR-023: to the island's dock, which can lie further from the town than 200 m)
	check(Vector2(player.global_position.x, player.global_position.z).distance_to(places[4].center) < float(places[4].radius) + 150.0 and boat.moored and boat.global_position.distance_to(player.global_position) < 15.0, "tp by name works (%s): you stand by your ship at its dock" % first_word)
	c.run("tp 900 -400")
	check(absf(player.global_position.x - 900.0) < 1.0 and absf(player.global_position.z + 400.0) < 1.0, "tp x z goes to those coordinates")
	check(c.run("tp nowhere").begins_with("Where?"), "a bad place says so")
	c.run("reveal")
	check(places.all(func(p: Dictionary) -> bool: return p.id in world.visited), "reveal discovers every island")

	# Player and boat.
	player.coins = 0
	c.run("coins 500")
	check(player.coins == 500, "coins 500")
	player.health.take_damage(60)
	c.run("heal")
	check(player.health.current == player.health.maximum, "heal")
	c.run("god")
	var hp: int = player.health.current
	player.take_hit(50, Vector3.ZERO, 0.0)
	check(player.health.current == hp and player.god, "god mode: nothing hurts")
	c.run("god")
	boat.hull = 10.0
	c.run("repair; speed 2")
	check(boat.hull == boat.stats.hull and boat.cheat_speed == 2.0, "repair + speed 2")
	c.run("speed 1")

	# Time and the world.
	c.run("time 6; day 5")
	check(world.clock.day() == 5 and int(world.clock.hour()) == 6, "time 6; day 5 -> %s" % world.clock.text())
	var minutes: float = world.clock.minutes
	c.run("skip 2")
	check(world.clock.minutes >= minutes + 2880.0, "skip 2: two days pass (%s)" % world.clock.text())
	c.run("wind 90 0.5")
	check(world.wind_locked and world.wind.distance_to(Vector2(0, 0.5)) < 0.01, "wind 90 0.5 locks the wind")
	c.run("wind off")
	check(not world.wind_locked, "wind off")

	# Factions and islands.
	check(c.run("factions").contains("navy"), "factions lists them")
	c.run("rep navy 40")
	check(player.reputation.get("navy", 0.0) >= 40.0, "rep navy 40")
	c.run("join pirates")
	check(player.member_of.any(func(f: String) -> bool: return f.begins_with("pirates")), "join pirates (by kind)")
	var region: Dictionary = gen.ledger[places[3].id]
	c.run("famine 3")
	check(region.food == 0.0 and region.mood < 0.2, "famine 3 starves %s" % region.name)
	c.run("revolt 3")
	check(region.control == "rebels" and region.unrest, "revolt 3: the rebels hold it")

	# Navigation.
	c.run("navskill 0.9")
	check(player.navigator_skill == 0.9, "navskill 0.9")
	check(c.run("hazards 0.9").contains("x0.") and gen.hazards.cheat_skill == 0.9, "hazards 0.9 forces the danger level: %s" % c.run("hazards 0.9"))
	c.run("hazards off")
	check(gen.hazards.cheat_skill < 0.0, "hazards off")
	c.run("sailed 30000")
	check(player.sailed == 30000.0, "sailed 30000")

	# Phase 1.6 cheats.
	check(InputMap.action_get_events("console").any(func(e: InputEvent) -> bool: return e is InputEventKey and e.physical_keycode == KEY_F1), "F1 opens the console too (no backtick key on Portuguese keyboards)")
	player.bag = {}
	c.run("give club; give meal 3")
	check(player.bag.get("club") == 1 and player.bag.get("meal") == 3, "give club; give meal 3")
	check(c.run("give nonsense").begins_with("Items:"), "give lists the items when the name is wrong")
	c.run("bounty navy 250")
	check(player.bounty.get("navy") == 250.0, "bounty navy 250")
	c.run("bounty navy 0")
	check(not player.bounty.has("navy"), "bounty navy 0 clears it")
	check(c.run("house").begins_with("You own") and player.home != "", "house: you own the nearest house for sale")
	main.get_node("HUD/DialogueBox").close()

	# New world, unknown commands, and the flag is saved.
	var old_island: String = gen.world.islands[0].name
	c.run("seed 4242")
	check(world.world_seed == 4242 and gen.built_seed == 4242 and gen.world.islands[0].name != old_island and world.visited == ["start"], "seed 4242: a brand-new world")
	check(c.run("blah").begins_with("Unknown command"), "unknown commands are told so")
	var saves: Node = root.get_node("SaveGame")
	saves.save_game()
	world.cheated = false
	saves.load_game()
	check(world.cheated, "a game that used cheats stays marked [CHEATS] after save/load")
