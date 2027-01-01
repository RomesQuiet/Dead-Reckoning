extends Node3D
## A merchant ship you can see (ADR-001): the view of a shipment at sea (world_gen.gd `shipments`). It isn't driven
## by physics: it sits where its voyage is at this game minute (shore to shore, nudged off any land on the way).
## Board it from your boat (E) to rob it: src/view/errands.gd board_ship().

const WATER_Y := -0.3
const ShipModel := preload("res://src/view/ship_model.gd")
const HeadTag := preload("res://src/view/head_tag.gd")
var _tag: Node3D
const Market := preload("res://src/sim/market.gd")
var ship: Dictionary = {}  ## the shipment: {id, from, to, good, amount, depart, arrive, fx, fz, tx, tz, robbed}
const HULL := 60.0
const STRIKE := 0.4  ## share of hull at which they strike their colours (surrender: board without a fight)
var hull := HULL
var max_hull := HULL  ## traffic ships are weaker or tougher by their size (traffic_merchant.gd)
var _attacked := false  ## the crime is counted once per ship
const Helm := preload("res://src/sim/helm.gd")
var _helm := Helm.new()
var _held_at := -1.0  ## game minute it stopped (grappled or struck): the voyage resumes later


var port := {}  ## in harbour, her voyage done: {at, dir, island, since} ({} = at sea)


## Arrived: to her berth, and there she lies, empty.
func tie_up(at: Vector2, dir: Vector2, island: String) -> void:
	port = {"at": at, "dir": dir, "island": island, "since": get_node("/root/World").clock.minutes}
	ship = ship.duplicate()
	ship.amount = 0.0


## The next cargo is aboard: out she goes.
func cast_off(next: Dictionary) -> void:
	port = {}
	ship = next
	_attacked = false


func _ready() -> void:
	hull = max_hull * clampf(float(ship.get("hull", 1.0)), 0.05, 1.0)  # (as she was when you saw her last)
	add_to_group("hull")
	add_to_group("boardable")
	for part: Array in [[Vector3(2.6, 1.2, 7.5), Vector3(0, 0.3, 0), "#7a5230"], [Vector3(0.2, 6.5, 0.2), Vector3(0, 3.8, 0), "#5c3a1e"],
			[Vector3(0.1, 4.0, 3.6), Vector3(0, 4.2, 0.3), "#e8dcc0"], [Vector3(1.8, 0.8, 2.2), Vector3(0, 1.2, -1.8), "#a0703c"]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		mi.mesh = box
		mi.position = part[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(part[2])
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		mi.material_override = mat
		mi.visibility_range_end = 1500.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	preload("res://src/view/assets.gd").dress(self, "ship_merchant", hash(name))  # a real ship model if a pack gives one
	var solid := StaticBody3D.new()  # her sides: you can climb them and stand on her
	solid.name = "Solid"
	solid.collision_layer = 4  # (the boats' layer: walkers and climbers meet her, boats don't ram into her)
	var side := CollisionShape3D.new()
	var beam := BoxShape3D.new()
	beam.size = Vector3(7.0, 4.0, 24.0)  # a 28 m merchant: 7 m beam
	side.shape = beam
	side.position.y = 1.0
	solid.add_child(side)
	add_child(solid)
	ShipModel.fit(side, self)
	_tag = HeadTag.on(self, 250.0)
	_place()


func _physics_process(delta: float) -> void:
	_place(delta)
	_guard_left -= delta
	if _guard_left <= 0.0:
		_guard_left = 1.0
		_defend()


const GUNS := 2  ## a trader's small guns, for those who come too near
const KEEPS_OFF := 75.0
var _guard_left := 1.0
var _loaded_at := 0
var _shot_by_you := false


## Pirates bearing down on her, or you with your guns: a bold captain shoots back, as long as she has not struck.
func _defend() -> void:
	if surrendered() or not port.is_empty() or ship.robbed or Time.get_ticks_msec() < _loaded_at or posmod(hash([str(ship.get("id", name)), "bold"]), 100) >= 55:
		return
	var at: Node3D = null
	for s: Node3D in get_tree().get_nodes_in_group("pirate_ship") + get_tree().get_nodes_in_group("order_ship"):
		if s.global_position.distance_to(global_position) < KEEPS_OFF and not (s.has_method("disabled") and s.disabled()) and not s.is_queued_for_deletion() and (s.is_in_group("pirate_ship") or s.entry.kind == "pirate" and not s.entry.get("corsair", false)):
			at = s
	var p := get_node("/root/Errands")._player() as Node3D
	if at == null and _shot_by_you and p and p._boat and p._boat.global_position.distance_to(global_position) < KEEPS_OFF:
		at = p._boat
	if at == null:
		return
	_loaded_at = Time.get_ticks_msec() + 7000
	get_node("/root/Naval").fire(self, at, 7, false, GUNS)


## Where the voyage is now. Over land (a straight route can cross an island)? Pushed out to that island's shore.
func _place(delta := 0.0) -> void:
	if _held_at >= 0.0 and _helm.speed >= 0.0:
		_helm.resume(0.0)  # held: she stays where she stopped
		_say_tag()
		return
	if not port.is_empty():
		_helm.follow(self, port.at, port.dir, hit_radius(), delta)
		global_position.y = WATER_Y
		get_node("/root/Naval").give_way(self, delta)
		_say_tag()
		return
	var now: float = get_node("/root/World").clock.minutes
	var t := clampf((now - float(ship.depart)) / maxf(float(ship.arrive) - float(ship.depart), 1.0), 0.0, 1.0)
	var a := Vector2(ship.fx, ship.fz)
	var b := Vector2(ship.tx, ship.tz)
	var p: Vector2 = a.lerp(b, t)
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.terrain and gen.terrain.terrain.height(p.x, p.y) > -1.0:
		for isl: Dictionary in gen.world.islands:
			var c := Vector2(isl.pos[0], isl.pos[1])
			if p.distance_to(c) < float(isl.radius) + 60.0:
				p = c + (p - c).normalized() * (float(isl.radius) + 60.0)
	_helm.follow(self, p, (b - a).normalized(), hit_radius(), delta)
	global_position.y = WATER_Y
	get_node("/root/Naval").give_way(self, delta)
	_say_tag()


func _say_tag() -> void:
	if not port.is_empty():
		_tag.say("", hull / max_hull, 1)
		return
	if float(ship.amount) < 1.0:
		_tag.say(tr("STRUCK") if surrendered() else tr("In ballast"), hull / max_hull, 1)
		return
	_tag.say("%d %s%s" % [int(ship.amount), ship.good, "  " + tr("STRUCK") if surrendered() else ""], hull / max_hull, 1)


# ---------------------------------------------------------------- ADR-002: fights

func hit_radius() -> float:
	return 12.5  # a 28 m merchant brig (real size, 2026-12-06)


## Its speed over the sea (m per real second: 1 game minute each), for gunners to lead it. Zero while held.
func lead() -> Vector3:
	return Vector3.ZERO if _held_at >= 0.0 else _helm.way(self)


func hit(damage: int, by_player: bool) -> void:
	if by_player:
		_shot_by_you = true
		on_boarded()  # firing on a lawful ship is the same crime as boarding it
	hull -= damage
	ship.hull = maxf(hull, 0.0) / max_hull
	if by_player:
		preload("res://src/view/ship_temper.gd").shout(self, "crippled" if surrendered() else "hurt", 6.0)
	if hull <= 0.0:
		ship.robbed = true  # down with its cargo: it never arrives
		_lost_to_owner()
		var had := float(ship.amount)
		ship.amount = 0.0
		if by_player:
			var law: String = get_node("/root/Errands").law_of(_from_name())
			if law != "":
				get_node("/root/Errands")._player().change_reputation(law, get_node("/root/Naval").SINK_MERCHANT_REP)
		get_node("/root/SaveGame").say(tr("The %s ship sinks with its cargo.") % ship.good if had >= 1.0 else tr("The trader sinks."))
		if by_player:
			get_node("/root/Errands")._player().deed_of_note("sink")
		load("res://src/view/wreck.gd").sink(self, 0.0, {str(ship.good): had} if had > 0.0 else {})
		queue_free()
	elif surrendered() and _held_at < 0.0:
		hold_still(true)
		get_node("/root/SaveGame").say(tr("The %s ship strikes its colours! Board it (E): no fight.") % (ship.good if float(ship.amount) >= 1.0 else tr("trading")))


## What you did to her is known at home once her crew are back there, and by the shore that saw it.
func _remembered(kind: String) -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.get("wrongs") != null:
		gen.Wrongs.note(gen, _from_name(), {"kind": kind, "crew": -1, "name": "you", "good": str(ship.good), "from": _from_name(), "minutes": get_node("/root/World").clock.minutes + 720.0})


## One trader fewer for her home island (ADR-009): a yard must build the next one.
func _lost_to_owner() -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.get("order") == null:
		return
	for i in gen.world.islands.size():
		if gen.world.islands[i].get("id", "gen_%d" % i) == ship.from:
			gen.order.BoatLost(i, false)


func surrendered() -> bool:
	return hull <= max_hull * STRIKE


func can_board() -> bool:
	return not ship.robbed and port.is_empty()


## Boarding or firing on it: a crime against the law of its home island (once per ship).
func on_boarded() -> void:
	if _attacked:
		return
	_attacked = true
	var p: Node = get_node("/root/Errands")._player()
	var law: String = get_node("/root/Errands").law_of(_from_name())
	if law != "":
		p.change_reputation(law, get_node("/root/Errands").ROB_REP)  # the word starts at sea, where it happened


func _from_name() -> String:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return gen.ledger.get(ship.from, {}).get("name", "") if gen else ""


## Stops it (grappled, struck) or lets it sail on: the voyage takes as much longer as it was held.
func hold_still(on: bool) -> void:
	if on and _held_at < 0.0:
		_held_at = get_node("/root/World").clock.minutes
	elif not on and _held_at >= 0.0:
		var held: float = get_node("/root/World").clock.minutes - _held_at
		ship.depart = float(ship.depart) + held
		ship.arrive = float(ship.arrive) + held
		_held_at = -1.0


## Where its crew comes from (they're people of its home port), and whose side they're on (none: merchants).
func crew_home() -> String:
	return _from_name()


func crew_faction() -> String:
	return ""


## Every ship has someone in charge (ADR-005): the first of the crew who meets you on deck is its captain.
func arm_fighter(npc: Node, k: int) -> void:
	if k == 0:
		npc.display_name = tr("Captain %s") % String(npc.real_name)


func prize_value() -> float:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return float(ship.amount) * Market.price(gen.ledger.get(ship.from, {}), ship.good) if gen else 0.0


## Sailors on deck: more on a richer cargo (1-5).
func crew_size() -> int:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var value: float = float(ship.amount) * Market.price(gen.ledger.get(ship.from, {}), ship.good) if gen else 0.0
	return clampi(2 + int(value / 40000.0), 2, 5)  # (nobody sails a 28 m ship alone)


## The prize: the cargo into your hold (what fits; the rest goes overboard). The ship never arrives.
func give_up(p: Node3D) -> String:
	var hold: Node3D = get_node("/root/Naval").hold_of(p)  # (your own ship lies alongside: you stand on this one)
	var take := mini(int(ship.amount), hold.hold_free() if hold else 0)
	if hold:
		hold.cargo[ship.good] = int(hold.cargo.get(ship.good, 0)) + take
	ship.robbed = true
	var gen_ := get_tree().get_first_node_in_group("world_gen")
	if gen_:  # (what you have no room for goes over the side)
		gen_.order.Overboard(0, ship.good, float(ship.amount) - take)
	ship.amount = 0.0
	_lost_to_owner()
	_remembered("cargo")
	var gen := get_tree().get_first_node_in_group("world_gen")
	get_node("/root/Naval").abandon(self)
	for f: String in p.member_of:
		if gen and gen.politics.factions.has(f) and gen.politics.factions[f].kind == "pirates":
			p.change_reputation(f, get_node("/root/Errands").CREW_REP)  # your crew likes a good haul
	return tr("You took %d %s! (hold: %d free)") % [take, ship.good, hold.hold_free() if hold else 0]
