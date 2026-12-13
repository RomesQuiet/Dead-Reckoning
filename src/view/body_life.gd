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
	"pray": ["Fixing_Kneeling", "", "Fixing_Kneeling"],  # (2026-12-13) the devout at dusk
}
const ONCE_ONLY := ["Interact", "PickUp_Table", "Fixing_Kneeling"]

var who := ""
var traits: Dictionary = {}  ## (2026-12-13) energy and patience change how they move
var _yaw := INF
var _lean := 0.0
var _side := 0.0
var _wait := 0.0
var _count := 0
var _last := ""
# (2026-12-13, developer: "refine the people's animations with the world so they feel way more natural")
var uphill := 0.0  ## -1 (steep down) .. 1 (steep up) along the way they walk
var against := 0.0  ## how hard the wind blows in their face (-1 at their back .. 1 in their face)
var across := 0.0  ## wind from their right (+) or left (-)
var rain := 0.0  ## 0..1


func _init(name: String) -> void:
	who = name
	_wait = 1.0 + _share("first") * 6.0


## A fixed number 0..1 for this person and this question.
func _share(what: String) -> float:
	return posmod(hash(who + "/" + what), 1000) / 1000.0


func _trait(t: String) -> float:
	return float(traits.get(t, 0.5))


## Their own pace: nobody moves in step with anybody else; the restless are quicker, the slow amble.
func tempo() -> float:
	return 0.9 + _share("tempo") * 0.2 + (_trait("energy") - 0.5) * 0.24


## How fast they walk about their day, x this: their energy, hurrying out of the rain, slower up a hill.
func pace() -> float:
	return (0.9 + 0.2 * _trait("energy")) * (1.0 + 0.3 * rain) * (1.0 - 0.25 * maxf(uphill, 0.0))


## What the world is doing to them (cheap: a few dot products). `ground` = the floor's normal, `going` = where they
## walk (flat, any length), `facing` = the way they face (yaw), `wind` = blows-to (length = strength).
func sense(ground: Vector3, going: Vector2, facing: float, wind: Vector2, wet: float) -> void:
	if going.length_squared() > 0.01 and ground.y > 0.2:
		var m := going.normalized()
		uphill = clampf(-(ground.x * m.x + ground.z * m.y) / ground.y / 0.45, -1.0, 1.0)  # 0.45 = about 24 degrees
	else:
		uphill = 0.0
	var fwd := Vector2(-sin(facing), -cos(facing))
	against = -fwd.dot(wind)
	across = Vector2(-fwd.y, fwd.x).dot(wind)
	rain = wet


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
	_wait = (3.5 + _share("wait%d" % _count) * 7.0) * (0.6 + 0.8 * _trait("patience"))  # the impatient fidget more
	if rain > 0.3 and doing != "work":
		return ""  # in the rain nobody stops to chat or potter about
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
	var moving := clampf(speed / 1.2, 0.0, 1.0)
	var want := clampf((speed - 2.0) * 0.03, 0.0, 0.14)  # into a run
	want += uphill * 0.1 * moving  # forward up a hill, back going down
	want += clampf(against, -0.3, 1.0) * 0.08  # into the wind
	want += rain * 0.07 * moving  # hunched against the rain
	_lean = lerpf(_lean, clampf(want, -0.1, 0.24), minf(delta * 4.0, 1.0))
	_side = lerpf(_side, clampf(across, -1.0, 1.0) * 0.05, minf(delta * 2.0, 1.0))  # braced against a side wind
	model.rotation.x = -_lean
	model.rotation.z = _side
