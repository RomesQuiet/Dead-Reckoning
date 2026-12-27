extends "res://tests/test_base.gd"
## Headless: a stopwatch round the world's own errands (heartbeat steps, land, raids, ship lists, crowd): median and worst of
## each, so a single hiccup gets a name. WHERE=city = the biggest town. POPULATION_MAX=1000000 for the real thing.
## Godot --headless --path . --script tests/probe_parts.gd

var gen: Node
var got := {}
var gc: RefCounted = load("res://src/bridge/LivingBridge.cs").new()


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _t(name: String, what: Callable, times := 12) -> void:
	for k in times:
		var g: float = gc.Gc()[3]
		var t := Time.get_ticks_usec()
		what.call()
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		got.get_or_add(name, []).append(ms)
		if gc.Gc()[3] - g > 1.0:
			print("STOP in %s: %.1f of %.1f ms were .NET clearing memory" % [name, gc.Gc()[3] - g, ms])
		await wait(2)


func run() -> void:
	gen = main.get_node("Generated")
	if OS.get_environment("WHERE") == "city":
		var best: Dictionary = {}
		for isl: Dictionary in gen.world.islands:
			for t: Dictionary in isl.get("towns", []):
				if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
					best = t
		var p := Vector2(best.pos[0], best.pos[1])
		player.global_position = Vector3(p.x, gen.terrain.terrain.height(p.x, p.y) + 1.5, p.y)
		gen.terrain.stream_around(p, 999)
	await wait(500)
	gen.population.Tidy()  # (as the loading screen does)
	await wait(200)
	var world: Node = root.get_node("World")
	var names := ["ledger", "factions", "order", "moves", "people", "market", "crowd"]
	gen.set_process(false)  # (it takes steps of its own, and every label is one off)
	for round in 9:
		if round >= 6:  # midnight, as it comes in play
			world.clock.minutes = floorf(world.clock.minutes / 1440.0) * 1440.0 + 1434.0
			gen.live()
			await wait(90)  # (the people's own thread is done by then, as it is in play)
		world.clock.minutes += 10.0
		gen.finish_live()
		gen.live(true)
		var i := 0
		while not gen._living_steps.is_empty():
			while not gen.order.DayDone:
				await process_frame
			var step: Callable = gen._living_steps.pop_front()
			var what := str(step.get_method())
			var n: String = "heart " + ("the day's news" if what == "_live_day" else (names[i] if i < names.size() else "group")) + (" (midnight %d)" % (round - 5) if round >= 6 else "")
			i += int(what != "_live_day")
			await _t(n, step, 1)
		await wait(30)
	gen.set_process(true)
	var here: Vector3 = player.global_position
	await _t("stream people", func() -> void: gen._stream_people(here))
	await _t("sync ships", func() -> void: gen._sync_ships(here))
	await _t("flags", func() -> void: gen._fly_flags(player))
	await _t("known", func() -> void: gen.refresh_known())
	var land: Node = gen.get_node("Land")
	await _t("land thefts", func() -> void: land.thefts.tick(player))
	await _t("land near", func() -> void: land._near(Vector2(here.x, here.z)))
	await _t("land remark", func() -> void:
		land._last_word = -100000
		land._count += 6
		land._remark(player), 30)
	await _t("land outings", func() -> void:
		land._count += 1
		land._outing_day.clear()
		land._outings(player), 30)
	var raids: Node = gen.get_node("OrderShips/Raids")
	await _t("raids moored", func() -> void: raids.moored(here, 5000.0))
	await _t("raids land", func() -> void: raids.land(here))
	await _t("raids fight", func() -> void: raids.fight(player))
	for k in 3:
		await _t("raids away %d" % (k + 1), func() -> void: raids.away(5 + k, here), 1)
	for name: String in got:
		var a: Array = got[name]
		a.sort()
		print("PART %-28s median %7.2f  worst %7.2f ms (%d)" % [name, a[a.size() / 2], a[-1], a.size()])
	print("GROUPS npc ", get_nodes_in_group("npc").size(), " awake ", get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.is_physics_processing()).size())
