extends SceneTree
## NOT headless: every tree, plant, rock and prop the game builds in code, alone in a studio, one picture each
## (2026-12-16, developer: "refine the textures and triangles, taking captures of every single one of them").
## Godot --path . --script tests/probe_gallery.gd -- /abs/prefix   -> prefix_tree_<kind>.png, _rock_<kind>_<v>.png, _prop_<kind>.png
## Prints the triangle count of each (lod 0).

const TreeMaker := preload("res://src/view/tree_maker.gd")
const RockMaker := preload("res://src/view/rock_maker.gd")
const PropMaker := preload("res://src/view/prop_maker.gd")

var _cam: Camera3D
var _stage: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var prefix: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://gallery"
	_studio()
	for kind: String in TreeMaker.SPECS:
		await _shoot(_multi(TreeMaker.mesh(kind, 0), Color(0.5, 0.0, 0.0, 0.0)), "%s_tree_%s.png" % [prefix, kind])
	for kind: String in RockMaker.KINDS:
		for v in mini(2, int(RockMaker.KINDS[kind].variants)):
			var m := _multi(RockMaker.mesh(kind, v), Color(0.55, 0.53, 0.5, 5.0 / 16.0))
			m.material_override = RockMaker.material()
			await _shoot(m, "%s_rock_%s_%d.png" % [prefix, kind, v])
	for kind: String in PropMaker.KINDS:
		await _shoot(PropMaker.make(kind, 7), "%s_prop_%s.png" % [prefix, kind])
	quit()


## One instance in a MultiMesh: the plant and rock shaders read their per-instance data (colour, layer, dryness).
func _multi(mesh: Mesh, custom: Color) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_custom_data(0, custom)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	return mi


func _shoot(n: Node3D, path: String) -> void:
	for c in _stage.get_children():
		c.queue_free()
	_stage.add_child(n)
	await process_frame
	var box := AABB()
	var first := true
	for g: Node in [n] + n.find_children("*", "GeometryInstance3D", true, false):
		if g is VisualInstance3D:
			var b: AABB = (g as VisualInstance3D).global_transform * (g as VisualInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
	var size := maxf(box.size.length(), 0.3)
	var centre := box.get_center()
	_cam.global_position = centre + Vector3(0.75, 0.42, 1.0).normalized() * size * 1.25
	_cam.look_at(centre)
	for i in 20:
		await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(path)
	var tris := 0
	for g: Node in [n] + n.find_children("*", "", true, false):
		var mesh: Mesh = g.multimesh.mesh if g is MultiMeshInstance3D else (g.mesh if g is MeshInstance3D else null)
		if mesh:
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				tris += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
	print("GALLERY %s  %d triangles  %.1f m" % [path.get_file(), tris, box.size.y])


func _studio() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.6
	w.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.4, 0.34)
	gm.roughness = 1.0
	ground.material_override = gm
	w.add_child(ground)
	_stage = Node3D.new()
	w.add_child(_stage)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	w.add_child(_cam)
	_cam.current = true
