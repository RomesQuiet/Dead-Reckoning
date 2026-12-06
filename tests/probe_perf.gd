extends "res://tests/test_base.gd"
## Headless CPU + RAM probe on the REAL game: average script time per frame (process + physics), memory, node counts,
## in the start town and in the biggest settlement. Compare before/after a change, on the same machine, back to back.
## Godot --headless --path . --script tests/probe_perf.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await wait(120)
	await _measure("start island")
	var best: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.get("towns", []):
			if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
				best = t
	if not best.is_empty():
		var p := Vector3(best.pos[0], 0.0, best.pos[1])
		gen.terrain.stream_around(Vector2(p.x, p.z), 999)
		p.y = gen.terrain.terrain.height(p.x, p.z) + 1.5
		player.global_position = p
		await wait(600)  # let the streets, people and chunks come in
		await _measure("biggest settlement (%d houses)" % int(best.houses))


func _measure(where: String) -> void:
	var frames := 600
	var proc := 0.0
	var phys := 0.0
	for i in frames:
		await physics_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var active := 0
	var npcs := get_nodes_in_group("npc")
	for n: Node in npcs:
		if n.is_physics_processing():
			active += 1
	print("PERF %s: process %.2f ms, physics %.2f ms per frame; memory %d MB static; nodes %d, objects %d; characters %d (%d active)" % [
		where, proc * 1000.0 / frames, phys * 1000.0 / frames, OS.get_static_memory_usage() / 1048576,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), npcs.size(), active])
