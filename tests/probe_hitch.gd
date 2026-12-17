extends "res://tests/test_base.gd"
## NOT headless: finds the stutters (2026-12-17, developer: "many second stutter from seconds to seconds").
## Plays 70 s in the real game (standing, then walking) and prints every frame over 60 ms with what took the time.
## POPULATION_MAX=1000000 Godot --path . --script tests/probe_hitch.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	if OS.get_environment("WHERE") == "city":  # the biggest settlement (it streams for ~40 s after you arrive)
		var gen: Node = main.get_node("Generated")
		var best: Dictionary = {}
		for isl: Dictionary in gen.world.islands:
			for t: Dictionary in isl.get("towns", []):
				if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
					best = t
		var p := Vector3(best.pos[0], 0.0, best.pos[1])
		gen.terrain.stream_around(Vector2(p.x, p.z), 999)
		player.global_position = Vector3(p.x, gen.terrain.terrain.height(p.x, p.z) + 1.5, p.z)
		await wait(2400)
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
		if int(s * 10.0) % 20 == 0 and s > 35.0:
			var cam3 := root.get_viewport().get_camera_3d()
			print("WHERE %5.1f s player %s swimming %s camera y %.2f" % [s, player.global_position, player.swimming, cam3.global_position.y if cam3 else 0.0])
		if OS.has_environment("OCCLUDE") and s > 20.0 and s < 25.0 and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_MINIMIZED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)  # (is the 25 s stall a hidden window?)
		elif OS.has_environment("OCCLUDE") and s >= 25.0 and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		if ms > 60.0:
			hitches += 1
			var imp := main.get_node_or_null("Generated/Impostors")
			var rocks := main.find_child("FallRocks", true, false)
			print("STATE impostor busy %s queue %d, fallrocks %s, last bake %s, focused %s" % [imp._busy if imp else "-", imp._queue.size() if imp else -1, (rocks as Node3D).global_position if rocks else "none", imp.get_meta("last", "") if imp else "", DisplayServer.window_is_focused()])
			print("HITCH %5.1f s  %6.0f ms | render cpu %.0f gpu %.0f | objects %d | static MB %.0f | process %.0f physics %.0f | nodes %d | game min %.0f" % [s, ms, RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()), RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT), root.get_node("World").clock.minutes])
	Input.action_release("move_right")
	print("HITCHES: %d in 70 s" % hitches)
