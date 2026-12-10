extends SkeletonModifier3D
## The climbing pose (our free animations have none): after the animation, the body is posed on the wall. Hanging,
## it breathes; climbing, one hand reaches high while the other pulls and the opposite foot steps up, hips swaying;
## a leap throws both arms up; over the top the arms press down and a knee comes up.

var into := Vector3.FORWARD  ## world direction into the wall
var phase := 0.0
var leap := 0.0  ## 0..1 how much of a leap
var over := 0.0  ## 0..1 pulling over the top
var _breath := 0.0
var _leap := 0.0  ## eased


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	var delta := get_process_delta_time()
	_breath += delta
	_leap = move_toward(_leap, leap, delta * 7.0)
	var right := into.cross(Vector3.UP).normalized()
	var sway := sin(phase)
	var up := Vector3.UP
	# the back: leaning in, hips swinging toward the reaching side, a slow breath
	_aim(skel, "spine_01", "spine_02", up + into * (0.12 + 0.02 * sin(_breath * 2.2) + 0.5 * over) + right * sway * 0.12)
	_aim(skel, "spine_02", "spine_03", up + into * (0.05 + 0.4 * over) - right * sway * 0.06)
	_aim(skel, "neck_01", "Head", up - into * 0.2)  # eyes up for the next hold
	for side: float in [-1.0, 1.0]:
		var raw := sin(phase + (0.0 if side < 0.0 else PI))
		var k := signf(raw) * pow(absf(raw), 0.6)  # holds longer at the ends: reach, grip, pull
		var s := right * side
		var tag := "_l" if side < 0.0 else "_r"
		var arm := up * (0.55 + 0.75 * k) + into * 0.45 + s * (0.45 - 0.2 * k)
		var fore := up * (0.85 + 0.25 * k) + into * (0.75 - 0.45 * k) - s * 0.1
		var thigh := Vector3.DOWN * (0.5 + 0.5 * k) + into * (0.75 - 0.15 * k) + s * (0.5 - 0.2 * k)
		var calf := Vector3.DOWN * 1.0 + into * (0.1 + 0.2 * k) - s * 0.1
		arm = arm.lerp(up * 1.0 + into * 0.25 + s * 0.15, _leap)
		fore = fore.lerp(up * 1.0 + into * 0.3, _leap)
		thigh = thigh.lerp(Vector3.DOWN + into * 0.15 + s * 0.15, _leap)
		calf = calf.lerp(Vector3.DOWN - into * 0.35, _leap)
		if over > 0.0:  # up and over: palms down on the ledge, one knee onto it
			var press := clampf(over * 1.6, 0.0, 1.0)
			arm = arm.lerp(Vector3.DOWN * 0.3 + into * 0.5 + s * 0.6, press)
			fore = fore.lerp(Vector3.DOWN + into * 0.3, press)
			if side > 0.0:
				thigh = thigh.lerp(into + up * 0.35 + s * 0.35, press)
				calf = calf.lerp(Vector3.DOWN + into * 0.2, press)
		_aim(skel, "upperarm" + tag, "lowerarm" + tag, arm)
		_aim(skel, "lowerarm" + tag, "hand" + tag, fore)
		_aim(skel, "hand" + tag, "middle_01" + tag, up + into * 0.8)  # fingers over the hold
		_aim(skel, "thigh" + tag, "calf" + tag, thigh)
		_aim(skel, "calf" + tag, "foot" + tag, calf)
		_aim(skel, "foot" + tag, "ball" + tag, into + Vector3.DOWN * 0.3)  # toes into the wall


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
