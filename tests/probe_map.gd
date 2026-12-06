extends "res://tests/test_base.gd"
## NOT headless: screenshot of the map (M2.1c) after visiting an island and meeting Mira.
## Godot --path . --script tests/probe_map.gd -- /abs/prefix  (saves prefix_250.png, _1300, _63, _10)


func run() -> void:
	var map: Node = get_first_node_in_group("map_screen")
	var mira: Node = main.get_node("Mira")
	await wait(30)
	map._refresh_places()
	var box: Node = get_first_node_in_group("dialogue_box")
	player.global_position = mira.global_position + Vector3(2, 0, 0)
	await wait(40)
	box.open(mira)
	box.close()
	root.get_node("World").visited.append(map.places[3].id)
	root.get_node("World").visited.append("harbor")
	await wait(30)
	map.open()
	map._selected = 3
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[0] if args.size() > 0 else "user://map"
	map._fly_to(map.places[3])
	for m in [25.0, 130.0, 6.3, 1.0]:  # opening zoom, the whole sea, an island, streets
		if m != 25.0:
			map.show_zoom(m)
		if m == 6.3 or m == 1.0:
			map.view.snap(map.places[3].arrive, m)
		await wait(8)
		for _k in 3:
			RenderingServer.force_draw()
		root.get_texture().get_image().save_png("%s_%d.png" % [prefix, int(m * 10)])
