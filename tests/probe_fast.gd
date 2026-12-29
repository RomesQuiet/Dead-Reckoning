extends "res://tests/test_base.gd"
## Smoothness of fast-forward at sea: at each speed, 15 real seconds past the same islands; frame times and how fast time
## really ran. Through hidden.ps1: POPULATION_MAX=1000000 MINE=1 Godot --path . --resolution 1920x1080 --script tests/probe_fast.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var settings: Node = root.get_node("Settings")
	if OS.has_environment("MINE"):
		var mine: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		settings.path = "user://probe_settings.json"
		for k: String in mine:
			if settings.values.has(k):
				settings.values[k] = mine[k]
	settings.values.vsync = "off"
	settings.apply()
	settings.apply_scene()
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var hurry: Node = root.get_node("Errands").hurry
	await wait(120)
	boat.moored = false
	player.god = true
	player.global_position = boat.global_position + Vector3(0, 1, 0)
	player._toggle_boat(boat)
	var home := Vector2(boat.global_position.x, boat.global_position.z)
	var near: Array = gen.world.islands.filter(func(i: Dictionary) -> bool: return home.distance_to(Vector2(i.pos[0], i.pos[1])) > 3000.0)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return home.distance_to(Vector2(a.pos[0], a.pos[1])) < home.distance_to(Vector2(b.pos[0], b.pos[1])))
	var isl: Dictionary = near[0]
	var mid := Vector2(isl.pos[0], isl.pos[1])
	var back := (home - mid).normalized()
	var beside := mid + back.orthogonal() * (float(isl.radius) + 120.0)  # pass along its coast: towns and ground must come in
	var from := beside + back * 2500.0
	print("island %s radius %.0f" % [isl.name, float(isl.radius)])
	Input.action_press("move_forward")
	if OS.has_environment("AHEAD"):  # (game minutes to put the clock forward)
		root.get_node("World").clock.minutes += float(OS.get_environment("AHEAD"))
	for step in [-1, 0]:
		hurry.set_step(-1)
		boat.global_position = Vector3(from.x, -0.3, from.y)
		boat.look_at(Vector3(beside.x, -0.3, beside.y), Vector3.UP)
		boat._speed = 9.0
		if not boat.has_meta("sound"):
			boat.set_meta("sound", boat.hull)
		boat.hull = boat.get_meta("sound")  # (damage from the run before must not sink her in this one)
		await create_timer(6.0, true, false, true).timeout
		hurry.set_step(step)
		var Spans: GDScript = load("res://src/sim/spans.gd")
		Spans.on = OS.has_environment("HUNT")
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		var ticked := Engine.get_physics_frames()
		for kind: String in OS.get_environment("OFF").split(",", false):  # (to see what costs)
			if kind == "particles":
				for p: Node in root.find_children("*", "GPUParticles3D", true, false):
					p.visible = false
					p.process_mode = Node.PROCESS_MODE_DISABLED
			else:
				for n: Node in root.find_children(kind, "", true, false):
					n.process_mode = Node.PROCESS_MODE_DISABLED
		var kids := 0
		if OS.has_environment("WHO"):
			for held in 900:
				await process_frame
			for i in 300:
				await process_frame
				_tick(root)
			var keys := _t.keys()
			keys.sort_custom(func(a, b): return _t[a] > _t[b])
			for k: String in keys.slice(0, 14):
				print("WHO %-40s %.2f ms a frame, worst %.0f ms, %d nodes" % [k, _t[k] / 1000.0 / 300, _m[k] / 1000.0, _n[k]])
			break
		var frames: Array = []
		var game := 0.0
		var real := 0.0
		var last := Time.get_ticks_usec()
		while real < 15.0:
			await process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) / 1000.0
			last = now
			frames.append(ms)
			if Spans.on:
				var n_now := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
				if ms > 40.0:
					print("SLOW t=%.1f %.0f ms (process %.0f, physics %.0f) nodes %+d, gpu %.0f draw %.0f, steps %d | %s" % [real, ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, n_now - kids, RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()), Engine.get_physics_frames() - ticked, ", ".join(Spans.frame)])
				kids = n_now
				Spans.frame.clear()
			ticked = Engine.get_physics_frames()
			real += ms / 1000.0
			game += root.get_process_delta_time()
			if step >= 0 and Engine.time_scale < hurry.STEPS[step] and not _fell:
				_fell = true
				var box := get_first_node_in_group("dialogue_box")
				print("FELL at ", real, " aboard ", player._boat != null, " paused ", paused, " hull ", boat.get("hull"), " sinking ", boat.get("sinking"), " health ", player.get("health"), " after you ", get_nodes_in_group("order_ship").filter(func(s): return s.engaged()).map(func(s): return int(s.global_position.distance_to(boat.global_position))), " ground ", gen.terrain.terrain.height(boat.global_position.x, boat.global_position.z))
		frames.sort()
		var n := frames.size()
		print("x%d: %.0f fps, 99%% under %.0f ms, worst %.0f ms, %d frames over 50 ms; time really ran x%.0f; way %.0f m" % [int(hurry.STEPS[step]) if step >= 0 else 1, n / real, frames[int(n * 0.99)], frames[n - 1],
				frames.filter(func(f: float) -> bool: return f > 50.0).size(), game / real, Vector2(boat.global_position.x, boat.global_position.z).distance_to(from)])
	hurry.set_step(-1)
	var after := 0.0
	var worst := 0.0
	var since := Time.get_ticks_usec()
	while after < 6.0:
		await process_frame
		var took := (Time.get_ticks_usec() - since) / 1000.0
		since = Time.get_ticks_usec()
		after += took / 1000.0
		worst = maxf(worst, took)
	print("slowing down again: worst frame %.0f ms, townspeople owed %.0f hours" % [worst, gen._folk_owed])




var _fell := false
var _p := {}
var _f := {}
var _t := {}
var _m := {}
var _n := {}


## Stopwatch per script (as probe_perf_who.gd), at the speed time really runs.
func _tick(n: Node) -> void:
	for c in n.get_children():
		_tick(c)
	var s: Script = n.get_script()
	if s == null:
		return
	if n.is_physics_processing() and n.has_method("_physics_process"):
		n.set_physics_process(false)
		_f[n] = true
	if n.is_processing() and n.has_method("_process"):
		n.set_process(false)
		_p[n] = true
	if not n.is_inside_tree() or not n.can_process():
		return
	var delta := root.get_process_delta_time()
	for way: Array in [[_f, " physics", "_physics_process"], [_p, " process", "_process"]]:
		if way[0].has(n):
			var key: String = s.resource_path.get_file() + way[1]
			var t := Time.get_ticks_usec()
			n.call(way[2], delta)
			var took := Time.get_ticks_usec() - t
			_t[key] = _t.get(key, 0) + took
			_m[key] = maxi(_m.get(key, 0), took)
			if not _n.has(key + str(n.get_instance_id())):
				_n[key + str(n.get_instance_id())] = true
				_n[key] = _n.get(key, 0) + 1
