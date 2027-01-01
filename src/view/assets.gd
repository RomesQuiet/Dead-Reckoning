extends RefCounted
## 3D asset slots (data/assets.json): real models where a pack provides them, the blockout everywhere else.
## dress(): a model added to a node (its blockout meshes hidden). mesh(): a model's first mesh, for MultiMeshes.

const Data := preload("res://src/sim/data.gd")
const ShipModel := preload("res://src/view/ship_model.gd")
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
static func dress(node: Node3D, name: String, seed: int, style: Dictionary = {}) -> Node3D:
	if slot(name).has("build"):  # a sailing ship built in code (ship_model.gd)
		var s2 := slot(name)
		var made: Node3D = ShipModel.make(String(s2.build), float(s2.get("length", 12.0)), String(s2.get("livery", "pirate")) if style.is_empty() else "player", int(s2.get("gun_decks", 0)), style)
		for c in node.get_children():
			if c is MeshInstance3D:
				c.visible = false
		node.add_child(made)
		return made
	if slot(name).has("make"):  # a prop built in code (prop_maker.gd, 2026-12-14: no pack models)
		var kinds: Array = slot(name).make
		var made_prop: Node3D = load("res://src/view/prop_maker.gd").make(String(kinds[posmod(seed, kinds.size())]), seed)
		for c in node.get_children():
			if c is MeshInstance3D:
				c.visible = false
		node.add_child(made_prop)
		return made_prop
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
	return model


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
		var tint: Variant = Data.shared("res://data/assets.json").get("recolor", {}).get(m.resource_name)
		if tint is String:
			c.albedo_color = Color(tint)
		c.metallic = 0.0
		c.roughness = 0.85
		c.metallic_specular = 0.35
		c.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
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
	if list.is_empty() and not slot(name).has("make"):
		return null
	var body := StaticBody3D.new()
	body.name = "Deco_" + name
	body.add_to_group("prop")  # a low thing people walk round, never over (character._is_blocked)
	body.position = at
	body.rotation.y = yaw
	parent.add_child(body)
	var model := dress(body, name, seed)
	if slot(name).has("make"):  # (which of the slot's things it is: what it is made of, src/view/force.gd)
		body.set_meta("thing", String(slot(name).make[posmod(seed, slot(name).make.size())]))
	if model:
		fit_collision(body, model)
	return body


static var _hulls := {}  ## [mesh, transform] -> the shape (shared: thousands of props, a few dozen shapes)


## The model's own triangles as the collider (developer, 2026-12-10: "refine the hitboxes"): you can walk between a
## cart's wheels' sides and a lamp post blocks only where the post is. Scale is baked in (physics shapes can't stretch).
static func fit_collision(body: Node3D, model: Node3D) -> void:
	if model.has_meta("prop") and model.get_meta("prop") != "cannon":  # a scanned prop: a box or a drum of its own size (a gun is all legs and barrel: its own shape)
		var Props := preload("res://src/view/props.gd")
		var col := CollisionShape3D.new()
		col.shape = Props.shape(model.get_meta("prop"))
		col.position = model.position + model.basis * (model as MeshInstance3D).mesh.get_aabb().get_center()
		col.rotation = model.rotation
		body.add_child(col)
		return
	var parts: Array = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		parts.append(model)
	for mi: MeshInstance3D in parts:
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != body:
			if n is Node3D:
				xf = n.transform * xf
			n = n.get_parent()
		var key := [mi.mesh, xf]
		if not _hulls.has(key):
			var faces := xf * preload("res://src/view/mesh_arrays.gd").faces(mi.mesh)
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			_hulls[key] = shape
		var col := CollisionShape3D.new()
		col.shape = _hulls[key]
		body.add_child(col)
