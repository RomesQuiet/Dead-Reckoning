extends "res://tests/test_base.gd"
## Pictures of what the sea does where it meets things: -- /abs/prefix <hour>. SEA_STATE = how rough (0..3), WEATHER.
## posts = the pier from the side, rock = a rock in the shallows, hull = a ship at anchor, lee / open = the same sea behind
## the island and on its weather side, sky = clouds and their shade on the land from high up.

func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var gen: Node = main.get_node("Generated")
	var Waves := preload("res://src/sim/waves.gd")
	main.get_node("HUD/CheatConsole").run("time %s; weather %s" % [args[1], OS.get_environment("WEATHER")])
	main.get_node("HUD").visible = false
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.far = 9000.0
	cam.fov = 60.0
	cam.current = true
	if OS.get_environment("SEA_STATE") != "":
		Waves.locked_state = float(OS.get_environment("SEA_STATE"))
	var dock: Node3D = get_nodes_in_group("dock")[0]
	var a: Vector3 = dock.get_meta("from")
	var b: Vector3 = dock.get_meta("to")
	var out := (b - a).normalized()
	var side := out.cross(Vector3.UP)
	player.global_position = b + Vector3.UP * 0.5 - out * 6.0
	player.set_physics_process(false)
	player.visible = false
	cam.global_position = b + side * 7.0 + Vector3.UP * 1.1 + out * 2.0
	cam.look_at(b - out * 5.0 + Vector3.DOWN * 0.6)
	await wait(420)
	var shot := func(name: String) -> void:
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png("%s_%s.png" % [args[0], name])
	shot.call("posts")
	var sim: Node = gen.get_node("WaterSim")
	var solid := 0
	for x in range(-40, 40):
		for z in range(-40, 40):
			if sim.bridge.SolidAt(b.x + x * 0.45, b.z + z * 0.45):
				solid += 1
	print("> solid cells round the pier's end: ", solid, ", foam at a post: ", snappedf(sim.bridge.Foam(b.x, b.z), 0.01))
	# a rock in the shallows: the nearest solid thing in the water that is not the pier
	var g: RefCounted = gen.terrain.terrain
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = 1
	var rock := Vector3.INF
	for k in 24000:
		var r := 10.0 + k * 0.02
		var p := b + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * r
		var h: float = g.height(p.x, p.z)
		if h < -1.0 and h > -4.0:
			q.position = Vector3(p.x, -0.35, p.z)
			if not space.intersect_point(q, 1).is_empty():
				rock = q.position
				break
	print("> rock: ", rock)
	if rock.is_finite():
		player.global_position = rock + Vector3(4, 0.4, 0)
		var away := (rock - a).normalized()
		cam.global_position = rock + away.rotated(Vector3.UP, 0.8) * 9.0 + Vector3.UP * 2.2
		cam.look_at(rock)
		await wait(400)
		shot.call("rock")
	var ships: Array = get_nodes_in_group("boardable").filter(func(s: Node3D) -> bool: return s.is_inside_tree())
	ships.sort_custom(func(p: Node3D, r: Node3D) -> bool: return p.global_position.distance_to(b) < r.global_position.distance_to(b))
	if not ships.is_empty():
		var s: Node3D = ships[0]
		player.global_position = s.global_position + s.global_basis.x * 12.0
		await wait(240)
		cam.global_position = s.global_position + s.global_basis * Vector3(11, 2.6, -13)
		cam.look_at(s.global_position + s.global_basis * Vector3(0, 0.5, -5))
		await wait(60)
		shot.call("hull")
	Waves.locked_state = -1.0
	var isl: Dictionary = gen.world.islands[0]
	var c := Vector3(isl.pos[0], 0, isl.pos[1])
	var way := Vector3(cos(Waves.swell), 0, sin(Waves.swell))
	for leg: Array in [["lee", 1.0], ["open", -1.0]]:
		var at: Vector3 = c + way * leg[1] * (float(isl.radius) * 1.15 + 120.0)
		player.global_position = Vector3(at.x, 0.0, at.z)
		cam.global_position = at + Vector3.UP * 5.0
		cam.look_at(Vector3(at.x + way.z * 60.0, 0.0, at.z - way.x * 60.0))
		await wait(260)
		print("> ", leg[0], ": state %.2f, exposure %.2f" % [Waves.state, Waves.exposure(at.x, at.z)])
		shot.call(leg[0])
	cam.global_position = c + Vector3(-900, 420, 900)
	cam.look_at(c + Vector3(300, 0, -300))
	await wait(60)
	shot.call("sky")
