extends "res://tests/test_base.gd"
## NOT headless: the warning light, a roll and a slide, boarding over the rails, pirates rowing ashore.
## Godot --path . --script tests/probe_moves.gd -- /abs/prefix


var cam: Camera3D


func _shot(name: String, at: Vector3, from: Vector3) -> void:
	cam.look_at_from_position(at + from, at)
	cam.current = true
	for i in 2:
		await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_cmdline_user_args()[0], name], 0.9)


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await remove_npcs(["Brawler"])
	(main.get_node("HUD") as CanvasLayer).visible = false
	cam = Camera3D.new()
	cam.fov = 45.0
	main.add_child(cam)
	player.god = true
	player.global_position = Vector3(4, 0.1, 4)
	var foe: CharacterBody3D = main.get_node("Brawler")
	foe.global_position = Vector3(4, 0.1, 2.3)
	foe._home = foe.global_position
	foe.weapon = "cutlass"
	foe.set_physics_process(false)
	await wait(90)
	foe._face(player.global_position - foe.global_position)
	foe._swing_at = player
	foe._windup_left = 1.2
	foe._begin_blow("sword_regular_a", 1.2, false)
	await wait(30)
	await _shot("light_coming", foe.global_position + Vector3.UP, Vector3(2.6, 0.7, 0.8))
	for k in 30:
		foe._windup_left -= 1.0 / 60.0
		await physics_frame
	foe._windup_left = 0.2
	await _shot("light_now", foe.global_position + Vector3.UP, Vector3(2.6, 0.7, 0.8))
	foe._windup_left = 0.0

	foe.global_position = Vector3(30, 0.1, 30)
	await wait(30)
	Input.action_press("move_left")
	Input.action_press("dodge")
	await wait(14)
	Input.action_release("dodge")
	await _shot("roll", player.global_position + Vector3.UP * 0.7, Vector3(0.5, 0.8, 3.2))
	Input.action_release("move_left")
	await wait(90)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await wait(40)
	Input.action_press("crouch")
	await wait(16)
	Input.action_release("crouch")
	await _shot("slide", player.global_position + Vector3.UP * 0.5, Vector3(3.0, 0.8, 0.6))
	Input.action_release("move_forward")
	Input.action_release("sprint")

	var life: Node = gen.get_node("ShipLife")
	var naval: Node = root.get_node("Naval")
	var isl: Dictionary = gen.world.islands[0]
	var sea := Vector3(float(isl.pos[0]) + float(isl.radius) + 900.0, -0.3, float(isl.pos[1]))
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	await wait(5)
	player._toggle_boat()
	await wait(90)
	boat.moored = false
	boat.global_position = sea
	for s in get_nodes_in_group("boardable"):
		s.remove_from_group("boardable")
	var m: Node3D = load("res://src/view/merchant_ship.gd").new()
	var home: String = gen.ledger.keys()[1]
	var minutes: float = root.get_node("World").clock.minutes
	var at := sea + Vector3(13, 0, 0)
	m.ship = {"id": 900, "from": home, "to": home, "good": "grain", "amount": 10.0, "depart": minutes, "arrive": minutes + 100000.0,
		"fx": at.x, "fz": at.z, "tx": at.x, "tz": at.z + 1.0, "robbed": false}
	gen.add_child(m)
	m.global_position = at
	m.hold_still(true)
	await wait(150)
	naval._grapple(player, m, true)
	await wait(75)
	await _shot("boarding_over", boat.global_position + Vector3(5, 2, 0), Vector3(1, 6, 17))
	await wait(60)
	await _shot("boarding_over2", boat.global_position + Vector3(4, 2, 0), Vector3(-3, 7, 14))
	await wait(240)
	for n: Node3D in naval.fight.get("crew", []):
		print("RAIDER at ", n.global_position - boat.global_position, " moving ", n.has_meta("transit"))
	await _shot("boarding_fight", boat.global_position + Vector3(0, 2, -1), Vector3(-5.5, 3.0, -1.5))

	# pirates rowing in
	var raids: Node = get_first_node_in_group("raids")
	var town: Array = isl.towns[0].pos
	var mid := Vector3(float(town[0]), 0, float(town[1]))
	player.health.heal_full()
	var shore: Array = raids.shore_off(Vector2(mid.x, mid.z))
	if shore.is_empty():
		check(false, "no shore found")
		return
	var beach := Vector3(shore[0].x, 0, shore[0].y)
	var side := Vector3(shore[1].x, 0, shore[1].y)
	gen.terrain.stream_around(shore[0], 999)
	gen.stream_props(shore[0], 100000)
	player.global_position = beach - side * 25.0 + Vector3.UP * 20.0
	player.set_physics_process(false)
	await wait(30)
	var e := {"id": 1, "name": "the Reds", "nature": "greedy", "coins": 0, "members": 10}
	var bodies: Array = []
	for k in 4:
		var npc: CharacterBody3D = load("res://src/view/npcs/character.tscn").instantiate()
		npc.stats = gen.get_node("OrderShips").soldier("probe_%d" % k, k, shore[0], 0.0, false)
		npc.position = beach + Vector3(k, 3, 0)
		gen.add_child(npc)
		bodies.append(npc)
	await wait(5)
	raids.row_ashore(Vector2(mid.x, mid.z), bodies)
	await wait(240)
	var launch: Node3D = gen.get_node("Launch")
	var right := side.cross(Vector3.UP)
	await _shot("rowing", launch.global_position + Vector3.UP, right * 9.0 + Vector3.UP * 4.0 - side * 3.0)
	while launch.global_position.distance_to(Vector3(beach.x, -0.35, beach.z)) > 0.3:
		await wait(20)
	await wait(25)
	await _shot("stepping_out", launch.global_position + Vector3.UP, right * 9.0 + Vector3.UP * 4.0 - side * 4.0)
	check(true, "filmed")
