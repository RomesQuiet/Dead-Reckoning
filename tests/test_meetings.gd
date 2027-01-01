extends "res://tests/test_base.gd"
## 2026-12-28 (developer: "improve ship spawn on sea and combat on sea"): somebody crosses your way on the open sea
## (src/view/meetings.gd), nobody comes or goes before your eyes, and a sea fight can be read and won by good sailing.

const Combat := preload("res://src/sim/combat.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _balls() -> Array:
	return root.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get_script() == load("res://src/view/cannonball.gd") and not n.is_queued_for_deletion())


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var ships: Node = gen.get_node("OrderShips")
	var meet: Node = ships.meetings
	var naval: Node = root.get_node("Naval")
	var world: Node = root.get_node("World")
	var boat: Node3D = main.get_node("Boat")
	await wait(30)
	world.wind_locked = true
	world.wind = Vector2(0.0, 0.6)

	# 1. The open sea: a spot far off every coast
	var spot := Vector2.ZERO
	for k in 400:
		var q := Vector2.from_angle(k * 0.61) * (9000.0 + k * 60.0)
		if meet.open_sea(q) and gen.router.is_sea(q) and not gen.world.islands.any(func(i: Dictionary) -> bool: return q.distance_to(Vector2(i.pos[0], i.pos[1])) < float(i.radius) + 4000.0):
			spot = q
			break
	check(spot != Vector2.ZERO and not meet.open_sea(Vector2(gen.world.islands[1].pos[0], gen.world.islands[1].pos[1])), "open water is told from a coast")
	player.global_position = boat.global_position + Vector3.UP * 2.0
	player._toggle_boat(boat)
	boat.moored = false
	boat.global_position = Vector3(spot.x, boat.global_position.y, spot.y)
	player.guide = {"over": true, "sails": true, "tips": {}}
	ships.refresh(boat.global_position)
	await wait(90)
	check(not meet.company(spot), "alone out here")
	meet._alone = 1000.0
	for i in 200:
		await wait(1)
		if meet.company(Vector2(boat.global_position.x, boat.global_position.z)):
			break
	check(not meet.on.is_empty() or not meet.traders.is_empty(), "after a while somebody comes")
	check(root.get_node("SaveGame").message.contains("horizon"), "and the lookout says where (\"%s\")" % root.get_node("SaveGame").message)
	meet.on.clear()
	meet._tidy(Vector2(1e6, 1e6))

	# Many of them: real ones, from far off, passing close, in the end gone back
	var kinds := {}
	var here := Vector2(boat.global_position.x, boat.global_position.z)
	for k in 24:
		var key: String = meet.meet(player, here)
		if key == "":
			continue
		if meet.on.has(key):
			var e: Dictionary = meet.on[key].e
			kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
			var line: PackedVector2Array = meet.on[key].plan.pts
			var near: float = Geometry2D.get_closest_point_to_segment(here, line[0], line[1]).distance_to(here)
			if k < 6:
				check(line[0].distance_to(here) > 1500.0 and near < 900.0 and str(e.ship) != "", "%s %s comes from %.0f m off and passes within %.0f m" % [e.kind, str(e.get("name", e.get("label", ""))), line[0].distance_to(here), near])
			if e.kind == "pirate":
				check(float(e.power) < player.power() * 60.0, "no terror of the seas for a beginner (%.0f)" % float(e.power))
		else:
			kinds.trader = int(kinds.get("trader", 0)) + 1
		var were: int = gen.get_node("Traffic")._all.size()
		meet.on.clear()
		meet._tidy(Vector2(1e6, 1e6))
		if key.begins_with("lane"):
			check(gen.get_node("Traffic")._all.size() == were - 1 and not gen.get_node("Traffic")._gone.has(key), "passed: she is back on her own lane") if int(kinds.trader) == 1 else null
	check(kinds.size() >= 2, "traders, pirates, Marines (%s)" % str(kinds))

	# 2. A sea fight that can be read
	var foe: Node3D = load("res://src/view/order_ship.gd").new()
	foe.key = "pTest"
	foe.entry = {"kind": "pirate", "id": 999999, "ship": "brig", "name": "test crew", "power": 60.0, "members": 20, "island": 0, "nature": "greedy", "faction": "", "captain": {"title": "Test"}, "home": 0}
	foe.plan = {"kind": "moor", "pos": here + Vector2(45, 0), "dir": Vector2(0, -1)}
	ships.add_child(foe)
	foe.set_physics_process(false)
	foe.global_position = boat.global_position + Vector3(45, 0, 0)
	foe.global_basis = Basis.IDENTITY
	boat.global_basis = Basis.IDENTITY
	for b: Node in _balls():
		b.free()
	naval.fire(foe, boat, 10, false, 4)
	check(_balls().size() == 1, "a broadside does not go off all at once")
	await wait(40)
	check(_balls().size() + int((float(boat.stats.hull) - boat.hull) / 5.0) >= 3, "gun after gun")
	boat.velocity = Vector3(0, 0, -9)
	check(naval._hard_to_hit(boat) > naval._hard_to_hit(foe) and boat.lead().length() > 8.0, "a moving ship is aimed ahead of, and harder to hit")
	boat.velocity = Vector3.ZERO
	player.xp = 0
	var green: float = naval._hard_to_hit(boat)
	player.xp = 1000000
	check(green > naval._hard_to_hit(boat) * 1.3, "worse gunners against a beginner")
	player.xp = 0

	# Raking and chain shot
	var ball: Node3D = load("res://src/view/cannonball.gd").new()
	root.add_child(ball)
	ball.set_physics_process(false)
	ball.velocity = Vector3(0, 0, 35)
	check(ball.rakes(foe), "down her length: raked")
	ball.velocity = Vector3(35, 0, 0)
	check(not ball.rakes(foe), "into her side: not")
	ball.kind = "chain"
	ball.by_player = true
	ball.shooter = boat
	ball._shot_effect(foe)
	check(naval.rigging(foe) < 0.6 and not foe._still, "chain shot: she goes on at half her speed")
	ball._shot_effect(foe)
	check(foe._still, "...and lies still when hit again before it is mended")
	foe.hold_still(false)
	ball.by_player = false
	ball.shooter = foe
	ball._shot_effect(boat)
	check(naval.rigging(boat) < 0.6, "they can do it to you")
	ball.queue_free()

	# The warning before a broadside, and one at a time
	foe._engaged = true
	var second: Node3D = load("res://src/view/order_ship.gd").new()
	second.key = "pTest2"
	second.entry = foe.entry
	second.plan = foe.plan
	ships.add_child(second)
	second.set_physics_process(false)
	check(not naval.may_engage(second), "a beginner fights one ship at a time")
	player.xp = 1000000
	check(naval.may_engage(second), "...a captain of name takes them as they come")
	second.free()
	player.xp = 0
	foe._you_shot = true
	foe.quarrel = {"why": "rob", "grace": 0.0, "terms": []}
	foe._fire_left = 0.5
	boat.remove_meta("rig_cut_until")
	foe.remove_meta("rig_cut_until")
	for b: Node in _balls():
		b.free()
	naval._volley.clear()
	foe.set_physics_process(true)
	var warned_at := -1
	var shot_at := -1
	for i in 900:
		await wait(1)
		boat.hull = boat.stats.hull
		if warned_at < 0 and foe._primed:
			warned_at = i
		if not foe._primed and shot_at < 0:
			warned_at = -1
		if not _balls().is_empty():
			shot_at = i
			break
	check(shot_at > 0, "she fires")
	check(foe._fire_left > 4.5, "a beginner has longer between broadsides (%.1f s)" % foe._fire_left)
	foe.set_physics_process(false)
	foe._primed = false
	foe.free()

	# 3. Nobody goes before your eyes
	var cam := player.get_viewport().get_camera_3d()
	var on := Vector3(-cam.global_basis.z.x, 0.0, -cam.global_basis.z.z).normalized()  # (on the water, where ships are: straight down the camera's line lies under the sea floor)
	var mast := Vector3(cam.global_position.x, 0.0, cam.global_position.z)
	check(ships._watched(mast + on * 500.0) and not ships._watched(mast - on * 500.0) and not ships._watched(mast + on * 1600.0), "watched ahead of you; not behind, and not in the haze")
