extends RefCounted
## A Quaternius person (assets/models/quaternius, CC0) in place of the capsule, and its animations.
## (The low-detail KayKit people were removed, developer 2026-12-05: "awful, they don't combine".)
## loop(name) = the ongoing pose (idle/walk/run/block); once(name) = an action that plays to the end first.
## Looks only: game rules never wait for an animation.

const Assets := preload("res://src/view/assets.gd")
const HeadLook := preload("res://src/view/head_look.gd")
const UAL := "res://assets/models/quaternius/anims/UAL1_Standard.glb"  ## Quaternius' shared animations (same 65-bone rig)
const HAIR_COLORS := [Color("#3a2a20"), Color("#4a3020"), Color("#6b4528"), Color("#8f6a3a"), Color("#c9a45c"), Color("#9a4a24"), Color("#17130f"), Color("#b4aca4")]  ## black-brown... ginger, black, grey
const BASE := "res://assets/models/quaternius/base/Superhero_%s_FullBody.gltf"
const HEAD_BONES := ["Head", "neck_01"]
const HAIR := "res://assets/models/quaternius/hair/"
const HAIRS := {"Male": ["Hair_SimpleParted", "Hair_Buzzed", "Hair_Long", ""], "Female": ["Hair_Long", "Hair_Buns", "Hair_BuzzedFemale"]}  ## "" = bald
const OUTFIT := "res://assets/models/quaternius/outfits/%s_%s.gltf"
## No two people alike (2026-12-10, developer: "add more different people"): the same four outfits and heads, told
## apart by height and build, skin, the dye of their clothes, a beard, and pieces borrowed from the other outfit.
const SKINS := [Color(1, 1, 1), Color(1, 0.93, 0.88), Color(0.93, 0.82, 0.70), Color(0.78, 0.62, 0.49), Color(0.62, 0.47, 0.37), Color(0.50, 0.37, 0.30)]
const DYES := [Color(1, 1, 1), Color(1.0, 0.72, 0.66), Color(0.68, 0.80, 1.0), Color(0.76, 0.96, 0.70), Color(1.0, 0.90, 0.62), Color(0.62, 0.62, 0.66), Color(0.92, 0.74, 0.95), Color(0.66, 0.92, 0.92), Color(1.0, 1.0, 0.92), Color(0.80, 0.62, 0.48)]
## The game asks for KayKit animation names; Quaternius people play the nearest move they have.
const UAL_NAMES := {"Unarmed_Idle": "Idle", "Walking_A": "Walk", "Running_A": "Jog_Fwd", "Blocking": "Sword_Idle",
	"Jump_Idle": "Jump", "Sit_Chair_Idle": "Sitting_Idle", "Lie_Idle": "Death01", "Lie_StandUp": "Sitting_Exit",
	"Block_Hit": "Hit_Chest", "Death_A": "Death01", "Death_B": "Death01", "Dodge_Forward": "Roll", "Hit_A": "Hit_Chest",
	"Hit_B": "Hit_Head", "Spellcast_Shoot": "Spell_Simple_Shoot", "Throw": "Punch_Cross", "Unarmed_Melee_Attack_Punch_A": "Punch_Jab",
	"Unarmed_Melee_Attack_Punch_B": "Punch_Cross", "Unarmed_Melee_Attack_Kick": "Punch_Cross", "Swim_Fwd": "Swim_Fwd", "Swim_Idle": "Swim_Idle"}
const LOOPS := ["Dance", "Sitting_Talking", "Crouch_Idle", "Idle_Talking", "Sprint", "Walk_Formal", "Unarmed_Idle", "Walking_A", "Running_A", "Blocking", "Jump_Idle", "Sit_Chair_Idle", "Lie_Idle", "Swim_Fwd", "Swim_Idle", "Pistol_Idle", "Fixing_Kneeling"]

var player: AnimationPlayer
var _oneshot := false
var _fidget := false
var phase := 0.0  ## where in a cycle this person starts (seconds)
var look: HeadLook  ## turns the head (null on the old models)
var names := {}  ## game animation name -> this model's (empty = the same)


## Instances the model under `model_root` (facing -Z like the game), hides the old capsule meshes and
## the pack's weapons/shields (fights are bare-handed). Returns null if the file is missing.
static func attach(model_root: Node3D, path: String, cloth := Color.WHITE) -> RefCounted:
	if path == "" or not ResourceLoader.exists(path):
		return null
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
		var who := str(model_root.get_parent().name)
		var seed := hash(who)
		_graft(model, BASE % sex, true)  # the outfits have no head: take it (and the eyes) from the base body
		var hair: String = pick[posmod(seed, pick.size())]  # (the base body brings its own eyebrows)
		if hair != "":
			_graft(model, HAIR + hair + ".gltf")
		if sex == "Male" and _roll(who, "beard", 3) == 0:
			_graft(model, HAIR + "Hair_Beard.gltf")
		if who != "Player":
			_vary(model, who, sex, path.contains("Peasant"))
			var tall := 0.92 + 0.15 * _roll(who, "height", 100) / 100.0
			var broad := tall * (0.93 + 0.15 * _roll(who, "build", 100) / 100.0)
			model.scale = Vector3(broad, tall, broad)
	var players := [] if quat else model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():  # Quaternius outfits ship without animations: the shared set
		var donor: Node = load(UAL).instantiate()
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
				var who := str(model_root.get_parent().name)
				if mat is BaseMaterial3D and (mat.resource_name.begins_with("MI_Regular") or mat.resource_name.begins_with("MI_Superhero")):
					m.set_surface_override_material(i, _skin(_dyed(mat, SKINS[_roll(who, "skin", SKINS.size())]) if who != "Player" else mat))
					continue
				if mat is BaseMaterial3D and mat.albedo_texture and mat.albedo_texture.resource_path.contains("T_Hair"):
					mat = _dyed(mat, tint)  # the pack's hair texture is grey: the game supplies the colour
				elif mat is BaseMaterial3D and mat.albedo_texture and (mat.albedo_texture.resource_path.contains("/T_Peasant_") or mat.albedo_texture.resource_path.contains("/T_Ranger_")):
					var piece := str(m.name).get_slice("_", 2)  # Body, Legs, Feet...: each can be its own colour
					var own: Color = DYES[_roll(who, "dye_" + piece, DYES.size())] if who != "Player" else Color.WHITE
					if who != "Player" and mat.albedo_texture.resource_path.contains("/T_Ranger_"):
						mat = _faded(mat)  # the pack's rangers are all green: greyed first, so a dye can colour them
					mat = _dyed(mat, cloth * own)  # the island's culture dresses its people (skin keeps its own texture)
				m.set_surface_override_material(i, mat)
	if quat:
		var me := str(model_root.get_parent().name)
		rig.phase = _roll(me, "phase", 300) / 100.0
		var skels := model.find_children("*", "Skeleton3D", true, false)
		if not skels.is_empty():
			rig.look = HeadLook.new()
			skels[0].add_child(rig.look)
	for anim: String in LOOPS:
		if rig._name(anim) != "Death01" and rig.player.has_animation(rig._name(anim)):  # lying down holds the fall's last pose; (KayKit has no swimming)
			rig.player.get_animation(rig._name(anim)).loop_mode = Animation.LOOP_LINEAR
	rig.loop("Unarmed_Idle")
	return rig


## `rate`: how fast to play it (so feet keep up with the ground, and no two people move in step).
func loop(anim: String, rate: float = 1.0) -> void:
	anim = _name(anim)
	if not player.has_animation(anim):  # e.g. swimming on the low-detail (KayKit) bodies: walk instead
		anim = _name("Walking_A" if anim.begins_with("Swim_Fwd") else "Unarmed_Idle")
	if _oneshot and player.is_playing() and not (_fidget and anim != _name("Unarmed_Idle") and anim != _name("Idle_Talking")):
		return  # (a small gesture gives way as soon as there's something to do; a blow or a fall plays out)
	_oneshot = false
	_fidget = false
	player.speed_scale = rate
	if player.assigned_animation == anim and (player.is_playing() or anim == "Death01"):
		return  # (a fall that ended stays down)
	if player.current_animation != anim:
		player.play(anim, 0.25)
		player.seek(fposmod(phase, player.get_animation(anim).length))  # not everyone on the same foot


## seconds > 0 squeezes the animation to that length (the pack's punches are slow, ~1.5 s).
func once(anim: String, seconds: float = 0.0, blend: float = 0.05) -> void:
	anim = _name(anim)
	_fidget = false
	player.speed_scale = 1.0
	_oneshot = true
	var speed := player.get_animation(anim).length / seconds if seconds > 0.0 else 1.0
	var again := player.current_animation == anim
	# (2026-12-16) no stop() first: it threw away the pose being left, so every blow and flinch snapped into place
	player.play(anim, maxf(blend, 0.08), speed)
	if again:
		player.seek(0.0, true)  # the same blow twice (a combo): from its start


## A small idle gesture: eased into, and dropped the moment they move.
func gesture(anim: String) -> void:
	if (_oneshot and player.is_playing()) or not player.has_animation(_name(anim)):
		return
	once(anim, 0.0, 0.3)
	_fidget = true


func busy() -> bool:
	return _oneshot and player.is_playing()


var _meshes: Array = []  ## the visible model meshes (filled on attach)


func shadows(on: bool) -> void:
	for m: MeshInstance3D in _meshes:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _name(anim: String) -> String:
	return names.get(anim, anim)


static var _grey := {}  ## material -> its copy with a washed-out texture


static func _faded(mat: Material) -> Material:
	if not _grey.has(mat):
		var c := mat.duplicate() as BaseMaterial3D
		var img: Image = c.albedo_texture.get_image()
		if img != null and (not img.is_compressed() or img.decompress() == OK):
			img.convert(Image.FORMAT_RGBA8)
			img.adjust_bcs(1.35, 1.0, 0.25)
			img.generate_mipmaps()
			c.albedo_texture = ImageTexture.create_from_image(img)
		_grey[mat] = c
	return _grey[mat]


static var _dye := {}  ## (hair material, colour) -> the dyed copy


static func _dyed(mat: Material, color: Color) -> Material:
	var key := [mat, color]
	if not _dye.has(key):
		var c := mat.duplicate() as BaseMaterial3D
		c.albedo_color = color
		_dye[key] = c
	return _dye[key]


## A number 0..n-1 that is always the same for this person and this question (no random draws).
static func _roll(who: String, what: String, n: int) -> int:
	return posmod(hash(who + "/" + what), n)


## Mix and match: a villager may wear a ranger's boots, belt or bracers; a ranger may go without hood or pauldron.
static func _vary(model: Node3D, who: String, sex: String, peasant: bool) -> void:
	if peasant:
		var other := OUTFIT % [sex, "Ranger"]
		if _roll(who, "boots", 3) == 0:
			_hide(model, "_Peasant_Feet")
			_graft(model, other, false, "_Feet")
		if _roll(who, "legs", 4) == 0:
			_hide(model, "_Peasant_Legs")
			_graft(model, other, false, "_Legs")
		if _roll(who, "belt", 3) == 0:
			_graft(model, other, false, "_Belt_1")
		if _roll(who, "bracer", 5) == 0:
			_graft(model, other, false, "_Bracer")
		if _roll(who, "hood", 12) == 0:
			_graft(model, other, false, "_Hood")
	else:
		for part: Array in [["_Head_Hood", 3], ["_Pauldron", 2], ["_Bracer", 2], ["_Belt", 4]]:
			if _roll(who, part[0], part[1]) != 0:
				_hide(model, part[0])
		if _roll(who, "legs", 4) == 0:
			_hide(model, "_Ranger_Legs")
			_graft(model, OUTFIT % [sex, "Peasant"], false, "_Legs")


static func _hide(model: Node3D, part: String) -> void:
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if str(m.name).contains(part):
			m.visible = false


## Moves a rigged part's meshes (hair, eyebrows) onto `model`'s skeleton: they follow its bones.
static var _heads := {}  ## base body path -> [the whole body mesh, its head-and-neck-only mesh] (cut once, shared)
static var _parts := {}  ## [path, only] -> [[name, mesh, skin, transform]]


static func _graft(model: Node3D, path: String, head_only := false, only := "") -> void:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	if _parts.has([path, only]):  # taken from the file once: opening it for every person was slow
		for p: Array in _parts[[path, only]]:
			var copy := MeshInstance3D.new()
			copy.name = p[0]
			copy.mesh = p[1]
			copy.skin = p[2]
			copy.transform = p[3]
			skel.add_child(copy)
			copy.skeleton = NodePath("..")
		return
	if not ResourceLoader.exists(path):
		return
	var taken: Array = []
	var part: Node = load(path).instantiate()
	for m: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
		if only != "" and not str(m.name).contains(only):
			continue
		m.get_parent().remove_child(m)
		m.owner = null
		skel.add_child(m)
		m.skeleton = NodePath("..")
		if head_only and not _heads.has(path) and m.mesh.get_faces().size() > 9000 * 3:  # the whole body (12k tris): keep the head + neck only
			_heads[path] = [m.mesh, _cut(m, HEAD_BONES)]
		if head_only and _heads.has(path) and _heads[path][0] == m.mesh:
			m.mesh = _heads[path][1]
		taken.append([m.name, m.mesh, m.skin, m.transform])
	_parts[[path, only]] = taken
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


static var _skins := {}  ## skin material -> its copy with light through it


## (2026-12-16, review vs other games: skin looked like painted plastic) light scatters under skin: soft and warm at
## the edges of shadows, ears and fingers glow against the sun (Forward+ subsurface scattering; Compatibility ignores it).
static func _skin(mat: Material) -> Material:
	if not mat is BaseMaterial3D:
		return mat
	if not _skins.has(mat):
		var c := mat.duplicate() as BaseMaterial3D
		c.subsurf_scatter_enabled = true
		c.subsurf_scatter_skin_mode = true
		c.subsurf_scatter_strength = 0.4
		c.roughness = 0.62
		c.metallic_specular = 0.45
		_skins[mat] = c
	return _skins[mat]
