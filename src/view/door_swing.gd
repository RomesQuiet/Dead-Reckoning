extends Node3D
## Doors swing (art pass, 2026-12-14; developer: "buildings with doors and all that"): every house door
## (house_style.gd, group "door_hinge") stands shut and opens inward when anyone walks up to it, then closes behind
## them. Looks only: doorways never had a collider. Only the doors near you are looked at (a short list kept fresh).

const NEAR := 45.0  ## doors further than this from the camera are left as they are
const REACH := 2.6  ## someone this close to the front or back of a door opens it
const OPEN := 1.75  ## radians (about 100 degrees)

var _near: Array[Node3D] = []
var _refresh := 0.0


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 1.0
		_near.clear()
		for d: Node3D in get_tree().get_nodes_in_group("door_hinge"):
			if d.is_inside_tree() and d.global_position.distance_squared_to(cam.global_position) < NEAR * NEAR:
				_near.append(d)
	if _near.is_empty():
		return
	var people: Array = get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("npc")
	for d: Node3D in _near:
		if not is_instance_valid(d):
			continue
		var mid: Vector3 = d.global_transform * Vector3(float(d.get_meta("width", 1.4)) / 2.0, 1.0, 0.0)
		var want := 0.0
		for p: Node3D in people:
			if p.visible and p.global_position.distance_squared_to(mid) < REACH * REACH:
				want = OPEN
				break
		d.rotation.y = move_toward(d.rotation.y, want, delta * (3.2 if want > 0.0 else 1.6))
