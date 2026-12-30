extends "res://tests/test_base.gd"
## Headless: long frames while time runs 50 and 75 times, in real weather, over open sea and past islands: when, how long, and
## which part of the game (src/sim/spans.gd). SPEED=3|4 (which of hurry.STEPS), REAL=seconds, POPULATION_MAX=1000000.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var hurry: Node = root.get_node("Errands").hurry
	var Spans: GDScript = load("res://src/sim/spans.gd")
	await wait(60)
	boat.moored = false
	player.god = true
	player.global_position = boat.global_position + Vector3(0, 1, 0)
	player._toggle_boat(boat)
	hurry.careful = false
	Input.action_press("move_forward")
	var crews := root.get_node("Errands").mates as Node
	var step := int(OS.get_environment("SPEED")) if OS.has_environment("SPEED") else 4
	var aim := 0.0
	boat.global_position = Vector3(0, -0.3, -9000)
	while crews.coast(boat.global_position) < 3000.0:
		boat.global_position.x += 900.0
	hurry.set_step(step)
	Spans.on = true
	var real := 0.0
	var last := Time.get_ticks_usec()
	var from := boat.global_position
	var way := 0.0
	var t0: float = root.get_node("World").clock.minutes
	var slow: Array = []
	var frames: Array = []
	var until := float(OS.get_environment("REAL")) if OS.has_environment("REAL") else 30.0
	while real < until:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		real += ms / 1000.0
		frames.append(ms)
		if ms > 60.0:
			slow.append("%.1f s: %.0f ms (process %.0f, physics %.0f), coast %.0f m | %s" % [real, ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, crews.coast(boat.global_position), ", ".join(Spans.frame)])
		Spans.frame.clear()
		way += boat.global_position.distance_to(from)
		from = boat.global_position
		boat.hull = boat.stats.hull
		var wind: Vector2 = root.get_node("World").wind.normalized().rotated(aim)
		if wind.length() > 0.5 and absf(boat.forward_2d().angle_to(wind)) > 0.6:  # (before the wind, where she is fast)
			boat.look_at(boat.global_position + Vector3(wind.x, 0, wind.y) * 100.0, Vector3.UP)
		boat.trim = 0.1
		if not hurry.on and player._boat:
			hurry.set_step(step)
		if crews.coast(boat.global_position) < 500.0 or absf(from.x) > 80000.0 or absf(from.z) > 80000.0:  # (a helmsman: away from there)
			aim = wrapf(aim + 0.5, -1.0, 1.0)
			boat.global_position.y = -0.3
			var isl: Dictionary = gen.world.islands[0]
			for i: Dictionary in gen.world.islands:
				if Vector2(i.pos[0], i.pos[1]).distance_to(Vector2(from.x, from.z)) < Vector2(isl.pos[0], isl.pos[1]).distance_to(Vector2(from.x, from.z)):
					isl = i
			var out := Vector2(from.x - isl.pos[0], from.z - isl.pos[1]).normalized().rotated(0.8) if absf(from.x) < 80000.0 and absf(from.z) < 80000.0 else -Vector2(from.x, from.z).normalized()
			boat.look_at(boat.global_position + Vector3(out.x, 0, out.y) * 100.0, Vector3.UP)
	frames.sort()
	print("x%d: %d frames, 99%% under %.0f ms, worst %.0f ms, %d over 60 ms; sailed %.1f km, %.0f game minutes" % [int(hurry.STEPS[step]), frames.size(), frames[int(frames.size() * 0.99)], frames[-1], slow.size(), way / 1000.0, root.get_node("World").clock.minutes - t0])
	for l: String in slow.slice(0, 30):
		print("SLOW ", l.left(420))
