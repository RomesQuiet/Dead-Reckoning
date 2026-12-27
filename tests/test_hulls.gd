extends "res://tests/test_base.gd"
## 2026-12-27, developer: "boats are always turning 180 degrees instantly"; "my old boat went through the merchant boat! the
## crew was gone!". Ships come about in an arc, hulls stop hulls, and a crew you leave is still aboard.

const Helm := preload("res://src/sim/helm.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _arc() -> void:
	for size: float in [3.5, 12.5, 30.0]:  # out and back along a line, as a trader's lane does
		var pos := Vector2.ZERO
		var fwd := Vector2.RIGHT
		var speed := 5.0
		var worst := 0.0
		var jump := 0.0
		var off := 0.0
		for k in 6000:
			var s := fposmod(k / 60.0 * 5.0, 400.0)
			var goal := Vector2(s if s < 200.0 else 400.0 - s, 0.0)
			var pace := Vector2(5.0 if s < 200.0 else -5.0, 0.0)
			var was := fwd
			var at := pos
			var to := Helm.step(pos, fwd, speed, goal, pace, Vector2.ZERO, size, 1.0 / 60.0)
			pos = to[0]
			fwd = to[1]
			speed = to[2]
			worst = maxf(worst, absf(was.angle_to(fwd)))
			jump = maxf(jump, at.distance_to(pos))
			if absf(s - 100.0) < 1.0 or absf(s - 300.0) < 1.0:
				off = maxf(off, pos.distance_to(goal))
		check(worst <= Helm.rate(size) / 60.0 + 0.0001 and jump * 60.0 < 13.0, "a hull of %d m turns back without a jerk (%.1f deg/s, at most %.1f m/s)" % [size * 2.2, rad_to_deg(worst) * 60.0, jump * 60.0])
		check(off < size * 2.5 + 12.0, "...and is on her course again half way (%.0f m off)" % off)


func run() -> void:
	_arc()
	var naval: Node = root.get_node("Naval")
	var gen: Node = main.get_node("Generated")
	var boat: Node3D = main.get_node("Boat")
	await wait(150)
	var s: Node3D = null
	for c: Node3D in get_nodes_in_group("traffic_ship"):
		s = c
		break
	check(s != null, "a trader is about")
	if s == null:
		return
	var life: Node = gen.get_node("ShipLife")
	player.global_position = s.global_position + s.global_basis.x * 20.0
	boat.moored = false
	boat.global_position = Vector3(player.global_position.x, boat.global_position.y, player.global_position.z)
	player._toggle_boat(boat)
	await wait(50)
	naval.board_by_force(player, s)
	await wait(10)
	var crew: Array = naval.fight.crew.duplicate()
	crew[0].take_hit(9999, player.global_position, 0.0, "player")
	await wait(5)
	player.global_position = boat.global_position + Vector3(0, 0, 40.0)  # off her: the fight is broken off
	await wait(20)
	check(naval.fight.is_empty() and is_instance_valid(s), "you left the fight, she sails on")
	check(crew.all(func(n: Variant) -> bool: return is_instance_valid(n) and n.visible) and life.aboard(s).size() == crew.size(), "her %d people are still aboard" % crew.size())
	check(crew[0].knocked_out, "whoever you knocked down still lies there")
	# she gives up; you take her helm; then your old boat is in the way
	for n: Node3D in crew:
		if not n.knocked_out:
			n.take_hit(9999, player.global_position, 0.0, "player")
	await wait(80)
	var prize: Node3D = null
	for b: Node3D in get_nodes_in_group("boat"):
		if b.prize:
			prize = b
	check(prize != null and prize.souls.size() == crew.size(), "nobody left standing: she is a prize, with her %d people on the deck" % (prize.souls.size() if prize else -1))
	if prize == null:
		return
	var deep := Vector3(prize.global_position.x, boat._float_height, prize.global_position.z)
	var apart: float = prize.hit_radius() + boat.hit_radius() + 6.0
	for driven: Node3D in [boat, prize]:
		var other: Node3D = prize if driven == boat else boat
		if player._boat:
			player._toggle_boat()
		other.global_position = deep
		other.rotation.y = PI / 2.0  # broadside on
		driven.global_position = deep + Vector3(0, 0, apart)
		driven.rotation.y = 0.0
		player.global_position = driven.global_position + Vector3.UP
		player._toggle_boat(driven)
		var inside := 0
		var near := INF
		Input.action_press("move_forward")
		driven.cheat_speed = 3.0
		for k in 420:
			await wait(1)
			other.global_position = deep
			near = minf(near, driven.global_position.distance_to(deep))
			inside += 1 if driven.ShipModel.hits(other, driven.global_position) or driven.ShipModel.hits(driven, other.global_position) else 0
		Input.action_release("move_forward")
		check(player._boat == driven and inside == 0 and near < apart - 4.0, "%s runs into %s and never into her hull (nearest %.1f m, from %.1f m; steps inside: %d)" % [driven.name, other.name, near, apart, inside])
