extends "res://tests/test_base.gd"
## The craft of stealth (ADR-012, second half): hay, bushes, luring, marking, dropping on people, blades, hidden bodies, a stolen uniform,
## blending in, the bell, the hunt and losing them, lamps.

var n: Node3D
var s: RefCounted
var T: RefCounted


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _put(who: Node3D, at: Vector3, yaw := 0.0) -> void:
	who.velocity = Vector3.ZERO
	who.global_position = at
	who.rotation.y = yaw
	who.attention.left = 0.0
	who.pastime.stop(who)


func _calm() -> void:
	s.minds.clear()
	s.hands_left = 0.0
	s.wrong = ""
	T.hunted = 0.0
	T.last_seen = Vector3.INF
	s.light = 1.0
	s._cover = 0.0


func run() -> void:
	var gen: Node = main.get_node("Generated")
	s = player.stealth
	T = s.tricks
	await wait(150)
	var view: Node = gen.get_node("Hideouts")
	var isl: Dictionary = gen.world.islands[0]
	var town: Dictionary = isl.towns[0]
	view.up.clear()
	view.look_round(Vector2(town.pos[0], town.pos[1]))
	var hay: Array = get_nodes_in_group("hideout")
	check(hay.size() >= 2, "hay about the town (%d heaps)" % hay.size())
	var folk: Array = get_nodes_in_group("npc").filter(func(o: Node3D) -> bool: return o.is_physics_processing() and o.role not in ["soldier", "mentor", "trader"] and not o.following and float(o.power) < 2.0)
	check(folk.size() >= 4, "people to try it on")
	n = folk[0]
	for o: Node3D in get_nodes_in_group("npc"):
		if not o in folk.slice(0, 4):
			o.set_physics_process(false)
			o.global_position += Vector3(0, 0, 500)
	for o: Node3D in folk.slice(1, 4):
		o.set_physics_process(false)
		o.global_position += Vector3(0, 0, 500)
	# open ground by a heap
	var h: Node3D = hay[0]
	var spot := Vector3.INF
	for k in 16:
		var d := Vector2.from_angle(k * TAU / 16.0) * 5.0
		var p := h.global_position + Vector3(d.x, 0, d.y)
		p.y = gen.terrain.terrain.height(p.x, p.z) + 0.1
		if absf(p.y - h.global_position.y) < 1.5 and player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, h.global_position + Vector3.UP * 1.9, 1)).is_empty():
			spot = p
			break
	check(spot.is_finite(), "room beside it")

	# --- the hay
	_put(n, spot, atan2(-(h.global_position.x - spot.x), -(h.global_position.z - spot.z)))
	player.global_position = h.global_position + (spot - h.global_position).normalized() * 1.7
	_calm()
	check(s.seen_by(n) > 0.3, "beside the heap they see you")
	var hand: Array = T.at_hand()
	check(not hand.is_empty() and T.hideout() == h, "\"%s\"" % (hand[0] if not hand.is_empty() else ""))
	hand[1].call()
	check(T.inside == h and s.crouched and not player._model.visible and s.seen_by(n) == 0.0, "in it nobody does")
	await wait(3)
	check(player.global_position.distance_to(h.global_position) < 0.5, "and you stay in")
	_put(n, h.global_position + (spot - h.global_position).normalized() * 1.6, n.rotation.y)
	_calm()
	check(s.takedown() and n.bound and not n.visible and n.has_meta("stowed"), "whoever stands by it is pulled in, and lies hidden")
	T.come_out()
	check(player._model.visible and T.inside == null and player.global_position.distance_to(h.global_position) > 1.3, "out again")
	revive(n, spot)
	check(n.visible and not n.has_meta("stowed"), "loose, they climb out")

	# --- a stone and a whistle
	_calm()
	s.crouched = true
	_put(n, spot)
	player.global_position = spot + Vector3(0, 0.1, 9)
	await wait(2)
	var went: Array = T.lure(spot + Vector3(6, 0, 0), 13.0, 2)
	check(n in went and n.has_meta("search") and s.minds[n].mode == "search", "a stone: they go and see")
	await wait(40)
	check(n.action == "search", "(%s)" % n.action)
	check(float(s.minds.get(n, {}).get("a", 0.0)) < 0.95 and not n.hunts, "but suspect nobody")
	n.remove_meta("search")
	_calm()
	n.remove_meta("fooled")
	T._throw = 0.0
	T.whistle()
	check(n.has_meta("search") and n.get_meta("search").distance_to(player.global_position) < 0.5, "a whistle brings them to you")
	n._home = n.global_position + (n.global_position - player.global_position).normalized() * 25.0  # far from where their day has them: they come all the same
	n.set_physics_process(true)
	var off: float = n.global_position.distance_to(player.global_position)
	await wait(150)
	check(n.global_position.distance_to(player.global_position) < off - 1.0, "on their own feet (%.1f -> %.1f m)" % [off, n.global_position.distance_to(player.global_position)])
	n.remove_meta("search")

	# --- from above
	_calm()
	_put(n, spot)
	player.global_position = spot + Vector3(1.8, 4.5, 0.4)
	player.velocity = Vector3.ZERO
	check(T.below() == n, "somebody under you")
	check(s.takedown() and T.leaping == n, "you leap")
	await wait(75)
	check(n.bound and n.health.current < n.health.maximum, "and land on them, with all your weight")
	check(player.global_position.distance_to(spot) < 3.0, "(%.1f m off)" % player.global_position.distance_to(spot))
	revive(n, spot)

	# --- a blade
	_calm()
	var v: Node3D = folk[1]
	v.set_physics_process(true)
	_put(v, spot)
	_put(n, spot + Vector3(0, 0, 300))
	n.set_physics_process(false)
	player.bag["knife"] = 1
	player.select_weapon("knife")
	player.global_position = spot + v.global_basis.z * 1.2
	player._model.global_rotation.y = v.rotation.y
	s.crouched = true
	check(s.mark() == v and s.takedown() and v.dead, "a blade from behind kills")
	check(player.bounty.is_empty() or player.bounty.values().all(func(b: Variant) -> bool: return float(b) == 0.0), "nobody saw: no bounty")
	player.weapon = ""

	# --- marking
	var c: Node3D = folk[2]
	c.set_physics_process(true)
	_put(c, spot)
	T.marks.clear()
	T.marks[c] = {"at": Vector3.ZERO, "ms": 0}
	player.global_position = spot + Vector3(0, 0.1, 5)
	T.slow(0.2)
	check(T.marks[c].at.distance_to(c.global_position) < 0.1, "a marked person is followed while you see them")

	# --- one of the crowd
	_calm()
	s.crouched = false
	player.velocity = Vector3.ZERO
	for k in 2:
		var o: Node3D = [folk[2], folk[3]][k]
		o.set_physics_process(true)
		_put(o, spot + Vector3(1.2 if k == 0 else -1.2, 0, 0.6))
		o.action = "idle"
	player.global_position = spot + Vector3(0, 0.1, 0)
	for k in 5:
		T._blend()
	check(T.blend >= 0.99, "between two people about their day you are one of them")
	check(T.veil(n, 8.0) < 0.2, "and hard to pick out")
	player.velocity = Vector3(6, 0, 0)
	for k in 5:
		T._blend()
	check(T.blend == 0.0, "not if you run")
	player.velocity = Vector3.ZERO

	# --- soldiers: a uniform, the hunt, the bell
	for o: Node3D in [folk[2], folk[3]]:
		o.set_physics_process(false)
		o.global_position += Vector3(0, 0, 400)
	var marine: Node3D = load("res://src/view/npcs/character.tscn").instantiate()
	marine.name = "Marine_test"
	marine.stats = gen.get_node("OrderShips").soldier("test", 0, Vector2(spot.x, spot.z), spot.y, false)
	marine.position = spot
	gen.add_child(marine)
	marine.faction = "navy"
	var second: Node3D = load("res://src/view/npcs/character.tscn").instantiate()
	second.name = "Marine_test2"
	second.stats = gen.get_node("OrderShips").soldier("test", 1, Vector2(spot.x, spot.z), spot.y, false)
	second.position = spot + Vector3(9, 0.3, 0)
	gen.add_child(second)
	second.faction = "navy"
	await wait(5)
	_put(marine, spot)
	player.global_position = spot - marine.global_basis.z * 6.0 + Vector3.UP * 0.1
	_calm()
	s.wrong = "fort"
	var plain: float = s.seen_by(marine)
	T.take_uniform(marine)
	check(T.disguise == "navy" and plain > 0.4 and s.seen_by(marine) < 0.03, "in their uniform you are one of theirs (%.2f before)" % plain)
	player.global_position = spot - marine.global_basis.z * 1.6 + Vector3.UP * 0.1
	check(s.seen_by(marine) > 0.1, "until they look you in the face")
	var saved: Dictionary = s.save_state()
	check(T.uniform and int(player.bag.navy_uniform) == 1 and saved.disguise == "navy", "a thing in your bag, and saved")
	var bell: Node3D = view._stand("alarm_bell", "test", Vector2(spot.x + 14, spot.z), 0.0, "alarm_bell")
	player.global_position = spot - marine.global_basis.z * 5.0 + Vector3.UP * 0.1
	s.wrong = "fort"
	s.minds.clear()
	s.caught(marine)
	check(T.disguise == "" and T.hunted > 30.0 and marine.hunts, "caught: the disguise is gone and he is after you")
	check(T.ringer == second and second.has_meta("hurry"), "the other runs for the bell")
	second.global_position = bell.global_position + Vector3(1.5, 0.2, 0)
	T._ringing()
	check(T.ringer == null and s.minds.has(second) and str(s.minds[second].mode) == "search", "it rings, and they come out to look")
	player.global_position = spot + marine.global_basis.z * 70.0 + Vector3.UP * 0.1
	for k in 20:
		T._hunters(0.2)
	check(not marine.hunts and s.minds.has(marine) and s.minds[marine].at.distance_to(spot) < 9.0, "out of sight: he goes to where he last had you")
	T.hunted = 0.05
	T.slow(0.2)
	check(T.hunted == 0.0 and not T.last_seen.is_finite(), "in the end the hunt is off")
	second.remove_meta("search")
	bell.set_meta("silent", true)
	s.wrong = "fort"
	T.ringer = null
	T._to_the_bell(marine)
	check(T.ringer == null, "a cut bell is no use to them")

	# --- lamps
	var l := MeshInstance3D.new()
	l.add_to_group("lamp")
	gen.add_child(l)
	l.global_position = player.global_position + Vector3(0.5, 2.4, 0)
	s._night = 1.0
	check(T.lamp() == l, "a lamp in reach")
	T.put_out(l)
	check(not l.visible and T.lamp() != l, "out")
	T._out[l] = -5
	T.relight()
	check(l.visible and l.is_in_group("lamp"), "lit again the next evening")
