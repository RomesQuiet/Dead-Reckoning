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
	world.wind_locked = true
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
	for step in [-1, 0, 2, 3, 4, 5]:
		hurry.set_step(-1)
		boat.global_position = Vector3(from.x, -0.3, from.y)
		boat.look_at(Vector3(beside.x, -0.3, beside.y), Vector3.UP)
		boat._speed = 9.0
		world.wind = (beside - from).normalized()
		await create_timer(6.0, true, false, true).timeout
		hurry.set_step(step)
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
			real += ms / 1000.0
			game += root.get_process_delta_time()
		frames.sort()
		var n := frames.size()
		print("x%d: %.0f fps, 99%% under %.0f ms, worst %.0f ms, %d frames over 50 ms; time really ran x%.0f; way %.0f m" % [int(hurry.STEPS[step]) if step >= 0 else 1, n / real, frames[int(n * 0.99)], frames[n - 1],
				frames.filter(func(f: float) -> bool: return f > 50.0).size(), game / real, Vector2(boat.global_position.x, boat.global_position.z).distance_to(from)])
	hurry.set_step(-1)
