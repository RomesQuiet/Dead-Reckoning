extends "res://tests/test_base.gd"
## NOT headless: the sea at work, six pictures of each: -- /abs/prefix surf,storm,crown,bow (SEA_STATE for the surf; WIND 0..1.5)

const Waves := preload("res://src/sim/waves.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var world := root.get_node("World")
	var gen: Node = main.get_node("Generated")
	var ground: RefCounted = gen.terrain.terrain
	main.get_node("HUD").visible = false
	var hour := OS.get_environment("HOUR") if OS.get_environment("HOUR") != "" else "10"
	main.get_node("HUD/CheatConsole").run("time %s; weather %s" % [hour, OS.get_environment("WEATHER") if OS.get_environment("WEATHER") != "" else "clear"])
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.far = 6000.0
	cam.fov = 62.0
	cam.current = true
	var isle: Dictionary = gen.world.islands[0]
	var mid := Vector2(isle.pos[0], isle.pos[1])
	var shore := Vector2.ZERO
	var out := Vector2.ZERO
	var best := INF
	for k in 64:
		var d := Vector2.from_angle(k * TAU / 64.0)
		var r := 60.0
		while r < 700.0 and ground.height(mid.x + d.x * r, mid.y + d.y * r) > -0.4:
			r += 1.0
		var p := mid + d * r
		var rise: float = ground.height(p.x - d.x * 8.0, p.y - d.y * 8.0) - ground.height(p.x + d.x * 12.0, p.y + d.y * 12.0)
		var near_dock := 0.0
		for dock: Node3D in get_nodes_in_group("dock"):
			if Vector2(dock.global_position.x, dock.global_position.z).distance_to(p) < 60.0:
				near_dock = 5.0
		if r < 699.0 and absf(rise - (float(OS.get_environment("RISE")) if OS.get_environment("RISE") != "" else 2.2)) + near_dock < best:
			best = absf(rise - (float(OS.get_environment("RISE")) if OS.get_environment("RISE") != "" else 2.2)) + near_dock
			shore = p
			out = d
	world.wind_locked = true
	world.wind = -out * float(OS.get_environment("WIND") if OS.get_environment("WIND") != "" else "0.8")
	Waves.locked_state = float(OS.get_environment("SEA_STATE")) if OS.get_environment("SEA_STATE") != "" else 1.2
	var side := Vector2(-out.y, out.x)
	var at := func(o: float, s: float, y: float) -> Vector3:
		var p := shore + out * o + side * s
		return Vector3(p.x, y, p.y)
	var shots := func(name: String, n: int, gap: int) -> void:
		for i in n:
			await wait(gap)
			RenderingServer.force_draw()
			root.get_texture().get_image().save_jpg("%s_%s%d.jpg" % [args[0], name, i])
	var spot := func(o: float, s: float) -> Vector3:
		var p: Vector3 = at.call(o, s, 0.0)
		return Vector3(p.x, maxf(ground.height(p.x, p.z), -2.0) + 0.1, p.z)
	for what: String in args[1].split(","):
		match what:
			"surf":
				player.global_position = spot.call(1.0, 0.0)
				cam.global_position = at.call(-7.0, 11.0, 2.4)
				cam.look_at(at.call(9.0, -4.0, -0.4))
				await wait(420)
				await shots.call("surf", 6, 40)
			"storm":
				player.global_position = at.call(260.0, 0.0, 0.0)
				world.wind = -out * 1.3
				Waves.locked_state = 4.0
				cam.global_position = at.call(260.0, 0.0, 5.0)
				cam.look_at(at.call(320.0, 40.0, -1.0))
				await wait(300)
				await shots.call("storm", 6, 25)
			"crown":
				player.global_position = at.call(40.0, 0.0, 0.0)
				cam.global_position = at.call(40.0, 7.0, 1.6)
				cam.look_at(at.call(48.0, 0.0, 0.6))
				await wait(240)
				for k in 3:
					load("res://src/view/splash.gd").burst(self, at.call(48.0, k * -4.0, -0.4), [0.3, 0.9, 1.5][k])
				await shots.call("crown", 6, 9)
			"bow":
				var boat: Node3D = get_first_node_in_group("boat")
				Waves.locked_state = 1.8
				boat.global_position = at.call(130.0, 0.0, boat.global_position.y)
				boat.look_at(boat.global_position + Vector3(side.x, 0, side.y))
				boat.moored = false
				boat.board(player) if boat.has_method("board") else null
				boat.cheat_speed = 2.0
				Input.action_press("move_forward")
				for i in 6:
					await wait(60 if i == 0 else 30)
					var f := -boat.global_basis.z
					cam.global_position = boat.global_position + f * 7.0 + f.cross(Vector3.UP) * 7.0 + Vector3.UP * 2.6
					cam.look_at(boat.global_position + f * 1.5 + Vector3.UP * 0.6)
					RenderingServer.force_draw()
					root.get_texture().get_image().save_jpg("%s_bow%d.jpg" % [args[0], i])
	print("spray thrown: ", load("res://src/view/spray.gd").thrown)
	check(true, "x")
