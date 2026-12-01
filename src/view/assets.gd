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
	model.scale = Vector3.ONE * float(s.get("scale", 1.0))
	model.position.y = float(s.get("y", 0.0))
	model.rotation.y = deg_to_rad(float(s.get("yaw", 0.0)))
	for c in node.get_children():
		if c is MeshInstance3D:
			c.visible = false
	node.add_child(model)
	return model


## Slot `name`'s first mesh (scaled by the slot), or null.
static func mesh(name: String) -> Mesh:
	if _meshes.has(name):
		return _meshes[name]
	var found: Mesh = null
	var list := files(name)
	if not list.is_empty():
		var scene := load(list[0]) as PackedScene
		if scene:
			var root := scene.instantiate()
			var mi := root.find_children("*", "MeshInstance3D", true, false)
			if not mi.is_empty():
				found = (mi[0] as MeshInstance3D).mesh
			root.free()
	_meshes[name] = found
	return found
