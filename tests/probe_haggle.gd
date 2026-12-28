extends "res://tests/test_base.gd"
## NOT headless: the haggling menu in pictures. Godot --path . --script tests/probe_haggle.gd -- /abs/prefix


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(60)
	main.get_node("HUD/CheatConsole").run("time 11; weather clear")
	player.coins = 3000
	var Deeds: GDScript = load("res://src/view/deeds.gd")
	var box: Node = get_first_node_in_group("dialogue_box")
	var who: Node3D = null
	for n: Node3D in get_nodes_in_group("npc"):
		if not n.dialogue.is_empty() and n.is_physics_processing() and n.role != "trader" and not Deeds.people_near(n).is_empty():
			who = n
	player.global_position = who.global_position + Vector3(1.8, 0.3, 0)
	await wait(60)
	box.open(who)
	Deeds.menu(box, who)
	for k in 3:
		if k == 1:
			Deeds._decide(box, who, "rob", Deeds.people_near(who)[0], 0.0, {})
		elif k == 2:
			Deeds._told(box, who, Deeds.sway(who, "reason"))
		await create_timer(0.8, true).timeout
		RenderingServer.force_draw()
		root.get_texture().get_image().save_jpg("%s_%d.jpg" % [OS.get_cmdline_user_args()[0], k], 0.9)
