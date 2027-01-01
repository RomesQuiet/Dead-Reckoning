extends "res://tests/test_base.gd"
## The sea at the shore and the people in it (2026-12-28): waves run up the beach, shove whoever stands in them, a breaker takes your
## legs; somebody who falls in swims to land; spray is thrown; and running over low things, you and others.

const Waves := preload("res://src/sim/waves.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var WaterSim: GDScript = load("res://src/view/water_sim.gd")
	var Spray: GDScript = load("res://src/view/spray.gd")
	var world := root.get_node("World")
	await wait(20)
	var gen: Node = main.get_node("Generated")
	var ground: RefCounted = gen.terrain.terrain
	# a beach: from the island's middle outward, where the ground goes gently under the sea
	var isle: Dictionary = gen.world.islands[0]
	var mid := Vector2(isle.pos[0], isle.pos[1]) if isle.pos is Array else Vector2(isle.pos.x, isle.pos.y)
	var shore := Vector2.ZERO
	var out := Vector2.ZERO
	var gentlest := INF
	for k in 48:
		var d := Vector2.from_angle(k * TAU / 48.0)
		var r := 60.0
		while r < 700.0 and ground.height(mid.x + d.x * r, mid.y + d.y * r) > -0.4:
			r += 1.0
		var rise: float = ground.height(mid.x + d.x * (r - 8.0), mid.y + d.y * (r - 8.0)) - ground.height(mid.x + d.x * (r + 12.0), mid.y + d.y * (r + 12.0))
		if r < 699.0 and absf(rise - 2.0) < gentlest and ground.height(mid.x + d.x * (r + 40.0), mid.y + d.y * (r + 40.0)) < -2.0:
			gentlest = absf(rise - 2.0)
			shore = mid + d * r
			out = d
	check(shore != Vector2.ZERO, "there is a beach")
	Waves.locked_state = 2.0
	world.wind_locked = true
	world.wind = -out * 0.9
	var sand := shore - out * 25.0
	player.global_position = Vector3(sand.x, ground.height(sand.x, sand.y) + 0.2, sand.y)
	gen.terrain.stream_around(sand, 999)
	await wait(240)
	check(WaterSim.live != null and WaterSim.live.bridge.Coast(), "the shallows are simulated here")
	var most := 0.0
	var up := 0.0
	var worst := 0.0
	for i in 1500:  # (swells come in sets, and take a while to get here)
		if i > 420 and most > 0.6 and up > 0.05:
			break
		await wait(1)
		for m: float in [-6.0, -3.0, 0.0, 3.0, 8.0]:
			var p := shore + out * m
			var at := Vector3(p.x, 0, p.y)
			var run: Vector3 = WaterSim.run_at(at)
			most = maxf(most, Vector2(run.x, run.z).length())
			if m < 0.0:
				up = maxf(up, run.y)
			worst = maxf(worst, absf(player.water_surface(Vector3(p.x, 0.0, p.y))))
	check(most > 0.6, "the surf runs (%.1f m/s)" % most)
	check(up > 0.05, "it runs up the sand (%.2f m of water where it was dry)" % up)
	check(worst < 4.0, "and stays water (%.1f m at most)" % worst)
	check(Spray.thrown > 0, "it throws spray (%d)" % Spray.thrown)
	# what it does to somebody standing in it
	var hold := Vector3.ZERO
	for i in 300:
		await wait(1)
		for m: float in [0.0, 3.0, 8.0]:
			var p := shore + out * m
			var s: Vector3 = player.surf_on(Vector3(p.x, 0, p.y), 0.8)
			if Vector2(s.x, s.y).length() > Vector2(hold.x, hold.y).length():
				hold = s
	check(Vector2(hold.x, hold.y).length() > 0.15, "it shoves people (%.2f m/s)" % Vector2(hold.x, hold.y).length())
	check(player.surf_on(player.global_position, 0.0) == Vector3.ZERO, "not on dry sand")
	# somebody who fell in
	var who: Node3D = main.get_node("StartMentor") if main.has_node("StartMentor") else get_nodes_in_group("npc")[0]
	Waves.locked_state = 0.4
	var sea := shore + out * 30.0
	who.set_physics_process(true)
	who.global_position = Vector3(sea.x, -1.6, sea.y)
	who.ensure_model()
	for k in 240:
		await wait(1)
		if who.swimming:
			break
	check(who.swimming, "in deep water they swim")
	var from: float = Vector2(who.global_position.x, who.global_position.z).distance_to(shore)
	for i in 60 * 40:
		await wait(1)
		if not who.swimming and who.global_position.y > -0.9:
			break
	check(not who.swimming, "and make for the land (%.0f m off, now %.0f)" % [from, Vector2(who.global_position.x, who.global_position.z).distance_to(shore)])
	Waves.locked_state = -1.0
	await _vaults(who)


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	main.add_child(body)
	body.global_position = at + Vector3(0, size.y / 2.0, 0)


func _vaults(who: Node3D) -> void:
	var y := 320.0
	var x := player.global_position.x
	var z := player.global_position.z
	_box(Vector3(x, y - 1.0, z), Vector3(60, 1, 60))
	_box(Vector3(x, y, z - 6.0), Vector3(20, 0.9, 0.4))  # a fence
	_box(Vector3(x, y, z - 14.0), Vector3(20, 1.0, 5.0))  # a platform: too wide to go over
	player.climb.stop(0.0)
	player.global_position = Vector3(x, y + 0.05, z)
	player.velocity = Vector3.ZERO
	player._yaw = 0.0
	player.stamina = 100.0
	await wait(20)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var took := 0
	var slow := INF
	for i in 150:
		await wait(1)
		took += 1
		if player.climb.vault.active:
			slow = minf(slow, Vector2(player.velocity.x, player.velocity.z).length())
		if player.global_position.z < z - 7.2:
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check(player.global_position.z < z - 7.0 and slow < INF, "at a run you go over a fence (%d frames)" % took)
	check(slow > 3.0 and slow < INF, "and keep your pace (%.1f m/s)" % slow)
	await wait(40)
	check(absf(player.global_position.y - y) < 0.2, "you land on your feet")
	var v: RefCounted = load("res://src/view/vault.gd").new()
	player.global_position = Vector3(x, y + 0.05, z - 10.9)
	await wait(3)
	check(not v.start(player, Vector3.FORWARD, 6.0), "a wide block is not vaulted")
	player.global_position = Vector3(x + 8.0, y + 0.05, z - 9.0)
	who.global_position = Vector3(x, y + 0.05, z - 5.2)
	who.velocity = Vector3.ZERO
	await wait(5)
	check(who._vault.start(who, Vector3.FORWARD, 5.0), "others can too")
	await wait(50)
	check(who.global_position.z < z - 6.2 and absf(who.global_position.y - y) < 0.3, "and come down behind it (%.1f, %.1f)" % [who.global_position.z - z, who.global_position.y - y])
