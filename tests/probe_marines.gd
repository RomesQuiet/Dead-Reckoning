extends "res://tests/test_base.gd"
## NOT headless: screenshots of a Marine captain's page and a squad marching (ADR-005).
## Godot --path . --script tests/probe_marines.gd -- /abs/prefix  -> _page.png, _march.png


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _shot(shot: String) -> void:
	await wait(10)
	RenderingServer.force_draw()  # (macOS barely draws a window hidden behind others)
	root.get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], shot])


func run() -> void:
	await wait(120)
	var gen: Node = main.get_node("Generated")
	var pause: Node = root.get_node("Pause")
	pause.close()  # (losing focus can open it)
	player.player_name = "Marta"
	player.join_faction("navy")
	player.marine_post = "captain"
	gen.live()
	root.get_node("World").clock.minutes += 60.0
	gen.live()
	pause.open()
	pause._page("character")
	await _shot("page")
	pause.close()
	var view: Node = gen.order_view
	view.set_physics_process(false)
	var at: Vector3 = player.global_position
	var squad: Array = []
	for k in 4:
		var npc: Node = load("res://src/view/npcs/character.tscn").instantiate()
		npc.stats = view.soldier("squad_p", k, Vector2(at.x, at.z), at.y, false)
		npc.stats.move_speed = view.march_speed(npc.stats.move_speed, k)
		gen.add_child(npc)
		npc.global_position = at + Vector3(3.0 + k, 0.4, 3.0)
		squad.append(npc)
	view._squads["squad_p"] = squad
	view._legs["squad_p"] = [Vector2(at.x, at.z), 0]
	for i in 90:
		view.march()
		await wait(12)
	var lead: Node3D = squad[0]
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = lead.global_position + Vector3(7.0, 6.0, 7.0)
	cam.look_at(lead.global_position + Vector3.UP)
	cam.current = true
	await _shot("march")
