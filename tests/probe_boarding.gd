extends "res://tests/test_ship_life.gd"
## Headless: what the moment of boarding costs, step by step (the lag he feels, 2026-12-30). POPULATION_MAX=1000000 for the real crowd.


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var naval: Node = root.get_node("Naval")
	var Spans: GDScript = load("res://src/sim/spans.gd")
	load("res://src/view/transit.gd").animate = true
	await wait(120)
	player.god = true
	player.global_position = boat.global_position + Vector3(2.0, 1.0, 0)
	await wait(3)
	if player._boat == null:
		player._toggle_boat()
	await wait(120)
	for round_ in 3:
		var foe := _trader(gen, boat.global_position + Vector3(18, 0, 0))
		await wait(90)
		Spans.on = true
		Spans.frame.clear()
		var t := Time.get_ticks_usec()
		naval._grapple(player, foe, round_ != 0)
		print("GRAPPLE %d (%s): %.1f ms | %s" % [round_, "they board you" if round_ else "you board them", (Time.get_ticks_usec() - t) / 1000.0, ", ".join(Spans.frame).left(260)])
		var worst: Array = []
		var last := Time.get_ticks_usec()
		for i in 240:
			Spans.frame.clear()
			await process_frame
			var now := Time.get_ticks_usec()
			worst.append([(now - last) / 1000.0, i, ", ".join(Spans.frame).left(150)])
			last = now
		worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for w: Array in worst.slice(0, 4):
			print("   frame %d: %.0f ms %s" % [w[1], w[0], w[2]])
		for n: Variant in naval.fight.get("crew", []):
			if is_instance_valid(n):
				n._knock_out()
		t = Time.get_ticks_usec()
		if not naval.fight.is_empty():
			naval._end_fight(true)
		print("   END %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		await wait(120)
		if player._boat == null:
			player.global_position = boat.global_position + Vector3(0, 1, 0)
			player._toggle_boat(boat)
		await wait(30)
