extends RefCounted
## Real things: photo-scanned props (Poly Haven, CC0; made by tools/props/convert.py, sizes in data/props.json).
## Each kind is one shared mesh with one shared material, so the graphics card draws many of them in one go.
## make(name) = the thing, standing on its foot; put() = the same with a box you bump into. Missing files = nothing.

const Data := preload("res://src/sim/data.gd")
static var _info := {}
static var _mesh := {}
static var _mats := {}


static func info() -> Dictionary:
	if _info.is_empty():
		_info = Data.load_json("res://data/props.json")
	return _info


static func has(name: String) -> bool:
	return info().has(name) and ResourceLoader.exists("res://assets/models/props/%s.glb" % name)


## Behind the loading screen: ask() has background threads read every model and picture while the world is being worked
## out, warm() then keeps them. (2026-12-25: the first smith to go to his anvil read it from the disk: a 50 ms hiccup.)
static func ask() -> void:
	if _asked or DisplayServer.get_name() == "headless":  # (without a graphics card the engine can't take models from two threads)
		return
	_asked = true
	for name: String in info():
		if name.begins_with("_") or not has(name):
			continue
		_ask("res://assets/models/props/%s.glb" % name)
		for picture: String in info()[name].pictures.values():
			for k: String in ["d", "n", "r"]:
				var file := "res://assets/textures/props/%s_%s.webp" % [picture, k]
				if not _pending.has(file) and ResourceLoader.exists(file):
					_ask(file)


static func _ask(file: String) -> void:
	if ResourceLoader.load_threaded_request(file) == OK:
		_pending[file] = null


static func warm() -> void:
	ask()
	for file: String in _pending:
		_pending[file] = ResourceLoader.load_threaded_get(file)
	for name: String in info():
		if not name.begins_with("_"):
			mesh(name)
	_pending.clear()


static var _asked := false
static var _old: Array = []  ## the models' own materials. Kept: thrown away while the engine still made their shader on another thread, they crashed one start in thirty (2026-12-27, tests/probe_warm.gd)
static var _pending := {}


## Width, height, depth in metres.
static func size(name: String) -> Vector3:
	var s: Array = info().get(name, {}).get("size", [0.0, 0.0, 0.0])
	return Vector3(s[0], s[1], s[2])


static func material(picture: String) -> ShaderMaterial:
	if not _mats.has(picture):
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/view/photo.gdshader")
		for k: Array in [["d", "colour"], ["n", "bumps"], ["r", "surface"]]:
			var file := "res://assets/textures/props/%s_%s.webp" % [picture, k[0]]
			if ResourceLoader.exists(file):
				m.set_shader_parameter(k[1], load(file))
		_mats[picture] = m
	return _mats[picture]


static func mesh(name: String) -> Mesh:
	if not _mesh.has(name):
		_mesh[name] = null
		if has(name):
			var scene := load("res://assets/models/props/%s.glb" % name) as PackedScene
			var root := scene.instantiate() if scene else null
			if root:
				var mi := root.find_children("*", "MeshInstance3D", true, false)
				if not mi.is_empty():
					var made: Mesh = mi[0].mesh
					var pictures: Dictionary = info()[name].pictures
					for s in made.get_surface_count():
						var was := made.surface_get_material(s)
						_old.append(was)
						var key: String = pictures.get(was.resource_name if was else "", pictures.values()[0])
						made.surface_set_material(s, material(key))
					_mesh[name] = made
				root.free()
	return _mesh[name]


static func make(name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Prop_" + name
	mi.mesh = mesh(name)
	return mi


## The thing at `at` (local to `parent`), turned by `yaw`, with a box of its own size that stops you.
static func put(parent: Node3D, name: String, at: Vector3, yaw := 0.0, solid := true, scale := 1.0) -> Node3D:
	var it := make(name)
	it.scale = Vector3.ONE * scale
	if not solid:
		it.position = at
		it.rotation.y = yaw
		parent.add_child(it, true)
		return it
	var body := StaticBody3D.new()
	body.name = "Solid_" + name
	body.add_to_group("prop")  # walked round, never over
	body.position = at
	body.rotation.y = yaw
	body.add_child(it)
	var c := CollisionShape3D.new()
	c.shape = shape(name, scale)
	c.position = (it.mesh.get_aabb().get_center() if it.mesh else Vector3.ZERO) * scale
	body.add_child(c)
	parent.add_child(body, true)
	return body


## The things people send you for (data/jobs.json "thing") and what lies about: a look only, standing on its foot.
static func goods(what: String) -> Node3D:
	const PropMaker := preload("res://src/view/prop_maker.gd")
	var way: Array = {"basket": ["basket_b", 1.7], "crate": ["crate_a", 0.95], "barrel": ["barrel_a", 0.85], "letter case": ["chest", 0.45], "log": ["log", 0.4], "chest": ["chest", 1.05], "chart roll": ["scroll", 1.0], "cloth bolt": ["bolt", 1.0], "stores": ["", 1.0]}.get(what, ["sack", 1.0])
	if what == "stores":  # a stack of crates and barrels
		var pile := Node3D.new()
		for it: Array in [["crate_b", Vector3(-0.35, 0, 0.1), PI / 2.0], ["crate_a", Vector3(-0.3, 0.46, 0.0), PI / 2.0 + 0.15], ["barrel_a", Vector3(0.55, 0, -0.25), 0.4], ["barrel_c", Vector3(0.6, 0, 0.55), 1.9], ["crate_a", Vector3(-0.9, 0, 0.55), 0.3]]:
			put(pile, it[0], it[1], it[2], false)
		return pile
	var it: Node3D = make(way[0]) if has(way[0]) else PropMaker.make(way[0], hash(what))
	it.scale = Vector3.ONE * float(way[1])
	return it


## A wooden lantern hanging from `hook` (its ring): a candle in it, lit after dark (sky.gd "lamp").
static func lantern(parent: Node3D, hook: Vector3, lamp := true) -> void:
	const SkyView := preload("res://src/view/sky.gd")
	var foot := hook - Vector3(0, 0.52, 0)
	if has("lantern"):
		put(parent, "lantern", foot, 0.4, false)
	var glow := SkyView.pane(parent, Vector3(0.1, 0.17, 0.1), foot + Vector3(0, 0.19, 0), lamp, true)
	glow.name = "Glow"


static var _shapes := {}


static func shape(name: String, scale := 1.0) -> Shape3D:
	var key := "%s%.2f" % [name, scale]
	if not _shapes.has(key):
		var s := size(name) * scale
		if name.begins_with("barrel") or name in ["tub", "bucket_a", "stool", "table_round", "firepit", "basket_open"]:
			var c := CylinderShape3D.new()
			c.radius = maxf(s.x, s.z) * 0.48
			c.height = maxf(s.y, 0.05)
			_shapes[key] = c
		else:
			var b := BoxShape3D.new()
			b.size = Vector3(maxf(s.x, 0.05), maxf(s.y, 0.05), maxf(s.z, 0.05))
			_shapes[key] = b
	return _shapes[key]
