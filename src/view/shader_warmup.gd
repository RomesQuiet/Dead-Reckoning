extends Node3D
## Shaders are compiled behind the loading screen, not in the middle of play (2026-12-17, developer: "those stutters
## still happen"): the graphics driver compiles a shader the first time something drawn with it comes into view, and
## a 25 s freeze was measured the first time after shaders changed. This draws one tiny quad (and one tiny MultiMesh,
## which compiles separately) with every material in the world and every spatial shader in src/view, in front of the
## camera, for a few frames while the loading screen is up, then tells Loading it is done. The driver keeps what it
## compiled (user://shader_cache, user://vulkan), so later loads only check.

const FRAMES := 4
var _left := FRAMES


func _ready() -> void:
	add_to_group("warming")  # (the loading screen waits for us)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_finish()
		return
	var mats: Array[Material] = []
	var multi: Array[Material] = []
	for g: Node in get_parent().find_children("*", "GeometryInstance3D", true, false):
		var into := multi if g is MultiMeshInstance3D else mats
		for m: Material in _materials_of(g as GeometryInstance3D):
			_add(into, m)
	for m: Material in _shader_files():
		_add(mats, m)
		_add(multi, m)
	for m: Material in preload("res://src/view/ready_looks.gd").all() + preload("res://src/view/arms_maker.gd").warm():
		if not mats.has(m):
			mats.append(m)
	_add(mats, preload("res://src/view/sky.gd").glass())
	_add(mats, preload("res://src/view/sky.gd").window_glow())
	var quad := QuadMesh.new()
	quad.size = Vector2(0.002, 0.002)
	var i := 0
	for m: Material in mats:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		mi.position = Vector3((i % 40) * 0.003 - 0.06, (i / 40) * 0.003 - 0.04, -0.5)
		add_child(mi)
		i += 1
	for m: Material in multi:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = 1
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.position = Vector3((i % 40) * 0.003 - 0.06, (i / 40) * 0.003 - 0.04, -0.5)
		add_child(mmi)
		i += 1
	_hold.call_deferred(cam)
	var loading := get_node_or_null("/root/Loading")
	var saves := get_node_or_null("/root/SaveGame")
	if loading and not (saves and saves.continue_after_load):  # (a save still to be loaded: the bar isn't nearly full yet)
		loading.span(0.0, 1.0)
		loading.step(tr("Preparing the graphics"), 0.88)
	print("Shader warm-up: %d materials, %d on MultiMeshes" % [mats.size(), multi.size()])


## In front of the camera (it moves with it), facing it.
func _hold(cam: Camera3D) -> void:
	reparent(cam, false)
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	_left = FRAMES


func _process(_delta: float) -> void:
	_left -= 1
	if _left <= 0:
		_finish()


func _finish() -> void:
	var llm := get_node_or_null("/root/Llm")
	if llm and DisplayServer.get_name() != "headless":  # the AI now: it fits itself round the memory the world uses
		llm.start()
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.population and DisplayServer.get_name() != "headless":
		gen.population.Tidy()
	remove_from_group("warming")
	var loading := get_node_or_null("/root/Loading")
	if loading:
		loading.done()
	queue_free()


func _add(into: Array[Material], m: Material) -> void:
	if m == null or not (m is ShaderMaterial or m is BaseMaterial3D):
		return
	if into.has(m):
		return
	for other: Material in into:  # one per shader is enough (the parameters don't change what gets compiled)
		if other is ShaderMaterial and m is ShaderMaterial and (other as ShaderMaterial).shader == (m as ShaderMaterial).shader:
			return
	into.append(m)
	if m.next_pass:
		_add(into, m.next_pass)


static func _materials_of(g: GeometryInstance3D) -> Array[Material]:
	var out: Array[Material] = []
	if g.material_override:
		out.append(g.material_override)
	if g.material_overlay:
		out.append(g.material_overlay)
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
		for s in (mesh.get_surface_count() if mesh else 0):
			var o := (g as MeshInstance3D).get_surface_override_material(s)
			if o:
				out.append(o)
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	elif g is GPUParticles3D:
		mesh = (g as GPUParticles3D).draw_pass_1
	if mesh:
		for s in mesh.get_surface_count():
			if mesh.surface_get_material(s):
				out.append(mesh.surface_get_material(s))
	return out


static func _shader_files() -> Array[Material]:
	var out: Array[Material] = []
	var files: Array = Array(DirAccess.get_files_at("res://src/view")) + Array(DirAccess.get_files_at("res://src/view/people")).map(func(f: String) -> String: return "people/" + f)
	for f: String in files:
		if not f.ends_with(".gdshader"):
			continue
		var sh: Shader = load("res://src/view/" + f)
		if sh and sh.get_mode() == Shader.MODE_SPATIAL:
			var m := ShaderMaterial.new()
			m.shader = sh
			out.append(m)
	return out
