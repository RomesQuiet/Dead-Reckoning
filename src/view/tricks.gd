extends RefCounted
## The craft of it (ADR-012, second half; developer, 2026-12-26: "I want horizon and AC depth stealth"): `player.stealth.tricks`.
## Hiding in hay, bushes and long grass; a whistle or a stone that brings one of them over; marking who you have made out; dropping
## on somebody from above; a stolen uniform; standing among people; bells that call the post out, lamps you can put out, listening in.
## What you know of a marked person is what you last SAW of them.

const Sfx := preload("res://src/view/sfx.gd")
const Flora := preload("res://src/view/flora_view.gd")
const STONE_FAR := 24.0
const WHISTLE := 15.0
const MARKS := 8
const HUNTED := 40.0  ## seconds out of sight before the hunt is off
const BELL_REACH := 160.0

var s: RefCounted  ## stealth.gd
var me: CharacterBody3D
var inside: Node3D  ## the hay pile you are in
var marks := {}  ## person -> {at: where last seen, ms: when}
const UNIFORM := "navy_uniform"
const OUTER := ["coat", "waistcoat", "baldric_coat", "tricorn"]
var uniform: bool:  ## you have one in your bag (data/items.json)
	get:
		return int(me.bag.get(UNIFORM, 0)) > 0
var disguise := ""  ## "navy" while you wear it (saved)
var hunted := 0.0
var last_seen := Vector3.INF  ## where they last made you out
var blend := 0.0  ## 0..1: one of a crowd
var leaping: Node3D
var ringer: Node3D  ## on the way to the bell
var _bell: Node3D
var _leap_left := 0.0
var _ear := 0.0
var _throw := 0.0
const PEBBLES := 5
var pebbles := 0  ## in your pocket: picked up where there are some (saved)
var _out := {}  ## lamps you put out -> day


func _init(stealth: RefCounted) -> void:
	s = stealth
	me = s.me


# ---------------------------------------------------------------- every step

func tick(delta: float) -> void:
	_throw = maxf(_throw - delta, 0.0)
	if _hop_left > 0.0:  # in over the edge of the heap, or out of it
		_hop_left -= delta
		var k := clampf(1.0 - _hop_left / HOP, 0.0, 1.0)
		me.velocity = Vector3.ZERO
		me.global_position = _hop_from.lerp(_hop_to, k) + Vector3.UP * 4.0 * 0.55 * k * (1.0 - k)
		if _hop_left <= 0.0:
			me.global_position = _hop_to
			me._model.visible = inside == null  # (the hay closes over you)
			if inside == null and is_instance_valid(_hop_heap):
				me.remove_collision_exception_with(_hop_heap)
		return
	if inside:
		if not is_instance_valid(inside) or not s.crouched:
			come_out()
		else:
			me.velocity = Vector3.ZERO
			me.global_position = Vector3(inside.global_position.x, me.global_position.y if absf(me.global_position.y - inside.global_position.y) < 0.6 else inside.global_position.y + 0.15, inside.global_position.z)
	if leaping:
		_leap_left -= delta
		if not is_instance_valid(leaping) or leaping.knocked_out or _leap_left < -0.4:
			leaping = null
			return
		var to: Vector3 = leaping.global_position - me.global_position
		if to.length() < 1.5 or (me.is_on_floor() and _leap_left < 0.25):
			var n := leaping
			leaping = null
			me.velocity = Vector3.ZERO
			me._fall = 0.0
			if to.length() < 2.6 and preload("res://src/view/reach.gd").clear(me, me.global_position + Vector3.UP * 0.8, n.global_position + Vector3.UP * 1.2):
				s.down(n, true)
			return
		to.y = 0.0
		var flat := to / maxf(_leap_left, 0.08)
		me.velocity.x = flat.x
		me.velocity.z = flat.z


## Five times a second.
func slow(delta: float) -> void:
	hunted = maxf(hunted - delta, 0.0)
	for n: Variant in marks.keys():
		if not is_instance_valid(n) or n.dead or n.global_position.distance_to(me.global_position) > 70.0:
			marks.erase(n)
		elif _clear(n):
			marks[n].at = n.global_position
			marks[n].ms = Time.get_ticks_msec()
	_blend()
	_hunters(delta)
	_listen(delta)
	if ringer:
		_ringing()
	if disguise != "" and (not uniform or me.swimming or s.wrong in ["hands", "body"] and s.seen_best > 0.3):
		drop_disguise()


func _clear(n: Node3D) -> bool:
	var from := me.global_position + Vector3.UP * (0.9 if s.crouched else 1.5)
	return s.Reach.clear(me, from, n.global_position + Vector3.UP * 1.2)


## How much of what they could see they take for you.
func veil(n: Node3D, d: float) -> float:
	if inside:
		return 0.0
	var f := 1.0
	if disguise == "navy" and hunted <= 0.0 and n.role == "soldier" and s.wrong in ["", "fort"]:
		var near := 6.5 if n.has_meta("unit") else 2.6  # (an officer knows his men)
		f *= clampf(1.0 - (d - near) / 2.0, 0.0, 1.0)
	if blend > 0.0 and d > 2.0:
		f *= 1.0 - 0.85 * blend
	return f


# ---------------------------------------------------------------- one of the crowd

## Two or more people about their day right by you, and you as calm as they are: nobody picks you out.
func _blend() -> void:
	var want := 0.0
	if not s.crouched and s.hands_left <= 0.0 and s.carrying == null and Vector2(me.velocity.x, me.velocity.z).length() < 3.4 and str(me.weapon) == "" and me._attack_recent_left <= 0.0:
		var calm := 0
		for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
			if n.global_position.distance_squared_to(me.global_position) < 9.0 and n.is_physics_processing() and not n.knocked_out and n.action in ["idle", "watch"] and n.role != "soldier":
				calm += 1
		want = 1.0 if calm >= 2 else 0.0
	blend = move_toward(blend, want, 0.25)


# ---------------------------------------------------------------- hiding

## The hay pile you could get into, or null.
func hideout(reach := 2.1) -> Node3D:
	for h: Node3D in me.get_tree().get_nodes_in_group("hideout"):
		if h.global_position.distance_to(me.global_position) < reach:
			return h
	return null


func go_in(h: Node3D) -> void:
	s.crouched = true
	inside = h
	me.add_collision_exception_with(h)  # (the ground still holds you)
	_hop(h, Vector3(h.global_position.x, h.global_position.y + 0.15, h.global_position.z))
	Sfx.play(h, "step_grass", 4.0, 0.8)
	for n: Variant in s.minds:  # (whoever watches you climb in knows where you are)
		if is_instance_valid(n) and s.minds[n].sees > 0.25:
			s.minds[n].saw_in = h


const HOP := 0.45
var _hop_left := 0.0
var _hop_from := Vector3.ZERO
var _hop_to := Vector3.ZERO
var _hop_heap: Node3D


func _hop(h: Node3D, to: Vector3) -> void:
	_hop_heap = h
	_hop_from = me.global_position
	_hop_to = to
	_hop_left = HOP
	if DisplayServer.get_name() == "headless":
		_hop_left = 0.0
		me.global_position = to
		me._model.visible = inside == null
		if inside == null:
			me.remove_collision_exception_with(h)
	elif me._rig:
		me._rig.once("jump_running", HOP)


func come_out() -> void:
	var h := inside
	inside = null
	me._model.visible = true
	if is_instance_valid(h):
		var side: Vector3 = -me._model.global_basis.z
		for k in 8:
			var p: Vector3 = h.global_position + side.rotated(Vector3.UP, k * PI / 4.0) * 1.75
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = SphereShape3D.new()
			q.shape.radius = 0.35
			q.transform.origin = p + Vector3.UP * 1.0
			q.collision_mask = 1
			if me.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
				_hop(h, p + Vector3.UP * 0.25)
				return
		_hop(h, h.global_position + Vector3.UP * 1.7)


## How well the ground covers you while you crouch: long grass and bushes well, short grass hardly.
func cover(gen: Node, ground: String) -> float:
	var here := Vector2(me.global_position.x, me.global_position.z)
	if in_bush(here):
		return 0.92
	if ground != "grass":
		return 0.0
	var g: Node = gen.get_node_or_null("Grass")
	return 0.85 if g and g.is_long(here) else 0.3


static func in_bush(p: Vector2, reach := 1.5) -> bool:
	for key: Vector2i in [Vector2i(floori(p.x / 64.0), floori(p.y / 64.0))]:
		for b: Vector3 in Flora.bushes.get(key, PackedVector3Array()):
			if Vector2(b.x - p.x, b.y - p.y).length() < reach * b.z:
				return true
	return false


## Somebody put down here won't be found from a distance.
func covers_body(at: Vector3) -> bool:
	var g: Node = s._gen().get_node_or_null("Grass") if s._gen() else null
	var p := Vector2(at.x, at.z)
	return in_bush(p) or g != null and g.is_long(p) and not g.is_blocked(p) and s._ground == "grass"


# ---------------------------------------------------------------- bringing them over

## Where the middle of the screen lies, no further than you can throw.
func aim() -> Vector3:
	var cam := me.get_viewport().get_camera_3d()
	var from: Vector3 = me.global_position + Vector3.UP * 1.4
	var to: Vector3 = from - me._model.global_basis.z * 14.0
	if cam:
		var ray := PhysicsRayQueryParameters3D.create(cam.project_ray_origin(me.get_viewport().get_visible_rect().size / 2.0), cam.project_ray_origin(me.get_viewport().get_visible_rect().size / 2.0) + cam.project_ray_normal(me.get_viewport().get_visible_rect().size / 2.0) * 60.0, 1)
		var hit := me.get_world_3d().direct_space_state.intersect_ray(ray)
		to = hit.position if not hit.is_empty() else ray.to
	var way := Vector3(to.x - from.x, 0, to.z - from.z)
	if way.length() > STONE_FAR:
		way = way.normalized() * STONE_FAR
		to = Vector3(from.x + way.x, from.y, from.z + way.z)
	var down := me.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3.UP * 2.0, to + Vector3.DOWN * 40.0, 1))
	return down.position if not down.is_empty() else to


func stone(at := Vector3.INF) -> void:
	if _throw > 0.0:
		return
	if pebbles <= 0 and not gather():
		me.get_node("/root/SaveGame").say(me.tr("No stone to throw here. There are some on any bare ground."))
		_throw = 0.5
		return
	_throw = 1.0
	pebbles -= 1
	if not at.is_finite():
		at = aim()
	if me._rig and inside == null:
		me._rig.upper("overhandthrow", 0.6)
	var from: Vector3 = me.global_position + Vector3.UP * 1.5
	var bit: Node3D = load("res://src/view/player/thrown.gd").new()  # (it flies for real, and is heard where it really comes down)
	me.get_parent().add_child(bit)
	bit.landed = func(there: Vector3) -> void:
		bit.landed = Callable()
		Sfx.play(there, "step_stone", 9.0, 1.4)
		lure(there, 13.0, 2)
	bit.fly(me, "stone", {"kind": "stone", "look": "stone", "damage": 1, "speed": 15.0}, from, at)


## A handful of stones off the ground at your feet (they are part of it). Boards and water have none.
func gather() -> bool:
	if inside != null or me.swimming or me._boat != null or s._ground in ["wood", "water"]:
		return false
	pebbles = PEBBLES
	if me._rig:
		me._rig.gesture("pick_up")
	return true


func whistle() -> void:
	if _throw > 0.0:
		return
	_throw = 1.2
	Sfx.play(me, "whistle")
	lure(me.global_position, WHISTLE, 1)


## Whoever hears it looks; the nearest few come to see. Fooled too often, they get wary.
func lure(at: Vector3, reach: float, come: int) -> Array:
	var near: Array = me.get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool:
		return n.global_position.distance_to(at) < reach and n.is_physics_processing() and not n.knocked_out and n != s.carrying and n.action in ["idle", "search"] and not n.id in me.crew and not n.following and not n.aboard and not (n.doing == "sleep" and n.global_position.distance_to(at) > reach * 0.35))
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	var went: Array = []
	for n: Node3D in near:
		if went.size() >= come:
			n.attention.look(at + Vector3.UP, 2.0)
			continue
		var m: Dictionary = s.minds.get(n, s.fresh(at))
		var fooled := int(n.get_meta("fooled", 0)) + 1
		n.set_meta("fooled", fooled)
		m.a = clampf(maxf(m.a, 0.35 + 0.1 * fooled), 0.0, 0.85)
		m.at = at
		m.mode = "search"
		m.left = 7.0 + 2.0 * fooled
		m.lured = true
		s.minds[n] = m
		n.set_meta("search", at)
		n.pastime.stop(n)
		s.say(n, "hm" if fooled < 3 else "who")
		went.append(n)
	return went


# ---------------------------------------------------------------- marking

## The person nearest the middle of your view: remember them (again = forget them).
func mark_one() -> Node3D:
	var cam := me.get_viewport().get_camera_3d()
	if cam == null:
		return null
	var ahead := -cam.global_basis.z
	var best: Node3D = null
	var near := 0.975
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		var to: Vector3 = n.global_position + Vector3.UP - cam.global_position
		var dot := ahead.dot(to.normalized())
		if to.length() < 45.0 and dot > near and n.is_physics_processing() and not n.dead and _clear(n):
			best = n
			near = dot
	if best and marks.has(best):
		marks.erase(best)
	elif best:
		marks[best] = {"at": best.global_position, "ms": Time.get_ticks_msec()}
		while marks.size() > MARKS:
			marks.erase(marks.keys()[0])
		Sfx.ui(me.get_tree(), "coins")
	return best


# ---------------------------------------------------------------- from above

## Somebody a storey or so below you and near: you could drop on them.
func below() -> Node3D:
	if s.carrying or inside:
		return null
	var best: Node3D = null
	var near := 5.0
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		var to: Vector3 = n.global_position - me.global_position
		var flat := Vector2(to.x, to.z).length()
		if to.y > -1.7 or to.y < -11.0 or flat > near or n.out_of_it() or not n.is_physics_processing() or n.aboard or n.id in me.crew or float(s.minds.get(n, {}).get("a", 0.0)) > 0.95:
			continue
		if not _clear(n) and me.is_on_floor() and flat > 3.0:
			continue
		best = n
		near = flat
	return best


func drop_on(n: Node3D) -> void:
	leaping = n
	var fall := maxf(me.global_position.y - n.global_position.y, 0.5)
	var g := 9.8 * float(me.gravity_scale)
	var up := 2.2 if me.is_on_floor() else minf(me.velocity.y, 1.0)
	_leap_left = (up + sqrt(maxf(up * up + 2.0 * g * fall, 0.0))) / g
	me.velocity.y = up
	me._leapt = true
	s.crouched = false


# ---------------------------------------------------------------- a stolen uniform

func take_uniform(n: Node3D) -> void:
	var gen: Node = s._gen()
	if n.has_meta("stripped") or gen and gen.get("arms") != null and not gen.Arms.uniform(gen, n):
		me.get_node("/root/SaveGame").say(me.tr("There is nothing left of it to wear."))
		return
	me.bag[UNIFORM] = int(me.bag.get(UNIFORM, 0)) + 1
	n.set_meta("stripped", true)
	if n._rig:
		n._rig.dress(n.own_look())
	wear_uniform()


## Without the coat and what goes over it.
static func stripped(look: Dictionary) -> Dictionary:
	look = look.duplicate(true)
	look.wear = look.get("wear", []).filter(func(w: Dictionary) -> bool: return not str(w.get("piece", "")) in OUTER)
	return look


func wear_uniform() -> void:
	if not uniform:
		return
	disguise = "navy"
	_dress()


func drop_disguise() -> void:
	if disguise != "":
		disguise = ""
		_dress()


func _dress() -> void:
	if me._rig == null:
		return
	var look: Dictionary = me.appearance.duplicate(true)
	if disguise == "navy":
		var Looks := preload("res://src/view/people/looks.gd")
		look.wear = Looks.wear("a marine", bool(look.shape.get("female", false)), "soldier", {"culture": ""})
	me._rig.dress(look)


# ---------------------------------------------------------------- the hunt, the bell

func seen_doing_it(n: Node3D) -> void:
	last_seen = me.global_position
	hunted = HUNTED
	drop_disguise()
	if n.role == "soldier":
		_after(n)
	_to_the_bell(n)


## A soldier who is sure comes for you: with words first (quarrels.gd), as over any crime.
func _after(n: Node3D) -> void:
	n.hunts = true
	n.remove_meta("search")
	if not n.has_meta("wants"):
		n.set_meta("wants", {"why": "arrest", "coins": maxi(int(me.get_node("/root/Errands")._known_bounty(n)), 60), "nature": ""})
	n.set_meta("on_you", 0.0)


## Out of sight they lose you: they go to where they last had you, and search from there.
func _hunters(delta: float) -> void:
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		if not n.has_meta("on_you"):
			continue
		if s.seen_by(n) > 0.04:
			n.set_meta("on_you", 0.0)
			last_seen = me.global_position
			hunted = HUNTED
			continue
		var blind := float(n.get_meta("on_you")) + delta
		n.set_meta("on_you", blind)
		if not n.hunts:  # settled, paid, given up
			n.remove_meta("on_you")
			n.remove_meta("wants")
		elif blind > 3.0 and n.global_position.distance_to(me.global_position) > 4.0:
			n.hunts = false
			n.remove_meta("on_you")
			n.remove_meta("wants")
			n.remove_meta("quarrel")
			_send(n, last_seen, 26.0)
	if hunted <= 0.0 and last_seen.is_finite():
		last_seen = Vector3.INF


func _send(n: Node3D, at: Vector3, seconds: float) -> void:
	var m: Dictionary = s.fresh(at)
	m.a = 0.8
	m.mode = "search"
	m.left = seconds
	s.minds[n] = m
	n.set_meta("search", at)


func bell_near(at: Vector3, reach: float) -> Node3D:
	for b: Node3D in me.get_tree().get_nodes_in_group("alarm_bell"):
		if b.global_position.distance_to(at) < reach:
			return b
	return null


## One of them runs to the bell: somebody else than the one who has you, if there is one.
func _to_the_bell(n: Node3D) -> void:
	if ringer != null or n.role != "soldier":
		return
	var b := bell_near(n.global_position, 90.0)
	if b == null or b.has_meta("silent"):
		return
	var best: Node3D = null
	for o: Node3D in me.get_tree().get_nodes_in_group("npc"):
		if o.role == "soldier" and o != n and not o.knocked_out and o.is_physics_processing() and not o.has_meta("on_you") and o.global_position.distance_to(b.global_position) < 70.0 and o.global_position.distance_to(n.global_position) < 45.0 \
				and (best == null or o.global_position.distance_to(b.global_position) < best.global_position.distance_to(b.global_position)):
			best = o
	if best == null:
		return
	ringer = best
	_bell = b
	s.minds.erase(best)
	best.set_meta("search", b.global_position)
	best.set_meta("hurry", true)
	s.say(best, "bell")


func _ringing() -> void:
	if not is_instance_valid(ringer) or ringer.knocked_out or not is_instance_valid(_bell) or _bell.has_meta("silent"):
		if is_instance_valid(ringer):
			ringer.remove_meta("search")
			ringer.remove_meta("hurry")
		ringer = null
		return
	ringer.set_meta("search", _bell.global_position)
	if ringer.global_position.distance_to(_bell.global_position) < 2.9:
		var r := ringer
		ringer = null
		r.remove_meta("search")
		r.remove_meta("hurry")
		ring(_bell)


## Everybody at the post who can hear it comes out to look for you where you were last seen. Real soldiers: those who are there.
func ring(b: Node3D) -> int:
	var tree := me.get_tree()
	for k in 5:
		tree.create_timer(0.1 + 0.75 * k).timeout.connect(func() -> void:
			if is_instance_valid(b):
				Sfx.play(b, "bell", 2.0, 1.25))
	var at: Vector3 = last_seen if last_seen.is_finite() else b.global_position
	hunted = maxf(hunted, HUNTED)
	var many := 0
	for n: Node3D in tree.get_nodes_in_group("npc"):
		if n.role == "soldier" and not n.knocked_out and n.is_physics_processing() and not n.has_meta("on_you") and n.global_position.distance_to(b.global_position) < BELL_REACH:
			_send(n, at + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7)), 34.0)
			many += 1
	me.get_node("/root/SaveGame").say(me.tr("The alarm bell! They are all looking for you."))
	return many


# ---------------------------------------------------------------- hands on things

## A burning lamp in reach of your hand (night only), or null.
func lamp() -> Node3D:
	if s._night < 0.25:
		return null
	for l: Node3D in me.get_tree().get_nodes_in_group("lamp"):
		var to: Vector3 = l.global_position - me.global_position
		if Vector2(to.x, to.z).length() < 1.7 and absf(to.y) < 3.4 and l.visible and l.is_visible_in_tree():
			return l
	return null


func put_out(l: Node3D) -> void:
	l.visible = false
	l.remove_from_group("lamp")
	_out[l] = s._world().clock.day()
	Sfx.play(l, "step_sand", 2.0, 1.6)
	lure(l.global_position, 9.0, 1)  # (somebody notices that it went dark)


## They are lit again the next evening.
func relight() -> void:
	for l: Variant in _out.keys():
		if not is_instance_valid(l):
			_out.erase(l)
		elif s._world().clock.day() > int(_out[l]):
			l.visible = true
			l.add_to_group("lamp")
			_out.erase(l)


## What E would do with the things about you: [words, Callable] or [].
func at_hand() -> Array:
	if inside:
		return [me.tr("Come out  (attack: pull somebody in)"), come_out.call_deferred]
	var h := hideout()
	if h:
		return [me.tr("Hide in the hay"), go_in.bind(h)]
	if not s.crouched:
		return []
	var b := bell_near(me.global_position, 2.6)
	if b and not b.has_meta("silent"):
		return [me.tr("Cut the bell rope"), func() -> void:
			b.set_meta("silent", true)
			s.hands_left = 1.5
			Sfx.play(b, "cut", -8.0)]
	var l := lamp()
	if l:
		return [me.tr("Put out the lamp"), put_out.bind(l)]
	return []


# ---------------------------------------------------------------- listening in

## Near enough to two people talking, unnoticed: after a while you have heard something worth knowing (land.gd: what they really know).
func _listen(delta: float) -> void:
	if not s.crouched and blend < 0.6:
		_ear = 0.0
		return
	var one: Node3D = null
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		if n.pastime.kind == "chat" and n.is_physics_processing() and n.global_position.distance_squared_to(me.global_position) < 49.0 and not s._done("ear_" + str(n.name)):
			one = n
			break
	_ear = _ear + delta if one else 0.0
	if _ear < 8.0:
		return
	_ear = 0.0
	var land: Node = s._gen().get_node_or_null("Land") if s._gen() else null
	for n: Variant in one.pastime.circle:
		if is_instance_valid(n):
			s._names["ear_" + str(n.name)] = s._world().clock.day()
	if land:
		land.overheard(me, one)
