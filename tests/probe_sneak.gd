extends "res://tests/test_base.gd"
## NOT headless: pictures of stealth: crouched behind somebody, the eye and the marks, carrying, by night at a lamp.
## Godot --path . --script tests/probe_sneak.gd -- /abs/prefix


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _shot(name: String) -> void:
	paused = false
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_cmdline_user_args()[0], name], 0.85)
	print("shot ", name)


func run() -> void:
	root.get_node("World").clock.minutes = 1440.0 + 10 * 60.0
	await wait(300)
	var s: RefCounted = player.stealth
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.role not in ["mentor", "trader"] and n.has_model() and not n.pastime.seated)
	folk.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	var n: Node3D = folk[0]
	n.pastime.stop(n)
	player.global_position = n.global_position + n.global_basis.z * 1.5 + Vector3.UP * 0.1
	player._yaw = n.rotation.y + 0.35
	player._model.global_rotation.y = n.rotation.y
	s.crouched = true
	await wait(50)
	_shot("behind")
	Input.action_press("move_forward")
	await wait(14)
	Input.action_release("move_forward")
	player.global_position = n.global_position - n.global_basis.z * 6.0 + n.global_basis.x * 2.0 + Vector3.UP * 0.1
	player._yaw = n.rotation.y + PI
	n.set_physics_process(true)
	for k in 5:
		s.hands_left = 3.0
		s.wrong = "hands"
		await wait(6)
	_shot("seen")
	s.minds.clear()
	n.set_physics_process(false)
	player.global_position = n.global_position + n.global_basis.z * 1.4 + Vector3.UP * 0.1
	player._model.global_rotation.y = n.rotation.y
	n._last_attacker = "someone"
	n.health.current = 0
	n._knock_out()
	s.pick_up(n)
	s.crouched = false
	await wait(30)
	_shot("carry")
