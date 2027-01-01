extends Node
## Loads between your ship and the shore (ADR-023, law 3: whole holds jumped to a trader's store at a click). What you buy lies in the
## trader's store until somebody has carried it down and it goes over her rail; what you sell leaves her hold crate by crate and is paid
## for as it comes in. Your own people who are ashore with you carry, and islanders with time on their hands (a few coins a load).
## Sail off and what was not yet moved stays where it is: unpaid, or your money back. Out of your sight it goes by the clock; where
## nobody looks at all (headless) it is done at once. Child "Quay" of Errands (`Errands.quay`), kept in the save.

const Load := preload("res://src/view/load.gd")
const Props := preload("res://src/view/props.gd")
const Transit := preload("res://src/view/transit.gd")
const Sight := preload("res://src/view/sight.gd")
const Shore := preload("res://src/view/shore_life.gd")
const Gangway := preload("res://src/view/gangway.gd")
const A_LOAD := 5  ## units in one pair of arms
const HANDS := 4  ## carriers on one load
const PACE := 1.4  ## m/s, by the clock
const FAR := 170.0  ## metres between store and ship: further than this nobody carries it
const SLOW := 90.0  ## seconds after which somebody who doesn't get there puts it down

var loads: Array = []  ## {no, good, wait, arms, out (true = to the ship), each, clean, food, isle, boat, who, x, y, z, then, key, clock}
var _carriers := {}  ## person -> {no, held, thing, n}
var _made := 0
var _wait := 0.0


func _ready() -> void:
	name = "Quay"


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


func _me() -> Node3D:
	return get_tree().get_first_node_in_group("player")


func _region(l: Dictionary) -> Dictionary:
	return get_parent()._region_named(str(l.isle))


func _boat(l: Dictionary) -> Node3D:
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if str(b.name) == l.boat and not b.is_queued_for_deletion() and b.sinking < 0.0:
			return b
	return null


func _trader(l: Dictionary) -> Node:
	return get_parent()._npc_by_id(str(l.who))


## Units of `good` already promised out of this hold (or on their way into it).
func spoken_for(boat: Node3D, good: String) -> int:
	return loads.reduce(func(a: int, l: Dictionary) -> int: return a + (int(l.wait) if not l.out and l.boat == str(boat.name) and l.good == good else 0), 0)


## Is what this job of yours asks for being carried up now?
func brings(key: String) -> bool:
	return loads.any(func(l: Dictionary) -> bool: return l.then != "" and l.key == key)


func carries(n: Variant) -> bool:
	return _carriers.has(n)


func coming(boat: Node3D) -> int:
	return loads.reduce(func(a: int, l: Dictionary) -> int: return a + (int(l.wait) + int(l.arms) if l.out and not l.food and l.boat == str(boat.name) else 0), 0)


func _new(npc: Node3D, at: Vector3, boat: Node3D, good: String, n: int, each: int) -> Dictionary:
	_made += 1
	return {"no": _made, "good": good, "wait": n, "arms": 0, "each": each, "isle": str(npc.island) if npc else "", "boat": str(boat.name), "who": str(npc.id) if npc else "", "x": at.x, "y": at.y, "z": at.z,
		"out": true, "clean": true, "food": false, "then": "", "key": "", "clock": 0.0}


## The caller has the goods out of the island's stores and has been paid: they are to go aboard. food = for the crew's stores.
func to_ship(npc: Node3D, boat: Node3D, good: String, n: int, each: int, food := false) -> void:
	var l := _new(npc, npc.global_position, boat, good, n, each)
	l.food = food
	_begin(l)


## Out of her hold to this person's store (or to `at`, a notice board of `isle`). Paid for as it comes in, `each` a unit; `then`, `key`: what is
## settled when all of it is there.
func to_shore(npc: Node3D, boat: Node3D, good: String, n: int, each: int, clean: bool, then := "", key := "", at := Vector3.INF, isle := "") -> void:
	var l := _new(npc, at if at.is_finite() else npc.global_position, boat, good, n, each)
	l.out = false
	l.clean = clean
	l.then = then
	l.key = key
	if isle != "":
		l.isle = isle
	_begin(l)


func _begin(l: Dictionary) -> void:
	loads.append(l)
	if not Transit.shown():
		while int(l.wait) > 0:
			var n := _lift(l)
			if n == 0:
				break
			_arrive(l, n)
		_settle(l, true)


# ---------------------------------------------------------------- the books of it

## Out of the store, or out of the hold: how many units somebody has in their arms now.
func _lift(l: Dictionary) -> int:
	var n := mini(int(l.wait), A_LOAD)
	if not l.out:
		var b := _boat(l)
		n = mini(n, int(b.cargo.get(l.good, 0)) if b else 0)
		if n > 0:
			b.cargo[l.good] = int(b.cargo[l.good]) - n
			if l.clean:
				b.bought[l.good] = maxi(int(b.bought.get(l.good, 0)) - n, 0)
			for d: Dictionary in [b.cargo, b.bought]:
				if int(d.get(l.good, 0)) <= 0:
					d.erase(l.good)
	l.wait = int(l.wait) - n
	l.arms = int(l.arms) + n
	return n


## It is there: in the hold, or in the store and paid for.
func _arrive(l: Dictionary, n: int) -> void:
	l.arms = int(l.arms) - n
	if l.out:
		var b := _boat(l)
		if b == null:
			l.wait = int(l.wait) + n
		elif l.food:
			b.stores += float(n)
		else:
			b.cargo[l.good] = int(b.cargo.get(l.good, 0)) + n
			b.bought[l.good] = int(b.bought.get(l.good, 0)) + n
		return
	var r := _region(l)
	get_parent().Books.store(r, l.good, float(n))
	if int(l.each) > 0:
		var who := _trader(l)
		_me().coins += get_parent().Books.pay(who, r, n * int(l.each)) if who else get_parent().Books.take(r, float(n * int(l.each)))


## All of it there, or it can't go on (the ship is gone; short = the goods are): what is left goes back, with your money.
func _settle(l: Dictionary, short := false) -> void:
	if int(l.arms) > 0 or int(l.wait) > 0 and not short and _near(l):
		return
	loads.erase(l)
	_clear_heaps()
	if int(l.wait) > 0:
		if l.out:
			var r := _region(l)
			get_parent().Books.store(r, l.good, float(l.wait))
			var who := _trader(l)
			var back: int = get_parent().Books.pay(who, r, int(l.wait) * int(l.each)) if who else get_parent().Books.take(r, float(int(l.wait) * int(l.each)))
			_me().coins += back
			get_node("/root/SaveGame").say(tr("Left behind: %d %s. Your %d coins are back.") % [l.wait, l.good, back])
		elif l.then != "":
			get_node("/root/SaveGame").say(tr("There are %d %s still to hand over.") % [l.wait, l.good])
			var a: Dictionary = _me().asks.get(l.key, {})
			if not a.is_empty():  # (what came in counts: the rest when you are back)
				a.units = int(l.wait)
		return
	if l.then != "":
		get_parent().cargo_is_in(l)


func _near(l: Dictionary) -> bool:
	var b := _boat(l)
	return b != null and Vector2(b.global_position.x - l.x, b.global_position.z - l.z).length() < FAR and b.ferry == ""


# ---------------------------------------------------------------- on their legs

func _process(delta: float) -> void:
	if loads.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.3
	for l: Dictionary in loads.duplicate():
		if int(l.wait) > 0 and _near(l):
			if not _hire(l):
				_by_the_clock(l, 0.3)
	for n: Variant in _carriers.keys():
		_step(n)
	for l: Dictionary in loads.duplicate():
		_settle(l)


func _load(no: int) -> Dictionary:
	for l: Dictionary in loads:
		if int(l.no) == no:
			return l
	return {}


func _counter(l: Dictionary) -> Vector3:
	return Vector3(l.x, l.y, l.z)


var _heaps := {}  ## load number -> what lies ready at the counter for the carriers

## What is to go aboard lies ready by the store, if you don't see it being laid out (a handful: each thing is a carrier's load).
func _lay_out(l: Dictionary) -> void:
	if not l.out or _heaps.has(int(l.no)) or not Transit.shown():
		return
	_heaps[int(l.no)] = []
	var at := _counter(l)
	if not _gen()._out_of_sight(Vector2(at.x, at.z), get_viewport().get_camera_3d()):
		return
	for k in mini(ceili(float(l.wait) / A_LOAD), 6):
		var thing: Node3D = Props.goods(Shore.CARGO.get(l.good, "crate"))
		_gen().add_child(thing)
		thing.scale *= 0.8
		thing.global_position = Load.slot(at + Vector3(0.0, 0.0, 0.5), k)
		_heaps[int(l.no)].append(thing)


## Loads that are over: what still lies there is carried in when nobody looks.
func _clear_heaps() -> void:
	for no: int in _heaps.keys():
		if _load(no).is_empty():
			get_parent()._left_things.append_array(_heaps[no].filter(func(t: Variant) -> bool: return is_instance_valid(t)))
			_heaps.erase(no)


## Somebody more for this load. false = nobody carries it.
func _hire(l: Dictionary) -> bool:
	var mine := _carriers.values().filter(func(c: Dictionary) -> bool: return c.no == l.no).size()
	if mine >= mini(HANDS, ceili(float(l.wait) / A_LOAD)):
		return mine > 0
	_lay_out(l)
	_clear_heaps()
	var at := _counter(l) if l.out else _boat(l).foot(0.0) as Vector3
	var gen := _gen()
	var shore: Node = gen.get_node_or_null("OrderShips/Shore") if gen else null
	var me := _me()
	var best: Node3D = null
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if _carriers.has(n) or n.out_of_it() or n.aboard or n.has_meta("carries") or n.has_meta("order_at") and not n.id in me.crew or not n.is_physics_processing() or Transit.moving(n) or n.swimming:
			continue
		var crew: bool = n.id in me.crew and n.following and not get_parent().command.busy(n) and n.action in ["idle", "follow", "approach", "watch"]
		if not crew and (n.action != "idle" or n.following or n.island != l.isle or str(n.id) == str(l.who) or shore and shore.hauls.has(n) or n.role in gen.KEEP_THEIR_POST or not n._stats.get("stroll", false) or n.has_meta("outing") \
				or n.has_meta("marching") or n.has_meta("shipwright") or not n.doing in ["work", "stroll"]):
			continue
		var d := n.global_position.distance_to(at) - (1000.0 if crew else 0.0)
		if d < 90.0 and (best == null or d < best.global_position.distance_to(at) - (1000.0 if best.id in me.crew else 0.0)):
			best = n
	if best == null:
		return mine > 0
	_carriers[best] = {"no": l.no, "held": 0.0, "thing": null, "n": 0}
	if best.pastime:
		best.pastime.stop(best)
	_send(best, at, _boat(l))
	return true


func _send(n: Node3D, to: Vector3, b: Node3D = null) -> void:
	to = Gangway.by_the_foot(n, to, b)
	n.set_meta("order_at", to)
	n.set_meta("order_run", false)


func _step(n: Variant) -> void:
	var c: Dictionary = _carriers[n]
	var l := _load(c.no)
	if not is_instance_valid(n):
		_carriers.erase(n)
		if int(c.n) > 0 and not l.is_empty():  # (dead, or gone with it in their arms: it lies there, the next one brings it)
			_drop(l, c)
		return
	if l.is_empty() or n.out_of_it() or n.aboard or not n.is_physics_processing() or not _near(l) or n.action in ["flee", "attack_player", "fight_foe"] or n.id in _me().crew and get_parent().command.busy(n) or get_parent().gangway.is_coming(n):
		_let_go(n, l, c)
		return
	var b := _boat(l)
	var full: bool = int(c.n) > 0
	var at_ship: bool = full == bool(l.out)
	var to: Vector3 = b.foot(0.0) if at_ship else _counter(l)
	c.held += 0.3
	if Vector2(n.global_position.x - to.x, n.global_position.z - to.z).length() > 2.4:
		if c.held > SLOW:
			_let_go(n, l, c)
		else:
			_send(n, to, b)
		return
	c.held = 0.0
	if full:
		_set_down(n, l, c, b)
		_arrive(l, int(c.n))
		c.n = 0
		if not n.id in _me().crew:
			n.coins += float(get_parent().Books.take(_region(l), float(Shore.FARE)))
		if int(l.wait) <= 0:
			_free(n)
	elif int(l.wait) > 0:
		c.n = _lift(l)
		if c.n == 0:
			_free(n)
			_settle(l, true)
			return
		var heap: Array = _heaps.get(int(l.no), []).filter(func(t: Variant) -> bool: return is_instance_valid(t))
		if not heap.is_empty() and not at_ship:  # off the heap that lies there
			c.thing = heap.pop_back()
			_heaps[int(l.no)] = heap
			Load.take(n, c.thing)
			return
		c.thing = Props.goods(Shore.CARGO.get(l.good, "crate"))
		_gen().add_child(c.thing)
		c.thing.scale *= 0.8
		c.thing.global_position = (b.deck.to_global(b.deck.clamp_to_deck(b.deck.to_local(n.global_position))) if at_ship else n.global_position - n.global_basis.z * 0.6)
		Load.take(n, c.thing)
	else:
		_free(n)


## Over the rail and down the hatch, or onto the heap in the store.
func _set_down(n: Node3D, l: Dictionary, c: Dictionary, b: Node3D) -> void:
	var thing: Variant = c.thing
	c.thing = null
	if not is_instance_valid(thing):
		n.remove_meta("carries")
		return
	if l.out:
		Load.put(n, thing, b, b.deck.to_global(b.deck.clamp_to_deck(b.deck.to_local(n.global_position))))
	else:
		l.laid = int(l.get("laid", -1)) + 1
		Load.put(n, thing, _gen(), Load.slot(_counter(l) + Vector3(0.0, 0.0, 0.5), int(l.laid) % 12))
		get_parent()._left_things.append(thing)  # (carried in when nobody looks)
		return
	var down := (thing as Node3D).create_tween()  # down the hatch
	down.tween_interval(0.5)
	down.tween_property(thing, "position:y", (thing as Node3D).position.y - 1.6, 1.3)
	down.tween_callback((thing as Node3D).queue_free)


func _free(n: Node3D) -> void:
	_carriers.erase(n)
	n.remove_meta("order_at")
	n.remove_meta("order_run")


func _let_go(n: Node3D, l: Dictionary, c: Dictionary) -> void:
	_free(n)
	n.remove_meta("carries")
	_drop(l, c)


## What was in their arms is back where it came from (somebody picks it up and brings it).
func _drop(l: Dictionary, c: Dictionary) -> void:
	if is_instance_valid(c.thing):
		c.thing.queue_free()
	if l.is_empty() or int(c.n) <= 0:
		return
	var b := _boat(l)
	l.arms = int(l.arms) - int(c.n)
	if not l.out and b:
		b.cargo[l.good] = int(b.cargo.get(l.good, 0)) + int(c.n)
		if l.clean:
			b.bought[l.good] = int(b.bought.get(l.good, 0)) + int(c.n)
	elif not l.out:  # (she is gone: it stays here)
		l.arms = int(l.arms) + int(c.n)
		_arrive(l, int(c.n))
		c.n = 0
		return
	l.wait = int(l.wait) + int(c.n)
	c.n = 0


## Nobody free to carry it: the trader's own people, as long as their way takes, and not while you stand looking at it.
func _by_the_clock(l: Dictionary, seconds: float) -> void:
	var b := _boat(l)
	l.clock = float(l.clock) + seconds
	var takes := 2.0 * Vector2(b.global_position.x - l.x, b.global_position.z - l.z).length() / PACE / 3.0 + 4.0
	if float(l.clock) < takes or float(l.clock) < takes * 3.0 and Sight.watched(b, b.global_position, 2.0, 60.0):
		return
	l.clock = 0.0
	var n := _lift(l)
	if n > 0:
		_arrive(l, n)
	else:
		_settle(l, true)


# ---------------------------------------------------------------- words, books, save

## What is still on its way, for the log and the hold ("" = nothing).
func words() -> String:
	return ", ".join(loads.map(func(l: Dictionary) -> String: return (tr("%d %s on the way to your ship") if l.out else tr("%d %s on the way ashore")) % [int(l.wait) + int(l.arms), tr(str(l.good))]))


func goods() -> Dictionary:
	var out := {}
	for l: Dictionary in loads:
		out[l.good] = float(out.get(l.good, 0.0)) + float(int(l.arms) + (int(l.wait) if l.out else 0))
	return out


func save_state() -> Array:
	return loads.duplicate(true)


func load_state(saved: Variant) -> void:
	for n: Variant in _carriers.keys():
		if is_instance_valid(n):
			if is_instance_valid(_carriers[n].thing):
				_carriers[n].thing.queue_free()
			n.remove_meta("carries")
			_free(n)
	_carriers = {}
	loads = []
	for l: Variant in saved if saved is Array else []:
		if l is Dictionary and l.has_all(["no", "good", "wait", "arms", "out", "each", "clean", "food", "isle", "boat", "who", "x", "y", "z", "then", "key"]) and l.good in ["timber", "iron", "cloth", "food"] \
				and ["wait", "arms", "each", "x", "y", "z"].all(func(k: String) -> bool: return l[k] is float or l[k] is int):
			var mine: Dictionary = l.duplicate()
			mine.clock = 0.0
			mine.no = int(l.no)
			for k: String in ["wait", "arms", "each"]:
				mine[k] = clampi(int(l[k]), 0, 100000)
			if mine.out:  # (put down where they stood: it is brought all the same)
				mine.wait += mine.arms
				mine.arms = 0
			_made = maxi(_made, mine.no)
			loads.append(mine)
			if not mine.out and mine.arms > 0:
				_land.call_deferred(mine)


## Those in somebody's arms on the way ashore when the game was saved: they get there.
func _land(l: Dictionary) -> void:
	if int(l.arms) > 0:
		_arrive(l, int(l.arms))
	_settle(l)
