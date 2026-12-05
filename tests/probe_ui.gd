extends "res://tests/test_base.gd"
## NOT headless: screenshots of every UI screen for review (HUD, pause, settings, character, controls, dialogue, map).
## Godot --path . --script tests/probe_ui.gd -- /abs/prefix   -> prefix_hud.png, _pause.png, _settings.png, _character.png, _controls.png, _dialogue.png, _map.png


func _shot(name: String) -> void:
	await wait(20)
	root.get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], name])


func run() -> void:
	await wait(120)
	await _shot("hud")
	player.health.current = 22  # low health glows; a mission shows; stamina part used
	player.stamina = 45.0
	player.coins = 1234
	player.bounty = {"navy": 800}
	root.get_node("Quests").state["start_trouble"] = "active"
	var brute := get_nodes_in_group("npc")[0]  # make a mission point: the quest's marker names "StartBrute"
	brute.name = "StartBrute"
	brute._home = player.global_position + Vector3(120, 0, -40)
	await _shot("hud_low")
	brute._home = player.global_position + Vector3(0, 0, 15)  # far side or behind the camera: edge arrow
	await _shot("hud_arrow")
	player.health.current = player.health.maximum
	player.stamina = player.STAMINA_MAX
	var pause := main.get_node("Pause") if main.has_node("Pause") else root.get_node("Pause")
	player.bag = {"bread": 2, "bandage": 1}
	player.health.current = 60
	pause.open()
	await _shot("pause")
	for page: String in ["bag", "character", "reputation", "system", "settings", "controls"]:
		pause._page(page)
		await _shot(page)
	pause._group = "game"
	pause._page("settings")
	await _shot("settings_game")
	player.health.current = player.health.maximum
	pause.close()
	var box := main.get_node("HUD/DialogueBox")
	box.menu("Welcome aboard, stranger. The tide turns at noon, and the harbour master asks questions of anyone who sails without papers. What brings you to Tolsamar?", [{"text": "I am looking for work.", "call": func() -> void: pass}, {"text": "Just passing through.", "call": func() -> void: pass}])
	await _shot("dialogue")
	box.close()
	main.get_node("HUD/MapScreen").open()
	await _shot("map")
	main.get_node("HUD/MapScreen").close() if main.get_node("HUD/MapScreen").has_method("close") else main.get_node("HUD/MapScreen").open()
	var boat := get_first_node_in_group("boat") as Node3D
	player.global_position = boat.global_position + Vector3(3.5, 1.0, 0)
	await wait(30)
	await _shot("prompt")
