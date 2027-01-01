extends "res://tests/test_base.gd"
## NOT headless: the art pass (2026-12-14) seen from the ground: a street, a house, a beach, a meadow, a rocky slope,
## trees, a far island. Godot --path . --script tests/probe_art.gd -- /abs/prefix [hour] [only-shot-name]
## Saves prefix_<shot>.png. ART_ISLAND=n picks another island (default: the first generated one with a town).

var gen: Node
var t: RefCounted


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	gen = main.get_node("Generated")
	t = gen.terrain.terrain
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[0] if args.size() > 0 else "user://art"
	var hour: String = args[1] if args.size() > 1 else "15"
	var only: String = args[2] if args.size() > 2 else ""
	main.get_node("HUD/CheatConsole").run("time " + hour + "; weather " + (OS.get_environment("WEATHER") if OS.get_environment("WEATHER") != "" else "clear"))
	var i := int(OS.get_environment("ART_ISLAND")) if OS.get_environment("ART_ISLAND") != "" else _town_island()
	for k in gen.world.islands.size():
		print("PROBE island ", k, " ", gen.world.islands[k].get("biome", "?"), " ", gen.world.islands[k].get("culture", "?"), " towns ", gen.world.islands[k].towns.size(), " radius ", int(gen.world.islands[k].radius))
	var isl: Dictionary = gen.world.islands[i]
	var c := Vector2(isl.pos[0], isl.pos[1])
	var town: Dictionary = isl.towns[0]
	var tp := Vector2(town.pos[0], town.pos[1])
	var cam := Camera3D.new()
	cam.far = 8000.0
	cam.fov = 70.0
	main.add_child(cam)
	cam.current = true
	(main.get_node("HUD") as CanvasLayer).visible = false
	var shots := []
	# street: from the square toward the dock
	var dock_dir := (tp - c).normalized() if tp.distance_to(c) > 1.0 else Vector2(1, 0)
	shots.append(["street", tp + dock_dir * 6.0, tp - dock_dir * 30.0, 1.7])
	shots.append(["house", tp + dock_dir.orthogonal() * 22.0, tp + dock_dir.orthogonal() * 40.0, 1.7])
	var beach := _find(c, float(isl.radius), func(x: float, z: float, h: float, s: float) -> bool: return h > 0.3 and h < 1.6 and s < 0.15)
	var sea_dir := (beach - c).normalized()
	shots.append(["beach", beach - sea_dir * 6.0, beach + sea_dir * 30.0 + sea_dir.orthogonal() * 12.0, 1.6])
	var edge := _find(c, float(isl.radius) * 1.2, func(x: float, z: float, h: float, s: float) -> bool: return h > -0.15 and h < 0.25 and s < 0.12)
	var along := (edge - c).normalized().orthogonal()
	shots.append(["surf", edge - (edge - c).normalized() * 4.0, edge + along * 25.0 + (edge - c).normalized() * 6.0, 1.7])
	var meadow := _find(c, float(isl.radius) * 0.7, func(x: float, z: float, h: float, s: float) -> bool: return h > 6.0 and s < 0.12 and tp.distance_to(Vector2(x, z)) > 120.0)
	shots.append(["meadow", meadow, meadow + Vector2(40, 15), 1.7])
	var rocky := _find(c, float(isl.radius) * 0.8, func(x: float, z: float, h: float, s: float) -> bool: return h > 10.0 and s > 0.5 and s < 0.9)
	shots.append(["rocky", rocky + Vector2(-14, -10), rocky + Vector2(6, 4), 2.5])
	shots.append(["house2", tp, tp, 1.7])
	var dress: Node = main.get_node("Generated/Dressing")
	for want: Array in [["yard", ["cabbages", "leeks", "beans"]], ["hens", ["hen_house"]], ["heap", ["handcart", "hay_heap"]]]:  # (dressing_view.gd)
		if not want[0] in only.split(","):
			continue
		for n in 81:
			var cell := Vector2i(floori(tp.x / 32.0), floori(tp.y / 32.0)) + Vector2i(n % 9 - 4, n / 9 - 4)
			var got := false
			var plan: Dictionary = dress.plan(cell)
			for k: String in plan:
				if k.get_slice("#", 0) in want[1]:
					var o: Vector3 = plan[k][0].origin
					shots.append([want[0], Vector2(o.x, o.z) + (tp - Vector2(o.x, o.z)).normalized().rotated(2.2) * 6.5, Vector2(o.x, o.z), 1.9])
					got = true
					break
			if got:
				break
	shots.append(["brick", tp, tp, 1.7])  # the nearest brick house, close (masonry_view)
	shots.append(["stone", tp, tp, 1.7])
	shots.append(["boards", tp, tp, 1.7])
	shots.append(["plaster", tp, tp, 1.7])
	shots.append(["market", tp, tp, 1.7])
	shots.append(["rooftops", tp + dock_dir * 45.0 + dock_dir.orthogonal() * 20.0, tp - dock_dir * 10.0, 22.0])
	shots.append(["fountain", tp + dock_dir * 7.0 + dock_dir.orthogonal() * 3.0, tp, 1.7])
	var peak := c
	var top := -INF
	for n in 900:  # the highest ground on the island
		var a := float(n) * 2.399
		var p := c + Vector2(cos(a), sin(a)) * float(isl.radius) * sqrt(float(n) / 900.0)
		var hh: float = t.height(p.x, p.y)
		if hh > top:
			top = hh
			peak = p
	var away := (c - peak).normalized() if c.distance_to(peak) > 10.0 else Vector2(1, 0)
	shots.append(["mountain", peak + away * 500.0, peak, 2.0])
	shots.append(["mountain_near", peak + away * 250.0, peak, 2.0])
	shots.append(["vista", c + dock_dir * float(isl.radius) * 0.55, c - dock_dir * float(isl.radius) * 0.6, 45.0])
	shots.append(["far", c + dock_dir * (float(isl.radius) + 900.0), c, 30.0])
	shots.append(["low_sun", meadow + Vector2(-10, 5), meadow + Vector2(60, -10), 1.7])
	shots.append(["room", tp, tp, 1.7])  # inside the house nearest the square
	if "forest" in only.split(","):  # where most trees stand together
		var Flora = load("res://src/sim/flora.gd")
		var many := -1
		var wood := c
		for n in 160:
			var a := float(n) * 2.399
			var o := ((c + Vector2(cos(a), sin(a)) * float(isl.radius) * sqrt(float(n) / 160.0)) / 64.0).floor() * 64.0
			var trees: Array = Flora.scatter(t, i, gen.terrain._biomes[i], o, 64.0).filter(func(q: Dictionary) -> bool: return not (q.kind in ["bush", "fern", "reed", "grass"]))
			if trees.size() > many:
				many = trees.size()
				wood = o + Vector2(32, 32)
		print("PROBE forest: ", many, " plants round ", wood)
		shots.append(["forest", wood + Vector2(-26, -14), wood + Vector2(10, 6), 1.7])
		shots.append(["forest_out", wood + Vector2(-90, -60), wood, 3.0])
	for s: Array in shots:
		if only != "" and not only.split(",").has(s[0]) and not (s[0] == "forest_out" and "forest" in only.split(",")):
			continue
		var at: Vector2 = s[1]
		var look: Vector2 = s[2]
		if s[0] in ["house", "house2", "brick", "stone", "boards", "plaster"]:  # the front of the house nearest the square (or the 8th nearest)
			var near := tp
			if s[0] in ["brick", "stone", "boards", "plaster"]:  # the nearest house in the world with walls of that kind
				var HSx = load("res://src/view/house_style.gd")
				var want: String = {"brick": "Brick", "stone": "Stone", "boards": "Siding", "plaster": "Plaster"}[s[0]]
				var best := 1e12
				for q: Dictionary in gen.world.props:
					if q.get("type", "") == "house" and HSx.wall_tex(q) == want and (s[0] != "plaster" or _front_patch(q)):  # (plaster: one broken down to the rubble on its front)
						var d := Vector2(q.pos[0], q.pos[1]).distance_squared_to(tp)
						if d < best:
							best = d
							near = Vector2(q.pos[0], q.pos[1])
				print("PROBE ", s[0], " house at ", near)
				player.global_position = Vector3(near.x, t.height(near.x, near.y) + 1.0, near.y)
			gen.stream_props(near, 100000)
			await wait(30)
			var hs: Array = root.get_tree().get_nodes_in_group("building").filter(func(b: Node3D) -> bool: return b.has_meta("half"))
			if s[0] in ["brick", "stone", "boards", "plaster"]:
				var kind: String = s[0]
				hs = hs.filter(func(b: Node3D) -> bool: return b.find_children("Facade", "MeshInstance3D", true, false).any(func(f: Node) -> bool: return f.has_meta("masonry") and f.get_meta("masonry")[2] == kind))
			hs.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Vector2(a.global_position.x, a.global_position.z).distance_to(near) < Vector2(b.global_position.x, b.global_position.z).distance_to(near))
			if not hs.is_empty():
				var h: Node3D = hs[mini(8 if s[0] == "house2" else 0, hs.size() - 1)]
				if OS.get_environment("ART_LIST") != "":  # (debug: every mesh on the front of that house, left of the door)
					var half_h: Vector3 = h.get_meta("half")
					var probe_box := AABB(Vector3(-half_h.x, 0.8, half_h.z - 0.4), Vector3(half_h.x - 0.9, 1.8, 0.8))
					print("LIST house ", h.name, " half ", half_h)
					for vi: Node in h.find_children("*", "VisualInstance3D", true, false):
						if not (vi is MeshInstance3D):
							print("LIST other ", h.get_path_to(vi), " ", vi.get_class(), " at ", h.to_local((vi as Node3D).global_position))
					for q2: Dictionary in gen.world.props:
						if q2.get("name", "") == String(h.name):
							var FA = load("res://src/view/facade.gd")
							var fo = FA.new()
							fo._grammar(q2)
							print("LIST prop ", q2, " style ", fo.style, " rows ", fo.rows, " shop ", fo.shop, " arcade ", fo.arcade)
							var arr2: Dictionary = FA.arrays(q2, 0.3, 3.4, Vector2(1.6, 2.4), 0)
							print("LIST panes ", arr2.panes)
							var wv: PackedVector3Array = arr2.wall[Mesh.ARRAY_VERTEX]
							for ti in range(0, wv.size(), 3):
								if absf(wv[ti].z - half_h.z) < 0.01 and absf(wv[ti + 1].z - half_h.z) < 0.01 and absf(wv[ti + 2].z - half_h.z) < 0.01:
									print("LIST front tri ", wv[ti], wv[ti + 1], wv[ti + 2])
							for sname: String in arr2:
								if sname != "panes" and not (arr2[sname] as Array).is_empty():
									var cnt := 0
									for v: Vector3 in (arr2[sname][Mesh.ARRAY_VERTEX] as PackedVector3Array):
										if v.x < -0.85 and v.z > half_h.z - 0.3:
											cnt += 1
									var lo3 := Vector3(99, 99, 99)
									var hi3 := -lo3
									for v3: Vector3 in (arr2[sname][Mesh.ARRAY_VERTEX] as PackedVector3Array):
										if v3.x < -0.85 and v3.z > half_h.z - 0.3:
											lo3 = lo3.min(v3)
											hi3 = hi3.max(v3)
									print("LIST surface ", sname, " front-left: ", cnt, " ", lo3, " .. ", hi3)
					for m: MeshInstance3D in h.find_children("*", "MeshInstance3D", true, false):
						var lb: AABB = h.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
						if lb.intersects(probe_box) and lb.size.x < 4.0 or (m.mesh is BoxMesh and m.get_parent() == h):
							print("LIST ", h.get_path_to(m), " ", lb, " tint ", (m.material_override as ShaderMaterial).get_shader_parameter("tint") if m.material_override is ShaderMaterial else "-")
				var front: Vector3 = h.global_transform * (Vector3(-2.5, 1.7, 8.0) if s[0] in ["brick", "stone", "boards", "plaster"] else Vector3(-3.5, 1.7, 9.5))
				var aim: Vector3 = h.global_transform * Vector3(0, 2.5, 0)
				at = Vector2(front.x, front.z)
				look = Vector2(aim.x, aim.z)
				if OS.get_environment("ART_LIST") != "":  # (debug: straight at the left front window)
					var hz: float = (h.get_meta("half") as Vector3).z
					var f2: Vector3 = h.global_transform * Vector3(-1.7, 0, hz + 2.5)
					var a2: Vector3 = h.global_transform * Vector3(-1.7, 0, 0)
					at = Vector2(f2.x, f2.z)
					look = Vector2(a2.x, a2.z)
		var indoors := Vector3.INF
		if s[0] == "room":
			gen.stream_props(tp, 100000)
			await wait(30)
			var rooms: Array = root.get_tree().get_nodes_in_group("building").filter(func(b: Node3D) -> bool: return b.has_meta("half") and (b.get_meta("half") as Vector3).x > 3.4)
			rooms.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Vector2(a.global_position.x, a.global_position.z).distance_to(tp) < Vector2(b.global_position.x, b.global_position.z).distance_to(tp))
			if not rooms.is_empty():
				var hf: Vector3 = rooms[0].get_meta("half")
				print("PROBE room in ", rooms[0].name, " half ", hf)
				indoors = rooms[0].global_transform * Vector3(-hf.x + 0.9, 1.75, -hf.z + 0.9)
				var to: Vector3 = rooms[0].global_transform * Vector3(hf.x - 0.4, 1.0, hf.z - 1.6)
				at = Vector2(indoors.x, indoors.z)
				look = Vector2(to.x, to.z)
		if s[0] == "fountain":  # close to the fountain nearest the square
			gen.stream_props(tp, 100000)
			await wait(30)
			var ws: Array = gen.find_children("Water", "MeshInstance3D", true, false).filter(func(w: Node3D) -> bool: return w.is_inside_tree())
			ws.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Vector2(a.global_position.x, a.global_position.z).distance_to(tp) < Vector2(b.global_position.x, b.global_position.z).distance_to(tp))
			if not ws.is_empty():
				var fw: Vector3 = (ws[0] as Node3D).global_position
				at = Vector2(fw.x + 4.2, fw.z + 3.0)
				look = Vector2(fw.x, fw.z)
		if s[0] == "market":  # in front of the stall nearest the square
			gen.stream_props(tp, 100000)
			await wait(30)
			var st: Array = gen.find_children("*Stall*", "Node3D", true, false).filter(func(b: Node3D) -> bool: return b.is_inside_tree())
			st.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Vector2(a.global_position.x, a.global_position.z).distance_to(tp) < Vector2(b.global_position.x, b.global_position.z).distance_to(tp))
			if not st.is_empty():
				var sn: Node3D = st[0]
				var fr: Vector3 = sn.global_transform * Vector3(1.5, 1.6, 5.5)
				var am: Vector3 = sn.global_transform * Vector3(0, 1.0, 0)
				at = Vector2(fr.x, fr.z)
				look = Vector2(am.x, am.z)
		if s[0] == "low_sun":
			main.get_node("HUD/CheatConsole").run("time 18.6")
		var gy := maxf(t.height(at.x, at.y), -0.4)
		player.global_position = Vector3(at.x, gy + 1.0, at.y)
		gen.terrain.stream_around(at, 999)
		gen.stream_props(at, 100000)
		await wait(240)
		cam.global_position = Vector3(at.x, gy + float(s[3]), at.y)
		var ly := maxf(t.height(look.x, look.y), -0.4) + (1.2 if s[0] != "far" else 40.0)
		if String(s[0]).begins_with("mountain"):
			ly = maxf(t.height(look.x, look.y), -0.4) * 0.6
		if indoors.is_finite():
			cam.global_position = indoors
			ly = indoors.y - 0.5
		cam.look_at(Vector3(look.x, ly, look.y))
		player.global_position = cam.global_position + (cam.global_position - Vector3(look.x, ly, look.y)).normalized() * 3.0
		await wait(60)
		for f in 900:  # (the paving is built on workers)
			if main.get_node("Generated/Dressing").laid(at):
				break
			await wait(1)
		_close_menus()
		await wait(4)
		for hide: String in OS.get_environment("ART_HIDE").split(",", false):  # (debug: hide terrain layers, e.g. Fine,Far)
			for ch: Node in gen.find_children("*", "", true, false):  # (Stones = the rocks, MultiMeshes on the chunks; any part of a name matches)
				var stone: bool = ch is MultiMeshInstance3D and ch.material_override is ShaderMaterial and String(ch.material_override.shader.resource_path).ends_with("rock.gdshader")
				if ch is Node3D and ((hide == "Stones" and stone) or (hide == "ALL" and ch.get_parent() == gen.terrain) or (hide != "Stones" and hide != "ALL" and String(ch.name).contains(hide))):
					ch.visible = false
		await wait(2)
		if OS.get_environment("ART_ENV") != "":  # (debug: the same picture once more for each setting turned off, "ssao_enabled,ssr_enabled")
			var e: Environment = main.get_node("WorldEnvironment").environment
			for off: String in OS.get_environment("ART_ENV").split(","):
				if off == "eye":  # (without the eye getting used to the dark)
					var kept: CameraAttributes = main.get_node("WorldEnvironment").camera_attributes
					main.get_node("WorldEnvironment").camera_attributes = null
					await wait(12)
					RenderingServer.force_draw()
					root.get_texture().get_image().save_png("%s_%s_no_eye.png" % [prefix, s[0]])
					main.get_node("WorldEnvironment").camera_attributes = kept
					await wait(90)
					continue
				if off.begins_with("soft") or off == "point":  # (soft0 .. soft5: the shadows' filter; point: a sun without a disc)
					var sun0 := main.get_node("Sun") as DirectionalLight3D
					if off == "point":
						sun0.light_angular_distance = 0.0
					else:
						RenderingServer.directional_soft_shadow_filter_set_quality(int(off.substr(4)))
					await wait(12)
					RenderingServer.force_draw()
					root.get_texture().get_image().save_png("%s_%s_%s.png" % [prefix, s[0], off])
					RenderingServer.directional_soft_shadow_filter_set_quality(2)
					sun0.light_angular_distance = 0.5
					continue
				var was: Variant = e.get(off)
				e.set(off, false)
				await wait(12)
				RenderingServer.force_draw()
				root.get_texture().get_image().save_png("%s_%s_no_%s.png" % [prefix, s[0], off])
				e.set(off, was)
			for l: Node in root.find_children("*", "DirectionalLight3D", true, false):
				l.shadow_enabled = false
			await wait(12)
			RenderingServer.force_draw()
			root.get_texture().get_image().save_png("%s_%s_no_shadow.png" % [prefix, s[0]])
			for l: Node in root.find_children("*", "DirectionalLight3D", true, false):
				l.shadow_enabled = true
			await wait(4)
		if OS.get_environment("ART_NOSHADOW") != "":  # (debug: is it a shadow?)
			for l: Node in root.find_children("*", "DirectionalLight3D", true, false):
				l.shadow_enabled = false
			await wait(3)
		if OS.get_environment("ART_NAMES") != "":  # (debug: every kind of node under the ground, digits folded)
			var kinds := {}
			var rx := RegEx.create_from_string("-?\\d+")
			for k: Node in gen.terrain.find_children("*", "", true, false):
				var key := "%s %s %s" % [rx.sub(String(k.name), "N", true), k.get_class(), str(k.get("material_override").shader.resource_path) if k.get("material_override") is ShaderMaterial else ""]
				kinds[key] = int(kinds.get(key, 0)) + 1
			for key: String in kinds:
				print("NAME %5d  %s" % [kinds[key], key])
		if OS.get_environment("ART_KIDS") != "":  # (debug: what a node holds, e.g. a ground chunk)
			var nd: Node = gen.terrain.find_child(OS.get_environment("ART_KIDS"), true, false)
			for k: Node in (nd.find_children("*", "", true, false) if nd else []):
				if k is MeshInstance3D and k.mesh is ArrayMesh:
					var arr: Array = (k.mesh as ArrayMesh).surface_get_arrays(0)
					var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
					var low := 0
					var sum := 0.0
					for v: Vector3 in nrm:
						sum += v.y
						low += 1 if v.y < 0.2 else 0
					print("GROUND %s verts %d  normal.y avg %.2f  below 0.2: %d  aabb %s  uv2 %s" % [k.name, nrm.size(), sum / maxf(nrm.size(), 1), low, str(k.get_aabb()), str(arr[Mesh.ARRAY_TEX_UV2] != null)])
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					for vi: int in [0, 40, 3280, 6520, 6560]:
						var w: Vector3 = (k as Node3D).global_transform * vs[vi]
						print("  vertex %d at (%.0f, %.0f): mesh %.1f  terrain.height %.1f  height_fast %.1f" % [vi, w.x, w.z, w.y, t.height(w.x, w.z), t.height_fast(w.x, w.z)])
				var km: Variant = k.get("material_override")
				print("KID %s %s %s vis=%s" % [k.name, k.get_class(), (km.shader.resource_path if km is ShaderMaterial else str(km)) if km else "", str(k.visible) if k is Node3D else "-"])
		if OS.get_environment("ART_PIXEL") != "":  # (debug: every mesh whose box the ray through this pixel crosses, "x,y" of 1280x720)
			var px: PackedStringArray = OS.get_environment("ART_PIXEL").split(",")
			var sp := Vector2(float(px[0]), float(px[1])) * (Vector2(root.get_visible_rect().size) / Vector2(1280, 720))
			var o := cam.project_ray_origin(sp)
			var dir := cam.project_ray_normal(sp)
			for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				if m.is_visible_in_tree() and m.mesh and (m.global_transform * m.get_aabb()).intersects_segment(o, o + dir * 3000.0):
					var mat: Material = m.material_override if m.material_override else m.mesh.surface_get_material(0)
					print("PIXEL %s  %s  dist %.0f" % [m.get_path(), (mat as ShaderMaterial).shader.resource_path if mat is ShaderMaterial else str(mat), o.distance_to(m.global_position)])
		if OS.get_environment("ART_WHAT") != "":  # (debug: what is drawn in the middle of the picture)
			var fwd := -cam.global_basis.z
			var hit := cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + fwd * 400.0))
			print("WHAT %s: physics hit %s at %.1f m" % [s[0], str(hit.get("collider", "nothing")), cam.global_position.distance_to(hit.get("position", cam.global_position))])
			for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				if not m.is_visible_in_tree() or m.mesh == null:
					continue
				var box := m.global_transform * m.get_aabb()
				if box.intersects_segment(cam.global_position, cam.global_position + fwd * 60.0):
					var mat: Material = m.material_override if m.material_override else m.mesh.surface_get_material(0)
					print("WHAT   mesh %s (%s) shader %s" % [m.get_path(), m.mesh.get_class(), (mat as ShaderMaterial).shader.resource_path if mat is ShaderMaterial else str(mat)])
		if OS.get_environment("ART_PICK") != "":  # (debug: which mesh draws the pixel ART_PICK = "x,y")
			var px: PackedStringArray = OS.get_environment("ART_PICK").split(",")
			var pp := Vector2i(int(px[0]), int(px[1]))
			RenderingServer.force_draw()
			var base_c: Color = root.get_texture().get_image().get_pixelv(pp)
			print("PICK base ", base_c)
			for m: Node in gen.find_children("*", "GeometryInstance3D", true, false):
				var g3 := m as GeometryInstance3D
				if not g3.is_visible_in_tree() or g3.global_position.distance_to(cam.global_position) > 40.0:
					continue
				g3.visible = false
				await wait(1)
				RenderingServer.force_draw()
				var c2: Color = root.get_texture().get_image().get_pixelv(pp)
				g3.visible = true
				if absf(c2.v - base_c.v) > 0.08:
					var mm := m as MeshInstance3D
					print("PICK ", gen.get_path_to(m), " ", m.get_class(), " -> ", c2, " aabb ", mm.get_aabb() if mm else AABB(), " pos ", mm.position if mm else Vector3(), " surfaces ", mm.mesh.get_surface_count() if mm and mm.mesh else 0, " mat ", (mm.mesh.surface_get_material(0) if mm and mm.mesh else null), " ", (mm.mesh.surface_get_material(0).get_shader_parameter("tint") if mm and mm.mesh and mm.mesh.surface_get_material(0) is ShaderMaterial else ""), " override ", mm.material_override if mm else null, " cast ", mm.cast_shadow if mm else -1, " vis ", mm.visibility_range_end if mm else 0.0)
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png(prefix + "_" + str(s[0]) + ".png")
		print("shot ", s[0], " at ", at)


func _town_island() -> int:
	for k in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[k]
		if k > 0 and isl.get("towns", []).size() > 0 and int(isl.towns[0].get("houses", 0)) > 12:
			return k
	return 0


## A spot on the island within `r` of `c` that `ok(x, z, height, slope)` accepts (slope = 1 - normal.y-ish).
func _find(c: Vector2, r: float, ok: Callable) -> Vector2:
	for n in 4000:
		var a := float(n) * 2.399
		var d := r * sqrt(float(n) / 4000.0)
		var p := c + Vector2(cos(a), sin(a)) * d
		var h: float = t.height(p.x, p.y)
		var dx: float = t.height(p.x + 2.0, p.y) - t.height(p.x - 2.0, p.y)
		var dz: float = t.height(p.x, p.y + 2.0) - t.height(p.x, p.y - 2.0)
		var s := Vector2(dx, dz).length() / 4.0
		if ok.call(p.x, p.y, h, s):
			return p
	return c


func _close_menus() -> void:
	for m: Node in root.find_children("*", "CanvasLayer", true, false):
		if m.has_method("is_open") and m.has_method("close") and m.is_open():
			m.close()
	root.get_tree().paused = false


func _front_patch(q: Dictionary) -> bool:
	var st: Array = load("res://src/view/facade.gd").relief_arrays(q, 0.3, 3.4, Vector2(1.6, 2.4), 0, "plaster", 0.0).stone
	if st.is_empty():
		return false
	for v: Vector3 in (st[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		if v.z > float(q.size[2]) / 2.0 - 0.05 and v.x < 0.0:
			return true
	return false
