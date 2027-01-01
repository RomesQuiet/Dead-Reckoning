extends Node
## Boats of other people that go somewhere because of you (ADR-023): somebody who sees you in the water after your ship went down comes
## out, hauls you aboard and lands you; the hand you hired sails off with your cargo and comes home. Each is a real boat.gd with a real
## person at her helm, out of an island's own boats, and goes back into its books when nobody can see her any more. What a boat is
## about is kept on herself (`ferry`, meta "of" = the island's number), so a save brings her back in the middle of it.
## Child "Ferries" of Errands (`Errands.ferries`).

const Fleet := preload("res://src/view/fleet.gd")
const Sight := preload("res://src/view/sight.gd")
const Transit := preload("res://src/view/transit.gd")
const CALL_AFTER := 14.0  ## seconds in the water, far from any shore, until somebody has seen you
const SHORE := 110.0  ## metres to the nearest coast under which you can swim it

var _wait := 0.0
var _swum := 0.0


func _ready() -> void:
	name = "Ferries"


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player")


func boats(what := "") -> Array:
	return get_tree().get_nodes_in_group("boat").filter(func(b: Node3D) -> bool: return b.ferry != "" and (what == "" or b.ferry == what) and not b.is_queued_for_deletion())


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var step := 0.5 - _wait
	_wait = 0.5
	var p := _player()
	if p == null or _gen() == null:
		return
	_watch_the_water(p, step)
	for b: Node3D in boats():
		_tend(b, p, step)


# ---------------------------------------------------------------- picked up

func _watch_the_water(p: Node3D, seconds: float) -> void:
	var lost: bool = p.swimming and p._boat == null and get_node("/root/Errands").mates.coast(p.global_position) > SHORE \
		and not Fleet.yours(get_tree()).any(func(b: Node3D) -> bool: return b.global_position.distance_to(p.global_position) < 150.0)
	_swum = _swum + seconds if lost else 0.0
	if _swum > CALL_AFTER and boats("rescue").is_empty():
		_swum = 0.0
		rescue(p)


## Out of sight a fisher of the nearest island that has a boat turns their bow to you. null = there is nobody left who could.
func rescue(p: Node3D) -> Node3D:
	var i := Fleet.lender(p, p.global_position)
	var at := Vector2(p.global_position.x, p.global_position.z)
	var from := Sight.off_stage(p, at, 240.0, 1500.0)
	if i < 0 or from == Vector2.INF:
		return null
	_gen().order.BoatLost(i, true)  # (out of the island's boats for as long as she is here)
	var b := Fleet.make(get_tree(), "boat", "boat_player", "Ferry")
	b.ferry = "rescue"
	b.set_meta("of", i)
	b.global_position = Vector3(from.x, b.global_position.y, from.y)
	b.rotation.y = atan2(-(at - from).x, -(at - from).y)
	b.reset_physics_interpolation()
	b.put_at_helm(Fleet.sailor(get_tree(), str(_gen().world.islands[i].name), b.global_position))
	b.set_meta("to_you", true)
	get_node("/root/SaveGame").say(tr("A sail! Somebody has seen you."))
	return b


func _tend(b: Node3D, p: Node3D, seconds: float) -> void:
	if b.sinking >= 0.0:
		return
	if not is_instance_valid(b.hand) and not b.moored:  # (whoever sailed her is dead or gone: she is anyone's)
		if b.ferry == "launched":  # (her owners' books had her already: they have lost her)
			var whose := str(b.get_meta("whose", ""))
			var order: Object = _gen().order
			if whose.begins_with("unit"):
				order.UnitShipLost(int(whose), true)
			elif whose.begins_with("crew"):
				order.Shipwreck(int(whose), get_node("/root/World").clock.minutes)
			else:
				order.BoatLost(int(b.get_meta("of", 0)), b.ship_class == "boat")
		b.ferry = ""
		return
	if b.has_meta("to_you"):
		if p._boat == b:
			b.set_meta("taking", float(b.get_meta("taking", 0.0)) + seconds)
			if float(b.get_meta("taking")) < 20.0 and get_parent().gangway.coming.values().any(func(c: Dictionary) -> bool: return c.boat == b):
				return  # (your people are still climbing in)
			b.holding_off = false
			b.remove_meta("to_you")
			b._under_helm(b.hand)
			b.hand.say_line(tr("Got you. Hold on to something, I'll put you ashore."), 5.0)
			return
		if not p.swimming and p.is_on_floor() or p._boat != null or p.global_position.distance_to(b.global_position) > 1800.0:
			b.set_meta("quiet", float(b.get_meta("quiet", 0.0)) + seconds)
			if float(b.get_meta("quiet")) > 6.0:
				_home(b)
			return
		b.set_meta("quiet", 0.0)
		var to := Vector2(p.global_position.x - b.global_position.x, p.global_position.z - b.global_position.z)
		if to.length() < b.reach() - 1.5:
			b._route = PackedVector2Array()
			b.holding_off = true
			if not b.has_meta("hailed"):
				b.set_meta("hailed", true)
				b.hand.say_line(tr("Give me your hand! Up you come!"), 6.0)
		else:
			b.holding_off = false
			b._route = PackedVector2Array([Vector2(p.global_position.x, p.global_position.z)])
		return
	if b.ferry == "out" and get_parent().gangway.coming.values().any(func(c: Dictionary) -> bool: return c.boat == b):
		b.set_meta("quiet", 0.0)  # (they are on their way down to her)
		return
	if b.moored and p._boat != b:  # she has landed whom she had to land
		var stood := float(b.get_meta("quiet", 0.0)) + seconds
		b.set_meta("quiet", stood)
		if stood > 9.0:
			_home(b)


## Tied up at the dock (boat.gd _step_ashore).
func in_port(b: Node3D, who: Variant) -> void:
	var p := _player()
	b.hand = who if is_instance_valid(who) else null
	b.set_meta("quiet", 0.0)
	match str(b.ferry):
		"rescue":
			if p._boat == b:
				if is_instance_valid(who):
					who.say_line(tr("There. Dry land. Any dock lends a boat to whoever has lost theirs."), 7.0)
				p._toggle_boat()
			var k := 1
			for r: Array in b.souls.duplicate():
				if is_instance_valid(r[0]) and r[0] != who:
					b._off(r[0], b._nearest_dock(), k)
					k += 1
		"home":  # the hand you hired is back
			if is_instance_valid(who):
				var row: Dictionary = {}
				for v: Dictionary in p.voyages:
					if v.who == String(who.name):
						row = v
				b.hand = null
				b._off(who, b._nearest_dock(), 0)
				who.aboard = false
				who.island = who.home_island if who.home_island != "" else who.island
				if not row.is_empty():
					row.back = true


## Her business is done: out to sea, and back into the island's boats once she is out of sight.
func _home(b: Node3D) -> void:
	if b.has_meta("leaving"):
		return
	b.set_meta("leaving", true)
	b.remove_meta("to_you")
	var here := Vector2(b.global_position.x, b.global_position.z)
	if not is_instance_valid(b.hand):  # (nobody aboard: she lies there until you look away)
		if Sight.watched(b, b.global_position):
			b.remove_meta("leaving")
			return
		_booked(b, null)
		b.remove_from_group("boat")
		b.queue_free()
		return
	var out := Sight.off_stage(b, here, 260.0, 1800.0)
	if out == Vector2.INF:
		out = here + here.normalized() * 900.0
	b.sail_away(out, _booked.bind(b, b.hand))


func _booked(b: Node3D, who: Variant) -> void:
	var gen := _gen()
	if gen and gen.get("order"):
		gen.order.BoatGained(int(b.get_meta("of", 0)), true)
	b.souls = []
	if is_instance_valid(who):
		go_ashore_unseen(who)


## Somebody whose boat has left your sight is home again by the clock.
func go_ashore_unseen(who: Node3D) -> void:
	var gen := _gen()
	var row: int = who.get_meta("row", -1)
	who.remove_meta("on_ship")
	if row >= 0 and gen and gen._bg.get(row) == who and not gen.population.Busy:
		gen._despawn(row)
	elif row < 0 and str(who.name).begins_with("Deckhand"):
		who.queue_free()
	else:
		who.set_physics_process(false)
		who.visible = false
		who.global_position = who._home + Vector3.UP * 0.3


## A new ship off the slip, for a crew, a unit or the island (the books have her already): her people sail her out of sight.
func launched(cls: String, whose: String, at: Transform3D, i: int) -> void:
	if not Transit.shown():
		return
	var kind := "boat" if cls == "dinghy" else cls
	var b := Fleet.make(get_tree(), kind, "boat_player" if kind == "boat" else ("marine_" if whose.begins_with("unit") else "pirate_") + kind, "Ferry")
	b.ferry = "launched"
	b.set_meta("whose", whose)
	b.set_meta("of", i)
	b.global_transform = Transform3D(at.basis, Vector3(at.origin.x, b.global_position.y, at.origin.z))
	b.reset_physics_interpolation()
	b.set_meta("leaving", true)
	var who := Fleet.sailor(get_tree(), str(_gen().world.islands[i].name), b.global_position)
	b.put_at_helm(who)
	var here := Vector2(at.origin.x, at.origin.z)
	var out := Sight.off_stage(b, here, 300.0, 1800.0)
	b.sail_away(out if out != Vector2.INF else here + here.normalized() * 900.0, func() -> void:
		if is_instance_valid(who):
			go_ashore_unseen(who))


# ---------------------------------------------------------------- the hand you hired to sail your cargo

## They go down to the dock, a boat of the island is there (or comes), and off they sail with it. Unseen, it simply happened.
func send_off(npc: Node3D, dock: Node3D, i: int) -> void:
	if not Transit.shown() or dock == null or i < 0:
		npc.join_crew()
		return
	var h: Dictionary = _gen().order.Haven(i)
	if float(h.get("fishers", 0.0)) < 1.0:
		npc.join_crew.call_deferred()
		return
	_gen().order.BoatLost(i, true)
	var b := Fleet.make(get_tree(), "boat", "boat_player", "Ferry")
	b.ferry = "out"
	b.set_meta("of", i)
	var berth := (dock.get_meta("to") as Vector3) + ((dock.get_meta("to") as Vector3) - (dock.get_meta("from") as Vector3)).cross(Vector3.UP).normalized() * 5.0
	b.global_position = Vector3(berth.x, b.global_position.y, berth.z)
	var gone := Sight.watched(b, dock.get_meta("to"))
	var at := Fleet.berth_at(b, dock)
	b.moor_at(at.pos, at.to_sea)
	b.reset_physics_interpolation()
	if gone:
		Fleet.bring(_player(), b, dock, str(_gen().world.islands[i].name))
	npc.set_meta("sails", b)
	get_parent().gangway.coming[npc] = {"boat": b, "since": 0.0,
		"then": _off_they_go.bind(npc, b), "fail": func() -> void:
			if is_instance_valid(npc):
				npc.join_crew()  # (lost to sight on the way down: they found another passage)
			if is_instance_valid(b):
				_home(b)}


func _off_they_go(npc: Node3D, b: Node3D) -> void:
	npc.aboard = true
	npc.visible = true
	for r: Array in b.souls.duplicate():  # (whoever brought her goes ashore)
		if is_instance_valid(r[0]) and r[0] != npc:
			b._off(r[0], b._nearest_dock(), 0)
	npc.set_meta("on_ship", true)
	npc.set_physics_process(false)
	b.souls.append([npc, npc.get_meta("deck_at", b.deck.helm), b.deck.helm])
	b.hand = npc
	b.set_meta("leaving", true)
	var here := Vector2(b.global_position.x, b.global_position.z)
	var out := Sight.off_stage(b, here, 260.0, 1800.0)
	if out == Vector2.INF:
		out = here + here.normalized() * 900.0
	b.sail_away(out, func() -> void:
		_gen().order.BoatGained(int(b.get_meta("of", 0)), true)
		b.souls = []
		if is_instance_valid(npc):
			npc.remove_meta("on_ship")
			npc.join_crew())


## Back from it: their boat comes in from the sea if you could see the dock; else they are simply home again.
func come_home(npc: Node3D, dock: Node3D, i: int) -> void:
	var p := _player()
	if dock == null or i < 0 or not Transit.shown() or p.global_position.distance_to(dock.get_meta("to")) > 700.0:
		var there: Vector3 = (dock.get_meta("from") as Vector3) + Vector3.UP * 0.3 if dock else npc._home + Vector3.UP * 0.3
		npc._set_aboard(false)
		if not Sight.watched(npc, there, 1.5, 90.0):
			npc.global_position = there
		return
	var end: Vector3 = dock.get_meta("to")
	var from := Sight.off_stage(p, Vector2(end.x, end.z), 200.0, 1500.0)
	if from == Vector2.INF:
		npc._set_aboard(false)
		return
	_gen().order.BoatLost(i, true)
	var b := Fleet.make(get_tree(), "boat", "boat_player", "Ferry")
	b.ferry = "home"
	b.set_meta("of", i)
	b.global_position = Vector3(from.x, b.global_position.y, from.y)
	b.reset_physics_interpolation()
	npc.remove_meta("sails")
	npc.visible = true
	npc.ensure_model()
	b.put_at_helm(npc, dock)
