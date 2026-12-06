extends "res://tests/test_base.gd"
## NOT headless: towns from above (one per plan + a walled town, a hill town and the biggest), a street at eye
## level, upstairs in a house, and the map's close zooms over the biggest town.
## Godot --path . --script tests/probe_town.gd -- /abs/prefix   (saves prefix_<what>.png)


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://town"
	var cam := Camera3D.new()
	cam.far = 3000.0
	main.add_child(cam)
	for g: GeometryInstance3D in gen.find_children("*", "GeometryInstance3D", true, false):  # draw the whole town from up here
		g.visibility_range_end = 0.0
	var shots := {}
	var big: Dictionary = {}
	var big_isl: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		print("%s: %s, %s, radius %d, %d settlements" % [isl.name, isl.get("size", "start"), isl.template, isl.radius, isl.towns.size()])
		for town: Dictionary in isl.towns:
			if big.is_empty() or int(town.houses) > int(big.houses):
				big = town
				big_isl = isl
			if int(town.houses) < 6:
				continue
			for what: String in [town.plan, "walled" if town.walled else "", "hill" if float(town.hill) > 0.0 else ""]:
				if what != "" and not shots.has(what):
					shots[what] = town
	shots["biggest"] = big
	for what: String in shots:
		var town: Dictionary = shots[what]
		var c := Vector2(town.pos[0], town.pos[1])
		gen.terrain.stream_around(c, 999)
		player.global_position = Vector3(c.x, float(town.height) + 1.0, c.y)
		cam.current = true
		var up := float(town.radius) * (0.9 if what != "hill" else 0.45)
		cam.global_position = Vector3(c.x, float(town.height) + up, c.y + up * (0.65 if what != "hill" else 1.6))
		cam.look_at(Vector3(c.x, float(town.height) - (float(town.hill) * 0.5), c.y))
		await _settle()
		print("%s: %s (%s, %s), %d houses, plan %s, walled %s, hill %.1f m, districts %s" % [what, town.name, town.rank, town.streets_key, town.houses, town.plan, town.walled, town.hill, str(town.districts.map(func(d: Dictionary) -> String: return d.name))])
		root.get_texture().get_image().save_png("%s_%s.png" % [prefix, what])
	# Eye level along a street of the biggest town.
	var street: Dictionary = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "path" and p.get("town") == big.streets_key)[2]
	var a := Vector2(street.from[0], street.from[1])
	var b := Vector2(street.to[0], street.to[1])
	cam.global_position = Vector3(a.x, float(street.y) + 2.2, a.y) + Vector3(a.x - b.x, 0, a.y - b.y).normalized() * 4.0
	cam.look_at(Vector3(b.x, float(street.get("y2", street.y)) + 2.0, b.y))
	player.global_position = Vector3(b.x, float(street.y) + 1.0, b.y)
	await _settle()
	print("street: %s" % street.street)
	root.get_texture().get_image().save_png("%s_street.png" % prefix)
	# Upstairs: the player on the first storey of a two- or three-storey house, seen by the game's own camera.
	var tall: Node3D = null
	for h: Node in gen.find_children("GenHouse*", "StaticBody3D", true, false):
		if h.has_node("Storey2"):
			tall = h
			break
	if tall:
		cam.current = false
		for c3: Camera3D in player.find_children("*", "Camera3D", true, false):
			c3.current = true
		player.global_position = tall.to_global(Vector3(1.0, 3.4 + 0.3, 0.0))
		player.velocity = Vector3.ZERO
		await _settle()
		print("upstairs in %s: storey %d" % [tall.name, player.indoor_storey])
		root.get_texture().get_image().save_png("%s_upstairs.png" % prefix)
	# The map over the biggest town, at the two close zooms.
	var c := Vector2(big.pos[0], big.pos[1])
	player.global_position = Vector3(c.x, float(big.height) + 1.0, c.y)
	await wait(30)
	var map: Control = root.find_child("MapScreen", true, false)
	var place_id := ""
	for p: Dictionary in map.places:
		if p.name == big_isl.name:
			place_id = p.id
	root.get_node("World").visited.append(place_id)
	map.open()
	for z in [2, 3]:
		map.show_zoom(6.3 if z == 2 else 1.0)
		map.queue_redraw()
		await wait(10)
		root.get_texture().get_image().save_png("%s_map%d.png" % [prefix, z])
	map.close()


func _settle() -> void:
	for k in 4:
		await wait(40)
		for m: Node in root.find_children("*", "CanvasLayer", true, false):
			if m.has_method("is_open") and m.has_method("close") and m.is_open():
				m.close()
		root.get_tree().paused = false
