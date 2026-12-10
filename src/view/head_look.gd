extends SkeletonModifier3D
## Heads turn toward whoever is near (you, usually), on top of whatever the body is doing.

var at := Vector3.INF  ## world point to look at; INF = look ahead
var _turn := Vector2.ZERO  ## current yaw, pitch (rad)
var _nod := 0.0


## A quick dip of the head: how people greet you in passing.
func nod() -> void:
	_nod = 1.0


func _process_modification() -> void:
	var skel := get_skeleton()
	var head := skel.find_bone("Head") if skel else -1
	if head == -1:
		return
	var want := Vector2.ZERO
	var pose := skel.get_bone_global_pose(head)
	if at.is_finite():
		var to := skel.global_transform.affine_inverse() * at - pose.origin  # the model's own space: +z is ahead
		var yaw := atan2(to.x, to.z)
		if absf(yaw) < 1.7:  # nobody turns their head right round
			want = Vector2(clampf(yaw, -1.1, 1.1), clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.5, 0.5))
	_turn = _turn.lerp(want, 0.12)
	_nod = maxf(_nod - 0.025, 0.0)
	var dip := sin((1.0 - _nod) * PI) * 0.35 if _nod > 0.0 else 0.0
	if _turn.length() < 0.005 and dip == 0.0:
		return
	pose.basis = Basis(Vector3.UP, _turn.x) * Basis(Vector3.RIGHT, dip - _turn.y) * pose.basis
	skel.set_bone_global_pose(head, pose)
