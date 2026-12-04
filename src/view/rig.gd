extends RefCounted
## A KayKit character model (assets/models/kaykit, CC0) in place of the capsule, and its animations.
## loop(name) = the ongoing pose (idle/walk/run/block); once(name) = an action that plays to the end first.
## Looks only: game rules never wait for an animation.

const Assets := preload("res://src/view/assets.gd")
const ANIM_DONOR := "res://assets/models/kaykit/Rogue.glb"  ## animations for models that have none
const UAL := "res://assets/models/quaternius/anims/UAL1_Standard.glb"  ## Quaternius' shared animations (same 65-bone rig)
const LOW := ["res://assets/models/kaykit/Rogue.glb", "res://assets/models/kaykit/Barbarian.glb", "res://assets/models/kaykit/Knight.glb", "res://assets/models/kaykit/Mage.glb"]  ## people_detail low
const HAIR_COLORS := [Color("#3a2a20"), Color("#4a3020"), Color("#6b4528"), Color("#8f6a3a"), Color("#c9a45c"), Color("#9a4a24"), Color("#17130f"), Color("#b4aca4")]  ## black-brown... ginger, black, grey
const BASE := "res://assets/models/quaternius/base/Superhero_%s_FullBody.gltf"
const HEAD_BONES := ["Head", "neck_01"]
const HAIR := "res://assets/models/quaternius/hair/"
const HAIRS := {"Male": ["Hair_SimpleParted", "Hair_Buzzed", "Hair_Long", "Hair_Beard"], "Female": ["Hair_Long", "Hair_Buns", "Hair_BuzzedFemale"]}
## The game asks for KayKit animation names; Quaternius people play the nearest move they have.
const UAL_NAMES := {"Unarmed_Idle": "Idle", "Walking_A": "Walk", "Running_A": "Jog_Fwd", "Blocking": "Sword_Idle",
	"Jump_Idle": "Jump", "Sit_Chair_Idle": "Sitting_Idle", "Lie_Idle": "Death01", "Lie_StandUp": "Sitting_Exit",
	"Block_Hit": "Hit_Chest", "Death_A": "Death01", "Death_B": "Death01", "Dodge_Forward": "Roll", "Hit_A": "Hit_Chest",
	"Hit_B": "Hit_Head", "Spellcast_Shoot": "Spell_Simple_Shoot", "Throw": "Punch_Cross", "Unarmed_Melee_Attack_Punch_A": "Punch_Jab",
	"Unarmed_Melee_Attack_Punch_B": "Punch_Cross", "Unarmed_Melee_Attack_Kick": "Punch_Cross", "Swim_Fwd": "Swim_Fwd", "Swim_Idle": "Swim_Idle"}
const LOOPS := ["Unarmed_Idle", "Walking_A", "Running_A", "Blocking", "Jump_Idle", "Sit_Chair_Idle", "Lie_Idle", "Swim_Fwd", "Swim_Idle"]

var player: AnimationPlayer
var _oneshot := false
var names := {}  ## game animation name -> this model's (empty = the same)


## Instances the model under `model_root` (facing -Z like the game), hides the old capsule meshes and
## the pack's weapons/shields (fights are bare-handed). Returns null if the file is missing.
static func attach(model_root: Node3D, path: String, cloth := Color.WHITE) -> RefCounted:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var settings := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")
	if path.contains("/quaternius/") and settings and settings.values.get("people_detail") == "low":
		path = LOW[posmod(hash(model_root.get_parent().name), LOW.size())]  # a cheap look-alike: same person, simpler model
	for old in model_root.get_children():
		if old is MeshInstance3D:
			old.visible = false
	var model: Node3D = load(path).instantiate()
	model.rotation.y = PI  # glTF faces +Z, the game's "forward" is -Z
	model_root.add_child(model)
	var keep := path.get_file().get_basename() + ("" if path.contains("/quaternius/") else "_")  # "Knight_Body", "Knight_Helmet"... ; not "1H_Sword"
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.visible = m.name.begins_with(keep)
	var rig := new()
	var quat := path.contains("/quaternius/")
	if quat:  # a Quaternius person: outfit (with its body) + a hairstyle + eyebrows, all on one skeleton
		var sex := "Female" if path.get_file().begins_with("Female") else "Male"
		var pick: Array = HAIRS[sex]
		var seed := hash(model_root.get_parent().name)
		_graft(model, BASE % sex, true)  # the outfits have no head: take it (and the eyes) from the base body
		for part: String in [pick[posmod(seed, pick.size())]]:  # (the base body brings its own eyebrows)
			_graft(model, HAIR + part + ".gltf")
	var players := [] if quat else model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():  # KayKit 2.0 models ship without animations: borrow the 1.0 set (same Rig_Medium bones)
		var rig_node := model.get_node_or_null("Rig_Medium")
		if rig_node:
			rig_node.name = "Rig"  # the 1.0 tracks say "Rig/Skeleton3D:<bone>"
		var donor: Node = load(UAL if quat else ANIM_DONOR).instantiate()
		var ap: AnimationPlayer = donor.find_children("*", "AnimationPlayer", true, false)[0]
		ap.get_parent().remove_child(ap)
		ap.owner = null
		model.add_child(ap)
		donor.free()
		players = [ap]
	rig.player = players[0]
	rig._meshes = model.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.visible)
	if quat:
		rig.names = UAL_NAMES
		var tint: Color = HAIR_COLORS[posmod(hash(model_root.get_parent().name) / 7, HAIR_COLORS.size())]
		for m: MeshInstance3D in rig._meshes:  # matte like every other model: no plastic sky sheen on skin, hair and cloth
			for i in m.mesh.get_surface_count():
				var mat := Assets.matte(m.mesh.surface_get_material(i))
				if mat is BaseMaterial3D and mat.albedo_texture and mat.albedo_texture.resource_path.contains("T_Hair"):
					mat = _dyed(mat, tint)  # the pack's hair texture is grey: the game supplies the colour
				elif cloth != Color.WHITE and mat is BaseMaterial3D and mat.albedo_texture and (mat.albedo_texture.resource_path.contains("/T_Peasant_") or mat.albedo_texture.resource_path.contains("/T_Ranger_")):
					mat = _dyed(mat, cloth)  # the island's culture dresses its people (skin keeps its own texture)
				m.set_surface_override_material(i, mat)
	for anim: String in LOOPS:
		if rig._name(anim) != "Death01" and rig.player.has_animation(rig._name(anim)):  # lying down holds the fall's last pose; (KayKit has no swimming)
			rig.player.get_animation(rig._name(anim)).loop_mode = Animation.LOOP_LINEAR
	rig.loop("Unarmed_Idle")
	return rig


func loop(anim: String) -> void:
	anim = _name(anim)
	if not player.has_animation(anim):  # e.g. swimming on the low-detail (KayKit) bodies: walk instead
		anim = _name("Walking_A" if anim.begins_with("Swim_Fwd") else "Unarmed_Idle")
	if _oneshot and player.is_playing():
		return
	_oneshot = false
	if player.assigned_animation == anim and (player.is_playing() or anim == "Death01"):
		return  # (a fall that ended stays down)
	if player.current_animation != anim:
		player.play(anim, 0.15)


## seconds > 0 squeezes the animation to that length (the pack's punches are slow, ~1.5 s).
func once(anim: String, seconds: float = 0.0) -> void:
	anim = _name(anim)
	_oneshot = true
	var speed := player.get_animation(anim).length / seconds if seconds > 0.0 else 1.0
	player.stop()
	player.play(anim, 0.05, speed)


var _meshes: Array = []  ## the visible model meshes (filled on attach)


func shadows(on: bool) -> void:
	for m: MeshInstance3D in _meshes:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _name(anim: String) -> String:
	return names.get(anim, anim)


static var _dye := {}  ## (hair material, colour) -> the dyed copy


static func _dyed(mat: Material, color: Color) -> Material:
	var key := [mat, color]
	if not _dye.has(key):
		var c := mat.duplicate() as BaseMaterial3D
		c.albedo_color = color
		_dye[key] = c
	return _dye[key]


## Moves a rigged part's meshes (hair, eyebrows) onto `model`'s skeleton: they follow its bones.
static var _heads := {}  ## base body path -> its head-and-neck-only mesh (cut once, shared)


static func _graft(model: Node3D, path: String, head_only := false) -> void:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	if not ResourceLoader.exists(path):
		return
	var part: Node = load(path).instantiate()
	for m: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
		m.get_parent().remove_child(m)
		m.owner = null
		skel.add_child(m)
		m.skeleton = NodePath("..")
		if head_only and m.mesh.get_faces().size() > 9000 * 3:  # the whole body (12k tris): keep the head + neck only
			if not _heads.has(path):
				_heads[path] = _cut(m, HEAD_BONES)
			m.mesh = _heads[path]
	part.free()


## A copy of `m`'s mesh with only the triangles held mostly by `bones` (the rest sits under the clothes).
static func _cut(m: MeshInstance3D, bones: Array) -> ArrayMesh:
	var arrays := m.mesh.surface_get_arrays(0)
	var bone_ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bone_ids.size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()  # 4 or 8 influences
	var keep_bind := {}
	for b in m.skin.get_bind_count():
		if m.skin.get_bind_name(b) in bones:
			keep_bind[b] = true
	var mine := func(v: int) -> bool:
		var w := 0.0
		for k in per:
			if keep_bind.has(bone_ids[v * per + k]):
				w += weights[v * per + k]
		return w > 0.5
	var src: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	for t in range(0, src.size(), 3):
		if mine.call(src[t]) or mine.call(src[t + 1]) or mine.call(src[t + 2]):
			out.append_array([src[t], src[t + 1], src[t + 2]])
	arrays[Mesh.ARRAY_INDEX] = out
	for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		arrays[c] = null  # (unused extra channels: their packed format doesn't survive the copy)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, m.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	mesh.surface_set_material(0, m.mesh.surface_get_material(0))
	return mesh
