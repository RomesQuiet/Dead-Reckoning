extends Node
## Commanding your crew ashore, on an enemy's deck and at sea (developer, 2026-12-28). Tap the order key: the sensible thing for what you look
## at. Hold it: the wheel (move the mouse, let go). Or say it, to everybody or to one of them (src/sim/orders.gd reads it), with plans:
## "go there, wait for my signal, then attack the strongest". Child "Command" of Errands.
## Each person keeps a plan (`plans`); every third of a second what they are at is set anew from what is really there. They answer, and they
## have a will: who hates you doesn't obey, the timid don't charge ten men, the honest don't fall on people who did nothing.

const Orders := preload("res://src/sim/orders.gd")
const Traits := preload("res://src/sim/traits.gd")
const Sfx := preload("res://src/view/sfx.gd")
const HEAR := 45.0  ## how far your shout carries
const RING := ["charge", "attack", "defend", "go", "free", "standby", "come", "back"]
const RING2 := ["surround", "scout", "search", "help", "signal", "say"]
const AFTER := 9.0  ## defending: how close somebody comes before they are dealt with

var plans := {}  ## crew id -> {steps, i, since, ...}
var foes := {}  ## who has been hostile to you or yours: node -> last time seen so (ms)
var fallen: Array = []  ## those your people put down: they may be searched
var on_signal := false  ## the next order from the wheel waits for your sign
var _signal := false
var _tick := 0.0
var _held := -1.0  ## how long the key has been down
var _open := false
var _page := 0
var _pick := Vector2.ZERO
var _whom := 0  ## 0 = everybody, else the n-th of those who hear you
var _wheel: Control
var _line: LineEdit
var _spoke := 0


func _ready() -> void:
	name = "Command"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _me() -> Node3D:
	return get_tree().get_first_node_in_group("player")


## Your crew who can hear you and stand on their feet.
func hands() -> Array:
	var me := _me()
	return Errands.crew_mates().filter(func(n: Node3D) -> bool:
		return not n.knocked_out and (n.aboard and me._boat != null or not n.aboard and n.is_inside_tree() and n.global_position.distance_to(me.global_position) < HEAR)) if me else []


# ---------------------------------------------------------------- giving orders

func give(groups: Array, from_talk: Node = null) -> String:
	var me := _me()
	var all := hands()
	if all.is_empty() or groups.is_empty():
		return ""
	var left := all.duplicate()
	var answer := ""
	for g: Dictionary in groups:
		var told: Array = []
		var who: Dictionary = g.who
		if not who.names.is_empty():
			told = all.filter(func(n: Node) -> bool: return _first(n) in who.names)
		elif who.kind == "guns":
			told = left.filter(func(n: Node) -> bool: return n.has_gun())
		elif who.count != 0:
			told = left.slice(0, who.count if who.count > 0 else ceili(left.size() / 2.0))
		else:
			told = left.duplicate()
		left = left.filter(func(n: Node) -> bool: return not n in told)
		if told.is_empty():
			continue
		if me._boat != null:
			answer = _at_sea(told, g.steps[0].do)
			continue
		var plan_steps: Array = g.steps.duplicate(true)
		for s: Dictionary in plan_steps:  # what you point at is what you look at NOW
			if s.do in ["go", "scout", "standby"]:
				s.at = _boat_at() if s.boat else _look_point()
			if s.do in ["attack", "surround"]:
				s.at_whom = those(str(s.what))
		var speaker: Node3D = null
		for n: Node3D in told:
			var no := _wont(n, plan_steps[0], told)
			if no != "":
				n.say_line(no, 5.0)
				answer = no
				if n.memory.opinion_of("player") < float(Errands.mates.rules.mutiny.mood):
					continue
				_plan(n, [{"do": "defend", "what": "", "when": "", "name": "", "boat": false}])
				continue
			_plan(n, plan_steps)
			speaker = n if speaker == null else speaker
		if speaker:
			var aye: Array = Errands.mates.rules.orders[plan_steps[0].do]
			var line: String = tr(aye.pick_random())
			answer = line if answer == "" else answer
			speaker.say_line(line, 3.0)
			if speaker._rig and speaker != from_talk:
				speaker._rig.gesture("agree_1")
	return answer


func _plan(n: Node3D, steps: Array) -> void:
	_drop(n)
	plans[n.id] = {"steps": steps, "i": 0, "since": Time.get_ticks_msec(), "did": false}


## Whatever they were at is over.
func _drop(n: Node3D) -> void:
	for key: String in ["order_at", "order_run", "order_face"]:
		n.remove_meta(key)
	if n.has_meta("deed") and n.foe != null:
		n.remove_meta("deed")
	n.foe = null
	n.fetching = null


## Why they don't do it, or "".
func _wont(n: Node3D, step: Dictionary, with: Array) -> String:
	var like: float = n.memory.opinion_of("player")
	var no: Dictionary = Errands.mates.rules.no
	if like < float(Errands.mates.rules.mutiny.mood):
		return tr(no.hate.pick_random())
	if not step.do in ["charge", "attack", "surround"]:
		return ""
	var against: Array = hostile() if step.do == "charge" else step.get("at_whom", [])
	if against.is_empty():
		return ""
	if not against.any(func(f: Node) -> bool: return foes.has(f)) and Traits.of(n.traits, "honesty") + Traits.of(n.traits, "kindness") - like / 100.0 > 1.25:
		return tr(no.innocent.pick_random())
	var sum := func(list: Array) -> float: return list.reduce(func(a: float, b: Node) -> float: return a + float(b.power), 0.0)
	if not Orders.dares(n.traits, like, sum.call(against), sum.call(with) + _me().own_power()):
		return tr(no.fear.pick_random())
	return ""


## At sea an order is about the ship: where they are needed for it.
func _at_sea(told: Array, what: String) -> String:
	var mates: Node = Errands.mates
	var post: String = {"charge": "guns", "attack": "guns", "standby": "guns", "surround": "guns", "back": "sails", "go": "sails", "come": "", "scout": "lookout", "search": "fish", "help": "repairs"}.get(what, "")
	var line := ""
	for k in told.size():
		var to := post
		if what == "defend":
			to = "guns" if k % 2 == 0 else "repairs"
		elif what == "free":
			to = needed(k)
		var said: String = mates.order(told[k], to)
		if k == 0:
			line = said
			told[k].say_line(said, 3.0)
	return line


## "Do something" at sea: what the ship needs most, for the k-th pair of hands.
func needed(k: int) -> String:
	var b: Node3D = _me()._boat
	var want: Array = []
	if get_tree().get_nodes_in_group("order_ship").any(func(s: Node3D) -> bool: return s.fighting()):
		want = ["guns", "guns", "repairs", "sails"]
	else:
		if b.hull < b.stats.hull * 0.65:
			want.append("repairs")
		if _me().stores < 2.0 * maxi(_me().crew.size(), 1):
			want.append("fish")
		want.append_array(["sails", "lookout", "fish"])
	return want[k % want.size()]


# ---------------------------------------------------------------- what you mean

## Everybody who means you harm, near you.
func hostile() -> Array:
	var me := _me()
	return foes.keys().filter(func(f: Variant) -> bool: return is_instance_valid(f) and not f.out_of_it() and f.global_position.distance_to(me.global_position) < 40.0)


## "Those": whom you look at, and whoever stands with them against you. A word may say which ("strongest", "nearest", "marines").
func those(which: String) -> Array:
	var me := _me()
	var all := hostile()
	if which in ["marines", "pirates"]:
		return get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return not n.out_of_it() and not n.aboard and not n.id in me.crew and n.role in (["soldier", "officer"] if which == "marines" else ["pirate"]) and n.global_position.distance_to(me.global_position) < 40.0)
	if which in ["strongest", "weakest"] and not all.is_empty():
		all.sort_custom(func(a: Node, b: Node) -> bool: return a.power > b.power if which == "strongest" else a.power < b.power)
		return [all[0]]
	if which == "nearest" and not all.is_empty():
		all.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(me.global_position) < b.global_position.distance_squared_to(me.global_position))
		return [all[0]]
	var one := looked_at()
	if one == null:
		return all if which != "one" else all.slice(0, 1)
	if which == "one":
		return [one]
	return [one] + get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool:
		return n != one and not n.out_of_it() and not n.id in me.crew and n.global_position.distance_to(one.global_position) < 8.0 and (foes.has(n) and foes.has(one) or one.faction != "" and n.faction == one.faction))


## The person in the middle of your view (not one of yours), or null.
func looked_at() -> Node3D:
	var cam := get_viewport().get_camera_3d()
	var me := _me()
	if me.lock != null and is_instance_valid(me.lock):
		return me.lock
	if cam == null:
		return null
	var best: Node3D = null
	var best_dot := cos(deg_to_rad(9.0))
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.knocked_out or n.aboard or n.id in me.crew or not n.visible or n.global_position.distance_to(me.global_position) > 45.0:
			continue
		var dot := (-cam.global_basis.z).dot(cam.global_position.direction_to(n.global_position + Vector3.UP * 1.1)) + (0.004 if foes.has(n) else 0.0)
		if dot > best_dot:
			best = n
			best_dot = dot
	return best


## The ground you look at (up to 60 m).
func _look_point() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	var me := _me()
	if cam == null:
		return me.global_position
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * 70.0, 1 | 4 | 32)
	var hit := me.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.normal.y < 0.5 and hit.position.distance_to(me.global_position) < 4.0:
		var way := -cam.global_basis.z
		return me.global_position + Vector3(way.x, 0.0, way.z).normalized() * 14.0
	return hit.position + (hit.normal * 0.8 if hit.normal.y < 0.5 else Vector3.ZERO)


func _boat_at() -> Vector3:
	var b := get_tree().get_first_node_in_group("boat") as Node3D
	return _me().moor_side(b) if b and _me().has_method("moor_side") else (b.global_position if b else _me().global_position)


func _first(n: Node) -> String:
	return str(n.real_name).get_slice(" ", 0).to_lower()


func names() -> Array:
	return Errands.crew_mates().map(_first)


# ---------------------------------------------------------------- carrying them out

func _physics_process(delta: float) -> void:
	if get_tree().paused or _me() == null:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.3
	_know_foes()
	var me := _me()
	if me._boat != null:
		return
	var all: Array = Errands.crew_mates().filter(func(n: Node3D) -> bool: return not n.aboard and not n.out_of_it() and n.is_physics_processing() and not Errands.quay.carries(n))
	for k in all.size():
		if all[k].has_meta("yours") and all[k].global_position.distance_to(me.global_position) < 3.5:
			_hand_in(all[k])
		_obey(all[k], k, all)
	_signal = false


func _know_foes() -> void:
	var now := Time.get_ticks_msec()
	var me := _me()
	for n: Node3D in get_tree().get_nodes_in_group("enemy"):
		if not n.sparring and not n.has_meta("drill"):
			foes[n] = now
	for f: Variant in foes.keys():
		if not is_instance_valid(f):
			foes.erase(f)
		elif f.out_of_it():
			if not f in fallen and not f.id in me.crew:
				fallen.append(f)
			foes.erase(f)
		elif is_instance_valid(f.foe) and f.foe.id in me.crew:
			foes[f] = now
		elif now - int(foes[f]) > 12000 or f.id in me.crew:
			foes.erase(f)
	fallen = fallen.filter(func(f: Variant) -> bool: return is_instance_valid(f) and not f.gone and f.out_of_it())


## Has somebody of yours an order to see to (other than to come along with you)?
func busy(n: Node3D) -> bool:
	var p: Dictionary = plans.get(n.id, {})
	return not p.is_empty() and p.steps[p.i].do != "come"


## One person, one third of a second.
func _obey(n: Node3D, k: int, all: Array) -> void:
	var me := _me()
	if not plans.has(n.id):
		if n.following:
			_plan(n, [{"do": "come", "what": "", "when": "", "name": "", "boat": false}])
		else:
			return  # (told to wait somewhere, in talk)
	var p: Dictionary = plans[n.id]
	if p.i + 1 < p.steps.size() and _go_on(n, p):
		_drop(n)
		p.i += 1
		p.since = Time.get_ticks_msec()
		p.did = false
	var s: Dictionary = p.steps[p.i]
	if s.when != "" and p.i == 0 and not p.get("begun", false):  # "charge on my signal"
		if not _now(s.when):
			_hold(n, n.global_position if not n.has_meta("order_at") else n.get_meta("order_at"))
			_fend(n, all)
			return
		p.begun = true
	n.following = s.do in ["come", "defend", "back"]
	match s.do:
		"charge", "attack":
			var list: Array = hostile() if s.do == "charge" else s.at_whom.filter(func(f: Variant) -> bool: return is_instance_valid(f) and not f.out_of_it())
			if list.is_empty():
				p.did = true
				if p.i + 1 >= p.steps.size():
					_plan(n, [{"do": "come", "what": "", "when": "", "name": "", "boat": false}])
				return
			_set_on(n, list, all)
		"surround":
			var list: Array = s.at_whom.filter(func(f: Variant) -> bool: return is_instance_valid(f) and not f.out_of_it())
			if list.is_empty():
				p.did = true
				_plan(n, [{"do": "come", "what": "", "when": "", "name": "", "boat": false}] if p.i + 1 >= p.steps.size() else p.steps.slice(p.i + 1))
				return
			var ring: Array = all.filter(func(o: Node) -> bool: return plans.has(o.id) and plans[o.id].steps[plans[o.id].i].do == "surround")
			var mid: Vector3 = list[0].global_position
			var a := TAU * (ring.find(n) + 1) / (ring.size() + 1) + atan2(me.global_position.z - mid.z, me.global_position.x - mid.x)  # (you are one of the ring)
			var spot := mid + Vector3(cos(a), 0.0, sin(a)) * 5.0
			if Time.get_ticks_msec() - int(p.since) > 9000 or ring.all(func(o: Node3D) -> bool: return absf(o.global_position.distance_to(mid) - 5.0) < 1.8) or n.foe != null:
				_set_on(n, list, all)
				p.did = n.foe != null
			else:
				_hold(n, spot, true, mid)
		"defend":
			var whom: Node3D = _named(s.name) if s.name != "" and _named(s.name) != null and _named(s.name) != n else me
			var near := hostile().filter(func(f: Node3D) -> bool: return f.global_position.distance_to(whom.global_position) < AFTER)
			if near.is_empty() or n.global_position.distance_to(whom.global_position) > 13.0:
				if n.foe != null and foes.has(n.foe):
					n.foe = null
				var a := TAU * k / maxi(all.size(), 1) + 0.6
				var spot := whom.global_position + Vector3(cos(a), 0.0, sin(a)) * 2.6
				_hold(n, spot, n.global_position.distance_to(spot) > 5.0, spot + (spot - whom.global_position) * 3.0)
			else:
				_set_on(n, near, all)
		"go":
			_hold(n, _spread(s.at, k), true)
			p.did = Vector2(n.global_position.x - n.get_meta("order_at").x, n.global_position.z - n.get_meta("order_at").z).length() < 2.0
			_fend(n, all)
		"standby":
			if not n.has_meta("order_at"):
				_hold(n, n.global_position)
			p.did = true
			_fend(n, all)
		"scout":
			_scout(n, s, p)
		"search":
			_search(n, p)
		"help":
			_help(n, p, all)
		"back":
			n.foe = null
			var behind: Vector3 = me.global_position + me._pivot.global_basis.z * 3.0
			_hold(n, _spread(Vector3(behind.x, me.global_position.y, behind.z), k), true)
			if n.global_position.distance_to(me.global_position) < 5.0:
				p.did = true
				_fend(n, all)
		"free":
			_judge(n, p, k, all)
		_:  # come with me: close behind you, and nobody touches you unpunished
			n.remove_meta("order_at")
			p.did = true
			_fend(n, all, true)


## The step before is done, or what the next one waits for has come.
func _go_on(n: Node3D, p: Dictionary) -> bool:
	var next: Dictionary = p.steps[p.i + 1]
	if next.when != "":
		return _now(next.when)
	return p.did and Time.get_ticks_msec() - int(p.since) > 700


func _now(when: String) -> bool:
	match when:
		"signal": return _signal
		"strike": return _me().is_attacking() or _me()._attack_recent_left > 0.0
		"seen": return not hostile().is_empty()
		"dark": return World.clock.is_night()
	return true


func _hold(n: Node3D, at: Vector3, run := false, face: Variant = null) -> void:
	n.set_meta("order_at", at)
	n.set_meta("order_run", run)
	if face != null:
		n.set_meta("order_face", face)
	else:
		n.remove_meta("order_face")


func _spread(at: Vector3, k: int) -> Vector3:
	return at + Vector3.FORWARD.rotated(Vector3.UP, k * 2.4) * (0.0 if k == 0 else 1.3 + 0.25 * k)


func _named(first: String) -> Node3D:
	for n: Node3D in Errands.crew_mates():
		if _first(n) == first:
			return n
	return null


## Each takes one: near them, and not the one three others are already on.
func _set_on(n: Node3D, list: Array, all: Array) -> void:
	n.remove_meta("order_at")
	if is_instance_valid(n.foe) and not n.foe.out_of_it() and n.foe in list:
		return
	var best: Node3D = null
	var best_score := INF
	for f: Node3D in list:
		var on_them: int = all.filter(func(o: Node3D) -> bool: return o != n and o.foe == f).size()
		var score := n.global_position.distance_to(f.global_position) + 5.0 * on_them + 1.5 * maxf(float(f.power) - float(n.power), 0.0)
		if score < best_score:
			best = f
			best_score = score
	n.foe = best
	n._think_left = 0.0
	if foes.has(best):
		if n.global_position.distance_to(best.global_position) < _me().global_position.distance_to(best.global_position) and best.foe == null:
			best.foe = n  # (whoever stands before them has their eyes: that is what a crew is for)
	else:  # they did nothing to you: a wrong, like any you hire somebody for (deeds.gd: witnesses, the law)
		n.set_meta("deed", "attack")
		if Traits.of(best.traits, "bravery") >= 0.5:
			best.foe = n
		else:
			best.fright = n


## Not looking for a fight; but who comes at them, or (watching over you) at you, gets one.
func _fend(n: Node3D, all: Array, over_you := false) -> void:
	var me := _me()
	var close := hostile().filter(func(f: Node3D) -> bool:
		return f.foe == n or f.global_position.distance_to(n.global_position) < 3.5 or over_you and f.global_position.distance_to(me.global_position) < 7.0)
	if close.is_empty():
		if n.foe != null and (not is_instance_valid(n.foe) or n.foe.out_of_it() or n.foe.global_position.distance_to(n.global_position) > 9.0):
			n.foe = null
		return
	if over_you and n.foe == null and not Orders.dares(n.traits, n.memory.opinion_of("player"), close.reduce(func(a: float, b: Node) -> float: return a + float(b.power), 0.0), me.own_power() + float(n.power) * all.size()):
		return  # (too much for them: they throw stones from where they are)
	var at: Variant = n.get_meta("order_at") if n.has_meta("order_at") else null
	_set_on(n, close, all)
	if at != null:
		n.set_meta("order_at", at)


func _scout(n: Node3D, s: Dictionary, p: Dictionary) -> void:
	var me := _me()
	if not p.has("seen"):
		var far: Vector3 = s.at
		var way: Vector3 = far - me.global_position
		if way.length() < 30.0:  # (ahead means ahead)
			far = me.global_position + Vector3(way.x, 0.0, way.z).normalized() * 45.0
			s.at = far
		_hold(n, far, true)
		if Vector2(n.global_position.x - far.x, n.global_position.z - far.z).length() < 4.0 or Time.get_ticks_msec() - int(p.since) > 25000:
			var folk: Array = get_tree().get_nodes_in_group("npc").filter(func(o: Node3D) -> bool: return o != n and not o.aboard and not o.id in me.crew and o.global_position.distance_to(n.global_position) < 40.0 and o.is_inside_tree() and n.sees(o.global_position))
			p.seen = [folk.size(), folk.filter(func(o: Node) -> bool: return o.role in ["soldier", "officer"]).size(), folk.filter(func(o: Node) -> bool: return foes.has(o) or o.role == "pirate").size(), WorldGen_.compass(Vector2(n.global_position.x - me.global_position.x, n.global_position.z - me.global_position.z))]
		return
	n.following = true
	_hold(n, me.global_position, true)
	if n.global_position.distance_to(me.global_position) < 5.0 and not p.did:
		p.did = true
		var c: Array = p.seen
		var words := tr("Nobody about to the %s.") % tr(c[3]) if c[0] == 0 else tr("%d people to the %s") % [c[0], tr(c[3])] + (tr(", %d of them Marines") % c[1] if c[1] > 0 else "") + (tr(", %d look like trouble") % c[2] if c[2] > 0 else "") + "."
		n.say_line(words, 7.0)
		SaveGame.say(words)
		if p.i + 1 >= p.steps.size():
			_plan(n, [{"do": "come", "what": "", "when": "", "name": "", "boat": false}])


const WorldGen_ := preload("res://src/sim/worldgen.gd")


## The purses of those you beat: brought to you (their own share, a fifth, stays with them).
func _search(n: Node3D, p: Dictionary) -> void:
	var me := _me()
	var list := fallen.filter(func(f: Node3D) -> bool: return f.coins >= 1.0 and f.global_position.distance_to(me.global_position) < 40.0 and not all_taken(f, n))
	if list.is_empty():
		if n.has_meta("yours"):
			_hold(n, me.global_position, true)
			if n.global_position.distance_to(me.global_position) > 3.5:
				return
			_hand_in(n)
		p.did = true
		if p.i + 1 >= p.steps.size():
			_plan(n, [{"do": "come", "what": "", "when": "", "name": "", "boat": false}])
		return
	list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(n.global_position) < b.global_position.distance_squared_to(n.global_position))
	p.body = list[0]
	_hold(n, list[0].global_position, true)
	if n.global_position.distance_to(list[0].global_position) < 1.9:
		var got := floorf(list[0].coins)
		n.coins += got  # (in their own pocket, whatever becomes of the order or of them; "yours" = how much of it is yours)
		n.set_meta("yours", int(n.get_meta("yours", 0)) + int(got * 0.8))
		list[0].coins -= got
		if n._rig:
			n._rig.once("fixing_kneeling", 1.2)


## Beside you, whatever they are at: what they took for you changes hands.
func _hand_in(n: Node3D) -> void:
	var mine := mini(int(n.get_meta("yours")), int(n.coins))
	n.remove_meta("yours")
	n.coins -= mine
	_me().coins += mine
	SaveGame.say(tr("%s brings you %d coins.") % [n.real_name, mine])


func all_taken(body: Node3D, but: Node3D) -> bool:
	for id: String in plans:
		if id != but.id and plans[id].get("body") == body:
			return true
	return false


## One of yours who is badly hurt or has given in: up on their feet, and their wounds bound with a real bandage out of your bag (none
## left: then only the arm to lean on). Four seconds over them.
func _help(n: Node3D, p: Dictionary, _all: Array) -> void:
	var down: Array = Errands.crew_mates().filter(func(m: Node3D) -> bool: return m != n and _needs_help(m) and m.global_position.distance_to(n.global_position) < 60.0)
	if down.is_empty():
		p.did = true
		if p.i + 1 >= p.steps.size():
			_plan(n, [{"do": "come", "what": "", "when": "", "name": "", "boat": false}])
		return
	down.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(n.global_position) < b.global_position.distance_squared_to(n.global_position))
	var m: Node3D = down[0]
	_hold(n, m.global_position, true)
	if n.global_position.distance_to(m.global_position) > 1.9:
		p.over = Time.get_ticks_msec()
		return
	if n._rig and not n._rig.busy():
		n._rig.once("fixing_kneeling", 2.0)
	if Time.get_ticks_msec() - int(p.get("over", 0)) > 4000:
		if m.given_up:
			m.Mortal.stand(m)
		if m.bound:
			m.Mortal.loosen(m, n)
		if m.health.current < m.health.maximum * 0.6:
			var heal: int = _bandage()
			m.Mortal.bandage(m, heal)  # (0 = nothing to bind them with: rest will do it, slowly)
			m.set_meta("tended", Time.get_ticks_msec())
		m.memory.remember("helped_me_up", n.id, 10.0)
		plans.erase(m.id)
		m.following = true
		m.say_line(tr("I'm up. I'm up."), 3.0)


func _needs_help(m: Node3D) -> bool:
	return m.given_up or m.bound or not m.aboard and m.health.current < m.health.maximum * 0.45 and Time.get_ticks_msec() - int(m.get_meta("tended", -600000)) > 300000


## A bandage (or other medicine) out of your bag: what it heals. 0 = you have none.
func _bandage() -> int:
	var bag: Dictionary = _me().bag
	for id: String in bag:
		var it: Dictionary = Errands.items.items.get(id, {})
		if it.get("kind", "") == "medicine" and int(bag[id]) > 0:
			Errands.Trade.take(bag, id)
			return int(it.get("heal", 0))
	return 0


## "Do something": each looks round and does what is most needed. A fight first, then the fallen, then your wounds, then a watch is kept.
func _judge(n: Node3D, p: Dictionary, k: int, all: Array) -> void:
	var me := _me()
	var enemies := hostile()
	if not enemies.is_empty():
		var ours: float = all.reduce(func(a: float, b: Node) -> float: return a + float(b.power), 0.0) + me.own_power()
		if Orders.dares(n.traits, n.memory.opinion_of("player"), enemies.reduce(func(a: float, b: Node) -> float: return a + float(b.power), 0.0), ours):
			_set_on(n, enemies, all)
		else:  # not brave enough to go in: they stay by you and take who comes near
			n.foe = null
			_hold(n, me.global_position + me._pivot.global_basis.z * 2.5, true)
			_fend(n, all)
		return
	if Errands.crew_mates().any(func(m: Node3D) -> bool: return m != n and _needs_help(m) and m.global_position.distance_to(n.global_position) < 40.0) and k % 2 == 0:
		var was: Array = p.steps
		p.steps = was + [{}]
		_help(n, p, all)
		p.steps = was
		return
	if me.health.current < me.health.maximum * 0.6 and k == 0 and not p.has("fed"):
		_hold(n, me.global_position, true)
		if n.global_position.distance_to(me.global_position) < 2.5:
			p.fed = true
			var heal := _bandage()  # (with a real one, out of your bag)
			me.health.current = mini(me.health.current + heal, me.health.maximum)
			n.say_line(tr("Hold still. There. That'll do.") if heal > 0 else tr("That wants a bandage, captain, and we have none."), 4.0)
		return
	if fallen.any(func(f: Node3D) -> bool: return f.coins >= 1.0 and f.global_position.distance_to(me.global_position) < 25.0) and (Traits.of(n.traits, "greed") >= 0.45 or n.has_meta("yours")) or n.has_meta("yours"):
		var steps: Array = p.steps
		p.steps = steps + [{}]  # (searching ends in "go on", not in a new plan)
		_search(n, p)
		p.steps = steps
		return
	# nothing pressing: a watch round you, each looking their own way
	var a := TAU * k / maxi(all.size(), 1)
	var out := Vector3(cos(a), 0.0, sin(a))
	if not n.has_meta("order_at") or me.global_position.distance_to(n.get_meta("order_at")) > 12.0:
		_hold(n, me.global_position + out * 5.0, false, me.global_position + out * 20.0)
	p.did = true


# ---------------------------------------------------------------- the key and the wheel

func _input(event: InputEvent) -> void:
	if _line != null:
		if event.is_action_pressed("ui_cancel"):
			_say_done("")
			get_viewport().set_input_as_handled()
		return
	var me := _me()
	if me == null or get_tree().paused and not _open or SaveGame.dying:
		return
	if event.is_action_pressed("crew_order") and not event.is_echo():
		_held = 0.0
		_pick = Vector2.ZERO
		get_viewport().set_input_as_handled()
	elif event.is_action_released("crew_order") and _held >= 0.0:
		var was_open := _open
		var choice := _choice()
		_close()
		if was_open:
			_do(choice)
		else:
			tap()
		get_viewport().set_input_as_handled()
	elif _open:
		if event is InputEventMouseMotion:
			_pick = (_pick + event.relative).limit_length(120.0)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_whom = posmod(_whom + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), hands().size() + 1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("lock_on"):
			_page = 1 - _page
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("type_message"):
			_close()
			say_it()
			get_viewport().set_input_as_handled()
		else:
			for i in 8:
				if event.is_action_pressed("choice_%d" % (i + 1)):
					var list: Array = RING if _page == 0 else RING2
					_close()
					if i < list.size():
						_do(list[i])
					get_viewport().set_input_as_handled()
					return


func _process(delta: float) -> void:
	if _held < 0.0:
		return
	_held += delta / maxf(Engine.time_scale, 0.05)
	if _held > 0.22 and not _open:
		if hands().is_empty():
			_held = -1.0
			SaveGame.say(tr("Nobody of your crew can hear you."))
			return
		_open = true
		_page = 0
		_whom = 0
		if not Errands.hurry.on:
			Engine.time_scale = 0.25  # (time to think, not a pause)
		_wheel = Wheel.new()
		_wheel.command = self
		var layer := CanvasLayer.new()
		layer.layer = 8
		add_child(layer)
		layer.add_child(_wheel)
	if _open:
		_wheel.queue_redraw()


func _close() -> void:
	_held = -1.0
	if _open:
		_open = false
		if not Errands.hurry.on:
			Engine.time_scale = 1.0
		_wheel.get_parent().queue_free()
		_wheel = null


## What the mouse points at on the wheel ("" = the middle: nothing).
func _choice() -> String:
	if _pick.length() < 28.0:
		return ""
	var list: Array = RING if _page == 0 else RING2
	return list[posmod(roundi((_pick.angle() + PI / 2.0) / TAU * list.size()), list.size())]


func _do(what: String) -> void:
	if what == "":
		return
	if what == "signal":
		on_signal = not on_signal
		SaveGame.say(tr("Your next order waits for your sign (tap %s).") % tr("the order key") if on_signal else tr("Orders are carried out at once again."))
		return
	if what == "say":
		say_it()
		return
	var list := hands()
	var who := {"all": _whom == 0 or _whom > list.size(), "names": [] if _whom == 0 or _whom > list.size() else [_first(list[_whom - 1])], "count": 0, "rest": false, "kind": ""}
	give([{"who": who, "steps": [{"do": what, "what": "", "when": "signal" if on_signal else "", "name": "", "boat": false}]}])
	on_signal = false


## A tap: the sign they wait for; else what makes sense for what you look at.
func tap() -> void:
	var list := hands()
	if list.is_empty():
		SaveGame.say(tr("Nobody of your crew can hear you."))
		return
	if waiting():
		_signal = true
		_tick = 0.0
		Sfx.play(_me(), "whistle")
		return
	_whom = 0
	var one := looked_at()
	if _me()._boat != null:
		_do("free")
	elif one != null and foes.has(one):
		_do("attack")
	elif not hostile().is_empty():
		_do("charge")
	elif list.any(func(n: Node) -> bool: return n.following):
		_do("standby")
	else:
		_do("come")


func waiting() -> bool:
	for id: String in plans:
		var p: Dictionary = plans[id]
		if p.i == 0 and p.steps[0].when == "signal" and not p.get("begun", false) or p.i + 1 < p.steps.size() and p.steps[p.i + 1].get("when", "") == "signal":
			return true
	return false


# ---------------------------------------------------------------- in your own words

## A line to type in: what you shout to everybody.
func say_it() -> void:
	if _line != null or get_tree().paused:
		return
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_line = LineEdit.new()
	_line.theme = get_tree().root.theme
	_line.placeholder_text = tr("An order, in your own words: \"two of you flank them, the rest stay with me\"")
	_line.max_length = 200
	_line.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_line.offset_left = -420.0
	_line.offset_right = 420.0
	_line.offset_top = -190.0
	_line.offset_bottom = -140.0
	layer.add_child(_line)
	_line.text_submitted.connect(_say_done)
	_line.grab_focus()


func _say_done(text: String) -> void:
	_line.get_parent().queue_free()
	_line = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if text.strip_edges() != "":
		shout(text)


func shout(text: String) -> void:
	var groups := Orders.read(text, names())
	if groups.is_empty() and Llm.is_ready():
		groups = Orders.parse(await Llm.chat(Orders.request(text, names()), 0), names())
	if groups.is_empty():
		var list := hands()
		if not list.is_empty():
			list[0].say_line(tr(Errands.mates.rules.no.what.pick_random()), 4.0)
		return
	give(groups)


## Said to one of them in a talk (dialogue_box.say): {} = no order.
func heard(npc: Node, text: String) -> Dictionary:
	if not npc.id in _me().crew or npc.aboard:
		return {}
	var groups := Orders.read(text, names(), _first(npc))
	if groups.is_empty():
		return {}
	var line := give(groups, npc)
	return {} if line == "" else {"ok": true, "line": line, "note": "The captain gave you an order: \"%s\"." % text.left(80)}


## What each of them is at, for the HUD and the Character page.
func doing(n: Node) -> String:
	var p: Dictionary = plans.get(n.id, {})
	if p.is_empty() or n.aboard:
		return ""
	return tr(Orders.NAMES[p.steps[p.i].do])


class Wheel extends Control:
	var command: Node

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var UiTheme := preload("res://src/view/ui_theme.gd")
		var font: Font = UiTheme.title_font()
		var c := size / 2.0
		var list: Array = RING if command._page == 0 else RING2
		var at: String = command._choice()
		draw_circle(c, 236.0, Color(0.07, 0.055, 0.043, 0.62))
		draw_arc(c, 236.0, 0.0, TAU, 96, Color("#e6c88c"), 2.0, true)
		draw_arc(c, 92.0, 0.0, TAU, 64, Color("#e6c88c", 0.35), 1.5, true)
		for i in list.size():
			var a := -PI / 2.0 + TAU * i / list.size()
			var on: bool = list[i] == at
			if on:
				draw_arc(c, 164.0, a - PI / list.size() * 0.94, a + PI / list.size() * 0.94, 24, Color("#e6c88c", 0.2), 138.0)
			var word: String = tr({"signal": "On my signal...", "say": "Say it..."}.get(list[i], Orders.NAMES.get(list[i], "")))
			var p := c + Vector2.from_angle(a) * 164.0
			var w := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			draw_string(font, p + Vector2(-w / 2.0, 4), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#ffe9b0") if on else Color("#efe6d2"))
			draw_string(font, p + Vector2(-5, 26), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#e6c88c"))
		var hands_: Array = command.hands()
		var who: String = tr("Everybody") if command._whom == 0 or command._whom > hands_.size() else hands_[command._whom - 1].real_name
		for row: Array in [[who, 24, -4.0, Color("#ffe9b0")], [tr("wheel: who"), 15, 20.0, Color("#b9ab8e")], [tr("X: more"), 15, 40.0, Color("#b9ab8e")], [tr("T: say it"), 15, 60.0, Color("#b9ab8e")]]:
			var w := font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1]).x
			draw_string(font, c + Vector2(-w / 2.0, row[2]), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1], row[3])
