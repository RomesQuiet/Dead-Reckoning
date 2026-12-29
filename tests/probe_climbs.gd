extends "res://tests/test_base.gd"
## A robot climbs what really stands in the world (houses from all sides, towers, walls, cliffs) with the keys a player presses
## (jump at it, hold forward) and says how each climb ended. Headless, SMALL_WORLD=4, --fixed-fps 60. HOW=1 = every one that failed.


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


## From `at` (feet on the ground) toward `dir`: {how, up, secs}.
func climb(at: Vector3, dir: Vector3, want: float) -> Dictionary:
	player.climb.stop(0.0)
	player.global_position = at + Vector3.UP * 0.05
	player.velocity = Vector3.ZERO
	player._yaw = atan2(-dir.x, -dir.z)
	player._face(dir, 1.0)
	player.stamina = 100.0
	player.knocked_down_left = 0.0  # (the last one may have ended in a fall)
	player.stunned_left = 0.0
	player.health.current = player.health.maximum
	await wait(8)
	var y0 := player.global_position.y
	Input.action_press("move_forward")
	Input.action_press("jump")
	await wait(3)
	Input.action_release("jump")
	var out := {"how": "never grabbed", "up": 0.0, "secs": 0.0, "at": at, "dir": dir}
	var best := y0
	var still := 0
	var grabs := 0
	var was := false
	var flips := 0
	var facing: Vector3 = player.climb._out
	for f in 60 * 22:
		await wait(1)
		player.stamina = maxf(player.stamina, 60.0)
		if player.climb.active and not was:
			grabs += 1
		was = player.climb.active
		if was and player.climb._out.dot(facing) < 0.5:
			flips += 1
		facing = player.climb._out
		if player.global_position.y > best + 0.05:
			best = player.global_position.y
			still = 0
		else:
			still += 1
		if grabs > 0:
			out.how = "stuck"
		out.secs = f / 60.0
		if not player.climb.active and player.is_on_floor() and player.global_position.y > y0 + want:
			out.how = "top"
			break
		if still > 150:
			break
	out.what = ""
	if out.how != "top":
		var a: Node = player.climb._anchor
		out.what = "%s active %s over %.2f floor %s" % [a.name if a else "-", player.climb.active, player.climb._over, player.is_on_floor()]
	Input.action_release("move_forward")
	out.up = best - y0
	out.grabs = grabs
	out.flips = flips
	return out


func ground(p: Vector2, near: float) -> Vector3:
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, near + 2.5, p.y), Vector3(p.x, near - 5.0, p.y), 1))
	return hit.position if not hit.is_empty() else Vector3.INF


func run() -> void:
	await wait(30)
	await remove_npcs([])
	var gen: Node = main.get_node("Generated")
	var town: Dictionary = gen.world.islands[0].towns[0]
	var c := Vector2(town.pos[0], town.pos[1])
	player.global_position = Vector3(c.x, gen.terrain.terrain.height(c.x, c.y) + 1.0, c.y)
	gen.stream_props(c, 100000)
	gen.terrain.stream_around(c, 999)
	await wait(30)
	var all: Array = []
	var houses: Array = get_nodes_in_group("building").filter(func(h: Node3D) -> bool: return h.has_meta("half") and Vector2(h.global_position.x, h.global_position.z).distance_to(c) < 700.0)
	print("houses ", houses.size())
	for h: Node3D in houses.slice(0, int(OS.get_environment("N")) if OS.get_environment("N") != "" else 14):
		var half: Vector3 = h.get_meta("half")
		for side: int in 4:
			for off: float in [-0.55, 0.1]:
				var n: Vector3 = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)][side]
				var along := Vector3(n.z, 0, n.x)
				var from: Vector3 = h.global_transform * (n * (absf(n.dot(half)) + 0.75) + along * absf(along.dot(half)) * off)
				var g := ground(Vector2(from.x, from.z), h.global_position.y)
				if g == Vector3.INF or absf(g.y - h.global_position.y) > 2.5:
					continue
				var r := await climb(g, -(h.global_basis * n).normalized(), half.y * 2.0 - 1.0)
				r.name = "%s side %d off %.1f" % [h.name, side, off]
				r.kind = "house"
				all.append(r)
	# cliffs
	var isl: Dictionary = gen.world.islands[1]
	var most := 0
	for i: Dictionary in gen.world.islands:  # (the steepest one)
		var n := 0
		for k in 1500:
			var q := Vector2(i.pos[0], i.pos[1]) + Vector2.from_angle(k * 2.4) * float(i.radius) * sqrt(k / 1500.0)
			n += int(absf(gen.terrain.terrain.height(q.x + 1.0, q.y) - gen.terrain.terrain.height(q.x, q.y)) > 1.2)
		if n > most:
			most = n
			isl = i
	print("steep island ", isl.name, " ", most)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cliffs := 0
	for k in 60000:
		if cliffs >= int(OS.get_environment("CLIFFS") if OS.get_environment("CLIFFS") != "" else "30"):
			break
		var a := rng.randf() * TAU
		var q := Vector2(isl.pos[0], isl.pos[1]) + Vector2.from_angle(a) * rng.randf() * float(isl.radius)
		var y: float = gen.terrain.terrain.height(q.x, q.y)
		if y < 1.0:
			continue
		var e := 0.8
		var grad := Vector2(gen.terrain.terrain.height(q.x + e, q.y) - y, gen.terrain.terrain.height(q.x, q.y + e) - y) / e
		if grad.length() < 1.15 or grad.length() < 2.0 and k % 3 == 0:
			continue
		cliffs += 1
		player.climb.stop(0.0)
		player.global_position = Vector3(q.x, y + 3.0, q.y)
		player.velocity = Vector3.ZERO
		gen.terrain.stream_around(q, 999)
		await wait(4)
		var foot := q - grad.normalized() * 1.2
		var g := ground(foot, gen.terrain.terrain.height(foot.x, foot.y))
		if g == Vector3.INF:
			continue
		var r := await climb(g, Vector3(grad.x, 0, grad.y).normalized(), 2.0)
		r.name = "cliff %.0f deg" % rad_to_deg(atan(grad.length()))
		r.kind = "cliff"
		var line := ""
		for i in 14:
			var o := Vector2(player.global_position.x, player.global_position.z) + Vector2(r.dir.x, r.dir.z) * (i * 0.5 - 1.5)
			var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(o.x, player.global_position.y + 9.0, o.y), Vector3(o.x, player.global_position.y - 9.0, o.y), 1))
			line += " %.1f" % (hit.position.y - player.global_position.y) if not hit.is_empty() else " -"
		r.what += " | profile from -1.5 m:" + line
		all.append(r)
	var sum := {}
	for r: Dictionary in all:
		var key := "%s %s" % [r.kind, r.how]
		sum[key] = int(sum.get(key, 0)) + 1
		if r.how != "top" or r.flips > 1 or r.grabs > 2:
			print("BAD %s: %s, %.1f m up, %.1f s, grabs %d, flips %d | %s | at %s" % [r.name, r.how, r.up, r.secs, r.grabs, r.flips, r.what, r.at])
	print("CLIMBS ", sum)
