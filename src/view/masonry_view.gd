extends Node3D
## Real masonry on the brick and stone walls near you (2026-12-17, developer: "do the walls too, real bricks and
## stone"): facade.gd's relief_arrays (every stone a block, brick courses standing out of the joints), worked out on a
## worker thread for the walls within BUILD of the camera, drawn to SHOW, let go beyond DROP. Far away the wall photo is
## enough. Island_builder tags the walls (group "masonry_wall", meta "masonry" = [house, floor, kind, wall material]).

const Facade := preload("res://src/view/facade.gd")
const BUILD := 32.0
const SHOW := 28.0
const DROP := 45.0
const AT_ONCE := 2  ## walls worked out at the same time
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
	_check = 0.4
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	for fi: Node3D in _done.keys():  # let go of the far ones
		if not is_instance_valid(fi) or not fi.is_inside_tree() or fi.global_position.distance_squared_to(eye) > DROP * DROP:
			var m: Node = _done[fi]
			if is_instance_valid(m):
				m.queue_free()
			_done.erase(fi)
	var busy := {}
	for job: Array in _jobs.values():
		busy[job[0]] = true
	for fi: Node3D in get_tree().get_nodes_in_group("masonry_wall"):
		if _jobs.size() >= AT_ONCE:
			return
		if _done.has(fi) or busy.has(fi) or fi.global_position.distance_squared_to(eye) > BUILD * BUILD:
			continue
		var tag: Array = fi.get_meta("masonry")
		var y := snappedf(fi.global_position.y, 0.001)
		var key := "%s|%d|%s" % [String(tag[0].get("name", "")), int(tag[1]), y]
		if _kept.has(key):
			_put(fi, _kept[key])
			continue
		var out := [[]]
		var p: Dictionary = tag[0]
		var id := WorkerThreadPool.add_task(func() -> void:
			out[0] = Facade.relief_arrays(p, 0.3, 3.4, Vector2(1.6, 2.4), int(tag[1]), String(tag[2]), y))
		_jobs[id] = [fi, key, out]
		busy[fi] = true


func _put(fi: Node3D, arr: Array) -> void:
	if arr.is_empty():
		_done[fi] = null
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Masonry"
	mi.mesh = mesh
	mi.material_override = fi.get_meta("masonry")[3]
	mi.visibility_range_end = SHOW
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (the wall's own shadow stands; stones are 4 cm)
	fi.add_child(mi)
	_done[fi] = mi


func _exit_tree() -> void:
	for id: int in _jobs:
		WorkerThreadPool.wait_for_task_completion(id)
	_jobs.clear()
