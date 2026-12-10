extends RefCounted
## What someone does with their free time (developer, 2026-12-10): sits on a bench, stops for a chat, dances in the
## evening. Chosen from the person and a count (no random draws), only near you; the walking is character.gd's.

const TOOLS := {"crops": "hoe", "fish": "rod", "timber": "axe", "iron": "hammer", "cloth": "basket"}  ## carried at work
const SWING := ["crops", "timber", "iron"]  ## trades whose work is a swing

static var _taken := {}  ## seat -> who is on it

var kind := ""  ## "", "sit", "chat", "dance"
var spot := Vector3.INF
var yaw := 0.0
var partner: Node3D
var seat: Node3D
var left := 0.0
var _rest := 3.0
var _count := 0
var _time := 0.0


func stop() -> void:
	if seat and is_instance_valid(seat):
		_taken.erase(seat)
	seat = null
	partner = null
	kind = ""
	spot = Vector3.INF


## Call each time they think. `free` = idle with time on their hands and somewhere near you.
func think(who: Node3D, delta: float, free: bool, hour: float) -> void:
	_time += delta
	if not free:
		stop()
		return
	if kind != "":
		left -= delta
		if left <= 0.0 or (kind == "chat" and (not is_instance_valid(partner) or partner.pastime.kind != "chat")):
			stop()
		return
	_rest -= delta
	if _rest > 0.0:
		return
	_count += 1
	var roll := posmod(hash("%s/pastime%d" % [who.name, _count]), 100)
	_rest = 6.0 + roll % 9
	if hour >= 18.0 and hour < 23.0 and roll < 20:
		start_dance(who, 10.0 + roll % 8)
	elif roll < 55:
		var best: Node3D = null
		for s: Node3D in who.get_tree().get_nodes_in_group("seat"):
			if _free_seat(s) and s.global_position.distance_to(who._home) < 14.0 and (best == null or s.global_position.distance_to(who.global_position) < best.global_position.distance_to(who.global_position)):
				best = s
		if best:
			start_sit(who, best, 20.0 + roll % 25)
	elif roll < 90:
		for o: Node3D in who.get_tree().get_nodes_in_group("npc"):
			if o != who and o.global_position.distance_to(who.global_position) < 8.0 and o.action == "idle" and not o.knocked_out and o.doing != "sleep" and o.pastime.kind == "":
				start_chat(who, o, 10.0 + roll % 12)
				return


func _free_seat(s: Node3D) -> bool:
	var by: Variant = _taken.get(s)
	return by == null or not is_instance_valid(by) or by.pastime.seat != s


func start_sit(who: Node3D, s: Node3D, seconds: float) -> void:
	_taken[s] = who
	seat = s
	kind = "sit"
	spot = s.global_position
	yaw = s.global_rotation.y + PI  # (the bench's front is its +z; a person's is -z)
	left = seconds


func start_chat(who: Node3D, other: Node3D, seconds: float) -> void:
	var apart: Vector3 = other.global_position - who.global_position
	apart.y = 0.0
	var dir := apart.normalized() if apart.length() > 0.1 else Vector3.RIGHT
	var middle: Vector3 = who.global_position + apart / 2.0
	for pair: Array in [[who, other, -dir], [other, who, dir]]:
		var mine: RefCounted = pair[0].pastime
		mine.stop()
		mine.kind = "chat"
		mine.partner = pair[1]
		mine.spot = middle + pair[2] * 0.7
		mine.left = seconds


func start_dance(who: Node3D, seconds: float) -> void:
	kind = "dance"
	spot = who.global_position
	yaw = who.rotation.y
	left = seconds


func there(who: Node3D) -> bool:
	return kind != "" and Vector2(who.global_position.x - spot.x, who.global_position.z - spot.z).length() < 0.45


## The animation once they are there. In a chat they take turns talking.
func pose(who: Node3D) -> String:
	match kind:
		"sit":
			return "Sitting_Talking" if posmod(int(_time / 6.0) + hash(str(who.name)), 3) == 0 else "Sit_Chair_Idle"
		"dance":
			return "Dance"
		"chat":
			var first := str(who.name) < str(partner.name) if is_instance_valid(partner) else true
			return "Idle_Talking" if (int(_time / 3.0) % 2 == 0) == first else "Unarmed_Idle"
	return "Unarmed_Idle"
