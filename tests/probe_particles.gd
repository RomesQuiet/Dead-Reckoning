extends "res://tests/test_base.gd"
## NOT headless: the effects that fly (smoke, dust, blast, splinters, sparks, splash), in a row by day and by night.
## tests/hidden.ps1 -Line "--path . --script tests/probe_particles.gd -- C:/abs/prefix"

const Ball := preload("res://src/view/cannonball.gd")
const Sparks := preload("res://src/view/sparks.gd")
const Spray := preload("res://src/view/spray.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var console: Node = main.get_node("HUD/CheatConsole")
	(main.get_node("HUD") as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = 4000.0
	main.add_child(cam)
	for hour: float in [12.0, 22.0]:
		console.run("time %s; weather clear" % hour)
		await wait(120)
		var at: Vector3 = player.global_position
		cam.global_position = at + Vector3(0, 2.6, 9.0)
		cam.look_at(at + Vector3(0, 1.6, 0))
		cam.current = true
		player.visible = false
		for moment: int in [8, 40]:
			var p := at + Vector3(0, 1.2, 0)
			Ball.puff(main, p + Vector3(-6, 0, 0), Vector3(5, 0, 0), Color(0.85, 0.83, 0.8, 0.6), 2.6, 2.6, 0.7)  # cannon smoke
			Ball.puff(main, p + Vector3(-3, 0, 0), Vector3.UP * 2.0, Color(0.55, 0.48, 0.38, 0.8), 1.0)  # dust
			Ball.puff(main, p + Vector3(-1, 0, 0), Vector3.UP * 5.0, Color(0.32, 0.3, 0.28, 0.9), 1.5)  # blast
			Ball.puff(main, p + Vector3(-1, 0, 0), Vector3.UP * 7.0, Color(1.0, 0.62, 0.22), 0.5)
			Ball.puff(main, p + Vector3(1, 0, 0), Vector3.UP * 2.0, Color(0.55, 0.4, 0.22), 0.12)  # splinters
			Sparks.at(main, p + Vector3(2.5, 0.3, 0), 1.2)
			Spray.crown(p + Vector3(5, -0.8, 0), 0.8)
			await wait(moment)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s_%d_%d.png" % [out, int(hour), moment])
			await wait(240)
	print("PROBE done")
