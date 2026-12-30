extends RefCounted
## A person's body for the game's scripts: puts one under a character's Model node and passes on what they do.
## The look comes from src/view/people/looks.gd, the meshes and the motion from src/bridge/PersonBridge.cs (csharp/Sim
## People.cs, Motion.cs). Looks only: game rules never wait for an animation.
## move() = where they are going; loop(name) = what they keep doing; once(name) = something that plays to its end.

const Looks := preload("res://src/view/people/looks.gd")
const Person := preload("res://src/bridge/PersonBridge.cs")
## The names the game uses -> the recorded motions ("" = standing about, "move" = walking as they really move).
const NAMES := {"Unarmed_Idle": "", "Walking_A": "move", "Running_A": "move", "Sprint": "move", "Walk_Formal": "move", "Idle_Talking": "talk_1", "Interact": "interact", "PickUp_Table": "pickup_table",
	"Blocking": "sword_block", "Guard": "defend", "Jump_Idle": "jump_air", "Jump_Start": "jump_start", "Jump_Land": "jump_land", "Sit_Chair_Idle": "sit_1", "Sitting_Talking": "sit_easy", "Lie_Idle": "death_a", "Lie_StandUp": "laytoidle",
	"Block_Hit": "weapon_block", "Death_A": "death_a", "Death_B": "death_b", "Dodge_Forward": "roll", "Hit_A": "hit_chest", "Hit_B": "hit_head", "Spellcast_Shoot": "two_handed_overhead_slam", "Throw": "overhandthrow",
	"Unarmed_Melee_Attack_Punch_A": "punch_jab", "Unarmed_Melee_Attack_Punch_B": "punch_cross", "Unarmed_Melee_Attack_Kick": "kick_front", "Sword_Attack": "sword_regular_a", "Swim_Fwd": "swim_fwd", "Swim_Idle": "swim_idle",
	"Pistol_Idle": "pistol_idle", "Pistol_Shoot": "pistol_shoot", "Fixing_Kneeling": "fixing_kneeling", "Crouch_Idle": "crouch_idle", "Dance": "dance_1", "Nod": "head_nod", "helm": "idle_rail", "Lie_Down": "sleeping"}
const STAY_DOWN := ["death_a", "death_b", "death_c", "death_d"]
const ROLLING := ["roll", "hit_knockback"]

var body: Person  ## the person (a Node3D)
var _root: Node3D
var _held := {}  ## hand -> what is in it
var _marks := Vector4(0.2, 0.0, 0.2, 0.0)  ## dirt, wet, flushed, freckles


## Puts a person under `model_root` (facing -Z like the game) and hides the old capsule. look = Looks.person(...) or your own.
static func attach(model_root: Node3D, look: Dictionary) -> RefCounted:
	if look.is_empty():
		return null
	for old in model_root.get_children():
		if old is MeshInstance3D:
			old.visible = false
	var rig := new()
	rig._root = model_root
	rig.body = Person.new()
	rig.body.name = "Person"
	model_root.add_child(rig.body)
	rig.dress(look)
	rig.body.Snap(model_root.global_rotation.y)
	return rig


func dress(look: Dictionary) -> void:
	_marks = look.get("marks", _marks)
	body.Dress(look)


## 0 dry .. 1 dripping: skin, hair and clothes go darker and shine.
func wet(w: float) -> void:
	body.Tone("marks", Vector4(_marks.x, w, _marks.z, _marks.w))


## Where they are going (world, m/s) and which way they face (the game's yaw). afloat = no ground under them.
var told := Vector3.ZERO  ## the way the legs were last told to go (tests/probe_wrong_moves.gd compares it with the way really gone)


func move(velocity: Vector3, facing: float, afloat := false) -> void:
	told = velocity
	body.OnGround = not afloat
	body.Drive(velocity, facing, afloat)


## They keep facing something whatever way they go (locked on, aiming, in a fight): they step sideways and back instead of turning.
func strafe(on: bool) -> void:
	body.Strafe(on)


## Both hands on something (world places); no places = let go.
func hands(places: Array = []) -> void:
	if places.size() == 2:
		body.HoldOn(places[0], places[1], 1.0)
	else:
		body.HoldOn(Vector3.ZERO, Vector3.ZERO, 0.0)


## How they carry themselves: gait (a walk clip, "" = the usual), rest (how they stand: nervous, tired, stiff, bored, fists, blade, gun),
## breath 0..1 (out of breath) and the wind on their clothes.
func manner(gait: String, rest: String, breath: float, wind: Vector2) -> void:
	body.Manner(gait, rest, breath, Vector3(wind.x, 0.0, wind.y))


## Arms and back held a certain way while the legs do as they like: a guard, a crate, a lantern ("" = nothing).
func stance(anim: String) -> void:
	body.Stance(NAMES.get(anim, anim))


## What shows on their face, 0..1 each.
func mood(smile: float, frown: float, anger: float, fear: float) -> void:
	body.Mood(smile, frown, anger, fear)


## Their mouth moves for as long as it takes to say it.
func say(seconds: float) -> void:
	body.Say(seconds)


## A knock from `from` (a world direction it pushes): 1 = a good punch.
func flinch(push: Vector3, strength := 1.0) -> void:
	body.Flinch(push, strength)


func loop(anim: String, rate: float = 1.0) -> void:
	var n: String = NAMES.get(anim, anim)
	if n == "" or n == "move":
		body.Free()
	else:
		body.Hold(n, rate)


## seconds > 0 squeezes it to that length. A fall stays down; anything can be cut short by the next.
func once(anim: String, seconds: float = 0.0, _blend: float = 0.05) -> void:
	var n: String = NAMES.get(anim, anim)
	if n != "" and n != "move":
		body.Play(n, seconds, false, "", n in STAY_DOWN, 0.05)


## A blow that lands exactly `wind` seconds from now, whatever clip it is; the follow-through runs at its own pace, and if
## they are walking the legs walk on under it.
func blow(anim: String, wind: float, after := 0.45) -> void:
	body.Blow(NAMES.get(anim, anim), wind, after)


## Only from the waist up: the legs go on with what they were doing.
func upper(anim: String, seconds: float = 0.0) -> void:
	body.Play(NAMES.get(anim, anim), seconds, true, "", false, 0.08)


## Do this, and then keep doing that (sit down, then sit).
func then(anim: String, after: String, seconds: float = 0.0) -> void:
	body.Play(NAMES.get(anim, anim), seconds, false, after, false, 0.12)


## A small thing on the side: only if they aren't busy, and dropped the moment they move.
func gesture(anim: String) -> void:
	if not body.Busy:
		body.Play(NAMES.get(anim, anim), 0.0, false, "", false, 0.14)


func busy() -> bool:
	return body.Busy


func playing() -> String:
	return body.Playing


## Their eyes, then their head, go to a point in the world (INF = look where they like).
func look_at(point: Vector3, pull := 1.0) -> void:
	if point.is_finite():
		body.LookAt_(point, pull)
	else:
		body.LookAway()


func nod() -> void:
	gesture("head_nod" if body.Has("head_nod") else "agree_1")


## Sit down on something: the body's origin goes to `seat` (a world place on the ground under it), facing `yaw`, and the
## clip does the rest. Returns how long it takes. stand() is the way back; it says where they end up standing.
func sit(owner: Node3D, seat: Vector3, yaw: float, enter: String, then_do: String) -> float:
	var was := owner.global_position
	owner.global_position = Vector3(seat.x, was.y, seat.z)
	body.Shift(owner.global_position - was)
	body.Hold(then_do, 1.0)
	body.Play(enter, 0.0, false, "", false, 0.10)
	return body.Seconds(enter)


func stand(leave: String, seconds := 0.0) -> float:
	body.Play(leave, seconds, false, "", true, 0.08)
	return seconds if seconds > 0.0 else body.Seconds(leave)


func shadows(on: bool) -> void:
	body.Shadows(on)


func overlay(material: Material) -> void:
	body.Overlay(material)


func awake(on: bool) -> void:
	body.Asleep = not on
