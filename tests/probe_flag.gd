extends "res://tests/test_base.gd"
## NOT headless: screenshots of your own flag (ADR-007).
## Godot --path . --script tests/probe_flag.gd -- /abs/prefix  -> _newworld.png, _flagpage.png, _character.png, _boat.png, _side.png


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _shot(shot: String) -> void:
	await wait(30)
	RenderingServer.force_draw()  # (macOS barely draws a window hidden behind others)
	root.get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], shot])


func run() -> void:
	await wait(120)
	var pause: Node = root.get_node("Pause")
	pause.close()  # (losing focus can open it)
	player.player_name = "Marta"
	pause.open()
	pause._page("flag")
	await _shot("flagpage")
	pause._root.find_child("FlagOk", true, false).pressed.emit()
	player.deed_of_note("sink")
	await _shot("character")
	pause.close()
	var boat_node := get_first_node_in_group("boat") as Node3D
	player.global_position = boat_node.global_position + Vector3(1.5, 1.0, 0)
	await wait(30)
	player._toggle_boat()
	await _shot("boat")
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = boat_node.global_position + boat_node.global_basis.x * 13.0 + Vector3.UP * 5.0
	cam.look_at(boat_node.global_position + Vector3.UP * 3.5)
	cam.current = true
	await _shot("side")
	cam.queue_free()
	pause.close()
	var menu: Node = load("res://src/view/menu/main_menu.tscn").instantiate()
	main.queue_free()
	root.add_child(menu)
	await wait(5)
	menu._show_new_world()
	await _shot("newworld")
