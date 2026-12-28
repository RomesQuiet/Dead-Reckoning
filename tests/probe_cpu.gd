extends "res://tests/test_base.gd"
## NOT headless: what one frame costs the PROCESSOR in the biggest town (or WHERE=start): the frame's time with one thing after
## the other switched off. PRESET=low WIN=1280x720 POPULATION_MAX=300000 Godot --path . --script tests/probe_cpu.gd (hidden.ps1)

var base := 0.0


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _ms(frames := 45) -> float:
	for k in 8:
		await process_frame
	var a: Array = []
	var t := Time.get_ticks_usec()
	for k in frames:
		await process_frame
		var n := Time.get_ticks_usec()
		a.append((n - t) / 1000.0)
		t = n
	a.sort()
	var sum := 0.0
	for k in range(frames / 10, frames * 9 / 10):
		sum += a[k]
	return sum / (frames * 9 / 10 - frames / 10)


var rows: Array = []


func _off(name: String, off: Callable, on: Callable) -> void:
	var before := await _ms(25)
	off.call()
	var ms := await _ms()
	on.call()
	var after := await _ms(25)
	rows.append([(before + after) * 0.5 - ms, name])
	print("PART %6.2f ms  %s" % rows[-1])


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var s: Node = root.get_node("Settings")
	var preset := OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "low"
	for k: String in s.PRESETS[preset]:
		s.values[k] = s.PRESETS[preset][k]
	s.apply()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var w := OS.get_environment("WIN").split("x") if OS.get_environment("WIN") != "" else PackedStringArray(["1280", "720"])
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(int(w[0]), int(w[1]))
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	if OS.get_environment("WHERE") != "start":
		var best: Dictionary = {}
		for isl: Dictionary in gen.world.islands:
			for t: Dictionary in isl.towns:
				if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
					best = t
		player.global_position = Vector3(best.pos[0], float(best.height) + 1.0, best.pos[1])
		gen.terrain.stand_on(Vector2(best.pos[0], best.pos[1]))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 42000:
		await process_frame
		paused = false
	print("CPU frame %.2f ms (%.0f fps), render cpu %.2f, gpu %.2f, draws %d, nodes %d" % [await _ms(150), 1000.0 / await _ms(60), RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()), RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	var stop := func(n: Node) -> Array:
		var was: int = n.process_mode
		return [func() -> void: n.process_mode = Node.PROCESS_MODE_DISABLED, func() -> void: n.process_mode = was]
	var hide := func(n: Node) -> Array: return [func() -> void: n.visible = false, func() -> void: n.visible = true]
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.is_physics_processing())
	print("awake people: ", folk.size())
	await _off("people: scripts", func() -> void: folk.map(func(n: Variant) -> void: if is_instance_valid(n): n.process_mode = Node.PROCESS_MODE_DISABLED), func() -> void: folk.map(func(n: Variant) -> void: if is_instance_valid(n): n.process_mode = Node.PROCESS_MODE_INHERIT))
	await _off("people: drawn", func() -> void: folk.map(func(n: Variant) -> void: if is_instance_valid(n): n.get_node("Model").visible = false), func() -> void: folk.map(func(n: Variant) -> void: if is_instance_valid(n): n.get_node("Model").visible = true))
	for n: Variant in root.get_children():
		if is_instance_valid(n) and n != self.root and n != main and n.get_script() and n.name != "SaveGame":
			var p: Array = stop.call(n)
			await _off("autoload " + n.name, p[0], p[1])
	for n: Variant in main.get_children():
		if not is_instance_valid(n) or n == player or n == gen:
			continue
		if n.get_script() or n.get_child_count() > 0:
			var p: Array = stop.call(n)
			await _off("main " + n.name, p[0], p[1])
	for n: Variant in gen.get_children():
		if is_instance_valid(n) and n.get_script() and not n.is_in_group("npc") and (n.is_processing() or n.is_physics_processing()):
			var p: Array = stop.call(n)
			await _off("world " + n.name + " script", p[0], p[1])
			if n is Node3D:
				p = hide.call(n)
				await _off("world " + n.name + " drawn", p[0], p[1])
	await _off("world_gen itself", func() -> void: gen.set_process(false), func() -> void: gen.set_process(true))
	await _off("you", func() -> void: player.process_mode = Node.PROCESS_MODE_DISABLED, func() -> void: player.process_mode = Node.PROCESS_MODE_INHERIT)
	var hud: Node = main.get_node("HUD")
	await _off("HUD drawn", func() -> void: hud.visible = false, func() -> void: hud.visible = true)
	var sun: DirectionalLight3D = main.get_node("Sun")
	var had := sun.shadow_enabled
	await _off("shadow", func() -> void: sun.shadow_enabled = false, func() -> void: sun.shadow_enabled = had)
	await _off("physics steps", func() -> void: PhysicsServer3D.set_active(false), func() -> void: PhysicsServer3D.set_active(true))
	await _off("3D altogether", func() -> void: root.disable_3d = true, func() -> void: root.disable_3d = false)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in rows:
		if absf(r[0]) > 0.07:
			print("COST %6.2f ms  %s" % r)
	check(true, "x")
