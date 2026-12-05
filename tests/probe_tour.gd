extends "res://tests/test_base.gd"
## NOT headless: a tour of screenshots of different parts of the game in the small TEST world (no world generation
## by hand, AI off: light on the machine). Godot --path . --script tests/probe_tour.gd -- /abs/prefix
## -> prefix_start, _town, _harbor, _night, _dusk, _combat, _talk, _boat, _sailing, _swim, _dive (.png)


func _shot(name: String, frames: int = 25) -> void:
	await wait(frames)
	root.get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], name])


func run() -> void:
	root.get_node("Settings").set_value("ai_quality", "off")
	OS.execute("pkill", ["-x", "llama-server"])
	await wait(150)
	await _shot("start")
	player.global_position = Vector3(4, 0, 27)
	await _shot("town", 60)
	player.global_position = Vector3(108, 0, 16)
	await _shot("harbor", 90)
	var clock = root.get_node("World").clock
	clock.minutes = 22.5 * 60.0 + (clock.day() - 1) * 1440.0
	await _shot("night", 20)
	clock.minutes = 18.6 * 60.0 + (clock.day() - 1) * 1440.0
	await _shot("dusk", 20)
	clock.minutes = 11.0 * 60.0 + (clock.day() - 1) * 1440.0
	# Combat: the Brawler in front, a combo.
	player.global_position = Vector3(0, 0, 0)
	var brawler := main.get_node("Brawler")
	brawler.global_position = Vector3(0, 0, -1.6)
	await wait(20)
	Input.action_press("attack")
	await wait(4)
	Input.action_release("attack")
	await wait(14)
	Input.action_press("attack")
	await wait(4)
	Input.action_release("attack")
	await _shot("combat", 6)
	# A conversation with Mira (scripted choices: the AI is off).
	var box := main.get_node("HUD/DialogueBox")
	box.open(main.get_node("Mira"))
	await _shot("talk", 20)
	box.close()
	# The boat: board it, sail out.
	player.global_position = boat.global_position + Vector3(3.0, 1.0, 0)
	await wait(30)
	player._toggle_boat()
	await _shot("boat", 40)
	Input.action_press("move_forward")
	await wait(240)
	Input.action_release("move_forward")
	await _shot("sailing", 5)
	# Swimming and diving.
	player._toggle_boat()
	await wait(30)
	player.global_position = Vector3(player.global_position.x + 6.0, 1.0, player.global_position.z)
	await _shot("swim", 120)
	Input.action_press("dive")
	await wait(70)
	await _shot("dive", 5)
	Input.action_release("dive")
