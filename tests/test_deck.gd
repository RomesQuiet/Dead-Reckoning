extends "res://tests/test_base.gd"
## Aboard your boat you walk the deck; the cannons need a person: you at one gun, or your crew on your order.


func run() -> void:
	await wait(30)
	await remove_npcs()
	var naval: Node = root.get_node("Naval")
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	boat.global_position = Vector3(0, boat.global_position.y, -400)  # open water
	boat.moored = false
	await wait(10)
	check(player.at_helm and boat.driver == player and boat.deck.guns.size() >= 2, "aboard at the helm, %d cannons on deck" % boat.deck.guns.size())
	Input.action_press("move_forward")
	await wait(200)
	Input.action_release("move_forward")
	var speed: float = boat._speed
	player.leave_helm()
	var heading: float = boat.rotation.y
	var was: Vector3 = boat.global_position
	Input.action_press("move_left")  # now these keys walk, they don't steer
	var local: Vector3 = player.position
	await wait(60)
	Input.action_release("move_left")
	check(boat.driver == null and player.position.distance_to(local) > 0.5 and absf(angle_difference(boat.rotation.y, heading)) < 0.01, "you walk the deck and nobody steers")
	check(boat.global_position.distance_to(was) > speed * 0.5, "she runs on as she was (%.1f m)" % boat.global_position.distance_to(was))
	for k in 40:
		player.position = boat.deck.clamp_to_deck(player.position + Vector3(5, 0, 5))
	check(absf(player.position.x) <= boat.deck.half_beam and absf(player.position.z) <= boat.deck.half_length, "the rails keep you aboard")
	var post: Array = boat.deck._things[1]
	var there: Vector3 = boat.deck.clamp_to_deck(Vector3(post[0], 0, post[1]))
	check(Vector2(there.x - post[0], there.z - post[1]).length() > float(post[2]) + 0.17, "you walk round the mast and the guns, not through them")
	check(boat.touch != null and boat.touch.collision_layer == 4 and boat.collision_layer == 64, "others touch her real shape")
	check(not player.order_broadside(), "with no crew an order from the helm fires nothing")
	var gun: Dictionary = boat.deck.guns[0]
	player.position = boat.deck.clamp_to_deck(gun.at + Vector3(0.4, 0, 0))
	check(player.deck_prompt() == "Fire the cannon" and not boat.deck.gun_near(player.position).is_empty(), "standing at a gun you can fire it")
	await wait(3)
	var dots: Array = boat.deck._arc.filter(func(m: Node3D) -> bool: return m.visible)
	print("arc: ", dots.size(), " dots, aim ", naval.aim_point(boat), " gun ", gun.node.global_position, " first ", dots[0].global_position if dots else Vector3.ZERO)
	check(dots.size() > 4, "the arc of the shot is drawn")
	check(naval.gun_fire(player, gun) and _balls() == 1 and not naval.gun_fire(player, gun), "one ball, then it reloads")
	player.position = boat.deck.clamp_to_deck(boat.deck.helm + Vector3(0, 0, -0.4))
	check(player.deck_prompt() == "Take the helm", "back at the wheel")
	player.take_helm()
	check(player.at_helm and boat.driver == player and not boat.holding, "and you steer again")
	var target := StaticBody3D.new()
	var script := GDScript.new()
	script.source_code = "extends StaticBody3D\nfunc hit_radius() -> float:\n\treturn 4.0\nfunc hit(_d: int, _p: bool) -> void:\n\tpass\n"
	script.reload()
	target.set_script(script)
	main.add_child(target)
	target.global_position = boat.global_position + boat.global_basis.x * 30.0
	target.add_to_group("hull")
	player.crew.append("test_hand")
	await wait(5)
	check(boat.deck._gunners.size() == 1, "your crewman stands to a gun")
	check(player.order_broadside() and _balls() >= 2, "and fires on your order")
	# You aim where you like: no target needed, and the ball comes down there.
	target.free()
	await wait(300)
	var spot: Vector3 = boat.global_position + boat.global_basis.x * 40.0 + boat.global_basis.z * 8.0
	spot.y = -0.4
	naval._guns_left = [0.0, 0.0]
	check(_balls() == 0 and naval.player_fire(player, spot), "an order with nothing there still fires")
	await wait(12)  # (they go off one after the other: the second is laid on the middle)
	var ball: Node3D = _all_balls()[1]
	var last := ball.global_position
	for k in 600:
		if not is_instance_valid(ball):
			break
		last = ball.global_position
		await wait(1)
	check(Vector2(last.x - spot.x, last.z - spot.z).length() < 3.0, "it comes down where you aimed (%.1f m off)" % Vector2(last.x - spot.x, last.z - spot.z).length())
	var gun0: Dictionary = boat.deck.guns[0]
	var across: Vector3 = boat.global_position - boat.global_basis.x * float(gun0.side) * 50.0
	check((naval.lay(boat, gun0, across).velocity as Vector3).dot(boat.global_basis.x * float(gun0.side)) > 0.0, "a gun never fires back across its own deck")
	player.crew.clear()
	player._toggle_boat()
	check(player.at_helm and player._boat == null and not boat.holding, "off the boat")


func _balls() -> int:
	return _all_balls().size()


func _all_balls() -> Array:
	return root.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get_script() == load("res://src/view/cannonball.gd"))
