extends "res://tests/test_base.gd"
## NOT headless (ADR-002): a pirate ship and your boat trading broadsides. Screenshot + FPS.
## Godot --path . --script tests/probe_seafight.gd -- /path/fight.png


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var naval: Node = root.get_node("Naval")
	await wait(30)
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	var start: Dictionary = gen.world.islands[0]
	var sea := Vector2(start.pos[0], start.pos[1]) + Vector2(1, 0) * (float(start.radius) + 350.0)
	boat.global_position = Vector3(sea.x, boat.global_position.y, sea.y)
	await wait(300)  # let the world settle (ground streaming) before measuring
	var ship: Node3D = preload("res://src/view/pirate_ship.gd").new()
	ship.crew_id = "probe"
	ship.crew_name = "the probe crew"
	ship.home = sea + Vector2(300, 0)
	gen.add_child(ship)
	ship.global_position = boat.global_position + Vector3(25, 0, 12)
	player._yaw = atan2(-(ship.global_position.x - boat.global_position.x), -(ship.global_position.z - boat.global_position.z)) - boat.global_rotation.y
	player._apply_camera_rotation()
	for k in 2:  # (three broadsides sink it)
		naval._reload_left = 0.0
		naval.player_fire(player)
		await wait(25)
	if is_instance_valid(ship):
		ship._fire_left = 0.0
	await wait(20)
	print("FPS in a sea fight: %d  (your hull %d, theirs %d)" % [Engine.get_frames_per_second(), boat.hull, ship.hull if is_instance_valid(ship) else 0])
	var args := OS.get_cmdline_user_args()
	root.get_texture().get_image().save_png(args[0] if args.size() > 0 else "user://fight.png")
