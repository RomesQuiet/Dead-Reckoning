extends "res://tests/test_base.gd"
## Headless: what bringing one of the crowd into the world costs the game's thread, part by part.
## Godot --headless --path . --script tests/probe_person.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(200)
	var gen: Node = main.get_node("Generated")
	gen.set_process(false)
	gen.finish_live()
	while gen.population.Busy:
		await wait(2)
	var sum := {}
	var n := 0
	var here: Vector3 = player.global_position
	for row in range(200, 230):
		if gen._bg.has(row):
			continue
		var t := Time.get_ticks_usec()
		var info: Dictionary = gen.population.Person(row)
		_add(sum, "info", t)
		t = Time.get_ticks_usec()
		var stats: Dictionary = gen.WorldGen.background_stats(gen._config, info)
		_add(sum, "stats", t)
		t = Time.get_ticks_usec()
		var npc: Node3D = gen.CHARACTER.instantiate()
		_add(sum, "instantiate", t)
		npc.stats = stats
		npc.name = "Probe_%d" % row
		npc.position = here + Vector3(n % 6, 1.0, n / 6)
		npc.defer_model = true
		t = Time.get_ticks_usec()
		main.add_child(npc)
		_add(sum, "ready", t)
		t = Time.get_ticks_usec()
		var look: Dictionary = npc.Looks.of_stats(npc._stats, "")
		_add(sum, "look", t)
		t = Time.get_ticks_usec()
		npc.ensure_model()
		_add(sum, "model", t)
		t = Time.get_ticks_usec()
		npc._physics_process(1.0 / 60.0)
		_add(sum, "first step", t)
		n += 1
		await physics_frame
		npc.queue_free()
	for k: String in sum:
		print("PERSON %-12s %.2f ms" % [k, sum[k] / n])


func _add(sum: Dictionary, what: String, t: int) -> void:
	sum[what] = float(sum.get(what, 0.0)) + (Time.get_ticks_usec() - t) / 1000.0
