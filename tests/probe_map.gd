extends "res://tests/test_base.gd"
## NOT headless: screenshots of the map (ADR-006) after visiting islands: opening zoom, the whole sea (wind + grid +
## flags + a route), an island with relief, and the streets.
## Godot --path . --script tests/probe_map.gd -- /abs/prefix  (saves prefix_250.png, _1300, _63, _10)


func run() -> void:
	var map: Node = get_first_node_in_group("map_screen")
	var mira: Node = main.get_node("Mira")
	var world: Node = root.get_node("World")
	var gen: Node = main.get_node("Generated")
	await wait(30)
	map._refresh_places()
	var box: Node = get_first_node_in_group("dialogue_box")
	player.global_position = mira.global_position + Vector3(2, 0, 0)
	await wait(40)
	box.open(mira)
	box.close()
	for k in [3, 4, 5, 6]:
		world.visited.append(map.places[k].id)
	world.visited.append("harbor")
	await wait(30)
	map.open()
	map._selected = 3
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[0] if args.size() > 0 else "user://map"
	map._fly_to(map.places[3])
	player.add_mark(map.places[5].arrive)
	player.add_mark(map.places[4].center + Vector2(900, 900))
	player.waypoint = 0
	map._route_dirty = true
	for m in [25.0, 130.0, 6.3, 1.0]:  # opening zoom, the whole sea, an island, streets
		if m != 25.0:
			map.show_zoom(m)
		if m == 6.3 or m == 1.0:
			map.view.snap(map.places[3].arrive, m)
		if m == 130.0:
			root.get_node("Settings").values.map_off = ""  # wind + grid on for this one
		else:
			root.get_node("Settings").values.map_off = "wind,grid"
		print("PROBE zoom ", m)
		for _k in 400:  # relief builds a few rows a frame
			map._build_relief()
		await wait(8)
		for _k in 3:
			RenderingServer.force_draw()
		root.get_texture().get_image().save_png("%s_%d.png" % [prefix, int(m * 10)])
