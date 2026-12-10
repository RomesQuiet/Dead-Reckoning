extends Node3D
## A cape from the shoulders: it hangs behind, streams out when its wearer runs, and the wind pushes it about.

const Cloth := preload("res://src/view/cloth.gd")

var skel: Skeleton3D
var _bone := -1
var _was := Vector3.INF
var _lift := 0.1
var _sway := 0.0


static func wear(model: Node3D, color: Color) -> void:
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var cape: Node3D = load("res://src/view/cape.gd").new()
	cape.name = "Cape"
	cape.skel = skels[0]
	var cloth := Cloth.sheet(0.42, 1.0, color, 1.55)
	cloth.position.z = -0.14  # behind the back (the model faces +z)
	cloth.visibility_range_end = 70.0
	cape.add_child(cloth)
	model.add_child(cape)


func _ready() -> void:
	_bone = skel.find_bone("spine_03")
	process_priority = 10  # after the animation has posed the bones


func _process(delta: float) -> void:
	if _bone == -1 or not is_visible_in_tree() or delta <= 0.0:
		return
	var model := get_parent() as Node3D
	var at := skel.global_transform * skel.get_bone_global_pose(_bone).origin
	global_position = at + Vector3(0, 0.13, 0)
	var ahead := model.global_basis.z.normalized()
	var right := ahead.cross(Vector3.UP)
	var moved := Vector3.ZERO
	if _was.is_finite() and _was.distance_to(at) < 3.0:
		moved = (at - _was) / delta
	_was = at
	var blow := Vector3(Cloth.wind.x, 0.0, Cloth.wind.y) * 4.0 - moved  # the air, as the wearer feels it
	var k := minf(delta * 4.0, 1.0)
	_lift = lerpf(_lift, clampf(-blow.dot(ahead) * 0.17, 0.04, 1.25), k)
	_sway = lerpf(_sway, clampf(blow.dot(right) * 0.07, -0.4, 0.4), k)
	var spine: Vector3 = (skel.global_basis * skel.get_bone_global_pose(_bone).basis).y.normalized()
	var bend := ahead.dot(spine)  # bent over, the cape goes with the back
	global_basis = Basis(Vector3.UP, atan2(ahead.x, ahead.z)) * Basis(Vector3.RIGHT, _lift - bend * 0.8) * Basis(Vector3.BACK, _sway)
