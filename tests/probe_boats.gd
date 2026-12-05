extends SceneTree
## NOT headless: every boat model in a row, seen from above-side, a red marker at -Z (the game's "forward") and a blue one at +Z.
## Godot --path . --script tests/probe_boats.gd -- /abs/out.png file1.glb file2.glb ...
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.8, 0.95)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var x := 0.0
	for i in range(1, args.size()):
		var m: Node3D = (load(args[i]) as PackedScene).instantiate()
		m.position.x = x
		root.add_child(m)
		var box := AABB(Vector3.ZERO, Vector3(4, 4, 10))
		for s in [-1.0, 1.0]:
			var mk := MeshInstance3D.new()
			mk.mesh = SphereMesh.new()
			mk.scale = Vector3.ONE * 0.6
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color.RED if s < 0.0 else Color.BLUE
			mk.material_override = mat
			mk.position = Vector3(x, 0.5, s * 4.0)
			root.add_child(mk)
		x += 7.0
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(x * 0.5, 14.0, 12.0), Vector3(x * 0.5, 0, 0))
	cam.fov = 60.0
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(args[0])
	quit()
