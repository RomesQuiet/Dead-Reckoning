extends "res://tests/test_base.gd"
## A cannon ashore: E mans it, it fires where you aim, the ball stops on what it hits, E leaves. Prop hitboxes
## follow the model.


func run() -> void:
	await wait(10)
	await remove_npcs([])
	var floor_y := 60.0
	var ground := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	col.shape = box
	ground.add_child(col)
	main.add_child(ground)
	ground.global_position = Vector3(0, floor_y - 0.5, 200)
	var builder: Node3D = load("res://src/view/island_builder.gd").new()
	main.add_child(builder)
	builder.build([{"type": "cannon", "name": "TestGun", "pos": [0.0, 200.0], "y": floor_y, "rot": 0.0}])
	await wait(5)
	var gun := builder.get_node("TestGun") as Node3D
	player.global_position = Vector3(0, floor_y + 0.05, 198.4)
	await wait(20)
	var errands: Node = root.get_node("Errands")
	check(errands.prompt(player) == "Man the cannon", "the prompt offers the gun ('%s')" % errands.prompt(player))
	errands.interact(player)
	await wait(5)
	check(player.land_gun.post == gun, "E mans it")
	var target := Vector3(8, floor_y, 220)
	var shot: Dictionary = player.land_gun.lay(target)
	check(absf(angle_difference(gun.global_rotation.y, atan2(8.0, 20.0))) < 0.01, "the barrel swings to where you aim")
	check(player.land_gun.fire(target), "it fires")
	check(not player.land_gun.fire(target), "and has to be reloaded")
	var last := Vector3.ZERO
	for i in 120:
		await wait(1)
		var found: Node3D = null
		for n in main.get_children():
			if n.get_script() == load("res://src/view/cannonball.gd"):
				found = n
		if found == null:
			break
		last = found.global_position
	check(last.distance_to(target) < 2.5, "the ball lands where you aimed (%.1f m off)" % last.distance_to(target))
	player.land_gun.lay(Vector3(0, floor_y, 100))
	check(absf(angle_difference(gun.global_rotation.y, 0.0)) <= 1.06, "it can't swing right round")
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	player._unhandled_input(press)
	await wait(5)
	check(player.land_gun.post == null, "E leaves it")
	var shapes := 0
	var concave := 0
	for c in gun.get_children():
		if c is CollisionShape3D:
			shapes += 1
			if c.shape is ConcavePolygonShape3D:
				concave += 1
	check(shapes > 0 and shapes == concave, "the hitbox is the model's own shape (%d parts)" % concave)
	var parapet := StaticBody3D.new()
	parapet.name = "MarineWall_test"
	var pc := CollisionShape3D.new()
	var pb := BoxShape3D.new()
	pb.size = Vector3(10, 3, 1)
	pc.shape = pb
	parapet.add_child(pc)
	main.add_child(parapet)
	parapet.global_position = Vector3(0, floor_y + 1.5, 204)
	player.land_gun.man(gun)
	gun.set_meta("ready_at", 0.0)
	await wait(5)
	var far := Vector3(0, floor_y, 260)
	player.land_gun.fire(far)
	await wait(40)
	var flying := false
	for n in main.get_children():
		if n.get_script() == load("res://src/view/cannonball.gd") and n.global_position.z > 206.0:
			flying = true
	check(flying, "the ball clears the battery's own parapet")
