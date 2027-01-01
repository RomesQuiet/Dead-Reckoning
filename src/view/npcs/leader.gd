extends RefCounted
## Whoever leads a handful of people leads them in a fight too (law 6, ADR-023: the orders you give your crew). Every few seconds the
## living leader (the first of a pirate party, the officer of a squad) weighs both sides and calls it: many against few = all round them,
## then in together; even = at them, each his own; too many = back to back. It is carried out through the very marks your own orders use
## (order_at, order_run, order_face, foe: command.gd). Leader dead or given in: nobody calls anything. Static. Numbers: data/own_will.json.

const Bag := preload("res://src/view/npcs/bag.gd")
const RING := 4.2


## Who leads them (null = nobody).
static func of(ours: Array) -> Node3D:
	return ours[0] if not ours.is_empty() and is_instance_valid(ours[0]) and not ours[0].out_of_it() else null


static func strength(list: Array) -> float:
	return list.reduce(func(a: float, n: Node) -> float: return a + float(n.power), 0.0)


## What he calls. Pure.
static func call_of(ours: float, theirs: float, many: int, foes: int) -> String:
	var c: Dictionary = Bag.cfg().lead
	if many < 3 or foes == 0:
		return ""
	var r := theirs / maxf(ours, 0.1)
	if r < float(c.surround) and foes <= many / 2:
		return "surround"
	return "charge" if r < float(c.charge) else "stand"


## all = everybody who came with him (the leader first), foes = whom they see. st = what was called last (kept by the caller).
static func lead(all: Array, foes: Array, st: Dictionary) -> void:
	var head := of(all)
	var ours: Array = all.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.out_of_it())
	var theirs: Array = foes.filter(func(n: Node3D) -> bool: return not n.out_of_it())
	if head == null or theirs.is_empty() or ours.size() < 2:
		_clear(ours, st)
		return
	var c: Dictionary = Bag.cfg().lead
	var now := Time.get_ticks_msec()
	if now > int(st.get("until", 0)):
		st.until = now + int(float(c.every) * 1000.0)
		var call := call_of(strength(ours), strength(theirs), ours.size(), theirs.size())
		if call != st.get("call", ""):
			_clear(ours, st)
			st.call = call
			st.since = now
			if c.words.has(call) and now > int(st.get("said", 0)) and head._bubble_left <= 0.0:
				st.said = now + int(float(c.say) * 1000.0)
				head.say_line(str(c.words[call][randi() % c.words[call].size()]), 2.4, false)
	match str(st.get("call", "")):
		"surround":
			_surround(ours, theirs, st, now)
		"stand":
			_stand(ours, theirs, head)


static func _clear(ours: Array, st: Dictionary) -> void:
	if not st.get("call", "") in ["surround", "stand"]:
		return
	st.call = ""
	for n: Node3D in ours:
		_free(n)


static func _free(n: Node3D) -> void:
	if n.has_meta("led_there"):
		for m: String in ["led_there", "order_at", "order_run", "order_face"]:
			n.remove_meta(m)


static func _to(n: Node3D, at: Vector3, face: Vector3) -> void:
	n.foe = null
	n.set_meta("led_there", true)
	n.set_meta("order_at", at)
	n.set_meta("order_run", true)
	n.set_meta("order_face", face)
	if n.action in ["idle", "watch"]:
		n._think_left = minf(n._think_left, 0.1)


static func _near(n: Node3D, list: Array) -> Node3D:
	var best: Node3D = null
	for f: Node3D in list:
		if best == null or f.global_position.distance_squared_to(n.global_position) < best.global_position.distance_squared_to(n.global_position):
			best = f
	return best


## All round the one nearest to him, out of reach, and in from every side at once.
static func _surround(ours: Array, theirs: Array, st: Dictionary, now: int) -> void:
	var mark := _near(ours[0], theirs)
	var mid := mark.global_position
	var set_ := now - int(st.since) > 4500 or ours.all(func(n: Node3D) -> bool: return absf(n.global_position.distance_to(mid) - RING) < 1.5)
	if set_:
		st["in"] = true
	var from := atan2(ours[0].global_position.z - mid.z, ours[0].global_position.x - mid.x)
	for k in ours.size():
		var n: Node3D = ours[k]
		if st.get("in", false) or n.global_position.distance_to(mid) < 2.3:
			_free(n)
			n.foe = mark if theirs.size() == 1 or k < 3 else _near(n, theirs)
		else:
			var a := from + TAU * k / ours.size()
			_to(n, mid + Vector3(cos(a), 0.0, sin(a)) * RING, mid)


## Back to back round the leader: only who comes close gets a fight.
static func _stand(ours: Array, theirs: Array, head: Node3D) -> void:
	for k in ours.size():
		var n: Node3D = ours[k]
		var f := _near(n, theirs)
		if f.global_position.distance_to(n.global_position) < 3.8 or f.global_position.distance_to(head.global_position) < 3.2:
			_free(n)
			n.foe = f
		else:
			var a := TAU * k / ours.size()
			var out := Vector3(cos(a), 0.0, sin(a))
			_to(n, head.global_position + out * 1.5 if n != head else head.global_position, f.global_position)
