extends SkeletonModifier3D
## The climbing pose (our free animations have none): after the animation, the arms reach up the wall and the legs
## brace against it, left and right taking turns as `phase` advances.

var into := Vector3.FORWARD  ## world direction into the wall
var phase := 0.0


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	var right := into.cross(Vector3.UP).normalized()
	for side: float in [-1.0, 1.0]:
		var k := sin(phase + (0.0 if side < 0.0 else PI))
		var tag := "_l" if side < 0.0 else "_r"
		_aim(skel, "upperarm" + tag, "lowerarm" + tag, Vector3.UP * (0.75 + 0.45 * k) + into * 0.5 + right * side * 0.4)
		_aim(skel, "lowerarm" + tag, "hand" + tag, Vector3.UP * (0.8 + 0.2 * k) + into * (0.7 - 0.3 * k))
		_aim(skel, "thigh" + tag, "calf" + tag, Vector3.DOWN * (0.55 + 0.4 * k) + into * 0.7 + right * side * 0.45)
		_aim(skel, "calf" + tag, "foot" + tag, Vector3.DOWN + into * 0.1 - right * side * 0.05)


## Turn a bone so its child lies along `dir` (a world direction).
func _aim(skel: Skeleton3D, bone: String, child: String, dir: Vector3) -> void:
	var b := skel.find_bone(bone)
	var c := skel.find_bone(child)
	if b < 0 or c < 0:
		return
	var pose := skel.get_bone_global_pose(b)
	var now := (skel.get_bone_global_pose(c).origin - pose.origin).normalized()
	var want := (skel.global_basis.inverse() * dir).normalized()
	pose.basis = Basis(Quaternion(now, want)) * pose.basis
	skel.set_bone_global_pose(b, pose)
