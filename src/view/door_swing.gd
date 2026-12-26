extends Node3D
## Doors swing (art pass, 2026-12-14; developer: "buildings with doors and all that"): every house door
## (house_style.gd, group "door_hinge") stands shut and opens inward when anyone walks up to it, then closes behind
## them. Looks only: doorways never had a collider. Cheap: the doors and the people near you are listed once a second,
## who stands at which door is checked 7 times a second, and only doors on the move are turned each frame.

const NEAR := 45.0  ## doors further than this from the camera are left as they are
const REACH := 2.6  ## someone this close to the front or back of a door opens it
const OPEN := 1.75  ## radians (about 100 degrees)

var _near: Array[Node3D] = []
var _mids: PackedVector3Array = []
var _want: PackedFloat32Array = []
var _people: Array[Node3D] = []
var _refresh := 0.0
var _check := 0.0


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 1.0
		_near.clear()
		_mids.clear()
		for d: Node3D in get_tree().get_nodes_in_group("door_hinge"):
			if d.is_inside_tree():
				var mid: Vector3 = d.global_transform * Vector3(float(d.get_meta("width", 1.4)) / 2.0, 1.0, 0.0)
				if mid.distance_squared_to(eye) < NEAR * NEAR:
					_near.append(d)
					_mids.append(mid)
		_want.resize(_near.size())
		_want.fill(0.0)
		_people.clear()
		if not _near.is_empty():
			for p: Node in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("npc"):
				var n := p as Node3D
				if n and n.is_inside_tree() and n.visible and n.global_position.distance_squared_to(eye) < (NEAR + 10.0) * (NEAR + 10.0):
					_people.append(n)
	_check -= delta
	if _check <= 0.0:
		_check = 0.15
		for i in _near.size():
			_want[i] = 0.0
			for p: Variant in _people:
				if is_instance_valid(p) and p.is_inside_tree() and p.global_position.distance_squared_to(_mids[i]) < REACH * REACH:
					_want[i] = OPEN
					break
	for i in _near.size():
		var d: Variant = _near[i]  # (untyped: its house may have been streamed away)
		if is_instance_valid(d) and d.rotation.y != _want[i]:
			d.rotation.y = move_toward(d.rotation.y, _want[i], delta * (3.2 if _want[i] > 0.0 else 1.6))
