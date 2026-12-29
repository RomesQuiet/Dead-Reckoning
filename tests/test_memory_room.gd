extends "res://tests/test_base.gd"
## .NET clears its memory behind menus and loading screens, not in play, and Godot's list of what C# was handed is big from the start
## (src/bridge/MemoryBridge.cs, 2026-12-29).


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var mem: RefCounted = load("res://src/bridge/MemoryBridge.cs").new()
	var gc: RefCounted = load("res://src/bridge/LivingBridge.cs").new()
	gen.population.Finish()
	var t := Time.get_ticks_usec()
	gen.population.Tidy()
	print("  Tidy with the list growing: %.0f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	check(mem.Tracked() >= 0, "the list is where we look for it (%d on it)" % mem.Tracked())
	var stops: float = gc.Gc()[0]
	var worst := 0.0
	var held: int = mem.Tracked()
	var d := {}
	for i in 60:
		d["k%d" % i] = {"a": i}
	for k in 1200:
		t = Time.get_ticks_usec()
		gen.population.LoadCrowd({"islands": {}, "extra": d})
		gc.Cycles()
		worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
	check(gc.Gc()[0] == stops, "no clean-up while there is room (%d MB filled, %d things handed over)" % [mem.Filled(), mem.Tracked() - held])
	print("  slowest hand-over %.1f ms" % worst)
	check(not mem.Look(false), "nothing to clear in the middle of play yet")
	var filled: float = mem.Filled()
	check(mem.Look(true) == (filled >= 48.0 or mem.Tracked() >= 60000), "behind a menu it clears when that is worth it")
