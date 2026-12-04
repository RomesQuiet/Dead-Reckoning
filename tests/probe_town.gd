extends "res://tests/test_base.gd"
## NOT headless: town plans from above, one screenshot per plan (radial, grid, lane, cluster) + one at street level.
## Godot --path . --script tests/probe_town.gd -- /abs/prefix   (saves prefix_<plan>.png, prefix_street.png)


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://town"
	var cam := Camera3D.new()
	cam.far = 2000.0
	main.add_child(cam)
	for g: GeometryInstance3D in gen.find_children("*", "GeometryInstance3D", true, false):  # draw the whole town from up here
		g.visibility_range_end = 0.0
	var shot := {}
	for isl: Dictionary in gen.world.islands:
		for town: Dictionary in isl.towns:
			if shot.has(town.plan) or (town.plan in ["radial", "grid"] and int(town.houses) < 8):
				continue
			shot[town.plan] = true
			var c := Vector2(town.pos[0], town.pos[1])
			gen.terrain.stream_around(c, 999)
			player.global_position = Vector3(c.x, float(town.height) + 1.0, c.y)
			cam.current = true
			cam.global_position = Vector3(c.x, float(town.height) + float(town.radius) * 1.1, c.y + float(town.radius) * 0.7)
			cam.look_at(Vector3(c.x, float(town.height), c.y))
			await _settle()
			print("%s: %s, %d houses, streets %s, districts %s" % [town.plan, isl.name, town.houses, str(town.streets), str(town.districts.map(func(d: Dictionary) -> String: return d.name))])
			root.get_texture().get_image().save_png("%s_%s.png" % [prefix, town.plan])
	# Street level in the biggest town: along a street, signs and storeys in view.
	var big: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for town: Dictionary in isl.towns:
			if big.is_empty() or int(town.houses) > int(big.houses):
				big = town
	var street: Dictionary = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "path" and p.get("town") == big.streets_key)[1]
	var a := Vector2(street.from[0], street.from[1])
	var b := Vector2(street.to[0], street.to[1])
	gen.terrain.stream_around(a, 999)
	cam.global_position = Vector3(a.x, float(big.height) + 2.2, a.y) + Vector3(a.x - b.x, 0, a.y - b.y).normalized() * 4.0
	cam.look_at(Vector3(b.x, float(big.height) + 2.0, b.y))
	player.global_position = Vector3(b.x, float(big.height) + 1.0, b.y)
	await _settle()
	print("street: %s (%s)" % [street.street, big.plan])
	root.get_texture().get_image().save_png("%s_street.png" % prefix)


func _settle() -> void:
	for k in 4:
		await wait(40)
		for m: Node in root.find_children("*", "CanvasLayer", true, false):
			if m.has_method("is_open") and m.has_method("close") and m.is_open():
				m.close()
		root.get_tree().paused = false
