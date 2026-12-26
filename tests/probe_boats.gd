extends SceneTree
## NOT headless: the ships of src/view/ship_model.gd in plain daylight, no world to load. One picture for each shot:
## Godot --path . --script tests/probe_boats.gd -- /abs/prefix <class>[:livery][@view],...      views: side, stern, bow, deck, top
## STYLE='{"hull":"#223344","sail_look":"stripes",...}' dresses them (src/sim/ship_style.gd).

const ShipModel := preload("res://src/view/ship_model.gd")
const Order := preload("res://src/sim/order.gd")


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var stage := Node3D.new()
	root.add_child(stage)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.30, 0.46, 0.70)
	mat.sky_horizon_color = Color(0.72, 0.78, 0.82)
	mat.ground_bottom_color = Color(0.05, 0.12, 0.18)
	mat.ground_horizon_color = Color(0.55, 0.62, 0.66)
	sky.sky_material = mat
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	we.environment = e
	stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 40, 0)
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	stage.add_child(sun)
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	sea.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.03, 0.09, 0.12)
	sm.roughness = 0.12
	sea.material_override = sm
	sea.position.y = 0.0
	stage.add_child(sea)
	var cam := Camera3D.new()
	cam.fov = 40.0
	stage.add_child(cam)
	cam.current = true
	RenderingServer.global_shader_parameter_set("sun_dir", Vector4(0.5, 0.6, 0.6, 1.5))
	load("res://src/view/cloth.gd").blow(Vector2(0.35, -0.45), 0.016)
	var style: Dictionary = JSON.parse_string(OS.get_environment("STYLE")) if OS.get_environment("STYLE") != "" else {}
	for shot: String in args[1].split(","):
		var view := shot.get_slice("@", 1) if shot.contains("@") else "side"
		var kind := shot.get_slice("@", 0).get_slice(":", 0)
		var livery := shot.get_slice("@", 0).get_slice(":", 1) if shot.get_slice("@", 0).contains(":") else "player"
		var length := float({"merchant": 28.0}.get(kind, Order.ship(kind).length if kind != "merchant" else 28.0))
		var t0 := Time.get_ticks_usec()
		var m: Node3D = ShipModel.make(kind, length, livery, {"warship": 2, "man_of_war": 3, "frigate": 1, "galleon": 2}.get(kind, 0), style)
		var t1 := Time.get_ticks_usec()
		m.set_process(false)
		stage.add_child(m)
		while m.coarse:
			m.coarse = not ShipModel.refine(m)
			await process_frame
		var tris := 0
		for mi: MeshInstance3D in m.find_children("Near", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				tris += mi.mesh.surface_get_array_index_len(s) / 3
		print("BOAT %s far copy %.1f ms, fine after %.0f ms, %d triangles" % [shot, (t1 - t0) / 1000.0, (Time.get_ticks_usec() - t1) / 1000.0, tris])
		var c: Dictionary = ShipModel.CLASSES[kind]
		var deck := float(c.deck)
		var high: float = (m.get_meta("top") as Vector3).y
		match view:
			"side": cam.look_at_from_position(Vector3(length * 0.95, high * 0.32, length * 0.55), Vector3(0, high * 0.36, -length * 0.04))
			"far": cam.look_at_from_position(Vector3(190, 14, 40), Vector3(0, high * 0.36, 0))
			"stern": cam.look_at_from_position(Vector3(length * 0.20, deck + length * 0.10, length * 0.90), Vector3(0, deck * 0.9, length * 0.3))
			"bow": cam.look_at_from_position(Vector3(length * 0.30, deck + length * 0.05, -length * 0.86), Vector3(0, deck, -length * 0.38))
			"deck": cam.look_at_from_position(Vector3(length * float(c.beam) * 0.2, ShipModel._deck(c, length, 0.8) + 2.1, length * 0.40), Vector3(0, deck + 0.2, -length * 0.1))
			"top": cam.look_at_from_position(Vector3(length * 0.25, high * 0.95, length * 0.35), Vector3(0, deck, -length * 0.05))
		for i in 12:
			await process_frame
		root.get_texture().get_image().save_png("%s_%s.png" % [args[0], shot.replace(":", "_").replace("@", "_")])
		m.free()
	quit()
