extends "res://tests/test_base.gd"
## M1.2 sim core: clock, seeded routines (same seed = same day), needs, characters following routines.

const Routine := preload("res://src/sim/routine.gd")
const WorldClock := preload("res://src/sim/world_clock.gd")
const Data := preload("res://src/sim/data.gd")


func run() -> void:
	var world: Node = root.get_node("World")
	var mira: Node = main.get_node("Mira")

	# 1. Clock.
	var c := WorldClock.new(1, 23.5, 1.0)
	c.advance(60.0)  # 60 real s * 1 game min/s = 1 game hour
	check(c.day() == 2 and absf(c.hour() - 0.5) < 0.01 and c.is_night(), "clock rolls past midnight into day 2 (%s)" % c.text())

	# 2. Routine slots (wrap past midnight, meals before work).
	var routine: Array = Data.load_json("res://data/npcs/mira.json").routine
	check(Routine.slot(routine, 23.0).doing == "sleep" and Routine.slot(routine, 3.0).doing == "sleep", "night slot wraps past midnight")
	check(Routine.slot(routine, 12.5).doing == "eat" and Routine.slot(routine, 9.0).doing == "work", "meal slot wins over work")
	check(Routine.slot(routine, 5.9, 30).doing == "sleep" and Routine.slot(routine, 5.9, -30).doing == "work", "jitter shifts the schedule (sleeps in / gets up early)")

	# 3. Needs.
	var n := Routine.tick_needs({"hunger": 0.5, "rest": 0.5}, "work", 2.0)
	check(n.hunger > 0.5 and n.rest > 0.5, "working makes you hungry and tired")
	n = Routine.tick_needs(n, "eat", 1.0)
	check(n.hunger < 0.5, "eating lowers hunger")
	n = Routine.tick_needs({"hunger": 0.0, "rest": 0.9}, "sleep", 8.0)
	check(n.rest < 0.1, "a night's sleep restores rest")

	# 4. Determinism: 3 characters, 3 days, headless.
	var days_a := []
	var days_b := []
	var days_c := []
	for id in ["mira", "rook", "tess"]:
		var r: Array = Data.load_json("res://data/npcs/%s.json" % id).routine
		days_a.append(Routine.simulate(r, 111, id, 0.0, 72, 30))
		days_b.append(Routine.simulate(r, 111, id, 0.0, 72, 30))
		days_c.append(Routine.simulate(r, 222, id, 0.0, 72, 30))
	check(days_a == days_b, "same seed -> identical 3 days for Mira, Rook and Tess")
	check(days_a != days_c, "different seed -> a different 3 days")
	var did := {}
	for entry: Dictionary in days_a[2]:
		did[entry.doing] = true
	check(did.has("sleep") and did.has("work") and did.has("eat") and did.has("chat"), "Tess sleeps, works, eats and chats over a day %s" % str(did.keys()))

	# 5. In the world: at night Mira walks home to bed (and stays on the ground the whole way).
	await remove_npcs(["Mira"])
	player.global_position = Vector3(20, 0, 20)  # out of her way
	world.clock.minutes = 22.0 * 60.0  # 22:00, day 1
	var bed := Vector3(-16, mira.global_position.y, -4)
	var lowest := 99.0
	for i in 40:  # up to 20 s
		await wait(30)
		lowest = minf(lowest, mira.global_position.y)
		if mira.global_position.distance_to(bed) < 1.5:
			break
	check(mira.doing == "sleep" and Vector2(mira.global_position.x - bed.x, mira.global_position.z - bed.z).length() < 1.5,
		"at 22:00 Mira walks home to sleep (%.1f from bed)" % Vector2(mira.global_position.x - bed.x, mira.global_position.z - bed.z).length())
	check(lowest > -0.2 and mira.is_on_floor(), "she walks on the ground the whole way (lowest y %.2f)" % lowest)
	world.clock.minutes = 9.0 * 60.0
	await wait(4 * 30)
	check(mira.doing == "work", "at 09:00 she goes back to work")

	# 6. Saves keep the time and needs.
	mira.needs = {"hunger": 0.77, "rest": 0.33}
	world.clock.minutes = 2000.0
	var saves: Node = root.get_node("SaveGame")
	saves.save_game("user://test_sim.json")
	world.clock.minutes = 100.0
	mira.needs = {"hunger": 0.0, "rest": 0.0}
	saves.load_game("user://test_sim.json")
	check(world.clock.minutes == 2000.0 and absf(mira.needs.hunger - 0.77) < 0.001, "save/load keeps the clock and needs")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_sim.json"))
