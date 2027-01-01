extends RefCounted
## A small workplace that stands before somebody while they work: a chopping block, an anvil, a spinning wheel, baskets
## of the day's crop, nets to mend, a fire. It stands at its place all day and night, whoever works there (ADR-023: it came and went with
## the worker); set up when you can't see it, and cleared once you are far away. What you see of it stops you (Props.put).

const Props := preload("res://src/view/props.gd")
## kind -> [prop, right of them, ahead of them, height, turn, scale, solid]
const SITES := {
	"logs": [["stump", 0.0, 0.85, -0.02, 0.4, 0.62, true], ["log", 1.35, 0.7, 0.0, 1.35, 0.55, true], ["branch_a", -0.9, 1.1, 0.02, 0.6, 1.0, false], ["branch_b", -1.0, 0.7, 0.02, 2.1, 1.0, false], ["branch_c", 0.55, 1.5, 0.02, 1.2, 1.0, false]],
	"produce": [["basket_a", -0.15, 0.75, 0.0, 0.0, 1.35, true], ["crate_open", 0.95, 0.75, 0.0, 1.5, 0.8, true], ["basket_open", -0.85, 0.55, 0.0, 0.0, 1.7, true]],
	"wheel": [["stool", 0.0, 0.0, 0.0, 0.3, 1.0, true], ["wheel", -0.1, 0.82, 0.0, 0.0, 1.0, true], ["basket_open", 0.75, 0.35, 0.0, 0.0, 1.6, true]],
	"nets": [["tub", 0.7, 0.75, 0.0, 0.0, 0.85, true], ["bucket_a", -0.75, 0.6, 0.0, 0.8, 1.0, true]],
	"fire": [["firepit", 0.0, 1.35, 0.0, 0.0, 0.8, true], ["log", -1.3, 1.6, 0.0, 0.3, 0.45, true], ["pot", 0.95, 0.9, 0.0, 0.0, 1.0, true]],
	"anvil": [["stump", 0.0, 0.8, -0.04, 1.1, 0.5, true], ["bucket_a", 0.8, 0.6, 0.0, 0.2, 1.0, true]],
}


static var _standing: Array = []  ## the sites there are: [node, kind, who works there or null]


## The place of this kind that stands by `at` and nobody is at, or a new one if you can't see it being set up. null = not now.
static func at_work(who: Node3D, kind: String, at: Vector3, yaw: float) -> Node3D:
	for s: Array in _standing.duplicate():
		if not is_instance_valid(s[0]) or not s[0].is_inside_tree():
			_standing.erase(s)
		elif s[1] == kind and (not is_instance_valid(s[2]) or s[2] == who or s[2].pastime._site != s[0]) and Vector2(s[0].global_position.x - at.x, s[0].global_position.z - at.z).length() < 3.5:
			s[2] = who
			for b: Node in s[0].find_children("*", "StaticBody3D", true, false):
				(b as StaticBody3D).add_collision_exception_with(who)
			return s[0]
	var gen := who.get_tree().get_first_node_in_group("world_gen")
	if gen and gen.has_method("_out_of_sight") and DisplayServer.get_name() != "headless" and gen._crowd_open <= 0 and not gen._out_of_sight(Vector2(at.x, at.z), who.get_viewport().get_camera_3d()):
		return null
	var made := build(who, kind, at, yaw)
	if made:
		_standing.append([made, kind, who])
	return made


## Those nobody is at and you are far from are cleared away.
static func tidy(at: Vector3) -> void:
	for s: Array in _standing.duplicate():
		if not is_instance_valid(s[0]):
			_standing.erase(s)
		elif s[0].global_position.distance_to(at) > 130.0:
			s[0].queue_free()
			_standing.erase(s)


static func build(who: Node3D, kind: String, at: Vector3, yaw: float) -> Node3D:
	if not SITES.has(kind) or not Props.has("stump"):
		return null
	var ground := 0.0
	var gen := who.get_tree().get_first_node_in_group("world_gen")
	var root := Node3D.new()
	root.name = "Worksite"
	root.position = Vector3(at.x, who.global_position.y, at.z)
	root.rotation.y = yaw
	who.get_parent().add_child(root)
	for p: Array in SITES[kind]:
		var here := Vector3(float(p[1]), 0.0, -float(p[2]))
		if gen and gen.get("terrain") and gen.terrain and gen.terrain.terrain:
			var w := root.global_transform * here
			ground = gen.terrain.terrain.height(w.x, w.z)
			here.y = clampf(ground - root.global_position.y, -0.5, 0.5) if ground > -0.4 else 0.0
		var it := Props.put(root, p[0], here + Vector3.UP * float(p[3]), float(p[4]), p[6], float(p[5]))
		if it is StaticBody3D:
			it.add_collision_exception_with(who)  # nobody trips over their own tools
	match kind:
		"produce":
			_heap(root, ["onion", "potato", "lime"][posmod(hash(str(who.name)), 3)], Vector3(-0.15, 0.10, -0.75), Vector2(0.16, 0.11), 16, 1.1)
			_heap(root, ["potato", "apple", "onion", "lemon"][posmod(hash(str(who.name) + "b"), 4)], Vector3(0.95, 0.24, -0.75), Vector2(0.33, 0.10), 22, 1.1)
		"fire":
			root.add_to_group("sound_spot")
			root.set_meta("sound", "fire")
		"anvil":
			_anvil(root, Vector3(0.0, 0.26, -0.8))
		"nets":
			_heap(root, "potato", Vector3(0.7, 0.12, -0.75), Vector2(0.2, 0.2), 0, 1.0)
	return root


## A pile of small things (one draw for all of them).
static func _heap(root: Node3D, what: String, at: Vector3, half: Vector2, n: int, scale: float) -> void:
	if n <= 0 or Props.mesh(what) == null:
		return
	# (eight ways to pile them, shared by all: each basket of each stall was piled anew)
	var way := posmod(hash([root.name, at]), 8)
	var key := "%s%d_%.2f_%.2f_%.2f_%d" % [what, n, half.x, half.y, scale, way]
	if not _heaps.has(key):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Props.mesh(what)
		mm.instance_count = n
		var r := RandomNumberGenerator.new()
		r.seed = hash([what, n, way])
		for i in n:
			var x := r.randf_range(-1.0, 1.0)
			var z := r.randf_range(-1.0, 1.0)
			var b := Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)).scaled(Vector3.ONE * scale * r.randf_range(0.85, 1.12))
			mm.set_instance_transform(i, Transform3D(b, Vector3(x * half.x, (1.0 - maxf(absf(x), absf(z))) * 0.09 + r.randf() * 0.02, z * half.y)))
		_heaps[key] = mm
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _heaps[key]
	mi.position = at
	mi.visibility_range_end = 45.0
	root.add_child(mi)


static var _heaps := {}


## A smith's anvil, made here: waist, face and horn.
static var _iron: ArrayMesh = null


static func _anvil(root: Node3D, at: Vector3) -> void:
	if _iron == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# rings of a lofted block, foot to face: [height, half width, half length]
		var rings := [[0.0, 0.10, 0.16], [0.045, 0.10, 0.16], [0.075, 0.055, 0.10], [0.14, 0.05, 0.09], [0.175, 0.062, 0.17], [0.25, 0.066, 0.19]]
		for k in rings.size() - 1:
			var a: Array = rings[k]
			var b: Array = rings[k + 1]
			var c := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
			for i in 4:
				var p: Vector3 = c[i]
				var q: Vector3 = c[(i + 1) % 4]
				var v := [Vector3(p.x * a[1], a[0], p.z * a[2]), Vector3(q.x * a[1], a[0], q.z * a[2]), Vector3(q.x * b[1], b[0], q.z * b[2]), Vector3(p.x * b[1], b[0], p.z * b[2])]
				for t: int in [0, 1, 2, 0, 2, 3]:
					st.add_vertex(v[t])
		var top: Array = rings[-1]
		for t: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.add_vertex(Vector3(t.x * top[1], top[0], t.y * top[2]))
		for i in 8:  # the horn: a cone off the front
			var a0 := TAU * i / 8.0
			var a1 := TAU * (i + 1) / 8.0
			st.add_vertex(Vector3(cos(a0) * 0.05, 0.205 + sin(a0) * 0.04, -0.185))
			st.add_vertex(Vector3(0, 0.235, -0.36))
			st.add_vertex(Vector3(cos(a1) * 0.05, 0.205 + sin(a1) * 0.04, -0.185))
		st.generate_normals()
		_iron = st.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.16, 0.155, 0.15)
		m.metallic = 0.9
		m.roughness = 0.42
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_iron.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.mesh = _iron
	mi.position = at
	mi.rotation.y = PI / 2.0
	root.add_child(mi)
