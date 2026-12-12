extends "res://tests/test_base.gd"
## Cliffs in the real world (2026-12-07, developer: "it gets stuck here forever"): push up rock too steep to stand on,
## let go, and sooner or later you must be on your feet (or in the water), never hanging there.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var ground: RefCounted = gen.terrain.terrain
	player.god = true
	# Steep spots on the highest mountain, close together so the ground is loaded once.
	var high: Dictionary = gen.world.islands[0]
	for isl: Dictionary in gen.world.islands:
		if float(isl.peak) > float(high.peak):
			high = isl
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spots: Array = []
	var near := Vector2.ZERO
	for i in 20000:
		var p := Vector2(high.pos[0], high.pos[1]) + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * float(high.radius) * 0.9
		if near != Vector2.ZERO:
			p = near + Vector2(rng.randf_range(-90.0, 90.0), rng.randf_range(-90.0, 90.0))
		var rise := Vector2(ground.height(p.x + 1.0, p.y) - ground.height(p.x - 1.0, p.y), ground.height(p.x, p.y + 1.0) - ground.height(p.x, p.y - 1.0)) / 2.0
		if rise.length() > tan(deg_to_rad(55.0)) and ground.height(p.x, p.y) > 10.0:
			near = p if near == Vector2.ZERO else near
			spots.append([p, rise])
			if spots.size() == 6:
				break
	check(spots.size() == 6, "found 6 cliff faces on %s" % high.name)
	gen.terrain.stream_around(near, 999)
	var hung: Array = []
	for spot: Array in spots:
		var p: Vector2 = spot[0]
		player.global_position = Vector3(p.x, ground.height(p.x, p.y) + 0.5, p.y)
		player.velocity = Vector3.ZERO
		player._yaw = atan2(-spot[1].x, -spot[1].y)  # facing uphill
		Input.action_press("move_forward")
		await wait(90)
		Input.action_release("move_forward")
		if player.climb.active:  # (walking into a cliff face grabs it: climbing.gd, 2026-12-10) let go and slide
			player.climb.stop(30.0)
		var footing := false
		for i in 3600:  # a long slide down a high mountain takes a while
			await wait(1)
			if player.is_on_floor() or player.swimming:
				footing = true
				break
		if not footing:
			var at := Vector2(player.global_position.x, player.global_position.z)
			hung.append("%s %.1f m up (moved %.1f m, slope %.0f deg, wall %s, vel %s)" % [str(p.round()), player.global_position.y - ground.height(at.x, at.y), at.distance_to(p), rad_to_deg(atan(player._rise(ground, at).length())), player.is_on_wall(), str(player.velocity.round())])
	check(hung.is_empty(), "never left hanging on a cliff %s" % str(hung))
