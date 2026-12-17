extends Node3D
## Real surfaces on the walls near you (2026-12-17, developer: "do the walls too, real bricks and stone", then "do the
## plaster and wood walls too"): facade.gd relief_arrays (stones as blocks, brick courses out of real joints, lapped
## boards, a plaster skin broken down to rubble here and there), worked out on a worker thread for the walls within
## BUILD of the camera, drawn to SHOW, let go beyond DROP. Far away the wall photo is enough. Island_builder tags the
## walls (group "masonry_wall", meta "masonry" = [house, floor, kind, wall material, stone material]).

const Facade := preload("res://src/view/facade.gd")
const BUILD := 32.0
const SHOW := 28.0
const DROP := 45.0
const AT_ONCE := 3  ## walls worked out at the same time
const KEEP := 48  ## worked-out walls kept in memory (walking back past a house costs nothing)

static var _kept := {}  ## key -> mesh arrays

var _jobs := {}  ## task id -> [facade node, key, result holder]
var _done := {}  ## facade node -> its masonry node
var _check := 0.0


func _process(delta: float) -> void:
	for id: int in _jobs.keys():  # finished work goes in on this thread
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			var job: Array = _jobs[id]
			_jobs.erase(id)
			if _kept.size() >= KEEP:
				_kept.clear()
			_kept[job[1]] = job[2][0]
			if is_instance_valid(job[0]) and (job[0] as Node).is_inside_tree():
				_put(job[0], job[2][0])
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.2
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	for fi: Variant in _done.keys():  # let go of the far ones (untyped: a house streamed away is already freed)
		if not is_instance_valid(fi) or not (fi as Node3D).is_inside_tree() or (fi as Node3D).global_position.distance_squared_to(eye) > DROP * DROP:
			var m: Variant = _done[fi]
			if is_instance_valid(m):
				m.queue_free()
			_done.erase(fi)
	var busy := {}
	for job: Array in _jobs.values():
		busy[job[0]] = true
	var todo: Array = []  # nearest first: the wall in front of you before the ones down the street
	for fi: Node3D in get_tree().get_nodes_in_group("masonry_wall"):
		if not _done.has(fi) and not busy.has(fi) and fi.global_position.distance_squared_to(eye) < BUILD * BUILD:
			todo.append(fi)
	todo.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	for fi: Node3D in todo:
		if _jobs.size() >= AT_ONCE:
			return
		var tag: Array = fi.get_meta("masonry")
		var y := snappedf(fi.global_position.y, 0.001)
		var key := "%s|%d|%s" % [String(tag[0].get("name", "")), int(tag[1]), y]
		if _kept.has(key):
			_put(fi, _kept[key])
			continue
		var out := [{}]
		var p: Dictionary = tag[0]
		var id := WorkerThreadPool.add_task(func() -> void:
			out[0] = Facade.relief_arrays(p, 0.3, 3.4, Vector2(1.6, 2.4), int(tag[1]), String(tag[2]), y))
		_jobs[id] = [fi, key, out]
		busy[fi] = true


func _put(fi: Node3D, arr: Dictionary) -> void:
	var tag: Array = fi.get_meta("masonry")
	var mesh := ArrayMesh.new()
	for s: String in ["relief", "stone"]:  # the wall's own material; bare rubble under broken plaster
		if not (arr.get(s, []) as Array).is_empty():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr[s])
			mesh.surface_set_material(mesh.get_surface_count() - 1, tag[3] if s == "relief" else tag[4])
	if mesh.get_surface_count() == 0:
		_done[fi] = null
		return
	var mi := MeshInstance3D.new()
	mi.name = "Masonry"
	mi.mesh = mesh
	mi.visibility_range_end = SHOW
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (the wall's own shadow stands; this is 2-6 cm)
	fi.add_child(mi)
	_done[fi] = mi


func _exit_tree() -> void:
	for id: int in _jobs:
		WorkerThreadPool.wait_for_task_completion(id)
	_jobs.clear()
