extends "res://tests/test_base.gd"
## NOT headless: what the player actually gets in the REAL game: loading time, frame times (standing, walking, in the
## biggest town) and, one at a time, what each part costs (shadows, resolution, people, sky, HUD...).
## POPULATION_MAX=1000000 Godot --path . --resolution 1280x720 --script tests/probe_fps.gd


class Clock extends Node:
	var frames: Array[float] = []
	var _last := 0

	func _process(_delta: float) -> void:
		var now := Time.get_ticks_usec()
		if _last > 0:
			frames.append((now - _last) / 1000.0)
		_last = now


var _clock := Clock.new()


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _measure(label: String, seconds: float = 6.0) -> void:
	root.get_node("Pause").close()  # (losing focus can open it)
	await create_timer(1.5).timeout  # settle
	_clock.frames.clear()
	var ticks := Engine.get_physics_frames()
	var proc := 0.0
	var phys := 0.0
	var gpu := 0.0
	var cpu_draw := 0.0
	var n := 0
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < int(seconds * 1000.0):
		await process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu_draw += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		n += 1
	var f := _clock.frames.duplicate()
	if f.is_empty():
		return
	f.sort()
	var total := 0.0
	for ms: float in f:
		total += ms
	print("FPS %-34s %5.1f fps | median %5.1f ms, worst 5%% %6.1f ms, worst %6.0f ms | process %5.1f, physics %5.1f, render cpu %5.1f, gpu %5.1f ms | %.1f ticks/frame | %dk tris, %d draws" % [
		label, 1000.0 * f.size() / total, f[f.size() / 2], f[int(f.size() * 0.95)], f[-1], proc * 1000.0 / n, phys * 1000.0 / n, cpu_draw / n, gpu / n,
		float(Engine.get_physics_frames() - ticks) / f.size(),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


func run() -> void:
	print("LOAD world ready after %.1f s (population cap %s)" % [Time.get_ticks_msec() / 1000.0, OS.get_environment("POPULATION_MAX")])
	var settings: Node = root.get_node("Settings")
	if OS.get_environment("PRESET") != "":  # PRESET=low|medium|high|ultra (never saved over the player's settings)
		settings.path = "user://probe_settings.json"
		settings.set_value("preset", OS.get_environment("PRESET"))
		settings.apply_scene()
		print("PRESET ", OS.get_environment("PRESET"))
	var gen: Node = main.get_node("Generated")
	settings.values.vsync = "off"  # measure the real cost, not the screen's 60 Hz
	settings.apply()
	if OS.get_environment("WIN") != "":  # WIN=1280x720: a window of that size, whatever the player's own settings say
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(int(OS.get_environment("WIN").get_slice("x", 0)), int(OS.get_environment("WIN").get_slice("x", 1))))
	root.add_child(_clock)
	await create_timer(4.0).timeout
	print("MEM %d MB static" % (OS.get_static_memory_usage() / 1048576))
	await _measure("start, standing")
	Input.action_press("move_forward")
	await _measure("start, walking")
	Input.action_release("move_forward")
	if OS.get_environment("QUICK") == "":  # QUICK=1: only the start town and the biggest town (~8 minutes)
		# What each part costs: switch one off, measure, switch it back.
		for q: String in ["off", "high", "ultra", "high"]:  # the water (2026-12-12): simulated ripples + the fine sea mesh
			settings.values.water = q
			await create_timer(3.0).timeout
			await _measure("water %s" % q)
		# The Forward+ extras one at a time (GPU side).
		var env: Environment = gen.get_node("Sky").get("_env")
		if env:
			for fx: String in ["ssao_enabled", "volumetric_fog_enabled", "glow_enabled", "sdfgi_enabled", "ssil_enabled", "ssr_enabled"]:
				if env.get(fx):
					env.set(fx, false)
					await _measure("no %s" % fx, 4.0)
					env.set(fx, true)
		for part: String in ["Grass", "Ambience", "WaterLife"]:
			var node3: Node = gen.get_node_or_null(part)
			if node3 and "visible" in node3:
				node3.visible = false
				await _measure("%s hidden" % part, 4.0)
				node3.visible = true
		for fxl: Node in get_nodes_in_group("post_fx"):
			fxl.visible = false
			await _measure("no post effects (shafts, vignette)", 4.0)
			fxl.visible = true
		settings.values.shadows = "off"
		settings.apply()
		await _measure("no shadows")
		settings.values.shadows = "high"
		settings.values.resolution_3d = "100%"
		settings.apply()
		await _measure("full Retina resolution")
		settings.values.resolution_3d = "auto"
		settings.apply()
		var hud: CanvasLayer = main.get_node("HUD")
		hud.visible = false
		await _measure("no HUD")
		hud.visible = true
		var people := get_nodes_in_group("npc")
		for p: Node in people:
			p.process_mode = Node.PROCESS_MODE_DISABLED
			p.visible = false
		await _measure("no people (%d hidden)" % people.size())
		for p: Node in people:
			p.process_mode = Node.PROCESS_MODE_INHERIT
			p.visible = true
		for part: String in ["Sky", "Terrain", "Traffic", "OrderShips", "Hazards"]:
			var node: Node = gen.get_node_or_null(part)
			if node:
				node.process_mode = Node.PROCESS_MODE_DISABLED
				await _measure("%s not updating" % part, 4.0)
				node.process_mode = Node.PROCESS_MODE_INHERIT
		gen.process_mode = Node.PROCESS_MODE_DISABLED
		await _measure("whole generated world frozen", 4.0)
		gen.process_mode = Node.PROCESS_MODE_INHERIT
		await _measure("start, standing (again: heat check)")
	var best: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.get("towns", []):
			if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
				best = t
	var p := Vector3(best.pos[0], 0.0, best.pos[1])
	var t0 := Time.get_ticks_msec()
	gen.terrain.stream_around(Vector2(p.x, p.z), 999)
	p.y = gen.terrain.terrain.height(p.x, p.z) + 1.5
	player.global_position = p
	print("LOAD jump to the biggest town (%d houses): %.1f s" % [int(best.houses), (Time.get_ticks_msec() - t0) / 1000.0])
	await create_timer(12.0).timeout
	await _measure("biggest town, standing", 8.0)
	Input.action_press("move_forward")
	await _measure("biggest town, walking", 8.0)
	Input.action_release("move_forward")
	if OS.get_environment("QUICK") != "":  # a town keeps streaming in for ~40 s after you arrive: measure once it has settled
		await create_timer(40.0).timeout
		await _measure("biggest town, settled", 8.0)
	if OS.get_environment("TOWN_PARTS") != "":  # what each new part costs in the town (art pass, 2026-12-14)
		var terr: Node = gen.get_node("Terrain")
		var groups := {"trees": "Flora_", "stones": "Stones_"}
		for g: String in groups:
			var hit: Array = terr.find_children(String(groups[g]) + "*", "MultiMeshInstance3D", true, false)
			for m: Node3D in hit:
				m.visible = false
			await _measure("town without %s (%d)" % [g, hit.size()], 6.0)
			for m: Node3D in hit:
				m.visible = true
		gen.get_node("Grass").visible = false
		await _measure("town without grass", 6.0)
		gen.get_node("Grass").visible = true
		var sun := main.get_node("Sun") as DirectionalLight3D
		sun.shadow_enabled = false
		await _measure("town without shadows", 6.0)
		sun.shadow_enabled = true
		gen.get_node("Doors").process_mode = Node.PROCESS_MODE_DISABLED
		await _measure("town without door swing", 6.0)
		gen.get_node("Doors").process_mode = Node.PROCESS_MODE_INHERIT
		await _measure("town again", 6.0)
	print("MEM %d MB static, %d MB video" % [OS.get_static_memory_usage() / 1048576, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576])
