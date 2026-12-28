extends "res://tests/test_base.gd"
## NOT headless: a sea fight in pictures (her guns run out, the broadside, a beaten ship) and somebody met on the open sea.
## Godot --path . --script tests/probe_seafight.gd -- /abs/prefix


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _look(at: Vector3) -> void:
	var to := at - boat.global_position
	player._yaw = atan2(-to.x, -to.z) - boat.global_rotation.y
	player._apply_camera_rotation()


func _shot(name: String) -> void:
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_cmdline_user_args()[0], name], 0.9)


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var ships: Node = gen.get_node("OrderShips")
	var naval: Node = root.get_node("Naval")
	await wait(30)
	main.get_node("HUD/CheatConsole").run("time 10; weather clear")
	player.guide = {"over": true, "sails": true, "guns": true, "tips": {}}
	root.get_node("Settings").values.hints = "off"
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	boat.moored = false
	var sea := Vector2.ZERO
	for k in 400:
		sea = Vector2.from_angle(k * 0.61) * (6000.0 + k * 60.0)
		if ships.meetings.open_sea(sea) and gen.router.is_sea(sea):
			break
	boat.global_position = Vector3(sea.x, boat.global_position.y, sea.y)
	await wait(200)
	ships.meetings.meet(player, sea)
	await wait(120)
	var met: Array = get_nodes_in_group("hull").filter(func(h: Node3D) -> bool: return h != boat and h.global_position.distance_to(boat.global_position) < 1800.0)
	if not met.is_empty():
		_look(met[0].global_position)
		await wait(40)
		_shot("horizon")
	var foe: Node3D = load("res://src/view/order_ship.gd").new()
	foe.key = "pTest"
	foe.entry = {"kind": "pirate", "id": 999999, "ship": "brig", "name": "test crew", "power": 60.0, "members": 20, "island": 0, "nature": "cruel", "faction": "", "captain": {"title": "Test"}, "home": 0}
	foe.plan = {"kind": "moor", "pos": sea + Vector2(48, 0), "dir": Vector2(0, -1)}
	ships.add_child(foe)
	foe.global_position = boat.global_position + Vector3(48, 0, 0)
	foe.rotation.y = 0.0
	foe._engaged = true
	foe._you_shot = true
	foe._fire_left = 3.0
	var names := {}
	for i in 1500:
		boat.hull = maxf(boat.hull, boat.stats.hull * 0.5)
		_look(foe.global_position)
		await wait(1)
		if foe._primed and foe._ready_left < 0.75 and not names.has("warning"):
			names.warning = true
			_shot("warning")
		if naval._volley.size() == 1 and not names.has("broadside"):
			names.broadside = true
			await wait(14)
			_look(foe.global_position)
			_shot("broadside")
			break
	foe.hull = foe.max_hull * 0.4
	await wait(150)
	_look(foe.global_position)
	await wait(2)
	naval._guns_left = [0.0, 0.0]
	naval.player_fire(player, foe.global_position + Vector3.UP)
	await wait(24)
	_shot("yours")
	print("PICTURES ", names.keys(), " fps ", Engine.get_frames_per_second())
