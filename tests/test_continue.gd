extends "res://tests/test_base.gd"
## Continue (the title screen's way into a save) makes the people ONCE, and they end up exactly as a load that makes
## them again from the seed (F9) leaves them. The real game scene.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _people(gen: Node) -> String:
	return var_to_str([gen.population.CrowdState(), gen.population.SaveState({}, []), gen.population.Count, gen.population.KnownCount])


func run() -> void:
	var saves: Node = root.get_node("SaveGame")
	var world: Node = root.get_node("World")
	var gen: Node = main.get_node("Generated")
	await wait(60)
	var made := _people(gen)
	gen.live()  # (the first beat only sets the clock)
	world.clock.minutes += 4 * 1440.0  # days pass: people earn, eat and move, so the save differs from the seed
	gen.live()
	player.coins = 777
	var path: String = saves.slot_dir + "continue.json"
	saves.save_game(path)
	check(made != _people(gen), "four days changed the people")

	main.free()
	await wait(2)
	saves.continue_after_load = true  # as main_menu.continue_game does
	saves.ready_world(path)
	main = load(scene_path).instantiate()
	root.add_child(main)  # the world is built here, in one go
	saves.continue_after_load = false
	gen = main.get_node("Generated")
	saves.load_game(path)
	var continued := _people(gen)
	check(gen.people_builds == 1, "Continue made the people once (%d)" % gen.people_builds)
	check(main.get_node("Player").coins == 777, "and loaded you")

	player = main.get_node("Player")
	await wait(30)
	saves.load_game(path)  # mid-game: people have lived on, so they are made again
	check(gen.people_builds == 2, "a load in the middle of play makes them again (%d)" % gen.people_builds)
	check(_people(gen) == continued, "both ways give the same people")

	main.free()
	await wait(2)
	saves.continue_after_load = true  # the whole path, through SaveGame's own _process
	saves.continue_path = path
	saves.ready_world(path)
	main = load(scene_path).instantiate()
	root.add_child(main)
	await wait(30)
	check(not saves.continue_after_load and main.get_node("Player").coins == 777, "the title screen's Continue loads the save")
	check(main.get_node("Generated").people_builds == 1, "and still makes the people once")
