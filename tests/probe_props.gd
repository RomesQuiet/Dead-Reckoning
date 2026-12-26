extends "res://tests/test_base.gd"
## Headless: what each kind of prop costs to build on the game's thread, first time and again (walls remembered).
## Godot --headless --path . --script tests/probe_props.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var cost := {}
	var n := {}
	var props: Array = []
	for key: Vector2i in gen._prop_cells:
		for p: Dictionary in gen._prop_cells[key]:
			var k := String(p.type) + ("+wing" if p.has("wing") else "")
			if int(n.get(k, 0)) < 40:
				n[k] = int(n.get(k, 0)) + 1
				props.append(p)
	for turn in 2:
		cost = {}
		var worst := {}
		for i in props.size():
			var p: Dictionary = props[i]
			var k := String(p.type) + ("+wing" if p.has("wing") else "")
			var t := Time.get_ticks_usec()
			var made: Array = gen._build_props([p])
			var d := (Time.get_ticks_usec() - t) / 1000.0
			cost[k] = float(cost.get(k, 0.0)) + d
			worst[k] = maxf(float(worst.get(k, 0.0)), d)
			for m: Node in made:
				m.free()
			if i % 8 == 0:
				await process_frame
		for k: String in cost:
			print("PROP %s %-12s %6.2f ms each, worst %6.1f (%d)" % [["first", "again"][turn], k, float(cost[k]) / int(n[k]), worst[k], n[k]])
