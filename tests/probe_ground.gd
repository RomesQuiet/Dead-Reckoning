extends "res://tests/test_base.gd"
## Headless: what putting one 64 m piece of ground in its place costs the game's thread.
## Godot --headless --path . --script tests/probe_ground.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var tv: Node = gen.terrain
	tv.set_process(false)
	var isl: Dictionary = gen.world.islands[3]
	var took: Array = []
	var stepped: Array = []
	for i in 30:
		var key := Vector2i(floori(isl.pos[0] / 64.0) + i % 6, floori(isl.pos[1] / 64.0) + i / 6)
		if tv._chunks.has(key):
			continue
		var job := {"key": key, "empty": false}
		tv._chunk_work(job)
		await physics_frame
		var t := Time.get_ticks_usec()
		tv._chunk_place(job)
		took.append((Time.get_ticks_usec() - t) / 1000.0)
		t = Time.get_ticks_usec()
		await physics_frame
		await physics_frame
		stepped.append((Time.get_ticks_usec() - t) / 1000.0)
	took.sort()
	stepped.sort()
	print("GROUND place: middle %.1f ms, worst %.1f; the two steps after it: middle %.1f, worst %.1f" % [took[took.size() / 2], took[-1], stepped[stepped.size() / 2], stepped[-1]])
