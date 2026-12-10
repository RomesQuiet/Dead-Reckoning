extends RefCounted
## What makes a person look alive (developer, 2026-12-10: "refine the animations a lot, like you did with the
## speech"): each has their own tempo and walk, turns smoothly, leans into a run, does small things that fit what
## they are doing (never the same twice running), and gestures while they speak. Looks only; no random draws.

## What someone standing still does now and then, by what they're about. "" = just stand.
const ACTS := {
	"work": ["Interact", "PickUp_Table", "Fixing_Kneeling", "Interact", "PickUp_Table", ""],
	"stroll": ["Idle_Talking", "Interact", "Idle_Talking", "", ""],
	"eat": ["PickUp_Table", "Interact", "Idle_Talking", ""],
	"guard": ["", "", "Idle_Talking", ""],
	"chop": ["Sword_Attack", "Sword_Attack", "PickUp_Table", "Sword_Attack", ""],
	"": ["Idle_Talking", "Interact", "", ""],
}
const ONCE_ONLY := ["Interact", "PickUp_Table", "Fixing_Kneeling"]

var who := ""
var _yaw := INF
var _lean := 0.0
var _wait := 0.0
var _count := 0
var _last := ""


func _init(name: String) -> void:
	who = name
	_wait = 1.0 + _share("first") * 6.0


## A fixed number 0..1 for this person and this question.
func _share(what: String) -> float:
	return posmod(hash(who + "/" + what), 1000) / 1000.0


## Their own pace: nobody moves in step with anybody else.
func tempo() -> float:
	return 0.9 + _share("tempo") * 0.2


## The animation for moving at `speed`, and how fast to play it so the feet keep up with the ground.
func gait(speed: float, upright: bool) -> Array:
	if speed > 6.0:
		return ["Sprint", clampf(speed / 7.0, 0.8, 1.4)]
	if speed > 2.4:
		return ["Running_A", clampf(speed / 3.8, 0.75, 1.5)]
	return ["Walk_Formal" if upright else "Walking_A", clampf(speed / 1.5, 0.7, 1.5) * tempo()]


## The next small thing to do while standing about ("" = nothing this time). Call every frame you're idle.
func fidget(delta: float, doing: String, role: String) -> String:
	_wait -= delta
	if _wait > 0.0:
		return ""
	_count += 1
	_wait = 3.5 + _share("wait%d" % _count) * 7.0
	var list: Array = ACTS["guard"] if role in ["soldier", "pirate"] and doing != "stroll" else ACTS.get(doing, ACTS[""])
	var i := posmod(hash("%s/act%d" % [who, _count]), list.size())
	if list[i] != "" and list[i] == _last:
		i = (i + 1) % list.size()
	_last = list[i]
	return _last


## Turns the drawn body toward the way the person faces (which snaps) and leans it with its speed.
func settle(model: Node3D, facing: float, speed: float, delta: float) -> void:
	_yaw = facing if _yaw == INF else lerp_angle(_yaw, facing, minf(delta * 9.0, 1.0))
	model.rotation.y = wrapf(_yaw - facing, -PI, PI)
	_lean = lerpf(_lean, clampf((speed - 2.0) * 0.03, 0.0, 0.14), minf(delta * 5.0, 1.0))
	model.rotation.x = -_lean
