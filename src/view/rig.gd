extends RefCounted
## A KayKit character model (assets/models/kaykit, CC0) in place of the capsule, and its animations.
## loop(name) = the ongoing pose (idle/walk/run/block); once(name) = an action that plays to the end first.
## Looks only: game rules never wait for an animation.

const LOOPS := ["Unarmed_Idle", "Walking_A", "Running_A", "Blocking", "Jump_Idle", "Sit_Chair_Idle", "Lie_Idle"]

var player: AnimationPlayer
var _oneshot := false


## Instances the model under `model_root` (facing -Z like the game), hides the old capsule meshes and
## the pack's weapons/shields (fights are bare-handed). Returns null if the file is missing.
static func attach(model_root: Node3D, path: String) -> RefCounted:
	if path == "" or not ResourceLoader.exists(path):
		return null
	for old in model_root.get_children():
		if old is MeshInstance3D:
			old.visible = false
	var model: Node3D = load(path).instantiate()
	model.rotation.y = PI  # glTF faces +Z, the game's "forward" is -Z
	model_root.add_child(model)
	var keep := path.get_file().get_basename() + "_"  # "Knight_Body", "Knight_Helmet"... ; not "1H_Sword"
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.visible = m.name.begins_with(keep)
	var rig := new()
	rig.player = model.find_children("*", "AnimationPlayer", true, false)[0]
	for anim: String in LOOPS:
		rig.player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	rig.loop("Unarmed_Idle")
	return rig


func loop(anim: String) -> void:
	if _oneshot and player.is_playing():
		return
	_oneshot = false
	if player.current_animation != anim:
		player.play(anim, 0.15)


## seconds > 0 squeezes the animation to that length (the pack's punches are slow, ~1.5 s).
func once(anim: String, seconds: float = 0.0) -> void:
	_oneshot = true
	var speed := player.get_animation(anim).length / seconds if seconds > 0.0 else 1.0
	player.stop()
	player.play(anim, 0.05, speed)
