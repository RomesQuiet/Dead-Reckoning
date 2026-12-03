extends "res://tests/test_base.gd"
## NOT headless: the REAL game's generated start island. Screenshot + FPS, looking toward the first island.
## Godot --path . --script tests/probe_start.gd -- /path/start.png


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var first: Dictionary = gen.world.islands[1]
	var dir := Vector2(first.pos[0], first.pos[1]).normalized()
	player._yaw = atan2(-dir.x, -dir.y)
	player._apply_camera_rotation()
	var mentor: Node = gen.get_node("StartMentor")
	mentor.say_line("Feeling better? Come talk to me.", 30.0)
	await wait(300)
	print("Start island %s, %.0f m across; FPS %d" % [gen.world.islands[0].name, gen.world.islands[0].radius * 2.0, Engine.get_frames_per_second()])
	print("Frame cost: %d triangles, %d draw calls, %d objects (heat-proof, unlike FPS)" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	var args := OS.get_cmdline_user_args()
	root.get_texture().get_image().save_png(args[0] if args.size() > 0 else "user://start.png")
