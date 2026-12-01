extends Node
## Autoload "Naval" (ADR-002): fights at sea.
##   - broadsides: fire(from, target, ...) launches cannonballs (src/view/cannonball.gd); your boat fires with
##     attack while you sail (player_fire); every ship has a hull (group "hull": hit(), hit_radius()).
##   - boarding fights: board(player) next to a ship. A merchant ship that struck its colours gives up its cargo; any
##     other is grappled: it stops, a deck appears, its crew fights you there. Knock them all out = the prize;
##     go back to your boat = you give up.
##   - pirate ships (src/view/pirate_ship.gd): each crew sails one near its hideout, attacks you unless you're one of
##     them, and robs merchant ships passing by (also when you're far away: rob_passing()).

const Data := preload("res://src/sim/data.gd")
const Cannonball := preload("res://src/view/cannonball.gd")
const PirateShip := preload("res://src/view/pirate_ship.gd")
const Market := preload("res://src/sim/market.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const BALL_SPEED := 35.0  ## m/s, level
const RELOAD := 3.0  ## seconds between your broadsides
const GUN_RANGE := 80.0  ## your guns reach this far
const BOARD_RANGE := 15.0
const PIRATE_SIGHT := 2000.0  ## a crew's ship is out when you're this close to its hideout
const PIRATE_ROB_RANGE := 1500.0  ## merchant ships passing this close to a hideout may be taken
const PIRATE_ROB_CHANCE := 0.02  ## per 10-minute tick, for each ship passing
const SINK_MERCHANT_REP := -30.0
const SINK_NAVY_REP := -40.0

var _reload_left := 0.0
var fight: Dictionary = {}  ## the boarding fight going on: {ship, deck, crew: [characters], boat}
var _config: Dictionary = Data.load_json("res://data/worldgen.json")


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player")


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


## Where ships, cannonballs and decks go: the world the player is in (works in tests too: no current scene there).
func _world() -> Node:
	var p := _player()
	return p.get_parent() if p and p._boat == null else (_gen() if _gen() else get_tree().root)


## Fires a broadside of `count` balls from `from` at `target` (spread along its length).
func fire(from: Node3D, target: Node3D, damage: int, by_player: bool, count: int = 3) -> void:
	var side := (target.global_position - from.global_position)
	side.y = 0.0
	var along := side.normalized().cross(Vector3.UP)
	for k in count:
		var b := Cannonball.new()
		b.shooter = from
		b.damage = damage
		b.by_player = by_player
		_world().add_child(b)
		var start: Vector3 = from.global_position + side.normalized() * 2.0 + Vector3.UP * 1.5 + along * (k - (count - 1) / 2.0) * 1.5
		b.global_position = start
		var aim_at: Vector3 = target.global_position + Vector3.UP * 0.8 + along * (k - (count - 1) / 2.0) * 1.2
		if target.has_method("lead"):  # where it will be when the ball gets there (ships move)
			aim_at += target.lead() * (Vector2(aim_at.x - start.x, aim_at.z - start.z).length() / BALL_SPEED)
		b.velocity = Cannonball.aim(start, aim_at, BALL_SPEED)


## Attack while sailing: a broadside at the nearest ship in range (the guns on that side). Reloads in RELOAD s.
func player_fire(p: Node3D) -> bool:
	if p._boat == null or _reload_left > 0.0:
		return false
	var best: Node3D = null
	for h: Node3D in get_tree().get_nodes_in_group("hull"):
		if h != p._boat and h.global_position.distance_to(p._boat.global_position) < GUN_RANGE and (best == null or h.global_position.distance_to(p._boat.global_position) < best.global_position.distance_to(p._boat.global_position)):
			best = h
	if best == null:
		SaveGame.say(tr("Nothing in range of your guns."))
		return false
	_reload_left = RELOAD
	fire(p._boat, best, 12, true)
	return true


# ---------------------------------------------------------------- boarding

## The ship alongside your boat you could board (a merchant ship, or a pirate ship you've beaten), or null.
func ship_alongside(p: Node3D) -> Node3D:
	if p._boat == null:
		return null
	for s: Node3D in get_tree().get_nodes_in_group("boardable"):
		if s.global_position.distance_to(p._boat.global_position) < BOARD_RANGE and s.can_board():
			return s
	return null


## E next to a ship: take a surrendered merchant's cargo, or grapple and fight its crew on deck.
func board(p: Node3D) -> bool:
	var s := ship_alongside(p)
	if s == null or not fight.is_empty():
		return false
	s.on_boarded()  # the crime (merchant ships of the law) happens here, whatever comes next
	if s.has_method("surrendered") and s.surrendered():
		_prize(p, s)
		return true
	_grapple(p, s)
	return true


func _grapple(p: Node3D, s: Node3D) -> void:
	var boat: Node3D = p._boat
	s.hold_still(true)
	var deck := StaticBody3D.new()
	deck.name = "BoardingDeck"
	_world().add_child(deck)
	deck.global_transform = Transform3D(s.global_basis, s.global_position + Vector3.UP * 0.6)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.2, 0.4, 8.0)
	shape.shape = box
	deck.add_child(shape)
	var crew: Array = []
	for k in s.crew_size():
		var npc := CHARACTER.instantiate()
		npc.name = "Deckhand_%d" % k
		npc.stats = _deckhand(k, deck.global_position)
		_world().add_child(npc)
		# the crew stands from the far end to the middle (two abreast); you board at the near end: nobody inside anybody
		npc.global_position = deck.global_position - s.global_basis.z * (3.0 - (k / 2) * 1.4) + s.global_basis.x * (0.7 if k % 2 else -0.7) + Vector3.UP * 0.6
		crew.append(npc)
	p._toggle_boat()  # off your boat...
	p.global_position = deck.global_position + s.global_basis.z * 3.3 + Vector3.UP * 0.8  # ...onto their deck (the near end)
	fight = {"ship": s, "deck": deck, "crew": crew, "boat": boat}
	SaveGame.say(tr("You board the ship! Knock out its crew (%d). Back to your boat to give up.") % crew.size())


## A sailor who fights for their ship (the start island brute's fighting, no talk).
func _deckhand(k: int, at: Vector3) -> Dictionary:
	var t: Dictionary = _config.start.brute
	var stats: Dictionary = _config.person.duplicate(true)
	for key: String in t:
		if not key in ["node", "id", "traits", "coins", "barks"]:
			stats[key] = t[key]
	stats.erase("dialogue")
	stats.merge({"id": "deckhand_%d" % k, "name": "Sailor", "hidden_name": true, "island": "", "role": "sailor",
		"traits": {"bravery": 0.8, "aggression": 0.9, "kindness": 0.2, "curiosity": 0.2},
		"coins": 300 + k * 100, "home": [at.x, at.z], "home_y": at.y, "max_health": 60, "attack_damage": 8,
		"color": "#8a6a42", "barks": {"stranger": ["Repel boarders!", "Off our ship!"], "trouble": ["Get them!"], "friend": ["..."]}}, true)
	return stats


func _process(delta: float) -> void:
	_reload_left = maxf(_reload_left - delta, 0.0)
	if fight.is_empty() or get_tree().paused:
		return
	var p := _player()
	var s: Node3D = fight.ship
	var standing: Array = fight.crew.filter(func(n: Node) -> bool: return is_instance_valid(n) and not n.knocked_out)
	if standing.is_empty():
		_end_fight(true)
	elif p._boat != null or p.global_position.distance_to(fight.deck.global_position) > 16.0 or not is_instance_valid(s):
		_end_fight(false)


func _end_fight(won: bool) -> void:
	var p := _player()
	var s: Node3D = fight.ship
	for n: Variant in fight.crew:
		if is_instance_valid(n):
			n.queue_free()
	fight.deck.queue_free()
	var boat: Node3D = fight.boat
	fight = {}
	if not is_instance_valid(s):
		return
	if won:
		if p._boat == null and is_instance_valid(boat):
			p.global_position = boat.global_position + Vector3.UP
			p._toggle_boat()  # back aboard your own boat with the prize
		_prize(p, s)
	else:
		s.hold_still(false)
		SaveGame.say(tr("You fall back. The ship sails on."))


## The prize: a merchant's cargo into your hold (what fits), or a pirate ship's plunder in coins.
func _prize(p: Node3D, s: Node3D) -> void:
	var got: String = s.give_up(p)
	SaveGame.say(got)


# ---------------------------------------------------------------- pirate ships

## Each pirate crew's ship sails near its hideout when you're around (and isn't after you if you're one of them).
## Also: merchant ships passing near a hideout may be taken, near you or far (the news says so when they're overdue).
func pirates_tick(p: Node3D) -> void:
	var gen := _gen()
	if gen == null or gen.world.is_empty():
		return
	var out := {}
	for n: Node in get_tree().get_nodes_in_group("pirate_ship"):
		out[n.crew_id] = n
	for fid: String in gen.politics.factions:
		var f: Dictionary = gen.politics.factions[fid]
		if f.kind != "pirates" or f.home == "" or f.strength < 5.0:
			continue
		var home := _island(gen, f.home)
		if home.is_empty():
			continue
		var c := Vector2(home.pos[0], home.pos[1])
		var near: bool = p._boat != null and c.distance_to(Vector2(p.global_position.x, p.global_position.z)) < PIRATE_SIGHT
		if near and not out.has(fid):
			var ship := PirateShip.new()
			ship.name = "PirateShip"
			ship.crew_id = fid
			ship.crew_name = f.name
			ship.home = c
			ship.home_radius = float(home.radius)
			_world().add_child(ship)
			var start: Vector2 = c + (Vector2(p.global_position.x, p.global_position.z) - c).normalized() * (float(home.radius) + 120.0)
			ship.global_position = Vector3(start.x, ship.WATER_Y, start.y)
		elif not near and out.has(fid):
			out[fid].queue_free()


## Off-screen piracy: each tick, merchant ships passing close to a crew's hideout may be taken.
func rob_passing(gen: Node, minutes: float, rng: RandomNumberGenerator) -> void:
	for fid: String in gen.politics.factions:
		var f: Dictionary = gen.politics.factions[fid]
		if f.kind != "pirates" or f.home == "" or f.strength < 5.0:
			continue
		var home := _island(gen, f.home)
		if home.is_empty():
			continue
		var c := Vector2(home.pos[0], home.pos[1])
		for ship: Dictionary in gen.shipments:
			if ship.robbed or Market.where(ship, minutes).distance_to(c) > float(home.radius) + PIRATE_ROB_RANGE:
				continue
			if rng.randf() < PIRATE_ROB_CHANCE:
				ship.robbed = true  # it never arrives ("pirates, they say")
				f.wealth += float(ship.amount) * Market.price(gen.ledger.get(ship.from, {}), ship.good) * 0.5
				ship.amount = 0.0


func _island(gen: Node, id: String) -> Dictionary:
	for i in gen.world.islands.size():
		if gen.world.islands[i].get("id", "gen_%d" % i) == id:
			return gen.world.islands[i]
	return {}
