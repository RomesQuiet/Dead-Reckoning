extends "res://tests/test_base.gd"
## Headless: coming up to the biggest town from 520 m at boat speed: what the world's step costs in every frame of it
## (houses built ahead of you, houses behind you taken away). Godot --headless --path . --script tests/probe_approach.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var best: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.get("towns", []):
			if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
				best = t
	var mid := Vector3(best.pos[0], 0.0, best.pos[1])
	var from := mid + Vector3(520.0, 0.0, 0.0)
	player.set_physics_process(false)
	gen.set_process(false)
	gen._living_left = 1e9
	var took := PackedFloat32Array()
	for i in 2000:  # a boat at full speed, 60 frames a second
		player.global_position = from.lerp(mid, i / 2000.0) + Vector3(0, 60.0, 0)
		var t := Time.get_ticks_usec()
		gen._process(1.0 / 60.0)
		took.append((Time.get_ticks_usec() - t) / 1000.0)
		await physics_frame
	var sorted := took.duplicate()
	sorted.sort()
	var over := 0
	for x in took:
		over += 1 if x > 16.0 else 0
	print("APPROACH houses %d: total %.0f ms, middle %.1f, 95%% under %.1f, worst %.1f, frames over 16 ms: %d, built cells %d" % [int(best.houses), Array(took).reduce(func(a: float, b: float) -> float: return a + b), sorted[1000], sorted[1900], sorted[1999], over, gen.prop_cells_built()])
	var t2 := Time.get_ticks_usec()
	var n := 0
	while gen.get("_building") != null and not gen.props_ready(mid.x, mid.z) and n < 3000:
		n += 1
		gen._process(1.0 / 60.0)
		await process_frame
	print("APPROACH everything round you ready after %d more frames" % n)
