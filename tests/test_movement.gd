extends "res://tests/test_base.gd"
## Walk, jump, board the boat, sail, leave.


func run() -> void:
	await remove_enemies()
	await wait(60)
	check(player.is_on_floor(), "player rests on the ground")

	var start := player.global_position
	Input.action_press("move_forward")
	await wait(60)
	Input.action_release("move_forward")
	var walked := player.global_position.distance_to(start)
	check(walked > 3.0, "walking forward moved %.1f units" % walked)

	Input.action_press("jump")
	await wait(10)
	Input.action_release("jump")
	check(player.global_position.y > 0.3, "jump raised player to y=%.2f" % player.global_position.y)
	await wait(110)
	check(player.is_on_floor(), "player lands again")

	player.global_position = Vector3(0, 0, -29.5)  # shore next to the boat
	await wait(20)
	player._toggle_boat()
	check(player.get_parent() == boat.seat, "player boards boat")
	start = boat.global_position
	Input.action_press("move_forward")
	await wait(120)
	Input.action_release("move_forward")
	var sailed := boat.global_position.distance_to(start)
	check(sailed > 5.0, "boat sailed %.1f units" % sailed)
	player._toggle_boat()
	check(player.get_parent() == main and not player.get_node("CollisionShape3D").disabled, "player leaves boat")
