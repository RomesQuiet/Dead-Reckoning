extends "res://tests/test_base.gd"
## Headless: the real world with its full population; prints the process memory and how long people took to make.
## POPULATION_MAX=1000000 Godot --headless --path . --script tests/probe_memory.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var t0 := Time.get_ticks_msec()
	gen._build_population(root.get_node("World").world_seed)
	var n: int = gen.population.Count  # (the people are made on a worker thread: this waits for them)
	var ms := Time.get_ticks_msec() - t0
	print("MEMORY people %d, made in %d ms, process %d MB (pid %d)" % [n, ms, OS.get_static_memory_usage() / 1048576, OS.get_process_id()])
	await wait(1)
