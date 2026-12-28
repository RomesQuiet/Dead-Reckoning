extends RefCounted
## Houses from afar (2026-12-26): a house is some 35 drawn pieces, so 40 houses were half of what a big town drew, and past
## 120 m they weren't drawn at all. Beyond NEAR each is one piece now, in one material that all houses share (far_house.gdshader),
## and stays in sight to FAR. The mesh is worked out on a worker thread from the same arrays the parts were made from
## (src/bridge/FarHouseBridge.cs); until it is ready the parts show as before.
## Near you (2026-12-28) each floor is one piece too: the parts drawn by prop.gdshader, joined as they are, in one material
## that knows them all (prop_many.gdshader). Same picture, a third of the draws. Glass, awnings, tiles and turned parts stay.

const NEAR := 50.0
const FAR := 1400.0
const SKIP := ["Inside", "Bed", "Chest", "Prop_", "Tiles", "Masonry", "Worksite"]  ## not seen from out there

static var _mat: ShaderMaterial
static var _tasks := {}  ## task id -> [house (WeakRef), [mesh], near groups]

const KINDS := 128  ## as many as prop_many.gdshader has room for (and never more than a byte holds)
const WALL_PARTS := ["wall", "stone", "wood", "paint", "glass", "iron", "canvas", "stripe", "room"]  ## the order of a facade's surfaces (island_builder)
static var _near_mat: ShaderMaterial
static var _rows := PackedVector4Array()  ## the shader's table: three to a kind
static var _kinds := {}  ## [its three rows] -> number


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://src/view/far_house.gdshader")
		_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/baked/surface_albedo.webp"))
	return _mat


static func near_material() -> ShaderMaterial:
	if _near_mat == null:
		_near_mat = ShaderMaterial.new()
		_near_mat.shader = preload("res://src/view/prop_many.gdshader")
		_near_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/baked/surface_albedo.webp"))
		_near_mat.set_shader_parameter("nrao_tex", load("res://assets/textures/baked/surface_nrao.webp"))
		_rows.resize(KINDS * 3)
		_near_mat.set_shader_parameter("kinds", _rows)
	return _near_mat


## Notes down the parts of a finished house and starts the work. `p`: its prop ({} = only the piece for the distance).
static func ask(house: Node3D, arrays: Dictionary, p: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		_forget(house)
		return
	var parts: Array = []
	_collect(house, Transform3D(), arrays, parts)
	var near: Array = []
	if not p.is_empty():
		_near_groups(house, p, arrays, near)
	_forget(house)
	var out := [null]
	var job := func() -> void:
		var bridge: RefCounted = load("res://src/bridge/FarHouseBridge.cs").new()
		for q: Array in parts:
			var a: Array = q[0]
			bridge.Add(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array(),
				a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(), q[1], q[2], q[3])
		out[0] = bridge.Done()
		for g: Dictionary in near:
			g.mesh = _join(bridge, g.parts)
			for w: Array in g.walls:
				w[2] = _rest(w[1])
	_tasks[WorkerThreadPool.add_task(job, false, "far house")] = [weakref(house), out, near]


## What may be joined near you, node by node (a storey, the top, the door: each hides or turns by itself): a list of
## {holder, parts [arrays, middle, tint, kind], old (the nodes it replaces), walls [facade, its other surfaces, their mesh], end, mesh}.
static func _near_groups(n: Node3D, p: Dictionary, arrays: Dictionary, groups: Array) -> void:
	var g := {"holder": n, "parts": [], "old": [], "walls": [], "end": 1.0, "mesh": null}
	var nm := str(n.name)
	var what: Dictionary = Builder._wing_walls(p) if nm == "Wing" and p.has("wing") else p
	var floor_ := nm.substr(6).to_int() if nm.begins_with("Storey") else 0
	for c: Node in n.get_children():
		var cn := str(c.name)
		if not c is Node3D or SKIP.any(func(s: String) -> bool: return cn.begins_with(s)):
			continue
		var m := c as MeshInstance3D
		if m == null:
			_near_groups(c as Node3D, p, arrays, groups)
		elif m.has_meta("parts"):
			_near_wall(m, what, floor_, g)
			floor_ += 1  # (a wing's floors hang in one node)
		elif cn.begins_with("@") and m.visible and m.mesh and m.material_override and m.material_overlay == null and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
				and m.get_child_count() == 0 and m.get_groups().is_empty() and m.mesh.get_surface_count() == 1 and m.transform.basis == Basis.IDENTITY \
				and (arrays.has(m.mesh) or m.mesh is PrimitiveMesh):  # (any other mesh would have to be read back from the graphics card)
			var kind := _kind(m.material_override)
			if kind.is_empty():
				continue
			if not arrays.has(m.mesh):
				arrays[m.mesh] = preload("res://src/view/mesh_arrays.gd").of(m.mesh)
			g.parts.append([arrays[m.mesh], m.position, kind[0], kind[1]])
			g.old.append(m)
			_reach(g, m)
	if g.parts.size() > 1:
		groups.append(g)


## A facade: its arrays are still in building_cache.gd, one per material. What can't be joined (glass, awnings) stays on it.
static func _near_wall(m: MeshInstance3D, what: Dictionary, floor_: int, g: Dictionary) -> void:
	if m.mesh == null or m.transform != Transform3D.IDENTITY:
		return
	var made: Dictionary = Facade.arrays(what, Builder.WALL, Builder.FLOOR_H, Builder.DOOR, floor_)
	var list: Array = WALL_PARTS.filter(func(s: String) -> bool: return made.has(s) and not (made[s] as Array).is_empty())
	if list.size() != m.mesh.get_surface_count():
		return
	var rest: Array = []
	var joined := false
	for k in list.size():
		var mat := m.mesh.surface_get_material(k)
		var kind := _kind(mat)
		if kind.is_empty():
			rest.append([made[list[k]], mat])
		else:
			g.parts.append([made[list[k]], Vector3.ZERO, kind[0], kind[1]])
			joined = true
	if joined:
		g.walls.append([m, rest, null])
		_reach(g, m)


## The joined piece is drawn as far as the furthest of its parts was (0 = always).
static func _reach(g: Dictionary, m: MeshInstance3D) -> void:
	g.end = 0.0 if m.visibility_range_end <= 0.0 or g.end <= 0.0 else maxf(g.end, m.visibility_range_end)


## [tint, row in the shader's table] of a prop.gdshader material; [] = it can't be joined.
static func _kind(mat: Material) -> Array:
	var sm := mat as ShaderMaterial
	if sm == null or sm.shader != Builder.PROP_SHADER or sm.next_pass != null or sm.render_priority != 0:
		return []
	if not sm.has_meta("near_kind"):  # (materials are shared and never changed: asked once)
		sm.set_meta("near_kind", _new_kind(sm))
	return sm.get_meta("near_kind")


static func _new_kind(sm: ShaderMaterial) -> Array:
	var get_it := func(k: String, otherwise: Variant) -> Variant:
		var v: Variant = sm.get_shader_parameter(k)
		return otherwise if v == null else v
	var tint: Color = get_it.call("tint", Color.WHITE)
	for ch: float in [tint.r, tint.g, tint.b]:  # (a point's colour is kept in bytes: only colours that fit exactly)
		if ch < 0.0 or ch > 1.0 or absf(ch * 255.0 - roundf(ch * 255.0)) > 0.002:
			return []
	var all := near_material()
	var layer: float = get_it.call("layer", -1.0)
	if layer >= 0.0 and (sm.get_shader_parameter("albedo_tex") != all.get_shader_parameter("albedo_tex") or sm.get_shader_parameter("nrao_tex") != all.get_shader_parameter("nrao_tex")):
		return []
	var unit: Vector2 = get_it.call("uv_unit", Vector2.ZERO)
	var span: float = get_it.call("span", 2.0)
	var squash: float = get_it.call("squash", 1.0)
	var amount: float = get_it.call("tint_amount", 1.0)
	var roofing: float = get_it.call("roofing", 0.0)
	var lying: float = get_it.call("lying", 0.0)
	var gloss: float = get_it.call("gloss", 0.0)
	var metal: float = get_it.call("metal", 0.0)
	var rows: Array = [Vector4(layer, span, squash, amount), Vector4(roofing, lying, gloss, metal), Vector4(unit.x, unit.y, 0.0, 0.0)]
	if not _kinds.has(rows):
		if _kinds.size() >= KINDS:
			return []
		var at := _kinds.size()
		_kinds[rows] = at
		for i in 3:
			_rows[at * 3 + i] = rows[i]
		all.set_shader_parameter("kinds", _rows)
	return [tint, _kinds[rows]]


static func _join(bridge: RefCounted, parts: Array) -> ArrayMesh:
	for q: Array in parts:
		var a: Array = q[0]
		bridge.Near(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array(),
			a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(), q[1], q[2], q[3])
	return bridge.NearMesh()


## What is left of a facade (null = nothing).
static func _rest(list: Array) -> ArrayMesh:
	if list.is_empty():
		return null
	var mesh := ArrayMesh.new()
	for q: Array in list:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q[0])
		mesh.surface_set_material(mesh.get_surface_count() - 1, q[1])
	return mesh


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
		if m and (m.visible or m.material_override == SkyView.window_glow()) and m.mesh and m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and not m.has_meta("fine"):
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
const Facade := preload("res://src/view/facade.gd")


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
			_wear_near(job[2])
			_wear(house, job[1][0])
		return


## The joined floors in place of their parts. (The facade's node stays: masonry_view.gd hangs its stones on it.)
static func _wear_near(near: Array) -> void:
	for g: Dictionary in near:
		var holder: Variant = g.holder  # (untyped: a "for sale" sign may have gone meanwhile)
		if not is_instance_valid(holder) or g.mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Near"
		mi.mesh = g.mesh
		mi.material_override = near_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = g.end
		holder.add_child(mi)
		for old: Variant in g.old:
			if is_instance_valid(old):
				old.free()
		for w: Array in g.walls:
			if is_instance_valid(w[0]):
				w[0].mesh = w[2]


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
	var seen := MeshInstance3D.new()  # how windows and puddles mirror this house, from near too (mirrors.gd; no camera sees it)
	seen.name = "Mirrored"
	seen.mesh = mesh
	seen.material_override = material()
	seen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seen.layers = 1 << 18  # (Mirrors.ONLY)
	seen.visibility_range_end = 300.0
	house.add_child(seen)
	for g: GeometryInstance3D in pieces:  # drawn only while the whole house is near: all of it changes over at once
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and not g is Label3D:
			g.visibility_parent = g.get_path_to(far)
