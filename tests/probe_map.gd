extends "res://tests/test_base.gd"
## NOT headless: screenshot of the map (M2.1c) after visiting an island and meeting Mira.
## Godot --path . --script tests/probe_map.gd -- /path/map.png /path/map_zoom.png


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
	await wait(10)
	var args := OS.get_cmdline_user_args()
	root.get_texture().get_image().save_png(args[0] if args.size() > 0 else "user://map.png")
	map._zoom = 2
	await wait(10)
	root.get_texture().get_image().save_png(args[1] if args.size() > 1 else "user://map_zoom.png")
