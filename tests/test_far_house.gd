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
	check(seen > 0, "houses looked at (%d)" % seen)
