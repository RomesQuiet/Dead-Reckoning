extends SceneTree
## NOT headless: every small thing of the ground (litter_maker.gd) and of the houses (house_growth.gd), four of a kind side by side, no
## world needed. tests/hidden.ps1 -Line "--path . --resolution 1800x1100 --script tests/probe_litter.gd -- /abs/prefix"


func _initialize() -> void:
	var prefix: String = OS.get_cmdline_user_args()[0]
	var Litter: GDScript = load("res://src/view/litter_maker.gd")
	var Growth: GDScript = load("res://src/view/house_growth.gd")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8a8f94")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#b8c4d0")
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#7a6a50")
	ground.material_override = gm
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.make_current()
	var kinds := {}
	for b: String in Litter.HERE:
		for t: Array in Litter.table(b):
			kinds[t[0]] = true
	var names: Array = kinds.keys()
	names.sort()
	var holder := Node3D.new()
	root.add_child(holder)
	for i in names.size():
		for v in 2:
			var p: Array = Litter.piece(names[i], v)
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = p[0]
			a[Mesh.ARRAY_NORMAL] = p[1]
			a[Mesh.ARRAY_COLOR] = p[2]
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			_show(holder, m, Growth.material(), Vector3((i % 8) * 2.4 + v * 1.1, 0, (i / 8) * 2.1))
		_label(holder, names[i], Vector3((i % 8) * 2.4 + 0.5, 0.02, (i / 8) * 2.1 + 0.85))
		print("PIECE ", names[i], " ", Litter.piece(names[i], 0)[0].size() / 3, " triangles")
	await process_frame
	for f in 30:
		cam.look_at_from_position(Vector3(9.0, 11.5, 15.0), Vector3(9.0, 0, 4.6))
		await process_frame
	root.get_texture().get_image().save_png(prefix + "_ground.png")
	holder.free()
	holder = Node3D.new()
	root.add_child(holder)
	names = []
	for k: String in Growth.CLIMB:
		names.append("climb:" + k)
	names += ["vine:", "box:hot", "box:mixed", "weeds:temperate", "weeds:desert"]
	for c: String in Growth.HANGS:
		for k: String in Growth.HANGS[c]:
			if not "hang:" + k in names:
				names.append("hang:" + k)
	var x := 0.0
	var y := 0.0
	for n: String in names:
		if n.begins_with("hang") and y == 0.0:
			y = 4.6
			x = 0.0
		var wall := MeshInstance3D.new()
		_show(holder, Growth.mesh(n, 0), Growth.material(), Vector3(x, y + (0.5 if n.begins_with("vine") or n.begins_with("box") else 0.0), 0.02))
		_label(holder, n, Vector3(x, y - 0.95 if y > 0.0 else 3.3, 0.1), true)
		x += 1.35 if n.begins_with("hang") else 2.0
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(60, 12, 0.02)
	back.mesh = bm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("#c8b99c")
	back.material_override = wm
	back.position = Vector3(0, 5, -0.02)
	holder.add_child(back)
	cam.position = Vector3(10.0, 3.2, 14.5)
	cam.look_at(Vector3(10.0, 2.6, 0))
	for f in 30:
		await process_frame
	root.get_texture().get_image().save_png(prefix + "_house.png")
	quit()


func _show(to: Node3D, m: Mesh, mat: Material, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	to.add_child(mi)


func _label(to: Node3D, text: String, at: Vector3, upright := false) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 40
	l.pixel_size = 0.005
	l.modulate = Color.BLACK
	l.outline_size = 0
	l.position = at
	if not upright:
		l.rotation_degrees.x = -70
	to.add_child(l)
