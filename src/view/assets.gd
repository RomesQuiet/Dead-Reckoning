extends RefCounted
## 3D asset slots (data/assets.json): real models where a pack provides them, the blockout everywhere else.
## dress(): a model added to a node (its blockout meshes hidden). mesh(): a model's first mesh, for MultiMeshes.

const Data := preload("res://src/sim/data.gd")
static var _slots: Dictionary = {}
static var _loaded := false
static var _meshes := {}


static func slot(name: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		_slots = Data.load_json("res://data/assets.json").get("slots", {})
	return _slots.get(name, {})


## The files of a slot that really exist (a missing file never breaks the game).
static func files(name: String) -> Array:
	return slot(name).get("files", []).filter(func(f: String) -> bool: return ResourceLoader.exists(f))


## Puts slot `name`'s model (picked by `seed`) on `node` and hides the blockout meshes already there.
## Returns the model, or null (no model: the blockout stays).
static func dress(node: Node3D, name: String, seed: int) -> Node3D:
	var list := files(name)
	if list.is_empty():
		return null
	var scene := load(list[posmod(seed, list.size())]) as PackedScene
	if scene == null:
		return null
	var s := slot(name)
	var model := scene.instantiate() as Node3D
	model.name = "Model"
	var stretch: Array = s.get("stretch", [1.0, 1.0])  # [width, height] against its length: a galleon is the same hull, fat and tall
	model.scale = Vector3(float(stretch[0]), float(stretch[1]), 1.0) * float(s.get("scale", 1.0)) * _fit(s, _bounds(model))
	model.position.y = float(s.get("y", 0.0))
	model.rotation.y = deg_to_rad(float(s.get("yaw", 0.0)))
	if s.get("center", false):  # packs whose origin isn't the keel's middle: put the middle of the hull at the node, its bottom at "y"
		var box := _bounds(model)
		var off := Vector3(box.get_center().x, 0.0, box.get_center().z) * model.scale.x
		model.position = Vector3(0.0, float(s.get("y", 0.0)) - box.position.y * model.scale.y, 0.0) - Basis(Vector3.UP, model.rotation.y) * off
	for c in node.get_children():
		if c is MeshInstance3D:
			c.visible = false
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, matte(mi.get_active_material(i)))
	node.add_child(model)
	if s.has("gun_decks"):
		_gun_ports(node, model, name, int(s.gun_decks), float(s.length))
	return model


static var _ports := {}  ## slot -> where its gun ports go


## Rows of black gun ports on both sides of a hull, so a line-of-battle ship reads as one. Each is set on the planks
## found by looking sideways at the model there (nothing is drawn where there is no hull).
static func _gun_ports(node: Node3D, model: Node3D, name: String, decks: int, length: float) -> void:
	if not _ports.has(name):
		var faces := PackedVector3Array()
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			faces.append_array((model.transform * _to_root(mi, model)) * mi.mesh.get_faces())
		var found: Array[Vector3] = []
		var each := int(length / 5.0)
		for deck in decks:
			var y := 0.9 + deck * length * 0.036
			for k in each:
				var z := lerpf(-0.28, 0.28, k / float(each - 1)) * length
				for side: float in [-1.0, 1.0]:
					var out := 0.0
					for t in range(0, faces.size(), 3):
						var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(side * length, y, z), Vector3(-side, 0, 0), faces[t], faces[t + 1], faces[t + 2])
						if hit != null and (hit as Vector3).x * side > out and (hit as Vector3).x * side < length * 0.22:
							out = (hit as Vector3).x * side
					if out > 0.0:
						found.append(Vector3(side * (out + 0.06), y, z))
		_ports[name] = found
	var port := BoxMesh.new()
	port.size = Vector3(0.2, length * 0.018, length * 0.024)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.04, 0.03, 0.03)
	port.material = black
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = port
	mm.instance_count = _ports[name].size()
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _ports[name][i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GunPorts"
	mmi.multimesh = mm
	model.add_sibling(mmi)


## Size fit: "height" (m, up) or "length" (m, the longest flat side) in the slot makes any pack's model the right size.
static func _fit(s: Dictionary, box: AABB) -> float:
	if s.has("height") and box.size.y > 0.001:
		return float(s.height) / box.size.y
	if s.has("length") and maxf(box.size.x, box.size.z) > 0.001:
		return float(s.length) / maxf(box.size.x, box.size.z)
	return 1.0


## A model's bounds, all its meshes together (in its own space).
static func _bounds(root: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var t := _to_root(mi, root)
		var b := t * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func _to_root(n: Node3D, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = n
	while at != null and at != root:
		if at is Node3D:
			t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


static var _matte := {}


## Packs' materials as the game's look: matte (no plastic sky reflections), one copy per source material.
static func matte(m: Material) -> Material:
	if not m is BaseMaterial3D:
		return m
	if not _matte.has(m):
		var c := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
		var tint: Variant = Data.load_json("res://data/assets.json").get("recolor", {}).get(m.resource_name)
		if tint is String:
			c.albedo_color = Color(tint)
		c.metallic = 0.0
		c.roughness = 1.0
		c.metallic_specular = 0.2
		c.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_matte[m] = c
	return _matte[m]


## Slot `name`'s model as ONE mesh (every part merged, materials kept, fitted to the slot's size), for MultiMeshes.
static func mesh(name: String) -> Mesh:
	if _meshes.has(name):
		return _meshes[name]
	var found: ArrayMesh = null
	var list := files(name)
	if not list.is_empty():
		var scene := load(list[0]) as PackedScene
		if scene:
			var root := scene.instantiate()
			var k := _fit(slot(name), _bounds(root))
			found = ArrayMesh.new()
			for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				var t := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3.ZERO) * _to_root(mi, root)
				for surface in mi.mesh.get_surface_count():
					var st := SurfaceTool.new()
					st.create_from(mi.mesh, surface)
					st.set_material(matte(mi.get_active_material(surface)))
					var part := st.commit_to_arrays()
					var verts: PackedVector3Array = part[Mesh.ARRAY_VERTEX]
					for v in verts.size():
						verts[v] = t * verts[v]
					part[Mesh.ARRAY_VERTEX] = verts
					if part[Mesh.ARRAY_NORMAL] != null:
						var normals: PackedVector3Array = part[Mesh.ARRAY_NORMAL]
						for v in normals.size():
							normals[v] = (t.basis * normals[v]).normalized()
						part[Mesh.ARRAY_NORMAL] = normals
					part[Mesh.ARRAY_TANGENT] = null
					found.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part)
					found.surface_set_material(found.get_surface_count() - 1, matte(mi.get_active_material(surface)))
			if found.get_surface_count() == 0:
				found = null
			root.free()
	_meshes[name] = found
	return found


## A decoration from slot `name` (picked by `seed`): a model on a solid box the size of its bounds, at `at` (local to
## `parent`), turned by `yaw`. Null when the slot has no model (nothing placed: decorations are extras).
static func place(parent: Node3D, name: String, seed: int, at: Vector3, yaw: float) -> StaticBody3D:
	var list := files(name)
	if list.is_empty():
		return null
	var body := StaticBody3D.new()
	body.name = "Deco_" + name
	body.add_to_group("prop")  # a low thing people walk round, never over (character._is_blocked)
	body.position = at
	body.rotation.y = yaw
	parent.add_child(body)
	var model := dress(body, name, seed)
	var box := _bounds(model)
	box = Transform3D(Basis.IDENTITY.scaled(model.scale), model.position) * box
	if box.size.length() > 0.01:
		var shape := BoxShape3D.new()
		shape.size = box.size
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = box.get_center()
		body.add_child(col)
	return body
