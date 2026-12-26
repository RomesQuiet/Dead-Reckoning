extends "res://tests/test_base.gd"
## Headless: the crowd's own step in the biggest town with two ways of doing something in turns: same run, same people,
## same load (set the switch where it says HERE).
## Godot --headless --path . --script tests/probe_crowd.gd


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
	var p := Vector2(best.pos[0], best.pos[1])
	gen.terrain.stream_around(p, 999)
	player.global_position = Vector3(p.x, gen.terrain.terrain.height(p.x, p.y) + 1.5, p.y)
	await wait(500)
	var C: GDScript = load("res://src/view/npcs/character.gd")
	var sum := [0.0, 0.0]
	var steps := [0, 0]
	var walking := [0, 0]
	for block in 16:
		var on := block % 2
		# HERE: C.some_static_switch = on == 1
		await wait(4)
		for f in 60:
			await physics_frame
			for n: Node in get_nodes_in_group("npc"):
				if n.is_physics_processing() or n.has_meta("__held"):
					n.set_meta("__held", true)
					n.set_physics_process(false)
					var t := Time.get_ticks_usec()
					n._physics_process(1.0 / 60.0)
					sum[on] += Time.get_ticks_usec() - t
					steps[on] += 1
					walking[on] += 1 if n.velocity.length_squared() > 0.1 else 0
		for n: Node in get_nodes_in_group("npc"):
			if n.has_meta("__held"):
				n.remove_meta("__held")
				n.set_physics_process(true)
	for on in 2:
		print("CROWD switch %s: %.3f ms a frame, %.0f people of whom %.0f walking, %.0f us each" % [["off", "on"][on], sum[on] / 480000.0, steps[on] / 480.0, walking[on] / 480.0, sum[on] / maxf(steps[on], 1)])
