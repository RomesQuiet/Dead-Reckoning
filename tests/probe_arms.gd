extends "res://tests/test_base.gd"
## NOT headless: weapons in hand, aiming, crouching, the stealth signs, through YOUR camera (2026-12-27).
## SMALL_WORLD=3 Godot --path . --script tests/probe_arms.gd -- /abs/prefix


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _shot(name_: String) -> void:
	await wait(3)
	RenderingServer.force_draw()
	root.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], name_])


func run() -> void:
	var gen: Node = main.get_node("Generated")
	main.get_node("HUD/CheatConsole").run("time 10; weather clear; god")
	var town: Dictionary = gen.world.islands[0].towns[0]
	var tp := Vector3(town.pos[0], 0, town.pos[1])
	tp.y = gen.terrain.terrain.height(tp.x + 9.0, tp.z + 9.0) + 0.4
	player.global_position = tp + Vector3(9, 0, 9)
	player._yaw = PI / 4.0
	player._pitch = -0.12
	player._apply_camera_rotation()
	await create_timer(5.0).timeout
	var near: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and not n.knocked_out)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	var ahead := -Basis(Vector3.UP, player._yaw).z
	var foe: Node3D = near[0]
	foe.set_physics_process(false)
	foe.global_position = player.global_position + ahead * 9.0 + Vector3(0.7, 0, 0)
	foe.global_position.y = gen.terrain.terrain.height(foe.global_position.x, foe.global_position.z)
	player.bag = {"musket": 1, "halberd": 1, "rapier": 1, "blunderbuss+fine": 1, "pistol": 1, "grenade": 2, "shot": 20}
	for w: String in ["musket", "pistol", "blunderbuss+fine"]:
		player.select_weapon(w)
		Input.action_press("aim")
		await wait(70)
		await _shot("aim_" + w.get_slice("+", 0))
		Input.action_release("aim")
		await wait(20)
	for w: String in ["halberd", "rapier", "musket"]:
		player.select_weapon(w)
		player._model.rotation.y = player._yaw + 2.4
		await wait(30)
		await _shot("hold_" + w)
	player.select_weapon("")
	Input.action_press("crouch")
	await wait(2)
	Input.action_release("crouch")
	Input.action_press("move_left")
	await wait(45)
	await _shot("creep")
	Input.action_release("move_left")
	var s: RefCounted = player.stealth
	for k in mini(near.size(), 4):
		var n: Node3D = near[k]
		n.set_physics_process(true)
		s.minds[n] = {"a": [0.35, 0.7, 0.9, 0.5][k], "sees": 0.1, "at": player.global_position, "mode": ["look", "search", "search", "look"][k], "left": 9.0}
	await wait(6)
	await _shot("signs")
	print("PROBE done crouched ", s.crouched)
