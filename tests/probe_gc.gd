extends "res://tests/test_base.gd"
## Headless: every time .NET stops the game to clear up its memory, for a minute of play (25 s in the start town, then the
## biggest one): when, how long, which kind, how much rubbish there was since the last, and whether the many's day was being
## worked out just then. Rubbish comes from C# making objects every frame, worst of all Godot Dictionaries, Arrays and texts
## handed to it one by one (each has a finalizer): hand over bytes instead (csharp/Sim/Packed.cs), or `using var`.
## POPULATION_MAX=1000000 Godot --headless --path . --script tests/probe_gc.gd      (the real game has the million)
func _init() -> void:
	scene_path = "res://src/view/main.tscn"
func run() -> void:
	var gen: Node = main.get_node("Generated")
	var gc: RefCounted = load("res://src/bridge/LivingBridge.cs").new()
	print("loaded: pauses so far ", snappedf(gc.Gc()[3], 1.0), " ms, memory ", snappedf(gc.Gc()[4], 1.0), " MB, clean-ups ", gc.Gc()[0], "/", gc.Gc()[1], "/", gc.Gc()[2])
	gen._living_minutes = root.get_node("World").clock.minutes - 1.0  # (as the windowed game does behind its loading screen)
	gen.live(false)
	var t1 := Time.get_ticks_msec()
	gen.population.Tidy()
	print("tidied in ", Time.get_ticks_msec() - t1, " ms, memory ", snappedf(gc.Gc()[4], 1.0), " MB")
	var stops: Array = []
	var best: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.towns:
			if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
				best = t
	var t0 := Time.get_ticks_msec()
	var a: PackedFloat64Array = gc.Gc()
	var alloc: float = gc.Allocated()
	var moved := false
	var ticking := 0
	var frames := 0
	while Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		paused = false
		frames += 1
		ticking += int(gen.population.Busy)
		if not moved and Time.get_ticks_msec() - t0 > 25000:
			moved = true
			print("-- to the big town")
			player.global_position = Vector3(best.pos[0], float(best.height) + 1.0, best.pos[1])
			gen.terrain.stand_on(Vector2(best.pos[0], best.pos[1]))
		var b: PackedFloat64Array = gc.Gc()
		if b[0] != a[0]:
			stops.append(b[3] - a[3])
			var now: float = gc.Allocated()
			print("STOP %6.1f s  %5.1f ms  kind %s  rubbish since %.1f MB  memory %.0f MB  people's day %s" % [(Time.get_ticks_msec() - t0) / 1000.0, b[3] - a[3], "full" if b[2] != a[2] else ("middle" if b[1] != a[1] else "small"), (now - alloc) / 1048576.0, b[4], gen.population.Busy])
			alloc = now
		a = b
	print("day being worked out in ", 100 * ticking / frames, "% of frames")
	stops.sort()
	print("STOPS %d in a minute, together %.0f ms, the longest %s" % [stops.size(), stops.reduce(func(x: float, y: float) -> float: return x + y, 0.0), str(stops.slice(-6).map(func(x: float) -> float: return snappedf(x, 0.1)))])
	check(true, "x")
