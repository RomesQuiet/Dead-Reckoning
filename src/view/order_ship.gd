extends Node3D
## One ship of the world order you can see (ADR-005; made by src/view/order_ships.gd): a pirate crew's or a Marine
## unit's. It sits where its course puts it at this game minute. Hostile ones (a pirate crew whose nature attacks,
## the Marines once they know your bounty) leave their course when you sail near and come for you with broadsides.
## Cripple it and board it (the crew fights on deck: at most data power.fighters_max at once, each with its share of
## the crew's power, the captain first and strongest); sink it and it's gone. Either way the order hears of it.

const Order := preload("res://src/sim/order.gd")
const ShipModel := preload("res://src/view/ship_model.gd")
const HeadTag := preload("res://src/view/head_tag.gd")
const Progression := preload("res://src/sim/progression.gd")
var _tag: Node3D
const Combat := preload("res://src/sim/combat.gd")
const OrderShips := preload("res://src/view/order_ships.gd")
const WATER_Y := -0.3
const ENGAGE := 320.0  ## a hostile ship comes for you within this
const LOSE := 900.0  ## and gives up beyond this
const FIRE_RANGE := 60.0
const FIRE_EVERY := 4.0
const DISABLED := 0.3
const CHASE_SPEED := 9.0
const Helm := preload("res://src/sim/helm.gd")
var _helm := Helm.new()

var key := ""
var entry: Dictionary = {}
var plan: Dictionary = {}
var hull := 100.0
var max_hull := 100.0
var _cls: Dictionary = {}
var _engaged := false
var _still := false
var _fire_left := 2.0
var _hit_r := 8.0
var _beaten := false
var _you_shot := false
var _unit_shot := false  ## your unit's guns were in this fight


func _ready() -> void:
	add_to_group("order_ship")
	add_to_group("hull")
	add_to_group("boardable")
	var cls_id: String = entry.ship
	_cls = Order.ship(cls_id)
	max_hull = float(_cls.hull)
	hull = max_hull
	var length := float(_cls.length)
	_hit_r = maxf(length * 0.45, 4.0)
	var slot := ("pirate_" if entry.kind == "pirate" else "marine_") + cls_id
	var ships := int(entry.get("ships", 1))
	hull = max_hull * maxf(float(entry.get("hull", 1.0)), 0.35)  # (as she is in the books; not a wreck you could board for nothing)
	for k in ships:  # an admiral's fleet: the flagship in front, the others in a V behind, each a ship of her own (escort.gd)
		var holder: Node3D = Node3D.new() if k == 0 else load("res://src/view/escort.gd").new()
		holder.name = "Hull%d" % k
		add_child(holder)
		if k > 0:
			var row := (k + 1) / 2
			holder.position = Vector3((1 if k % 2 == 1 else -1) * row * 45.0, 0, row * 70.0)
		var model := preload("res://src/view/assets.gd").dress(holder, slot if k == 0 else (("marine_" + String(entry.get("escort", "warship"))) if entry.kind == "marine" else slot), hash([key, k]))
		if model == null:
			_box(holder, Vector3(length * 0.28, 2.0, length), Vector3(0, 0.6, 0), "#2a2a2a" if entry.kind == "pirate" else "#e8e8f0")
		if k > 0:
			holder.flagship = self
			holder.rig_up(Order.ship(String(entry.get("escort", "warship"))) if entry.kind == "marine" and String(entry.get("escort", "")) != "" else _cls)
	var body := StaticBody3D.new()  # solid: your boat crashes into it
	body.collision_layer = 1
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(length * 0.25, 2.2), 4.0, length * 0.85)
	shape.shape = box
	shape.position = Vector3(0, 0.5, 0)
	body.add_child(shape)
	ShipModel.fit(shape, self)
	_tag = HeadTag.on(self, 400.0)
	_place(true)


func _box(parent: Node3D, size: Vector3, at: Vector3, color: String) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = at
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mi.material_override = m
	parent.add_child(mi)


## Kept drawn while it matters: chasing you, held, or being boarded.
func busy() -> bool:
	return _engaged or _still or _foe != null or disabled() or get_node("/root/Naval").boarding(self)


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player")


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


## Does this ship want a fight with you? Pirates by their nature (not your own crew, not your ruler's flag);
## the Marines once your bounty is known in these waters (and never if you're one of them).
func hostile() -> bool:
	var p := _player()
	if p == null or _beaten:
		return false
	if float(p.bribed.get(key, 0.0)) > get_node("/root/World").clock.minutes:
		return false  # paid to leave you be
	if entry.kind == "pirate":
		if int(entry.id) == int(p.pirate_crew) or (entry.faction != "" and entry.faction in p.member_of):
			return false
	quarrel = Quarrel.sea(_facts(p))
	return not quarrel.is_empty()


const Quarrel := preload("res://src/sim/quarrel.gd")
const HAILING := 130.0  ## metres across which captains shout at each other
var quarrel := {}  ## why they are after you: {why, grace, terms} (src/sim/quarrel.gd)


## What they can see of you from there, and what has been heard of you in these waters.
func _facts(p: Node3D) -> Dictionary:
	var boat: Node3D = p._boat if p._boat else null
	var f := {"kind": entry.kind, "nature": str(entry.get("nature", "")), "guns": int(_cls.guns), "your_guns": int(Order.ship(str(p.ship_class)).get("guns", 4)), "marine": "navy" in p.member_of, "shot": _you_shot,
		"flag": bool(p.flag_up), "toll": int(Order.bribe(float(entry.power)) * 0.25), "corsair": false, "outlaw": false, "price": 0.0}
	if boat and boat.get("cargo") is Dictionary:
		f.load = boat.cargo.values().reduce(func(a: int, b: Variant) -> int: return a + int(b), 0)
	var gen := _gen()
	if gen == null:
		return f
	var isl: String = gen.island_near(global_position)
	if entry.kind == "pirate":
		var i: int = gen.island_index(isl)
		f.their_waters = i >= 0 and (int(entry.get("home", -1)) == i or (str(entry.faction) != "" and gen.ledger.get(gen.world.islands[i].get("id", "gen_%d" % i), {}).get("control", "") == entry.faction))
		return f
	var known: Dictionary = gen.known_at(isl)
	f.price = float(known.bounty.get("navy", 0.0))
	f.least = float(gen.faction_config.patrol.bounty)
	f.corsair = p.corsair and "corsair" in known.members  # they have heard you hold a letter
	f.outlaw = int(p.pirate_crew) >= 0 and not gen.order.CrewInfo(int(p.pirate_crew)).get("corsair", false) or p.flag_up and "own_flag" in known.members  # ADR-007: a flag they've heard of
	return f


## They have said what they want and wait for your answer.
func waiting() -> bool:
	return _engaged and not fighting() and not quarrel.get("terms", []).is_empty()


## The talking is over.
func fighting() -> bool:
	return _engaged and (_you_shot or _warned > maxf(float(quarrel.get("grace", 0.0)), float(ShipTemper.get_(self, "warns", 0.0))))


## What they want, shouted across once you can hear it.
func _say_why(p: Node3D) -> void:
	if _said_why or quarrel.is_empty():
		return
	_said_why = true
	set_meta("nature_known", true)
	var lines: Array = Quarrel.cfg().sea[quarrel.why].lines
	var n := 0
	for t: Array in quarrel.terms:
		n = maxi(n, int(t[1]))
	preload("res://src/view/speech.gd").over(self, str(lines[posmod(hash(key), lines.size())]).replace("{n}", str(n)).replace("{who}", str(entry.get("captain", {}).get("title", "the Marines"))), float(hit_radius()) * 0.6 + 4.0, 7.0)
	if not quarrel.terms.is_empty():
		get_node("/root/SaveGame").say(tr("They want something: answer them (E), get away, or fight."))


var _said_why := false


const ShipTemper := preload("res://src/view/ship_temper.gd")
var _warned := 0.0  ## seconds since they first called to you in this quarrel
var _had_enough := false  ## they broke off: no more of it from them


var _title_left := 0.0
var _foe: Node3D  ## another ship they are fighting: Marines and pirates in the same waters (2026-12-26)
var _foe_left := 0.0
var _boarding_left := 45.0  ## seconds they try to get alongside a crippled foe


## Marines and pirates who sight each other near you fight it out, unless one of them is paid, licensed or far too weak.
func _look_for_foe() -> void:
	_foe = null
	if entry.kind != "marine" or entry.get("corrupt", false) or entry.mode in ["base", "fortress", "hq"] or disabled():
		return
	for o: Node3D in get_tree().get_nodes_in_group("order_ship"):
		if o == self or o.entry.kind != "pirate" or o.entry.get("corsair", false) or o.disabled() or o._still or o.engaged() or o.is_queued_for_deletion():
			continue
		if o.global_position.distance_to(global_position) < ENGAGE * 1.3 and float(entry.power) > float(o.entry.power) * 0.25:
			_foe = o
			o._foe = self
			return


## One of the two in that fight: round each other, broadsides, until one strikes, sinks or gets away.
func _quarrel(delta: float) -> bool:
	var f: Variant = _foe
	if is_instance_valid(f) and not f.is_queued_for_deletion() and f.disabled() and not f._beaten and _boarding_left > 0.0:  # she lies still: alongside, and over her rail (ship_life.gd)
		_boarding_left -= delta
		if f.global_position.distance_to(global_position) > 32.0:
			get_node("/root/Naval").sail_at(self, f.global_position, CHASE_SPEED * float(_cls.speed) * 0.7, 12.0, _hit_r, delta)
		global_position.y = WATER_Y
		return true
	if not is_instance_valid(f) or f.is_queued_for_deletion() or f.disabled() or f._beaten or f.global_position.distance_to(global_position) > LOSE:
		_foe = null
		_boarding_left = 45.0
		return false
	if entry.kind == "pirate" and hull < max_hull * float(ShipTemper.get_(self, "flees", 0.2)):
		var away: Vector3 = (global_position - f.global_position).normalized()
		get_node("/root/Naval").sail_at(self, global_position + away * 400.0, CHASE_SPEED * float(_cls.speed) * 1.1, 10.0, _hit_r, delta)
	elif get_node("/root/Naval").sail_at(self, f.global_position, CHASE_SPEED * float(_cls.speed), FIRE_RANGE, _hit_r, delta):
		_fire_left -= delta
		if _fire_left <= 0.0 and int(_cls.guns) > 0:
			_fire_left = FIRE_EVERY * 1.4
			get_node("/root/Naval").fire(self, f, _gun_damage(), false, clampi(int(_cls.guns) / 6, 1, 4))
	global_position.y = WATER_Y
	return true


func _physics_process(delta: float) -> void:
	var p := _player()
	var boat: Node3D = p._boat if p else null
	_title_left -= delta / maxf(Engine.time_scale, 1.0)
	if _title_left <= 0.0:  # (4 times a second: a pirate's name asks the world order who's known here)
		_title_left = 0.25
		_tag.say(_title(), hull / max_hull, captain_level())
	if _still or disabled():
		return
	_escort(p, delta)
	if boat and hostile():
		var d := boat.global_position.distance_to(global_position)
		var keen := 2.2 if entry.kind == "marine" else 1.0  # (the Marines come from further off for a wanted captain, and hold on longer: no patrol ship out of nowhere any more)
		if d < ENGAGE * keen and not _had_enough and (_engaged or _you_shot or get_node("/root/Naval").may_engage(self)):
			if not _engaged:
				_warned = 0.0
				_said_why = false
			_engaged = true
		elif d > LOSE * keen:
			_engaged = false
	elif _engaged:
		_engaged = false
	if not _engaged:
		_foe_left -= delta / maxf(Engine.time_scale, 1.0)
		if _foe_left <= 0.0:
			_foe_left = 2.0
			if _foe == null:
				_look_for_foe()
		if _foe != null and _quarrel(delta):
			return
		_place(false)
		if boat and not _had_enough and boat.global_position.distance_to(global_position) < 90.0:
			ShipTemper.shout(self, "pass", 240.0)  # (sailing by: a word across the water)
		return
	# Each captain fights in their own way: how close, how fast, and when it is enough (data/ship_tempers.json).
	if boat.global_position.distance_to(global_position) < HAILING:  # (the time to answer runs from when you can hear each other)
		_warned += delta
		_say_why(p)
	if fighting():
		ShipTemper.shout(self, "engage", 60.0)
	var left := hull / max_hull
	if left < float(ShipTemper.get_(self, "flees", 0.0)) and not disabled():
		_had_enough = true
		_engaged = false
		ShipTemper.shout(self, "flee", 30.0)
		return
	var beaten_you: bool = boat.get("hull") != null and float(boat.hull) < 0.25 * float(boat.stats.hull)
	if beaten_you and ShipTemper.get_(self, "spares", false):
		_had_enough = true
		_engaged = false
		ShipTemper.shout(self, "you_low", 30.0)
		return
	var likes := FIRE_RANGE * float(ShipTemper.get_(self, "range", 0.8)) / 0.8
	if _dry:  # (out of shot: they come alongside and over your rail)
		likes = 6.0
	var bears: bool = get_node("/root/Naval").sail_at(self, boat.global_position, CHASE_SPEED * float(_cls.speed), likes, _hit_r, delta)
	global_position.y = WATER_Y
	_fire_left -= delta
	_ready_left = maxf(_ready_left - delta, 0.0)
	if not bears or _dry or int(_cls.guns) <= 0 or not fighting():
		_primed = false  # (you got out of the way of her guns: they have to lay them anew)
	elif not _primed and _fire_left <= WARNING:
		_primed = true
		_ready_left = WARNING
		_run_out(boat)
		ShipTemper.shout(self, "you_low" if beaten_you else "fire", 14.0)
	elif _primed and _ready_left <= 0.0 and _fire_left <= 0.0:
		_primed = false
		_fire_left = FIRE_EVERY * float(ShipTemper.get_(self, "every", 1.0)) * Combat.ease_at(Progression.level_for(p.xp))
		var guns := clampi(int(_cls.guns) / 4, 1, 6)
		# whoever means to come over your rail cuts your sails first
		var chain: bool = float(ShipTemper.get_(self, "boards", 4.0)) < 4.0 and get_node("/root/Naval").rigging(boat) == 1.0 and boat.global_position.distance_to(global_position) > 40.0 and randf() < 0.35
		_dry = not get_node("/root/Naval").fire(self, boat, _gun_damage(), false, mini(guns, 2) if chain else guns, "chain" if chain else ("grape" if _sweeps(boat) else "round"))


## Whoever means to come over your rail sweeps the deck first, close in, if there are people on it (never at somebody new to this).
func _sweeps(boat: Node3D) -> bool:
	var p := _player()
	return float(ShipTemper.get_(self, "boards", 4.0)) < 4.0 and boat.global_position.distance_to(global_position) < 55.0 and Combat.ease_at(Progression.level_for(p.xp)) <= 1.0 and p.hands() > 2 and randf() < 0.3


## Your own unit sailing with you shoots at whatever pirate is coming for you.
func _escort(p: Node3D, delta: float) -> void:
	if p == null or not entry.get("player", false) or p.marine_order != "escort":
		return
	_fire_left -= delta
	if _fire_left > 0.0 or int(_cls.guns) <= 0:
		return
	for other: Node3D in get_tree().get_nodes_in_group("order_ship"):
		if other != self and other.entry.kind == "pirate" and other.engaged() and global_position.distance_to(other.global_position) < FIRE_RANGE * 2.0:
			_fire_left = FIRE_EVERY
			other._unit_shot = true
			get_node("/root/Naval").fire(self, other, _gun_damage(), false, clampi(int(_cls.guns) / 4, 1, 6))
			return


var _dry := false  ## her shot locker is empty
const WARNING := 1.3  ## seconds between her guns being run out and the first shot: time to turn away or put your bow to her
var _primed := false
var _ready_left := 0.0


## The gun ports open and the matches glow along the side that is turned to you: a broadside is coming.
func _run_out(boat: Node3D) -> void:
	var side := signf((boat.global_position - global_position).dot(global_basis.x))
	var many := clampi(int(_cls.guns) / 4, 1, 6)
	for k in many:
		preload("res://src/view/glint.gd").at(self, preload("res://src/view/glint.gd").RED, Vector3(side * _hit_r * 0.32, 1.9, (k - (many - 1) / 2.0) * _hit_r * 1.2 / many), WARNING)
	Sfx.play(self, "creak", 8.0)
	var gen := _gen()
	if gen and gen.has_node("ShipLife"):
		gen.get_node("ShipLife").to_the_guns(self, boat.global_position, many)


const Sfx := preload("res://src/view/sfx.gd")


func engaged() -> bool:
	return _engaged


## Stops coming for you (paid off).
func stand_down() -> void:
	_engaged = false
	_you_shot = false


func _gun_damage() -> int:
	return int(clampf(6.0 + float(entry.power) * 0.02, 6.0, 40.0))


func _title() -> String:
	var share := "  " + tr("DISABLED") if disabled() else ""
	if entry.kind == "marine":
		var doing := tr("Patrolling") if entry.mode in ["patrol", "hunt", "war", "voyage"] else tr("In port")
		return "%s\n%s%s" % [tr("Marine ship"), doing, share]
	var gen := _gen()
	var i: int = gen.island_index(gen.island_near(global_position)) if gen else -1
	var known: bool = i >= 0 and gen.order.BoardShows(int(entry.id), i, get_node("/root/World").clock.minutes)
	return ("%s\n%s" % [String(entry.name).capitalize(), entry.captain.get("title", "")] if known else tr("Pirate ship")) + share


## Where its course puts it now (snaps into place when it isn't near you, glides when it is).
func _place(snap: bool) -> void:
	var at: Dictionary = OrderShips.place(plan, get_node("/root/World").clock.minutes)
	if snap:
		_helm.speed = -1.0
	elif has_meta("way"):  # back from a chase: on from how she goes now
		_helm.resume((get_meta("way") as Vector3).length())
		remove_meta("way")
	var to: Vector2 = at.pos
	var here := Vector2(global_position.x, global_position.z)
	if not snap and here.distance_to(to) < Helm.LOST and (here.distance_to(to) > 60.0 or _gen().router != null and not _gen().router.is_sea(here.move_toward(to, _hit_r + 15.0))):  # a way off her course: not through a headland
		var way := _clear_way(Vector3(to.x - here.x, 0.0, to.y - here.y).normalized())
		to = here + Vector2(way.x, way.z) * minf(here.distance_to(to), 90.0)
	_helm.follow(self, to, at.dir, _hit_r, get_physics_process_delta_time())
	global_position.y = WATER_Y
	get_node("/root/Naval").give_way(self, get_physics_process_delta_time())


func _clear_way(want: Vector3) -> Vector3:
	var gen := _gen()
	if gen == null or gen.router == null:
		return want
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var dir := want.rotated(Vector3.UP, turn)
		var ahead := global_position + dir * (_hit_r + 25.0)
		if gen.router.is_sea(Vector2(ahead.x, ahead.z)):
			return dir
	return -want


func lead() -> Vector3:
	return get_meta("way", Vector3.ZERO) if _engaged or _foe != null else (Vector3.ZERO if _still or disabled() else _helm.way(self))


func hit_radius() -> float:
	return _hit_r


func hit(damage: int, by_player: bool) -> void:
	hull -= damage
	var was_after_you := hostile()
	_you_shot = _you_shot or by_player
	if by_player:
		_had_enough = false
		ShipTemper.shout(self, "crippled" if disabled() else "hurt", 6.0)
	if by_player and _player():
		_player().bribed.erase(key)  # shoot at them and the deal is off
	if by_player and not _beaten:
		_engaged = was_after_you or entry.kind == "pirate"  # you started it: pirates fight back whatever their nature
		if entry.kind == "marine" and not _engaged:
			_engaged = true
			quarrel = Quarrel.sea({"kind": "marine", "shot": true})  # shooting at the Marines makes them fight
			var p := _player()
			if p:
				p.change_reputation("navy", -10.0)
	if hull <= 0.0:
		_sunk(by_player)
	elif disabled() and by_player:
		get_node("/root/SaveGame").say(tr("The ship is crippled. Board it (E)!"))


## One of her escorts was fired on: the whole fleet is.
func escort_hit(by_player: bool) -> void:
	hit(0, by_player)


func escort_lost(by_player: bool) -> void:
	entry.ships = maxi(int(entry.get("ships", 1)) - 1, 1)
	var gen := _gen()
	if gen and entry.kind == "marine":
		gen.order.UnitShipLost(int(entry.id), true)
	if by_player:
		get_node("/root/SaveGame").say(tr("You sank one of the fleet!"))


## Out of sight: how she is goes into the books (a real crew mends her with real timber).
func _exit_tree() -> void:
	var gen := _gen()
	if gen and gen.get("order") != null and not _beaten and hull > 0.0 and hull < max_hull * 0.98 and is_queued_for_deletion():
		gen.order.ShipHurt(entry.kind == "marine", int(entry.id), hull / max_hull)


func _sunk(by_player: bool) -> void:
	var gen := _gen()
	var p := _player()
	var hold: Dictionary = gen.order.TakeHold(int(entry.id)) if gen and gen.get("order") and entry.kind == "pirate" else {}  # (what was in her comes up or goes down: flotsam.gd)
	if by_player and gen and p:
		_beaten = true
		if entry.kind == "pirate":
			gen.crew_beaten(int(entry.id), " (sunk)")
			get_node("/root/Errands").on_crew_beaten(int(entry.id))
			p.train(float(entry.power) * 0.5)
			p.fight_honour(_honour(), _unit_shot)
		else:
			gen.order.UnitBeaten(int(entry.id), get_node("/root/World").clock.minutes)
			p.change_reputation("navy", -clampf(float(entry.power) / 4.0, 10.0, 150.0))
		get_node("/root/SaveGame").say(tr("You sank the ship!"))
		p.deed_of_note("sink")
	elif entry.kind == "pirate" and gen and not _unit_shot and not _you_shot:  # the Marines (or a rival) sank her: they swim ashore
		gen.order.Shipwreck(int(entry.id), get_node("/root/World").clock.minutes)
	elif entry.kind == "pirate" and gen:  # your escort (or a stray ball) finished them
		gen.crew_beaten(int(entry.id), " (sunk)")
		if p and _unit_shot and _you_shot:
			p.fight_honour(_honour(), true)
		elif p and _unit_shot:  # your unit did it alone
			p.change_reputation("navy", _honour() * float(Order.cfg().marines.honour_share.unit_only))
	if get_parent().has_method("lose"):
		get_parent().lose(key)
	load("res://src/view/wreck.gd").sink(self, 0.0, hold)  # she goes down where she lies
	queue_free()


## What beating this pirate crew is worth to the Marines.
func _honour() -> float:
	return clampf(float(entry.power) / 10.0, 1.0, 60.0)


func disabled() -> bool:
	return hull <= max_hull * DISABLED


func can_board() -> bool:
	return disabled()


func on_boarded() -> void:
	if entry.kind == "marine":
		var p := _player()
		if p:
			p.change_reputation("navy", -clampf(float(entry.power) / 4.0, 10.0, 150.0))  # boarding the Marines: a crime they saw


## Alongside and not fighting: you can hail it (talk to its captain).
func can_hail() -> bool:
	var p := _player()
	var may: bool = not _engaged or waiting() or entry.kind == "marine" or (p != null and "navy" in p.member_of)  # (money talks)
	return not disabled() and not _beaten and may


func hold_still(on: bool) -> void:
	_still = on


## You gave in to them: they have what they wanted.
func had_enough() -> void:
	_had_enough = true
	_engaged = false
	_you_shot = false
	quarrel = {}


func _captain_power() -> float:
	return Order.leader_power(int(entry.get("members", entry.get("crew", 1))), float(entry.power))


## A ship is as dangerous as who commands her.
func captain_level() -> int:
	return Progression.level_of_power(_captain_power())


## The crew that fights you on deck: at most fighters_max, each with its share of the crew's power.
func crew_size() -> int:
	return int(Order.fighters(int(entry.get("members", entry.get("crew", 1))), float(entry.power))[0])


func crew_home() -> String:
	var gen := _gen()
	var i := int(entry.get("home", entry.get("island", 0)))
	return gen.world.islands[i].name if gen and i >= 0 and i < gen.world.islands.size() else ""


func crew_faction() -> String:
	return "navy" if entry.kind == "marine" else String(entry.get("faction", ""))


## Naval._grapple calls this for each fighter: power, and the captain (or officer) comes first, by name.
func arm_fighter(npc: Node, k: int) -> void:
	var f: Array = Order.fighters(int(entry.get("members", entry.get("crew", 1))), float(entry.power))
	npc.power = _captain_power() if k == 0 else float(f[1]) * 0.88
	var who: Dictionary = entry.get("captain", entry.get("officer", {})) if k == 0 else {}
	if k > 0 and entry.kind == "pirate" and _gen():  # then the first mate, the navigator, the sniper...
		var named: Array = [entry.get("mate", {})]
		named.append_array(_gen().order.CrewInfo(int(entry.id)).get("officers", []))
		named = named.filter(func(o: Dictionary) -> bool: return not o.is_empty())
		if k - 1 < named.size():
			who = named[k - 1]
			npc.power = float(f[1]) * 1.15
	if who.has("name"):
		npc.real_name = String(who.name)
		npc.display_name = String(who.title)
	# whose dead they would be, in the order's books (law 11: exactly those who fall, mortal.gd)
	for m: String in ["captain_of", "mate_of", "pirate_of", "soldier_of", "officer_of", "captain"]:
		npc.remove_meta(m)
	if entry.kind == "pirate":
		npc.set_meta("captain_of" if k == 0 else ("mate_of" if k == 1 and not entry.get("mate", {}).is_empty() else "pirate_of"), int(entry.id))
	else:
		npc.set_meta("officer_of" if k == 0 else "soldier_of", int(entry.id))
	if k == 0:
		npc.set_meta("captain", true)
	var carries := "captain" if k == 0 else ("pirate" if entry.kind == "pirate" else "soldier")
	var gen := _gen()
	if gen:  # (out of her own arms chest: src/view/arms.gd)
		gen.Arms.back(gen, npc)
		gen.Arms.issue(gen, npc, ("c%d" if entry.kind == "pirate" else "u%d") % int(entry.id), carries, int(entry.get("members", entry.get("crew", 1))))


func prize_value() -> float:
	if entry.kind == "pirate":
		return float(entry.get("coins", 0))  # (their real purse: ADR-009)
	return clampf(float(entry.power) * 400.0, 2000.0, 5000000.0)


## Beaten on deck: plunder (pirates) or the Marines' pay chest; the crew is broken; you grow from the fight.
func give_up(p: Node3D) -> String:
	var gen := _gen()
	var loot := int(prize_value())
	var goods := ""
	if entry.kind == "pirate" and gen:
		var purse: Dictionary = gen.order.TakePurse(int(entry.id))
		loot = int(purse.coins)
		var hold: Node3D = get_node("/root/Naval").hold_of(p)
		for good: String in purse.hold:
			var take := mini(int(purse.hold[good]), hold.hold_free() if hold else 0)
			gen.order.Overboard(0, good, float(purse.hold[good]) - take)
			if take > 0:
				hold.cargo[good] = int(hold.cargo.get(good, 0)) + take
				goods += ", %d %s" % [take, good]
	elif gen:
		loot = int(gen.order.Spend(float(loot)))  # (the pay chest is the Marines' own money)
	p.coins += loot
	p.train(float(entry.power))
	_beaten = true
	if entry.kind == "pirate":
		get_node("/root/Naval").keep_shot(self)
	var now: float = get_node("/root/World").clock.minutes
	var out := ""
	if entry.kind == "pirate":
		if gen:
			gen.crew_beaten(int(entry.id), " at sea")
		get_node("/root/Errands").on_crew_beaten(int(entry.id))
		p.fight_honour(_honour(), _unit_shot)
		if gen and p.marine_post != "" and gen.order.PlayerCapture(String(entry.tier), p.reputation.get("navy", 0.0), now):
			p.new_post(gen.order.PlayerPost)
		out = tr("You beat %s and took their plunder: %d coins%s!") % [String(entry.name).capitalize(), loot, goods]
	else:
		if gen:
			gen.order.UnitBeaten(int(entry.id), now)
		out = tr("You beat the Marines on their own deck and took their pay chest: %d coins!") % loot
	get_node("/root/Naval").abandon(self)
	return out
