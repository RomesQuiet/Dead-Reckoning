extends "res://tests/test_base.gd"
## NOT headless: finds the stutters (2026-12-17, developer: "many second stutter from seconds to seconds").
## Plays 70 s in the real game (standing, then walking) and prints every frame over 60 ms with what took the time.
## POPULATION_MAX=1000000 Godot --path . --script tests/probe_hitch.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await wait(300)  # (let the first loading settle)
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var hitches := 0
	while Time.get_ticks_msec() - t0 < 70000:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		var s := (Time.get_ticks_msec() - t0) / 1000.0
		if s > 35.0:  # walk the second half
			player.velocity = Vector3(3, 0, 0)
			Input.action_press("move_right")
		if ms > 60.0:
			hitches += 1
			print("HITCH %5.1f s  %6.0f ms | render cpu %.0f gpu %.0f | objects %d | static MB %.0f | process %.0f physics %.0f | nodes %d | game min %.0f" % [s, ms, RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()), RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT), root.get_node("World").clock.minutes])
	Input.action_release("move_right")
	print("HITCHES: %d in 70 s" % hitches)
