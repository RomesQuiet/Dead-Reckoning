extends "res://tests/test_base.gd"
## Saving and loading in the REAL game world (generated island, boat, order): what you were is what you get back.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var sg: Node = root.get_node("SaveGame")
	await wait(60)
	var gen: Node = main.get_node("Generated")
	# -- the people: every known person comes back exactly (the fast binary file beside the save)
	gen.live()
	root.get_node("World").clock.minutes += 120.0
	gen.live()
	await wait(30)
	var before := _fingerprint(gen)
	check(before.known > 0, "there are known people to save (%d)" % before.known)
	check(sg.save_new() == "Saved" and FileAccess.file_exists(sg.latest_slot() + ".pop"), "the people go to a .pop file")
	var pop_path: String = sg.latest_slot()
	await wait(2)
	gen.live()
	root.get_node("World").clock.minutes += 300.0
	gen.live()
	await wait(30)
	check(_fingerprint(gen).hash != before.hash, "(the world moved on)")
	check(sg.load_game(pop_path) == "Loaded", "load it")
	await wait(5)
	var after := _fingerprint(gen)
	check(after.known == before.known and after.hash == before.hash, "the same people, purses, diaries and memories (%d known, %s vs %s)" % [after.known, str(after.hash), str(before.hash)])
	# -- on foot
	player.global_position += Vector3(3, 0, 2)
	await wait(5)
	player.coins = 4321
	player.xp = 77
	player.health.current = 55
	player.reputation["navy"] = -12.0
	player.bounty = {"navy": 5000}
	root.get_node("World").clock.minutes += 90.0
	var at: Vector3 = player.global_position
	var minutes: float = root.get_node("World").clock.minutes
	var bag: Dictionary = player.bag.duplicate(true)
	check(sg.save_new() == "Saved", "save in the real world")
	var path: String = sg.latest_slot()
	check(path != "" and FileAccess.file_exists(path + ".info"), "the save and its info file exist")
	# change everything
	player.global_position = at + Vector3(20, 0, 20)
	player.coins = 1
	player.xp = 0
	player.health.current = 10
	player.reputation.clear()
	player.bounty = {}
	root.get_node("World").clock.minutes += 500.0
	await wait(5)
	check(sg.load_game(path) == "Loaded", "load says Loaded")
	await wait(5)
	check(player.global_position.distance_to(at) < 1.0, "you are where you saved (%s vs %s)" % [str(player.global_position), str(at)])
	check(player.coins == 4321 and player.xp == 77 and int(player.health.current) == 55, "coins, xp, health are back")
	check(float(player.reputation.get("navy", 0.0)) == -12.0 and int(player.bounty.get("navy", 0)) == 5000, "reputation and bounty are back")
	check(absf(root.get_node("World").clock.minutes - minutes) < 3.0, "the clock is back (%.1f vs %.1f)" % [root.get_node("World").clock.minutes, minutes])
	check(player.bag == bag, "the bag is back")
	# -- afloat
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	await wait(3)
	player._toggle_boat()
	await wait(5)
	check(player._boat != null, "aboard")
	boat.cargo["grain"] = 7
	var boat_at: Vector3 = boat.global_position
	check(sg.save_new() == "Saved", "save aboard")
	var path2: String = sg.latest_slot()
	player._toggle_boat()
	boat.global_position += Vector3(30, 0, 0)
	boat.cargo.clear()
	await wait(5)
	check(sg.load_game(path2) == "Loaded", "load aboard")
	await wait(10)
	check(player._boat != null and boat.global_position.distance_to(boat_at) < 2.0, "back aboard, the boat where it was (%s vs %s)" % [str(boat.global_position), str(boat_at)])
	check(int(boat.cargo.get("grain", 0)) == 7, "the hold is back")
	# -- from the water to land and back: loading the first save while afloat
	check(sg.load_game(path) == "Loaded", "load the on-foot save while aboard")
	await wait(10)
	check(player._boat == null and player.global_position.distance_to(at) < 1.5, "you step off and stand where you saved on foot (boat %s, %s)" % [str(player._boat), str(player.global_position)])
	# -- two loads in a row, and a save list
	check(sg.list_saves().size() == 3, "all three saves are listed")
	check(sg.load_game(path2) == "Loaded" and sg.load_game(path) == "Loaded", "loading twice in a row works")


func _fingerprint(gen: Node) -> Dictionary:
	var pop: Object = gen.population
	pop.Finish()
	var h := 0
	var known := 0
	for i in pop.Count:
		if pop.IsKnown(i):
			known += 1
			var st: Dictionary = pop.Person(i).state
			h = hash([h, i, st.coins, st.life_log.size(), st.memory.size(), st.debts, st.goods, st.ate_day, st.role])
	return {"known": known, "hash": h}