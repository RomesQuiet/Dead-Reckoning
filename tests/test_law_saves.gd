extends "res://tests/test_base.gd"
## The second law check (docs/reports/2027-01-01_law_check.md): a save keeps the coins of the street's strangers, the clock of the world and the
## thief's name; a debt you collected never leaves the world; what your crew takes off the fallen is in their pocket.

var gen: Node
var errands: Node


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")
	super()


func run() -> void:
	await wait(60)
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	var world: Node = root.get_node("World")
	var saves: Node = root.get_node("SaveGame")
	player.god = true
	player.guide.over = true
	var here: Vector3 = player.global_position
	var home: String = gen.island_near(here)

	# --- strangers in the street, saved and loaded
	gen.population.Finish()
	var out := 0
	for row in gen.population.Count:
		if out >= 12:
			break
		if not gen._bg.has(row) and gen.population.Person(row).island != "":
			var n: Node3D = gen._spawn(row, here + Vector3(3.0 + out % 4, 0.3, 3.0 + out / 4))
			if n:
				gen._bg[row] = n
				out += 1
	var with_them := 0.0
	for n: Variant in gen._bg.values():
		with_them += n.coins
	check(out >= 8 and with_them > 500.0, "%d strangers stand about with %.0f coins" % [gen._bg.size(), with_them])
	gen._living_left = 1e12
	gen.get_node("Land").thefts.all.append({"what": "purse", "house": "", "island": home, "x": 0.0, "y": 0.0, "z": 0.0, "coins": 20, "minutes": world.clock.minutes, "at": 0.0, "owners": ["a"], "seen": [], "victim": "Ann", "state": "", "thief": "bg_3", "thief_name": "Tom Reed"})
	var before: float = gen.all_coins()
	var then: float = world.clock.minutes
	saves.save_game()
	world.clock.minutes -= 5000.0  # (an older game is running when the newer save is loaded)
	gen._living_minutes = world.clock.minutes
	saves.load_game()
	await wait(3)
	check(absf(gen.all_coins() - before) < 2.0, "saved and loaded: every coin still there (%+.1f)" % (gen.all_coins() - before))
	check(absf(gen._living_minutes - then) < 30.0, "the world's heartbeat goes on from the save (%.0f min off)" % (gen._living_minutes - then))
	var theft: Dictionary = gen.get_node("Land").thefts.all.back()
	check(theft.get("thief", "") == "bg_3" and theft.get("thief_name", "") == "Tom Reed", "the thief is still the thief")

	# --- a debt: less than was owed, and a giver who dies meanwhile
	gen._living_left = 1e12
	var giver: Node3D = main.get_node_or_null("Generated/StartMentor")
	check(giver != null, "somebody to ask for it")
	var ask := {"kind": "debt", "sum": 400, "amount": 400, "held": 30, "state": "collected", "giver_id": giver.id, "giver_name": giver.real_name, "target": "x", "target_name": "Jon", "hours": 72, "until": world.clock.minutes + 5000.0}
	player.asks[giver.id] = ask.duplicate()
	before = gen.all_coins()
	var purse: float = giver.coins
	errands._finish(giver)
	check(absf(gen.all_coins() - before) < 0.5 and giver.coins >= purse, "only 30 of 400 came in: not a coin lost (%+.1f), the giver is not poorer" % (gen.all_coins() - before))
	player.asks[giver.id] = ask.merged({"held": 300}, true)
	before = gen.all_coins()
	errands._fail(giver.id, "gone")
	check(absf(gen.all_coins() - before) < 0.5, "the giver is dead: the money went to their people (%+.1f)" % (gen.all_coins() - before))

	# --- the crew searches the fallen
	var command: Node = errands.command
	giver.coins = 50.0
	before = gen.all_coins()
	giver.coins += 100.0
	giver.set_meta("yours", 80)
	var mine: int = player.coins
	command._hand_in(giver)
	check(player.coins == mine + 80 and is_equal_approx(giver.coins, 70.0) and not giver.has_meta("yours"), "handed in: your share, and theirs stays theirs")
