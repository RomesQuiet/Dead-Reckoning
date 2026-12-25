extends "res://tests/test_base.gd"
## Headless: a fast voyage past the islands in the real game, every frame timed (2026-12-25 freezes). Prints frames over 100 ms.
## Drawing is not measured (nothing is drawn).
## POPULATION_MAX=1000000 Godot --headless --path . --script tests/probe_voyage.gd      (SECONDS=n, default 40; WHO=1 also names the script
## behind every call over 40 ms: the probe then calls each node's _process and _physics_process itself)


var _p := {}
var _f := {}


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(120)
	player.god = true
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	await wait(5)
	var isles: Array = main.get_node("Generated").world.islands
	var length := float(OS.get_environment("SECONDS")) if OS.has_environment("SECONDS") else 40.0
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var slow := 0
	var frames := 0
	var worst := 0.0
	var stop := -1
	var minutes: float = root.get_node("World").clock.minutes
	while Time.get_ticks_msec() - t0 < length * 1000.0:
		await process_frame
		if OS.has_environment("WHO"):
			_tick(root)
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		var s := (Time.get_ticks_msec() - t0) / 1000.0
		frames += 1
		worst = maxf(worst, ms)
		if ms > 100.0:
			slow += 1
			print("SLOW %5.1f s %6.0f ms (leg %d) physics %.0f process %.0f" % [s, ms, stop, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
		if int(s / 5.0) != stop:  # every 5 s: off the next island's coast, as fast travel would put you
			stop = int(s / 5.0)
			var isl: Dictionary = isles[(stop + 1) % isles.size()]
			boat.global_position = Vector3(isl.pos[0] + float(isl.radius) + 900.0, boat.global_position.y, isl.pos[1] - 300.0)
		boat.global_position.z += 0.7
		last = Time.get_ticks_usec()
	print("SAIL: %d frames, %d over 100 ms, worst %.0f ms, %.0f game minutes, hulls %d" % [frames, slow, worst, root.get_node("World").clock.minutes - minutes, get_nodes_in_group("hull").size()])


func _tick(n: Node) -> void:
	for c in n.get_children():
		_tick(c)
	if n == main or n.get_script() == null:
		return
	if n.is_physics_processing() and n.has_method("_physics_process"):
		n.set_physics_process(false)
		_f[n] = true
	if n.is_processing() and n.has_method("_process"):
		n.set_process(false)
		_p[n] = true
	for physics: bool in [true, false]:
		if not is_instance_valid(n) or not n.is_inside_tree() or not (_f if physics else _p).has(n):
			continue
		var what := str(n.get_script().resource_path.get_file()) + (" physics" if physics else " process")
		var t := Time.get_ticks_usec()
		if physics:
			n._physics_process(1.0 / 60.0)
		else:
			n._process(1.0 / 60.0)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		if ms > 40.0:
			print("SLOW CALL %s %.0f ms" % [what, ms])
