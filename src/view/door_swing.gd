extends Node3D
## House doors (art pass, 2026-12-14; solid since ADR-023, law 2: "nobody goes through a solid thing"). Every house door
## (house_style.gd, group "door_hinge") stands shut and stops people, bullets, blades and eyes. Whoever lives here or comes by
## opens it by hand as they walk up, away from themselves; YOU open it by walking against it, or with E, which also shuts it.
## At night a house where people are in is locked: those who live there have the key; you can force it (E, or an axe), or pick
## the lock crouched. A broken door is gone (breakage.gd).
## Cheap: the doors and the people near you are listed once a second, who stands at which door is checked 7 times a second, and
## only doors on the move are turned each frame. A door further off than NEAR has no body: nobody is there to be fooled by it.

const Reach := preload("res://src/view/reach.gd")
const Sfx := preload("res://src/view/sfx.gd")
const NEAR := 45.0  ## doors further than this from the camera are left as they are
const REACH := 2.6  ## someone this close to the front or back of a door opens it
const PUSH := 1.25  ## you, walking against it
const HAND := 1.9  ## metres from which E reaches a door
const OPEN := 1.75  ## radians (about 100 degrees)
const LOCK_FROM := 22.0
const LOCK_TO := 6.0
const PICK_SECONDS := 4.0
const STAYS := 9000  ## ms a door you opened by hand stands open after the last one near it has gone

var _near: Array[Node3D] = []
var _mids: PackedVector3Array = []
var _want := {}  ## door -> the turn it is going to (kept from one look to the next: it used to forget who stood there once a second, and twitched)
var _people: Array[Node3D] = []
var _refresh := 0.0
var _check := 0.0
var _by_hand := {}  ## door -> when (ms) it may shut again by itself
var _waits := {}  ## locked door -> seconds somebody has stood at it who has no key
var _homes := {}  ## door -> [when asked (ms), who lives there]
var picking: Node3D = null  ## the lock you are at
var _pick_left := 0.0


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 1.0
		var were := _near.duplicate()
		_near.clear()
		for list: Dictionary in [_want, _by_hand, _waits, _homes]:
			for d: Variant in list.keys():
				if not is_instance_valid(d):
					list.erase(d)
		_mids.clear()
		for d: Node3D in get_tree().get_nodes_in_group("door_hinge"):
			if d.is_inside_tree():
				var mid := middle(d)
				if mid.distance_squared_to(eye) < NEAR * NEAR:
					_near.append(d)
					_mids.append(mid)
					_leaf(d)
		for d: Variant in were:
			if is_instance_valid(d) and not d in _near:
				_solid(d, false)
		_people.clear()
		if not _near.is_empty():
			for p: Node in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("npc"):
				var n := p as Node3D
				if n and n.is_inside_tree() and n.visible and n.global_position.distance_squared_to(eye) < (NEAR + 10.0) * (NEAR + 10.0):
					_people.append(n)
	_check -= delta
	if _check <= 0.0:
		_check = 0.15
		for i in _near.size():
			var d: Variant = _near[i]
			if is_instance_valid(d):
				_look_at(d, _mids[i])
	_pick(delta)
	for i in _near.size():
		var d: Variant = _near[i]  # (untyped: its house may have been streamed away)
		if is_instance_valid(d) and d.rotation.y != float(_want.get(d, 0.0)):
			var to := float(_want.get(d, 0.0))
			if to == 0.0 and _in_the_way(_mids[i]):
				continue  # (somebody stands in it: it never shuts on them)
			if d.rotation.y == 0.0:
				Sfx.play(_mids[i], "door_open")
				_solid(d, false)  # (it moves away from whoever opens it: nobody is shoved by it)
			d.rotation.y = move_toward(d.rotation.y, to, delta * (6.5 if to != 0.0 else 1.9))
			if d.rotation.y == to:
				_solid(d, true)
			if to == 0.0 and d.rotation.y == 0.0:
				Sfx.play(_mids[i], "door_close")
				_want.erase(d)


static func middle(d: Node3D) -> Vector3:
	return d.get_parent().global_transform * (d.position + Vector3(float(d.get_meta("width", 1.4)) / 2.0, 1.0, 0.0)) if d.get_parent() is Node3D else d.global_position + Vector3(float(d.get_meta("width", 1.4)) / 2.0, 1.0, 0.0)


## The door's own body: a leaf as thick as it is, on a layer of its own (reach.gd DOOR), turning with it.
func _leaf(d: Node3D) -> void:
	if d.has_node("Leaf"):
		if d.rotation.y == float(_want.get(d, 0.0)):
			_solid(d, true)
		return
	var w := float(d.get_meta("width", 1.4))
	var body := StaticBody3D.new()
	body.name = "Leaf"
	body.collision_layer = Reach.DOOR
	body.collision_mask = 0
	body.set_meta("hinge", d)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w - 0.04, 2.34, 0.09)
	col.shape = box
	col.position = Vector3(w / 2.0, 1.17, 0.0)
	body.add_child(col)
	d.add_child(body)


func _solid(d: Node3D, on: bool) -> void:
	var leaf := d.get_node_or_null("Leaf")
	if leaf:
		(leaf.get_child(0) as CollisionShape3D).disabled = not on


func _in_the_way(mid: Vector3) -> bool:
	for p: Variant in _people:
		if is_instance_valid(p) and p.is_inside_tree() and Vector2(p.global_position.x - mid.x, p.global_position.z - mid.z).length_squared() < 0.72 and absf(p.global_position.y + 1.0 - mid.y) < 1.6:
			return true
	return false


## Who is at this door, and does it open to them?
func _look_at(d: Node3D, mid: Vector3) -> void:
	var held := int(_by_hand.get(d, 0)) > Time.get_ticks_msec()
	var open: float = float(_want.get(d, 0.0)) if held else 0.0
	if held and open == 0.0:
		return  # (you are shutting it)
	for p: Variant in _people:
		if not is_instance_valid(p) or not p.is_inside_tree():
			continue
		var by: Vector3 = p.global_position - mid
		var fast: float = Vector2(p.velocity.x, p.velocity.z).length() if "velocity" in p else 0.0
		var reach := REACH + fast * 0.28  # (a runner needs it open sooner)
		if by.length_squared() >= reach * reach or absf(by.y) >= 2.2:
			continue
		if held and absf(float(_want.get(d, 0.0))) > 0.1:
			_by_hand[d] = Time.get_ticks_msec() + STAYS
			continue
		var stands := absf(d.rotation.y) > 0.6
		if p.is_in_group("player") and p.has_method("own_power"):
			if not stands and not _pushes(p, mid):
				continue
			if not stands and locked(d):
				_say_locked(p)
				continue
		elif p.get("knocked_out") == true or p.get("dead") == true:
			continue
		elif not stands and locked(d) and not p in _household(d) and not _without_key(d, p, by):
			continue
		# it goes the way they are going; who is already in the doorway keeps it as it is
		var side: float = (d.global_transform.basis.inverse() * by).z if not stands else 1.0
		open = d.rotation.y if stands else (OPEN if side > 0.0 else -OPEN)
		open = OPEN if open > 0.0 else -OPEN
		if not stands and float(_want.get(d, 0.0)) == 0.0 and p.get("_rig"):
			p._rig.upper("open_door", 0.5)
		break
	_want[d] = open


## You, against the door: near it, turned to it, and walking.
func _pushes(p: Node3D, mid: Vector3) -> bool:
	var to := mid - p.global_position
	to.y = 0.0
	if to.length() > PUSH + Vector2(p.velocity.x, p.velocity.z).length() * 0.17:
		return false
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.2 and (-p.get_node("Model").global_basis.z).dot(to.normalized()) > 0.35


# ---------------------------------------------------------------- locks

func _hour() -> float:
	var world := get_node_or_null("/root/World")
	return world.clock.hour() if world else 12.0


## Shut for the night: somebody lives here, and at least one of them is in.
func locked(d: Node3D) -> bool:
	var hour := _hour()
	if hour < LOCK_FROM and hour >= LOCK_TO or absf(d.rotation.y) > 0.3:
		return false
	var house := d.get_parent()
	var me := get_tree().get_first_node_in_group("player")
	if house == null or not house.has_meta("half") or me == null or str(house.name) == str(me.get("home")):
		return false
	if int(d.get_meta("unlocked", -1)) == _night():
		return false
	return _household(d).any(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree() and not n.knocked_out and _within(house, n.global_position))


## The night a lock was opened in (it counts from noon to noon).
func _night() -> int:
	return int((float(get_node("/root/World").clock.minutes) - 720.0) / 1440.0)


static func _within(house: Node3D, at: Vector3) -> bool:
	var l := house.to_local(at)
	var half: Vector3 = house.get_meta("half")
	return absf(l.x) < half.x + 0.3 and absf(l.z) < half.z + 0.3


func _household(d: Node3D) -> Array:
	var now := Time.get_ticks_msec()
	if not _homes.has(d) or now - int(_homes[d][0]) > 8000:
		var me := get_tree().get_first_node_in_group("player")
		_homes[d] = [now, me.stealth.household(d.get_parent()) if me and me.get("stealth") != null and d.get_parent() is Node3D else []]
	return _homes[d][1]


## Somebody without a key at a locked door: an enemy breaks it in, anybody else is let in after a moment.
func _without_key(d: Node3D, p: Node3D, by: Vector3) -> bool:
	if Vector2(by.x, by.z).length() > 1.5:
		return false
	_waits[d] = float(_waits.get(d, 0.0)) + 0.15
	if _waits[d] < 1.4:
		return false
	_waits[d] = 0.0
	if p.get("action") in ["attack_player", "fight_foe"] or p.has_meta("pirate_of"):
		var leaf := d.get_node_or_null("Leaf")
		if leaf:
			if p.get("_rig"):
				p._rig.once("kick_front", 0.6)
			preload("res://src/view/force.gd").hit(leaf, middle(d), -by, 900.0 * pow(maxf(float(p.power), 1.0), 0.35), str(p.name), "blunt")
		return false
	d.set_meta("unlocked", _night())
	return true


var _told := 0


func _say_locked(p: Node3D) -> void:
	if Time.get_ticks_msec() > _told:
		_told = Time.get_ticks_msec() + 12000
		Sfx.play(p, "door_close", -4.0, 1.4)
		p.get_node("/root/SaveGame").say(tr("Locked. They have gone to bed."))


# ---------------------------------------------------------------- your hand

## The door within reach of your hand that you look at, or null.
func at_hand(p: Node3D) -> Node3D:
	var best: Node3D = null
	var best_d := HAND
	var ahead: Vector3 = -p.get_node("Model").global_basis.z
	for i in _near.size():
		var d: Variant = _near[i]
		if not is_instance_valid(d):
			continue
		var to := _mids[i] - p.global_position
		var high := absf(to.y - 1.0)
		to.y = 0.0
		if high < 1.2 and to.length() < best_d and (to.length() < 0.4 or ahead.dot(to.normalized()) > 0.45):
			best = d
			best_d = to.length()
	return best


## Are you crouched at a locked door (or at its lock already)?
func locked_before(p: Node3D) -> bool:
	if not p.stealth.crouched or p.stealth.carrying != null:
		return false
	var d := at_hand(p)
	return picking != null or d != null and locked(d)


func prompt(p: Node3D) -> String:
	if picking != null:
		return "Picking the lock..."
	var d := at_hand(p)
	if d == null:
		return ""
	if absf(d.rotation.y) > 0.6:
		return "Shut the door"
	if locked(d):
		return "Pick the lock" if p.stealth.crouched else "Force the door"
	return "Open the door"


## E at a door. False = there is none.
func use(p: Node3D) -> bool:
	var d := at_hand(p)
	if d == null:
		return false
	if absf(d.rotation.y) > 0.6:
		_want[d] = 0.0
		_by_hand[d] = Time.get_ticks_msec() + 2500
		return true
	if locked(d):
		if p.stealth.crouched:
			picking = d
			_pick_left = PICK_SECONDS * (1.0 - 0.06 * float(p.stats.get("agility", 0)))
			if p._rig:
				p._rig.upper("bag", 0.0)
		else:
			_shoulder(p, d)
		return true
	var side: float = (d.global_transform.basis.inverse() * (p.global_position - middle(d))).z
	_want[d] = OPEN if side > 0.0 else -OPEN
	if p._rig:
		p._rig.upper("open_door", 0.5)
	_by_hand[d] = Time.get_ticks_msec() + STAYS
	return true


## Your shoulder, or your foot, against a locked door: a few of them and the lock gives. Everybody hears it.
func _shoulder(p: Node3D, d: Node3D) -> void:
	var leaf := d.get_node_or_null("Leaf")
	if leaf == null or float(p.get_meta("shoulder_at", 0.0)) > Time.get_ticks_msec():
		return
	p.set_meta("shoulder_at", Time.get_ticks_msec() + 700)
	if p._rig:
		p._rig.once("kick_front", 0.6)
	var way := middle(d) - p.global_position
	p.stealth.hands_left = 2.0
	p.stealth.wrong = "hands"
	Sfx.play(middle(d), "hammer_wood", 4.0, 0.7)
	preload("res://src/view/force.gd").hit(leaf, middle(d), way, 900.0 * pow(maxf(p.own_power(), 1.0), 0.35), "player", "blunt")
	p.stealth.heard(p.global_position, 22.0, true)


func _pick(delta: float) -> void:
	if picking == null:
		return
	var p := get_tree().get_first_node_in_group("player")
	if not is_instance_valid(picking) or p == null or not p.stealth.crouched or p.global_position.distance_to(middle(picking)) > HAND + 0.6 or p.velocity.length() > 0.6:
		picking = null
		return
	p.stealth.hands_left = 0.6
	p.stealth.wrong = "hands"
	_pick_left -= delta
	if _pick_left > 0.0:
		return
	picking.set_meta("unlocked", _night())
	Sfx.play(middle(picking), "draw", -6.0, 1.5)
	p.gain_xp("sneak")
	p.get_node("/root/SaveGame").say(tr("The lock gives."))
	picking = null
