extends SceneTree
## NOT headless: people in a plain outdoor light, no world to load (a few seconds): faces, clothes, motions, the character maker.
## Godot --path . --script tests/probe_look.gd -- /abs/prefix <shot,shot|all>     (run it hidden: tests/hidden.ps1)

const Looks := preload("res://src/view/people/looks.gd")
const Rig := preload("res://src/view/rig.gd")
var prefix := ""
var cam: Camera3D
var stage: Node3D


func _initialize() -> void:
	prefix = OS.get_cmdline_user_args()[0]
	var want := OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "all"
	_go.call_deferred(want)


func light(angle := -46.0, turn := 215.0, energy := 1.5) -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.30, 0.46, 0.70)
	mat.sky_horizon_color = Color(0.72, 0.78, 0.82)
	mat.ground_bottom_color = Color(0.20, 0.17, 0.13)
	mat.ground_horizon_color = Color(0.55, 0.52, 0.46)
	sky.sky_material = mat
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.0
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	we.environment = e
	stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(angle, turn, 0)
	sun.light_energy = energy
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	sun.light_angular_distance = 0.5
	stage.add_child(sun)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.36, 0.31, 0.24)
	fm.roughness = 0.95
	floor.material_override = fm
	stage.add_child(floor)
	cam = Camera3D.new()
	stage.add_child(cam)
	cam.current = true


func someone(who: String, p: Dictionary, at: Vector3, yaw := 0.0) -> Rig:
	var n := Node3D.new()
	stage.add_child(n)
	n.position = at
	n.rotation.y = yaw
	var r: Rig = Rig.attach(n, Looks.person(who, p))
	return r


func shot(name: String, from: Vector3, to: Vector3, fov := 35.0, frames := 40) -> void:
	cam.fov = fov
	cam.position = from
	cam.look_at(to)
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png("%s_%s.png" % [prefix, name])
	print("shot ", name)


func all_dressed(limit := 600) -> void:
	for i in limit:
		await process_frame
		var waiting := stage.find_children("Person", "", true, false).filter(func(p: Node) -> bool: return not p.Dressed)
		if waiting.is_empty():
			return


func _go(want: String) -> void:
	var t0 := Time.get_ticks_msec()
	for s in want.split(",") if want != "all" else ["crowd", "faces", "women"]:
		light()
		if s == "crowd":
			var roles := ["", "fisher", "farmer", "trader", "soldier", "captain", "pirate", "miner", "weaver", "thug"]
			for i in roles.size():
				var r := someone("Person %d of %s" % [i, roles[i]], {"female": i % 3 == 2, "role": roles[i], "rover": i % 2 == 1, "culture": ["harbour", "whitewash", "thatch", "northern"][i % 4], "wealth": i / 10.0}, Vector3((i - 4.5) * 0.95, 0, (i % 2) * 0.5))
				r.move(Vector3.ZERO, 0.0)
			await all_dressed()
			await shot("crowd", Vector3(0, 1.5, -11), Vector3(0, 0.95, 0), 38, 90)
		elif s == "faces" or s == "women":
			for i in 6:
				someone("Face %d %s" % [i, s], {"female": s == "women", "role": ["", "fisher", "trader", "pirate", "farmer", "navigator"][i], "culture": ["harbour", "whitewash", "thatch", "northern", "", "thatch"][i], "wealth": 0.4}, Vector3((i - 2.5) * 0.62, 0, 0))
			await all_dressed()
			await shot(s, Vector3(0, 1.62, -3.3), Vector3(0, 1.5, 0), 34, 60)
		elif s.begins_with("close"):  # close0, close1...: one face, near
			var i := int(s.substr(5))
			var r := someone("Close %d" % i, {"female": i % 2 == 1, "role": ["", "", "pirate", "trader", "fisher", "weaver", "captain", "rover"][i % 8], "culture": ["northern", "harbour", "thatch", "whitewash"][i % 4], "wealth": 0.4}, Vector3.ZERO)
			r.look_at(Vector3(0.1, 1.6, -3))
			await all_dressed()
			if OS.get_environment("LOOK_WIND") != "":
				r.manner("", "", 0.0, Vector2(float(OS.get_environment("LOOK_WIND")), 0.2))
			var eye: Vector3 = r.body.BoneAt("Head") + Vector3(0, 0.05, 0)
			await shot(s, eye + Vector3(0.25, 0.02, -0.95), eye + Vector3(0, -0.06, 0), 32, 50)
		elif s.begins_with("moves:"):  # moves:clip+clip+...  each held by somebody, at a few moments
			var clips: PackedStringArray = str(s).substr(6).split("+")
			var each := 3
			for i in clips.size():
				for k in each:
					var r := someone("Mover %d" % i, {"female": clips[i].begins_with("f_"), "role": "fisher"}, Vector3((i * each + k) * 1.15 - clips.size() * each * 1.15 / 2.0 + 0.6, 0, 0), 0.6)
					var clip: String = clips[i].trim_prefix("f_").trim_prefix("m_")
					r.body.Play(clip, 0.0, false, "", true, 0.01)
					r.body.set_process(false)
					var secs: float = r.body.Seconds(clip)
					for q in 40:
						r.body.StepNow(secs * (k + 0.5) / each / 40.0)
					r.body.Asleep = true
			await all_dressed()
			var wide: float = clips.size() * each * 1.15
			await shot("moves_" + clips[0], Vector3(0, 1.4, -wide * 1.62), Vector3(0, 0.80, 0), 10.5, 4)
		elif s.begins_with("held"):  # held: one person for each thing in the hand
			var looks := ["sabre", "cutlass", "knife", "axe", "hammer", "hoe", "goblet", "basket", "lantern", "pistol", "club", "rod"]
			var does := ["one_hand_weapon_idle", "one_hand_weapon_idle", "", "chop_wood", "hammering", "shovel_dig", "cup", "", "idle_lantern", "pistol_idle", "", "fishing_reel"]
			for i in looks.size():
				var r := someone("Holder %d" % i, {"role": "fisher"}, Vector3((i % 6 - 2.5) * 1.25, 0, (i / 6) * -2.2), 0.45)
				preload("res://src/view/weapons.gd").hold(r, looks[i])
				if does[i] != "":
					r.loop(does[i])
			await all_dressed()
			await shot("held", Vector3(0, 2.0, -9.4), Vector3(0, 0.9, -0.8), 38, 30)
		elif s == "maker":  # the character screen, each page
			var screen: Control = load("res://src/view/menu/looks_screen.gd").new()
			root.add_child(screen)
			screen.open(Looks.yours(), "Done")
			for t: String in ["body", "face", "hair", "clothes"]:
				screen.show_tab(t)
				for i in 90:
					await process_frame
				root.get_texture().get_image().save_png("%s_maker_%s.png" % [prefix, t])
			screen.queue_free()
		stage.free()
	print("done in ", Time.get_ticks_msec() - t0, " ms")
	quit()
