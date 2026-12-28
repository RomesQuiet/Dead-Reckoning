extends "res://tests/test_base.gd"
## NOT headless: crew orders in pictures (the wheel, a charge, a ring round you, the typed line). -- /abs/prefix


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _shot(name: String) -> void:
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_cmdline_user_args()[0], name], 0.9)


func run() -> void:
	var errands: Node = root.get_node("Errands")
	var command: Node = errands.command
	await wait(40)
	main.get_node("HUD/CheatConsole").run("time 11; weather clear")
	player.guide = {"over": true, "sails": true, "guns": true, "tips": {}}
	root.get_node("Settings").values.hints = "off"
	player.ship_class = "sloop"
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.navigation <= 0.0 and n.faction == "" and not n.dialogue.is_empty() and not str(n.name).begins_with("Start") and n.role != "trader")
	folk.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	for k in 4:
		var n: Node3D = folk[k]
		n.set_physics_process(true)
		n.visible = true
		n.traits.merge({"bravery": 0.9, "loyalty": 0.9}, true)
		n.memory.remember("saved_me", "player", 50.0)
		n.power = 3.0
		errands.sign_on(n)
		n.global_position = player.global_position + Vector3(1.4 * k - 2.0, 0.3, 2.5)
	root.get_node("SaveGame").popups.clear()
	command.shout("defend me")
	await wait(200)
	_shot("defend")
	for k in 3:
		var b: Node3D = folk[4 + k]
		b.set_physics_process(true)
		b.visible = true
		b.global_position = player.global_position - player._pivot.global_basis.z * 11.0 + Vector3(2.0 * k - 2.0, 0.6, 0)
		b.hunts = true
		b.health.maximum = 300
		b.health.heal_full()
		b.set_meta("refused", Time.get_ticks_msec() + 3600000)
	await wait(20)
	var e := InputEventAction.new()
	e.action = "crew_order"
	e.pressed = true
	command._input(e)
	await wait(14)
	command._pick = Vector2(0, -100)
	await wait(2)
	_shot("wheel")
	command._page = 1
	await wait(2)
	_shot("wheel2")
	command._close()
	command.shout("charge!")
	await wait(110)
	_shot("charge")
	command.say_it()
	command._line.text = "two of you flank them, the rest stay with me"
	await create_timer(0.3, true).timeout
	_shot("say")
	command._say_done("")
