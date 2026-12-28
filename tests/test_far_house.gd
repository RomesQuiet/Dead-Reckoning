extends "res://tests/test_base.gd"
## 2026-12-27, developer: "if I get too far from the buildings, they become black or black artifacts". The house for the distance:
## its lighter copies leave out thin trimmings, never a wall (Godot's simplifier took walls away, and you looked into the dark inside).

const FarHouse := preload("res://src/view/far_house.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(40)
	var Mesh_ := preload("res://src/view/mesh_arrays.gd")
	var seen := 0
	for h: Node3D in get_nodes_in_group("building"):
		if seen >= 6 or h.find_children("Facade*", "MeshInstance3D", true, false).is_empty():
			continue
		seen += 1
		for f: MeshInstance3D in h.find_children("Facade*", "MeshInstance3D", true, false):  # (headless the kept arrays are let go: from the mesh again)
			var list: Array = []
			for s in f.mesh.get_surface_count():
				list.append([f.mesh.surface_get_arrays(s), f.mesh.surface_get_material(s) if f.get_surface_override_material(s) == null else f.get_surface_override_material(s)])
			f.set_meta("parts", list)
		var parts: Array = []
		FarHouse._collect(h, Transform3D(), {}, parts)
		var bridge: RefCounted = load("res://src/bridge/FarHouseBridge.cs").new()
		for p: Array in parts:
			var a: Array = p[0]
			bridge.Add(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array(), a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(), p[1], p[2], p[3])
		var full: int = bridge.Triangles()
		bridge.Done()
		check(bridge.AreaKept > 0.6, "%s: %d parts, %d triangles, %d lighter copies, the lightest with %d%% of the triangles and %d%% of the outside" % [h.name, parts.size(), full, bridge.Levels, bridge.TrianglesKept * 100.0, bridge.AreaKept * 100.0])
		_near(h, bridge)
	check(seen > 0, "houses looked at (%d)" % seen)


## 2026-12-28: near you each floor is one piece. Every corner of every part must be in it, in order, with its place, colour and kind.
func _near(h: Node3D, bridge: RefCounted) -> void:
	var gen := get_first_node_in_group("world_gen")
	var mine: Array = gen.world.props.filter(func(q: Dictionary) -> bool: return q.type == "house" and str(q.get("name", "")) == str(h.name))
	if mine.is_empty():
		check(false, "%s has its prop" % h.name)
		return
	var groups: Array = []
	FarHouse._near_groups(h, mine[0], gen._arrays, groups)
	var parts := 0
	var corners := 0
	var wrong := 0
	for g: Dictionary in groups:
		var mesh: ArrayMesh = FarHouse._join(bridge, g.parts)
		var a := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var mid: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var at := 0
		for q: Array in g.parts:
			parts += 1
			var pv: PackedVector3Array = q[0][Mesh.ARRAY_VERTEX]
			var pn: PackedVector3Array = q[0][Mesh.ARRAY_NORMAL]
			var pi: PackedInt32Array = q[0][Mesh.ARRAY_INDEX] if q[0][Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var tint: Color = q[2]
			for i in (pi.size() if not pi.is_empty() else pv.size()):
				var from: int = pi[i] if not pi.is_empty() else i
				var to := ix[at] if at < ix.size() else 0
				at += 1
				if not v[to].is_equal_approx(pv[from] + q[1]) or n[to].dot(pn[from]) < 0.999 or not Vector3(mid[to * 3], mid[to * 3 + 1], mid[to * 3 + 2]).is_equal_approx(q[1]) \
						or c[to].to_rgba32() != Color(tint.r, tint.g, tint.b, int(q[3]) / 255.0).to_rgba32():
					wrong += 1
		corners += at
		if at != ix.size():
			wrong += 1
	check(not groups.is_empty() and wrong == 0, "%s near you: %d parts in %d pieces, all %d corners right (%d wrong)" % [h.name, parts, groups.size(), corners, wrong])
	for k: Array in FarHouse._kinds:
		for i in 3:
			wrong += 0 if FarHouse._rows[int(FarHouse._kinds[k]) * 3 + i] == k[i] else 1
	check(wrong == 0, "what each is made of is in the shader's table (%d kinds)" % FarHouse._kinds.size())
