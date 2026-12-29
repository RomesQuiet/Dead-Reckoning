extends "res://tests/test_base.gd"
## What each step of the world's heartbeat costs, over some game days (2026-12-29). Headless. BEATS=n (30), STEP=game minutes (10).

func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await wait(60)
	gen.set_process(false)
	var clock: RefCounted = root.get_node("World").clock
	var beats := int(OS.get_environment("BEATS")) if OS.has_environment("BEATS") else 30
	var step := float(OS.get_environment("STEP")) if OS.has_environment("STEP") else 10.0
	var gc: RefCounted = load("res://src/bridge/LivingBridge.cs").new()
	var mem: RefCounted = load("res://src/bridge/MemoryBridge.cs").new()
	var by := {}
	for b in beats:
		clock.minutes += step
		gen.live(true)
		var line := ""
		var k := 0
		while not gen._living_steps.is_empty():
			if gen.order and not gen.order.DayDone:
				await process_frame
				continue
			var f: Callable = gen._living_steps[0]
			var g0: float = gc.Gc()[3]
			var n0: int = mem.Tracked()
			var t := Time.get_ticks_usec()
			gen._living_steps.pop_front().call()
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			var key: String = str(f.get_method()) + ("#%d" % k if k < 7 else ("" if gen._living_steps.size() > 3 else "-%d" % gen._living_steps.size()))
			by[key] = int(by.get(key, 0)) + mem.Tracked() - n0
			if ms > 6.0:
				line += "  %s#%d(%d left) %.1f (.NET %.1f, list %d)" % [f.get_method(), k, gen._living_steps.size(), ms, gc.Gc()[3] - g0, n0]
			k += 1
			await process_frame
		gen.population.Finish()
		print("BEAT %2d, day %.2f, %d ships at sea, %d steps, list %d:%s" % [b, clock.minutes / 1440.0, gen.shipments.size(), k, mem.Tracked(), line])
	print("BEAT handed over: ", by)
	check(true, "timed")
