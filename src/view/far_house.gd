extends RefCounted
## Houses from afar (2026-12-26): a house is some 35 drawn pieces, so 40 houses were half of what a big town drew, and past
## 120 m they weren't drawn at all. Beyond NEAR each is one piece now, in one material that all houses share (far_house.gdshader),
## and stays in sight to FAR. The mesh is worked out on a worker thread from the same arrays the parts were made from
## (src/bridge/FarHouseBridge.cs); until it is ready the parts show as before.

const NEAR := 50.0
const FAR := 1400.0
const SKIP := ["Inside", "Bed", "Chest", "Prop_", "Tiles", "Masonry", "Worksite"]  ## not seen from out there

static var _mat: ShaderMaterial
static var _tasks := {}  ## task id -> [house (WeakRef), [mesh]]


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://src/view/far_house.gdshader")
		_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/baked/surface_albedo.webp"))
	return _mat


## Notes down the parts of a finished house and starts the work.
static func ask(house: Node3D, arrays: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		_forget(house)
		return
	var parts: Array = []
	_collect(house, Transform3D(), arrays, parts)
	_forget(house)
	var out := [null]
	var job := func() -> void:
		var bridge: RefCounted = load("res://src/bridge/FarHouseBridge.cs").new()
		for p: Array in parts:
			var a: Array = p[0]
			bridge.Add(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array(),
				a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(), p[1], p[2], p[3])
		out[0] = bridge.Done()
	_tasks[WorkerThreadPool.add_task(job, false, "far house")] = [weakref(house), out]


static func _forget(house: Node) -> void:
	for f: Node in house.find_children("Facade*", "MeshInstance3D", true, false):
		f.remove_meta("parts")


static func _collect(n: Node, xf: Transform3D, arrays: Dictionary, parts: Array) -> void:
	for c: Node in n.get_children():
		var nm := str(c.name)
		if not c is Node3D or SKIP.any(func(s: String) -> bool: return nm.begins_with(s)):
			continue
		var at: Transform3D = xf * (c as Node3D).transform
		var m := c as MeshInstance3D
		if m and m.visible and m.mesh and m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and not m.has_meta("fine"):
			if m.has_meta("parts"):  # a facade: its arrays were kept, one per material
				for p: Array in m.get_meta("parts"):
					_part(p[0], p[1], at, parts)
			elif m.mesh.get_surface_count() == 1:
				if not arrays.has(m.mesh):
					arrays[m.mesh] = preload("res://src/view/mesh_arrays.gd").of(m.mesh)
				_part(arrays[m.mesh], m.material_override if m.material_override else m.mesh.surface_get_material(0), at, parts)
		_collect(c, at, arrays, parts)


static func _part(a: Array, mat: Material, at: Transform3D, parts: Array) -> void:
	var sm := mat as ShaderMaterial
	# (real glass was left out before 1.11, and you saw the sky through a far house)
	if mat == SkyView.window_glow() or mat == SkyView.glass() or sm and sm.shader.resource_path.ends_with("/glass.gdshader"):  # a window: dark glass by day, lit at night
		parts.append([a, at, Color("#0b0f12"), PackedFloat32Array([-2.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0])])
	elif sm and sm.shader == Builder.PROP_SHADER:
		var get_it := func(k: String, otherwise: Variant) -> Variant:
			var v: Variant = sm.get_shader_parameter(k)
			return otherwise if v == null else v
		var unit: Vector2 = get_it.call("uv_unit", Vector2.ZERO)
		var gloss: float = get_it.call("gloss", 0.0)
		parts.append([a, at, get_it.call("tint", Color.WHITE), PackedFloat32Array([-2.0 if gloss > 0.5 else float(get_it.call("layer", -1.0)), get_it.call("span", 2.0), get_it.call("tint_amount", 1.0),
			get_it.call("squash", 1.0), get_it.call("roofing", 0.0), get_it.call("lying", 0.0), get_it.call("metal", 0.0), unit.x, unit.y])])


const SkyView := preload("res://src/view/sky.gd")
const Builder := preload("res://src/view/island_builder.gd")


## Call every frame: puts on what is ready (one a frame).
static func tick() -> void:
	for id: int in _tasks:
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		var job: Array = _tasks[id]
		_tasks.erase(id)
		var house: Node3D = job[0].get_ref()
		if house and house.is_inside_tree() and job[1][0]:
			_wear(house, job[1][0])
		return


static func _wear(house: Node3D, mesh: ArrayMesh) -> void:
	var far := MeshInstance3D.new()
	far.name = "Far"
	far.mesh = mesh
	far.material_override = material()
	far.visibility_range_begin = NEAR
	far.visibility_range_begin_margin = 2.0
	far.visibility_range_end = FAR
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (its shadow is the plain box, world_gen._shadow_proxy)
	var pieces := house.find_children("*", "GeometryInstance3D", true, false)
	house.add_child(far)
	for g: GeometryInstance3D in pieces:  # drawn only while the whole house is near: all of it changes over at once
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and not g is Label3D:
			g.visibility_parent = g.get_path_to(far)
