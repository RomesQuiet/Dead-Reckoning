extends Node3D
## Doors swing (art pass, 2026-12-14; developer: "buildings with doors and all that"): every house door
## (house_style.gd, group "door_hinge") stands shut and opens away from whoever walks up to it, early enough for how
## fast they come, and closes behind them once they are clear of it. Looks only: doorways never had a collider. Cheap: the doors and the people near you are listed once a second,
## who stands at which door is checked 7 times a second, and only doors on the move are turned each frame.

const NEAR := 45.0  ## doors further than this from the camera are left as they are
const REACH := 2.6  ## someone this close to the front or back of a door opens it
const OPEN := 1.75  ## radians (about 100 degrees)

var _near: Array[Node3D] = []
var _mids: PackedVector3Array = []
var _want := {}  ## door -> the turn it is going to (kept from one look to the next: it used to forget who stood there once a second, and twitched)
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
		for d: Variant in _want.keys():
			if not is_instance_valid(d):
				_want.erase(d)
		_mids.clear()
		for d: Node3D in get_tree().get_nodes_in_group("door_hinge"):
			if d.is_inside_tree():
				var mid: Vector3 = d.global_transform * Vector3(float(d.get_meta("width", 1.4)) / 2.0, 1.0, 0.0)
				if mid.distance_squared_to(eye) < NEAR * NEAR:
					_near.append(d)
					_mids.append(mid)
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
			var d: Variant = _near[i]
			if not is_instance_valid(d):
				continue
			var open := 0.0
			for p: Variant in _people:
				if not is_instance_valid(p) or not p.is_inside_tree():
					continue
				var by: Vector3 = p.global_position - _mids[i]
				var fast: float = Vector2(p.velocity.x, p.velocity.z).length() if "velocity" in p else 0.0
				var reach := REACH + fast * 0.28  # (a runner needs it open sooner)
				if by.length_squared() < reach * reach and absf(by.y) < 2.2:
					# it goes the way they are going; who is already in the doorway keeps it as it is
					var side: float = (d.global_transform.basis.inverse() * by).z
					open = d.rotation.y if absf(d.rotation.y) > 0.6 else (OPEN if side > 0.0 else -OPEN)
					open = OPEN if open > 0.0 else -OPEN
					break
			_want[d] = open
	for i in _near.size():
		var d: Variant = _near[i]  # (untyped: its house may have been streamed away)
		if is_instance_valid(d) and d.rotation.y != float(_want.get(d, 0.0)):
			var to := float(_want.get(d, 0.0))
			if d.rotation.y == 0.0:
				preload("res://src/view/sfx.gd").play(_mids[i], "door_open")
			d.rotation.y = move_toward(d.rotation.y, to, delta * (6.5 if to != 0.0 else 1.9))
			if to == 0.0 and d.rotation.y == 0.0:
				preload("res://src/view/sfx.gd").play(_mids[i], "door_close")
			if to == 0.0 and d.rotation.y == 0.0:
				_want.erase(d)
