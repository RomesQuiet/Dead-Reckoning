extends "res://tests/test_base.gd"
## A shut door is solid (ADR-023, law 2): it stops people, bullets and eyes; it is opened by hand, locked at night when they are
## in, forced with a shoulder, picked crouched, and is gone once broken.

var gen: Node3D
var doors: Node


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "4")


func run() -> void:
	await wait(10)
	await remove_npcs(["Mira", "Rook"])
	gen = get_first_node_in_group("world_gen")
	doors = gen.get_node("Doors")
	var world: Node = root.get_node("World")
	world.clock.minutes = 12.0 * 60.0
	var isl: Dictionary = gen.world.islands[2]
	var mid := Vector3(isl.pos[0], 300.0, isl.pos[1])
	var ground := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	col.shape = box
	ground.add_child(col)
	main.add_child(ground)
	ground.global_position = mid + Vector3(0, -0.5, 0)
	var p := {"type": "house", "name": "GenHouseDoor", "pos": [mid.x, mid.z], "y": mid.y, "rot": 0.0, "size": [9.0, 3.4, 7.0], "floors": 1, "color": "#c9b79a", "roof": "#b5523b", "roof_style": "pitched", "clutter": false}
	gen.world.props.append(p)
	gen._build_props([p])
	var house: Node3D = gen.get_node("GenHouseDoor")
	var hinge: Node3D = house.get_node("DoorHinge")
	player.global_position = mid + Vector3(0, 0.05, 6.5)
	player._yaw = 0.0
	player._model.rotation.y = 0.0
	player._apply_camera_rotation()
	await wait(90)
	var Reach: GDScript = load("res://src/view/reach.gd")
	var a := mid + Vector3(0, 1.2, 6)
	var b := mid + Vector3(0, 1.2, 0)
	check(hinge.has_node("Leaf") and not Reach.clear(player, a, b), "a shut door stops a shot and a look")
	# you, not walking against it: it stays shut and you don't go through
	player.global_position = mid + Vector3(0, 0.05, 4.6)
	await wait(60)
	check(hinge.rotation.y == 0.0, "it does not open by itself because you stand near it")
	player.velocity = Vector3.ZERO
	var hit := KinematicCollision3D.new()
	check(player.test_move(player.global_transform.translated(Vector3.UP * 0.2), Vector3(0, 0, -3.0), hit) and hit.get_collider().name == "Leaf", "it is solid for you")
	Input.action_press("move_forward")
	await wait(70)
	Input.action_release("move_forward")
	check(player.global_position.z < mid.z + 3.0, "walking against it pushes it open, and in you go (z %.2f)" % (player.global_position.z - mid.z))
	await wait(200)
	check(absf(hinge.rotation.y) < 0.01, "it shuts after you")
	player.global_position = mid + Vector3(0, 0.15, 2.2)
	player._model.rotation.y = PI
	await wait(30)
	var errands: Node = root.get_node("Errands")
	check(errands.prompt(player) == "Open the door" and errands.interact(player), "E opens it (%s)" % errands.prompt(player))
	await wait(40)
	check(absf(hinge.rotation.y) > 1.6, "wide")
	check(errands.prompt(player) == "Shut the door" and errands.interact(player), "E shuts it")
	await wait(120)
	check(absf(hinge.rotation.y) < 0.01, "and it stays shut with you beside it (%.2f)" % hinge.rotation.y)
	# somebody else walks up: they open it by hand
	var who: Node3D = main.find_child("Mira", true, false)
	who.set_physics_process(false)
	player.global_position = mid + Vector3(8, 0.05, 12)
	who.global_position = mid + Vector3(0, 0.05, 4.4)
	await wait(90)
	check(absf(hinge.rotation.y) > 1.6, "somebody else opens it as they come")
	# night: they are in, and it is locked
	who._stats.home = [mid.x, mid.z]
	who.global_position = mid + Vector3(3.0, 0.15, -2.0)
	world.clock.minutes = 24.0 * 60.0 * 2.0 + 60.0
	doors._homes.clear()
	await wait(400)
	check(doors.locked(hinge), "at night, with somebody in, it is locked")
	player.global_position = mid + Vector3(0, 0.05, 4.4)
	player._model.rotation.y = 0.0
	Input.action_press("move_forward")
	await wait(60)
	Input.action_release("move_forward")
	check(absf(hinge.rotation.y) < 0.01 and player.global_position.z > mid.z + 3.4, "you can't walk in")
	check(errands.prompt(player) == "Force the door", "you can force it (%s)" % errands.prompt(player))
	player.stealth.crouched = true
	check(errands.prompt(player) == "Pick the lock", "or pick it, crouched (%s)" % errands.prompt(player))
	errands.interact(player)
	await wait(330)
	check(not doors.locked(hinge), "after some seconds the lock gives")
	hinge.set_meta("unlocked", -5)
	player.stealth.crouched = false
	var tries := 0
	while tries < 20 and is_instance_valid(hinge) and hinge.is_inside_tree():
		player.remove_meta("shoulder_at") if player.has_meta("shoulder_at") else null
		doors.use(player)
		tries += 1
		await wait(2)
	check(tries in range(3, 13), "your shoulder breaks it in (%d tries)" % tries)
	check(float(gen.broken.GenHouseDoor.parts.door) == -1.0, "and it is written down as broken")
	gen._rebuild("GenHouseDoor")
	await wait(2)
	check(not gen.get_node("GenHouseDoor").has_node("DoorHinge"), "built again, the house has no door till somebody mends it")
	var region: Dictionary = gen.ledger[isl.get("id", "gen_2")]
	region.market.timber = 500.0
	player.global_position = mid + Vector3(0, 0.05, 300)
	gen.breakage.mend_day(world.clock.minutes + 3000.0)
	gen.breakage.settle()
	check(gen.get_node("GenHouseDoor").has_node("DoorHinge") and float(region.market.timber) < 500.0, "the island hangs a new one, out of its own timber (%.0f left)" % region.market.timber)
