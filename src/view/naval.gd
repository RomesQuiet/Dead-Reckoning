extends Node
## Autoload "Naval" (ADR-002): fights at sea.
##   - broadsides: fire(from, target, ...) launches cannonballs (src/view/cannonball.gd); your boat fires with
##     attack while you sail (player_fire); every ship has a hull (group "hull": hit(), hit_radius()).
##   - boarding fights: board(player) next to a ship. A merchant ship that struck its colours gives up its cargo; any
##     other is grappled: it stops, a deck appears, its crew fights you there. Knock them all out = the prize;
##     go back to your boat = you give up.
##   - pirate ships (src/view/pirate_ship.gd): each crew sails one near its hideout, attacks you unless you're one of
##     them, and robs merchant ships passing by (also when you're far away: rob_passing()).

const Spans := preload("res://src/sim/spans.gd")
const Data := preload("res://src/sim/data.gd")
const Cannonball := preload("res://src/view/cannonball.gd")
const PirateShip := preload("res://src/view/pirate_ship.gd")
const Market := preload("res://src/sim/market.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const ShipModel := preload("res://src/view/ship_model.gd")
const Order := preload("res://src/sim/order.gd")
const BALL_SPEED := 35.0  ## m/s, level
const SCATTER := 0.05  ## an enemy gun's miss, a share of the range (yours go where you aim)
const RELOAD := 3.0  ## seconds between your broadsides
const SHOTS := ["round", "chain", "grape"]  ## (2026-12-16) what your guns are loaded with: keys 1-3 aboard (player.gd)
const SHOT_DAMAGE := {"round": 1.0, "chain": 0.45, "grape": 0.3}  ## of a round shot's hole in the hull
var shot := "round"
const GUN_RANGE := 140.0  ## your guns reach this far
const BOARD_RANGE := 25.0
const PIRATE_SIGHT := 700.0  ## a crew's ship is out when you're this far off its hideout's shore (or closer)
const PIRATE_ROB_RANGE := 1500.0  ## merchant ships passing this close to a hideout may be taken
const PIRATE_ROB_CHANCE := 0.02  ## per 10-minute tick, for each ship passing
const SINK_MERCHANT_REP := -30.0
const SINK_NAVY_REP := -40.0
const YIELD_AFTER := 3.0  ## seconds with nobody willing to fight: the crew gives up
const SHARE := 0.05  ## each crewmate's share of a prize's value

var _guns_left: Array = [0.0, 0.0]  ## seconds until the port / starboard guns are loaded again
var _volley: Array = []  ## [seconds left, what goes off]: a broadside rolls down the side, gun after gun
var _reload_left: float:  ## the side you are looking over
	get:
		return float(_guns_left[side_looked_at()])
	set(v):
		_guns_left = [v, v]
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
## Returns whether she had shot for it (nobody at the guns is another matter: law 6, a gun needs a hand at it, theirs as well as yours).
func fire(from: Node3D, target: Node3D, damage: int, by_player: bool, count: int = 3, load_ := "round") -> bool:
	var life: Node = _gen().get_node_or_null("ShipLife") if _gen() else null
	if life and not by_player:
		count = mini(count, life.hands_for_guns(from))
		if count <= 0:
			return true
		life.to_the_guns(from, target.global_position, count)
	count = _has_shot(from, count)
	if count <= 0:
		return false
	preload("res://src/view/happenings.gd").tell("cannon", from.global_position)
	for k in count:
		_after(k * ROLL, _ball.bind(from, target, damage, by_player, k, count, load_))
	return true


const ROLL := 0.13  ## seconds between one gun of a broadside and the next


func _after(seconds: float, what: Callable) -> void:
	if seconds <= 0.0:
		what.call()
	else:
		_volley.append([seconds, what])


## How many of these balls she really has (order.TakeShot: the locker of a real crew or unit). A ship of nobody's books fires as she likes (old tests).
func _has_shot(from: Node3D, count: int) -> int:
	var gen := _gen()
	if not from.is_in_group("order_ship") or gen == null or gen.get("order") == null:
		return count
	var got: int = gen.order.TakeShot(from.entry.kind == "marine", int(from.entry.id), count)
	return got if got >= 0 else count


## One gun of a broadside of theirs. (Everything is asked now: both ships have moved since the first gun.)
func _ball(from_: Variant, target_: Variant, damage: int, by_player: bool, k: int, count: int, load_: String) -> void:
	if not is_instance_valid(from_) or not is_instance_valid(target_) or from_.is_queued_for_deletion() or target_.is_queued_for_deletion():
		return
	var from: Node3D = from_
	var target: Node3D = target_
	var side := (target.global_position - from.global_position)
	side.y = 0.0
	var along := side.normalized().cross(Vector3.UP)
	var b := Cannonball.new()
	b.shooter = from
	b.damage = int(ceil(damage * float(SHOT_DAMAGE[load_])))
	b.by_player = by_player
	b.kind = load_
	b.iron = 0.1 if from.is_in_group("order_ship") else 0.0
	_world().add_child(b)
	preload("res://src/view/sfx.gd").gun(from.global_position)
	var wide: float = clampf(float(from.hit_radius()) * 1.2 / maxf(count, 1), 1.5, 5.0) if from.has_method("hit_radius") else 1.5  # (her guns stand along her whole side)
	var start: Vector3 = from.global_position + side.normalized() * (maxf(float(from.hit_radius()) * 0.32, 2.0) if from.has_method("hit_radius") else 2.0) + Vector3.UP * 1.5 + along * (k - (count - 1) / 2.0) * wide
	b.global_position = start
	var aim_at: Vector3 = target.global_position + Vector3.UP * 0.8 + along * (k - (count - 1) / 2.0) * 1.2
	if not by_player:  # (2026-12-17) their gunners miss more the further off you are: about 1 m in 20
		var off := Vector2(aim_at.x - start.x, aim_at.z - start.z).length() * SCATTER * _hard_to_hit(target)
		aim_at += Vector3(randf_range(-off, off), randf_range(-0.3, 0.6) * off, randf_range(-off, off))
	if target.has_method("lead"):  # where it will be when the ball gets there (ships move)
		aim_at += target.lead() * (Vector2(aim_at.x - start.x, aim_at.z - start.z).length() / BALL_SPEED)
	b.velocity = Cannonball.aim(start, aim_at, BALL_SPEED)
	Cannonball.puff(_world(), start, side.normalized() * 5.0, Color(0.85, 0.83, 0.8, 0.6), 2.6, 2.6, 0.7)  # powder smoke


## Their gunners' trouble with you: a ship that moves is harder to hit than one that lies still, and whoever is new to this is shot
## at by worse gunners (data/combat.json fighting.ease).
func _hard_to_hit(target: Node3D) -> float:
	var f := 1.0
	if target.has_method("lead"):
		f += target.lead().length() * 0.09
	var p := _player()
	if p and p.get("_boat") == target:
		f *= Combat.ease_at(Progression.level_for(p.xp))
	return f


const Combat := preload("res://src/sim/combat.gd")
const Progression := preload("res://src/sim/progression.gd")
const GUN_ARC := 1.0  ## radians a gun swings either side of straight out over its rail
const SEA := -0.4


## Where you are aiming: what the middle dot lies on (a ship, or the sea). Looking at the sky = as far as the guns reach.
func aim_point(boat: Node3D) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return boat.global_position + boat.global_basis.x * 40.0
	var middle := get_viewport().get_visible_rect().size / 2.0
	var from := cam.project_ray_origin(middle)
	var dir := cam.project_ray_normal(middle)
	var hulls: Array = get_tree().get_nodes_in_group("hull").filter(func(h: Node) -> bool: return h != boat)
	for k in 400:
		var at: Vector3 = from + dir * (k * 1.0)
		if at.y <= SEA:
			return at
		for h: Node3D in hulls:
			if Vector2(h.global_position.x - at.x, h.global_position.z - at.z).length() < h.hit_radius() * 0.7 and at.y < h.global_position.y + 4.0:
				return at
		if Vector2(at.x - boat.global_position.x, at.z - boat.global_position.z).length() >= GUN_RANGE:
			break
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var far := boat.global_position + flat * GUN_RANGE
	return Vector3(far.x, SEA, far.z)


## One gun laid on `at`: {start, velocity}. It only swings so far, and only reaches GUN_RANGE.
func lay(boat: Node3D, gun: Dictionary, at: Vector3) -> Dictionary:
	var out: Vector3 = boat.global_basis.x * float(gun.side)
	out = Vector3(out.x, 0.0, out.z).normalized()
	var start: Vector3 = gun.node.global_position + out * 0.7 + Vector3.UP * 0.4
	var to := Vector3(at.x - start.x, 0.0, at.z - start.z)
	var far := clampf(to.length(), 6.0, GUN_RANGE)
	var swing := clampf(out.signed_angle_to(to, Vector3.UP), -GUN_ARC, GUN_ARC)
	var target := start + out.rotated(Vector3.UP, swing) * far
	target.y = at.y
	return {"start": start, "velocity": Cannonball.aim(start, target, BALL_SPEED)}


## 0 = port (left), 1 = starboard: the side of the boat `at` is on.
func side_of(boat: Node3D, at: Vector3) -> int:
	return 1 if (at - boat.global_position).dot(boat.global_basis.x) >= 0.0 else 0


func side_looked_at() -> int:
	var p := _player()
	return 1 if p == null or p.get("_boat") == null else side_of(p._boat, aim_point(p._boat))


## Your crew's broadside, on your order: that side's guns fire where you aim (`at`, for tests; else the middle dot).
## Each side reloads on its own.
func player_fire(p: Node3D, at: Variant = null) -> bool:
	if p._boat == null:
		return false
	var b: Node3D = p._boat
	var target: Vector3 = at if at != null else aim_point(b)
	var side := side_of(b, target)
	if float(_guns_left[side]) > 0.0 or not _shot_left(b):
		return false
	_guns_left[side] = RELOAD * (1.0 - 0.1 * mini(get_node("/root/Errands").mates.posted("guns"), 3))  # (hands at the guns load quicker)
	p.guide.guns = true
	var rail: Array = b.deck.guns.filter(func(g: Dictionary) -> bool: return (g.side > 0.0) == (side == 1))
	var count := mini(clampi(int(b.guns) / 2, 1, 8), b.shot)  # ADR-005: your class and upgrades
	var off := target - b.global_position  # (the ship sails on while her guns go off one by one)
	for k in count:
		_after(k * ROLL, func() -> void:
			if is_instance_valid(b) and b.sinking < 0.0:
				_launch(b, rail[k % rail.size()], b.global_position + off + b.global_basis.z * (k - (count - 1) / 2.0) * 1.6))
	return true


## You at one gun yourself: one ball, laid where you aim.
func gun_fire(p: Node3D, gun: Dictionary, at: Variant = null) -> bool:
	var b: Node3D = p._boat
	if b == null or float(gun.left) > 0.0 or not _shot_left(b):
		return false
	gun.left = RELOAD
	p.guide.guns = true  # (the guide: you know your cannons)
	_launch(b, gun, at if at != null else aim_point(b))
	return true


## Is there a ball left to fire?
func _shot_left(b: Node3D) -> bool:
	if b.shot > 0:
		return true
	SaveGame.say(tr("No shot left. A boat seller or a shipyard has more."))
	return false


func _launch(b: Node3D, gun: Dictionary, at: Vector3) -> void:
	if b.shot <= 0:
		return
	b.shot -= 1
	var arc := lay(b, gun, at)
	var ball := Cannonball.new()
	ball.shooter = b
	ball.damage = int(12.0 * float(b.gun_damage) * float(SHOT_DAMAGE[shot]))
	ball.kind = shot
	ball.by_player = true
	ball.iron = 0.1
	_world().add_child(ball)
	ball.global_position = arc.start
	ball.velocity = arc.velocity
	preload("res://src/view/sfx.gd").gun(b.global_position)
	var out: Vector3 = b.global_basis.x * float(gun.side)
	Cannonball.puff(_world(), arc.start, out * 5.0, Color(0.85, 0.83, 0.8, 0.6), 2.6, 2.6, 0.7)  # powder smoke

# ---------------------------------------------------------------- boarding

## The ship alongside your boat you could board (a merchant ship, or a pirate ship you've beaten), or null.
func ship_alongside(p: Node3D) -> Node3D:
	if p._boat == null:
		return null
	var best: Node3D = null
	var best_d := INF
	for s: Node3D in get_tree().get_nodes_in_group("boardable"):  # (the nearest one, when several are alongside)
		var reach: float = BOARD_RANGE + (s.hit_radius() if s.is_in_group("order_ship") else 0.0)
		if s.is_in_group("order_ship") and s.waiting():
			reach = s.HAILING  # (they shout, you shout back)
		var d := s.global_position.distance_to(p._boat.global_position)
		if d < reach and d < best_d and (s.can_board() or (s.has_method("can_hail") and s.can_hail())):
			best = s
			best_d = d
	return best


const Transit := preload("res://src/view/transit.gd")


## A place on somebody's rail, on the side that faces `toward`, at `u` along her.
func _rail(ship: Node3D, toward: Vector3, u: float) -> Vector3:
	var side := 1.0 if ship.global_basis.x.dot(toward - ship.global_position) > 0.0 else -1.0
	return ShipModel.on_deck(ship, side * 0.95, u) + Vector3.UP * 0.1


## Over her rail uninvited (a climb up her side, a leap from your deck): her crew defends her.
func board_by_force(p: Node3D, s: Node3D) -> bool:
	if not fight.is_empty() or boarding(s) or not is_instance_valid(s):
		return false
	_grapple(p, s)
	s.on_boarded()  # (a crime if she's lawful: it is reported like any boarding)
	return true


## The ship close enough to leap to from your deck (null = none).
func in_leap(p: Node3D) -> Node3D:
	if p._boat == null or not fight.is_empty():
		return null
	for s: Node3D in get_tree().get_nodes_in_group("boardable"):
		if s.global_position.distance_to(p._boat.global_position) < s.hit_radius() + 6.0:
			return s
	return null


## E next to a ship: take a surrendered merchant's cargo, or grapple and fight its crew on deck.
func board(p: Node3D) -> bool:
	var s := ship_alongside(p)
	if s == null or not fight.is_empty():
		return take_over(p)
	if not s.can_board() and s.has_method("can_hail"):
		var g := get_tree().get_first_node_in_group("world_gen")
		if g:
			p.learn_flag(g.flag_key_of_ship(s))
		Errands.hail(s)  # ADR-005: a ship that isn't after you: talk to its captain (join the crew, the Marines)
		return true
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen:
		p.learn_flag(gen.flag_key_of_ship(s))  # face to face: you know whose flag that was now
	s.on_boarded()  # the crime (merchant ships of the law) happens here, whatever comes next
	if s.has_method("surrendered") and s.surrendered():
		_prize(p, s)
		return true
	_grapple(p, s)
	return true


## Is she grappled right now (by you, or by pirates)?
func boarding(ship: Node3D) -> bool:
	if not fight.is_empty() and fight.ship == ship:
		return true
	var g := _gen()
	var life: Node = g.get_node_or_null("ShipLife") if g else null
	return life != null and (life.raid.get("pirate") == ship or life.raid.get("prey") == ship)


var _was := Transform3D.IDENTITY  ## where the grappled ship was a step ago


func _physics_process(_delta: float) -> void:
	if fight.is_empty() or not is_instance_valid(fight.ship):
		return
	var s: Node3D = fight.ship
	var moved := s.global_transform * _was.affine_inverse()
	_was = s.global_transform
	var aboard: Array = [fight.deck] + fight.crew + fight.mates
	var p := _player()
	if p and p._boat == null:
		aboard.append(p)
		if is_instance_valid(fight.boat) and fight.boat != s:
			aboard.append(fight.boat)  # lashed alongside
	carry(moved, aboard)


## Move everything aboard as the ship moved this step.
func carry(moved: Transform3D, bodies: Array) -> void:
	if moved.origin.length() < 0.0001 and moved.basis.is_equal_approx(Basis.IDENTITY):
		return
	for n: Variant in bodies:
		if not is_instance_valid(n):
			continue
		n.global_position = moved * n.global_position
		if "_home" in n:  # a person's post goes with the ship, and any old route is stale
			n._home = moved * n._home
			n._route = PackedVector2Array()


## A grappled ship's hull box would hold the fighters up in the air: off while the deck is fought over.
func _walls(s: Node3D, on: bool) -> void:
	if ShipModel.model_of(s):
		return  # (her solid shape IS her deck and rails: they fight on it)
	for body: Node in s.find_children("*", "StaticBody3D", true, false):
		for c: Node in body.get_children():
			if c is CollisionShape3D:
				c.set_deferred("disabled", not on)


## A deck to fight on, laid over a grappled ship at the height of the one you see.
func make_deck(s: Node3D) -> Node3D:
	var built := ShipModel.model_of(s)
	if built:  # her own deck: only a mark that says where it is
		var mark := Node3D.new()
		mark.name = "BoardingDeck"
		_world().add_child(mark)
		mark.global_transform = Transform3D(s.global_basis, ShipModel.on_deck(s, 0.0, 0.5))
		mark.set_meta("long", float(built.get_meta("length")))
		return mark
	var deck := StaticBody3D.new()
	deck.name = "BoardingDeck"
	_world().add_child(deck)
	deck.set_meta("long", 24.0)
	var size := Vector3(7.0, 0.4, 24.0)  # a 28 m merchant's deck
	var high := 2.0
	var model := s.get_node_or_null("Model") as Node3D
	if model == null:
		model = s.get_node_or_null("Hull0/Model") as Node3D
	if model and model.has_meta("kind"):
		var c: Dictionary = preload("res://src/view/ship_model.gd").CLASSES[model.get_meta("kind")]
		var length: float = model.get_meta("length")
		size = Vector3(maxf(length * float(c.beam) * 0.85, 3.5), 0.4, maxf(length * 0.8, 10.0))
		high = float(c.deck) - 0.25  # (the model sits 0.1 low; the slab is 0.4 thick)
	deck.global_transform = Transform3D(s.global_basis, s.global_position + Vector3.UP * high)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	deck.add_child(shape)
	return deck


## Someone with no home port: a sailor who signed on for the voyage.
func hand(k: int, at: Vector3, ship: Node3D = null) -> Node3D:
	var npc: Node3D = CHARACTER.instantiate()
	npc.name = "Deckhand_%d" % k
	npc.stats = _deckhand(k, at)
	_world().add_child(npc, true)
	npc.global_position = at
	npc.add_to_group("ships_hand")
	var gen := _gen()
	if gen and gen.has_method("lend"):  # (their pay, out of the purse that ship lives from)
		var whose: Variant = ship.crew_home() if ship and ship.has_method("crew_home") else ""
		if ship and ship.is_in_group("order_ship"):
			whose = "navy" if ship.entry.kind == "marine" else int(ship.entry.id)
		gen.lend(npc, whose, 300.0 + k * 100.0)
		var order_ship: bool = ship != null and ship.is_in_group("order_ship")
		gen.Arms.issue(gen, npc, (("u%d" if whose is String else "c%d") % int(ship.entry.id)) if order_ship else "@" + str(whose), "sailor", 8)
	return npc


## The `k`-th of a real crew's (or Marine unit's) own people who is still alive: always the same ones, by name, and nobody's neighbour from
## some island far off. They are in the crew's count in the order's books (Members), which is where they go when you lose sight of them.
func crewman(ship: Node3D, k: int, at: Vector3) -> Node3D:
	var gen := _gen()
	if gen == null or gen.get("order_view") == null or not ship.is_in_group("order_ship"):
		return hand(k, at, ship)
	var pirate: bool = ship.entry.kind == "pirate"
	var key := ("p%d" if pirate else "m%d") % int(ship.entry.id)
	var lost: Array = gen.lost_hands.get(key, [])
	var no := 0
	var left := k
	while left > 0 or no in lost:
		if not no in lost:
			left -= 1
		no += 1
	var npc: Node3D = CHARACTER.instantiate()
	npc.name = "Deckhand_%s_%d" % [key, no]
	npc.defer_model = true
	npc.stats = gen.order_view.soldier("ship_" + key, no, Vector2(at.x, at.z), at.y, false)
	npc.stats.merge({"id": "crew_%s_%d" % [key, no], "max_health": _config.person.max_health, "attack_damage": _config.person.attack_damage}, true)
	if pirate:
		npc.stats.merge({"role": "pirate", "faction": "", "faction_label": "Pirate of " + str(ship.entry.name), "cloth": "#4a2a24", "color": "#2b2b2b",
			"barks": {"stranger": ["Repel boarders!", "Off our ship!"], "trouble": ["Get them!"], "friend": ["Hah!"]}}, true)
	else:
		gen.order_view.marine_talk(npc.stats, at)
	npc.position = at
	gen.add_child(npc, true)
	npc.faction = ""  # (they serve only aboard: set when it comes to blows)
	npc.set_meta("hand_of", [key, no])
	npc.add_to_group("ships_hand")
	gen.lend(npc, int(ship.entry.id) if pirate else "navy", 60.0 + absi(hash([key, no])) % 120)
	return npc


const Fleet := preload("res://src/view/fleet.gd")


## The nearest of your ships within `reach` metres of you (null = none).
func _your_ship_near(p: Node3D, reach: float) -> Node3D:
	var best: Node3D = null
	for b: Node3D in Fleet.yours(get_tree()):
		if b.global_position.distance_to(p.global_position) < reach and (best == null or b.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position)):
			best = b
	return best


## Whose hold a prize's goods go into: the ship you came with, also when you stand on the prize's deck.
func hold_of(p: Node3D) -> Node3D:
	return p._boat if p._boat else (_came_with if is_instance_valid(_came_with) and _came_with.sinking < 0.0 and _came_with.global_position.distance_to(p.global_position) < 120.0 else _your_ship_near(p, 90.0))


var _came_with: Variant = null


## `mine`: they are the ones coming over, onto your boat.
func _grapple(p: Node3D, s: Node3D, mine: bool = false) -> void:
	var t0 := Spans.start()
	var boat: Node3D = p._boat
	if boat == null:  # climbed or swam aboard: the nearest of your ships, if any lies about
		boat = _your_ship_near(p, 150.0)
	var g := _gen()
	var life: Node = g.get_node_or_null("ShipLife") if g else null
	var lost: int = life.fallen(s) if life else 0  # (those who lie dead on her deck already: nobody comes up in their place)
	var aboard: Array = life.release(s, maxi(int(s.crew_size()) - lost, 1)) if life else []  # the people you saw on her deck
	# She keeps sailing while you fight (and everyone aboard goes with her); only a crippled ship lies dead.
	s.hold_still((s.has_method("disabled") and s.disabled()) or (s.has_method("surrendered") and s.surrendered()))
	s.set_meta("calm", true)  # grappled: she rides level
	var deck := make_deck(s)
	var field: Node3D = s  # whose deck they fight on
	if mine:  # the fight is on your own boat's deck: as solid as it looks, on a layer of its own (she herself mustn't feel it)
		field = boat
		deck.free()
		deck = StaticBody3D.new()
		deck.name = "BoardingDeck"
		(deck as StaticBody3D).collision_layer = OWN_DECK
		(deck as StaticBody3D).collision_mask = 0
		_world().add_child(deck)
		var own := ShipModel.model_of(boat)
		if own:
			var col := CollisionShape3D.new()
			col.shape = ShipModel.solid(own)
			deck.add_child(col)
			deck.global_transform = own.global_transform
			deck.set_meta("long", float(own.get_meta("length")))
		boat.set_meta("calm", true)
	Spans.add("boarding: deck", t0)
	t0 = Spans.start()
	# The crew are real people from the ship's home port (the population): names, traits, families, memories. They
	# remember being boarded, and their traits decide whether they fight, back off or give up.
	var gen := _gen()
	var rows: Array = []
	if gen and gen.population and not s.is_in_group("order_ship"):  # (pirates and Marines are their own people: crewman())
		gen.population.Finish()
		rows = gen.population.Pick(s.crew_home(), s.crew_size() * 2, hash([s.name, "crew"])).filter(func(r: int) -> bool: return not gen._bg.has(r))
	Spans.add("boarding: who", t0)
	var crew: Array = []
	var many := maxi(int(s.crew_size()) - lost, aboard.size())
	var long: float = deck.get_meta("long", 24.0)
	if mine:  # only as many come over as there is room for on your deck
		var room := maxi(int(long * 0.55), 2)
		for extra: Node3D in aboard.slice(room):
			life.send(extra)
		aboard = aboard.slice(0, room)
		many = mini(many, room)
	for k in many:
		# the crew stands from the bow to the middle, two abreast, where her deck really is; you board aft of them
		var u := 0.27 + minf(1.4 / long, 0.32 / maxf(ceilf(many / 2.0), 1.0)) * (k / 2)
		var at: Vector3 = ShipModel.on_deck(field, 0.55 if k % 2 else -0.55, u) + Vector3.UP * 0.15
		var t1 := Spans.start()
		var npc: Node3D = aboard[k] if k < aboard.size() else null
		var was_at: Vector3 = npc.global_position if npc else at + Vector3.DOWN * 1.7  # (else up from below)
		var below := npc == null
		if npc:
			npc.global_position = at
		elif not rows.is_empty():
			npc = gen._spawn(rows.pop_front(), at)
		if npc == null:  # one of that crew's own; or nobody left at home: an outsider signed on for the voyage
			npc = crewman(s, k, at)
		npc.set_meta("deckhand", true)
		npc.given_up = false
		npc.remove_meta("struck_you")
		npc.remove_meta("struck_first")
		if mine:
			npc.set_meta("struck_first", true)  # (it is they who come over your rail)
		if mine:
			npc.collision_mask = (npc.collision_mask & ~4) | OWN_DECK
		npc._home = at
		if s.has_method("arm_fighter"):
			s.arm_fighter(npc, k)  # ADR-005: the crew's power, the captain first
		if s.crew_faction() != "":
			npc.faction = s.crew_faction()  # pirates of that crew, navy sailors: beating them is reported to their faction
		npc.memory.remember("boarded_my_ship", "player", -35.0)
		npc._think_left = 0.0
		crew.append(npc)
		if Transit.shown():  # nobody pops up: they walk to their places, climb from below, or come over the rails
			npc.global_position = was_at
			if mine:  # one after the other: to their own rail, then across onto yours
				var u_at := 0.35 + 0.3 * float(k % 3) / 2.0
				Transit.go(npc, [Transit.leg(_rail(s, boat.global_position, u_at), "run", s), Transit.leg(at, "jump", field)], 0.3 + k * 0.4)
			else:
				if below and life:  # up through the hatch, one after the other
					var hatch: Vector3 = life.hatch(s)
					npc.global_position = hatch + Vector3.DOWN * 2.1
					Transit.go(npc, [Transit.leg(hatch, "climb", s), Transit.leg(at, "run", s)], 0.12 * k)
				else:
					Transit.go(npc, [Transit.leg(at, "climb" if below else "walk", s)], 0.12 * k)
		Spans.add("boarding: person", t1)
	var from_me: Vector3 = p.global_position
	var off_her: Node3D = p.let_go_of_boat()  # off your boat...
	_came_with = boat
	Transit.stop(p)
	p.global_position = ShipModel.on_deck(field, 0.0, 0.66) + Vector3.UP * 0.25  # ...onto the deck, aft of them
	t0 = Spans.start()
	var mates := _crew_on_deck(p, deck, field)
	if Transit.shown():
		var aft: Vector3 = p.global_position
		p.global_position = from_me
		Transit.go(p, _over(from_me, aft, off_her, field))
		for i in mates.size():
			var spot: Vector3 = mates[i].global_position
			mates[i].global_position = mates[i].get_meta("stood", from_me)
			Transit.go(mates[i], _over(mates[i].global_position, spot, off_her, field), 0.35 + 0.3 * i)
		if is_instance_valid(boat) and boat != s and boat.global_position.distance_to(s.global_position) < float(s.hit_radius()) + 30.0:
			Transit.lash(deck, s, boat)  # grappling lines, rail to rail
	if mine:
		for m: Node3D in mates:
			m.collision_mask = (m.collision_mask & ~4) | OWN_DECK
	_was = s.global_transform
	_walls(s, false)
	Spans.add("boarding: walls", t0)
	fight = {"ship": s, "deck": deck, "crew": crew, "boat": boat, "calm": 0.0, "age": 0.0, "mates": mates, "mine": mine, "field": field, "gone": false, "up": crew.size()}
	if crew.is_empty():  # (everybody on her was dead before you came over the rail)
		return
	if mine:
		SaveGame.say("They're boarding you! %d come over your rail." % crew.size())
		return
	SaveGame.say(tr("You board the ship! Its crew of %d against you%s. Back to your boat to give up.") % [crew.size(), (tr(" and your %d crewmates") % mates.size()) if not mates.is_empty() else ""])


## The way over: to the rail of the ship they stand on, and across. On the same ship already: over her deck.
func _over(from: Vector3, to: Vector3, ship: Variant, field: Node3D) -> Array:
	if not is_instance_valid(ship) or ship == field:
		return [Transit.leg(to, "walk" if from.distance_to(field.global_position) < float(field.hit_radius()) + 1.0 and from.y > -0.2 else "climb", field)]
	var her: Node3D = ship
	var u := clampf(her.to_local(from).z / maxf(float(her.hit_radius()) / 0.45, 5.0) + 0.5, 0.2, 0.8)
	return [Transit.leg(_rail(her, field.global_position, u), "walk", her), Transit.leg(to, "jump", field)]


var _alongside := 0.0  ## seconds a hostile ship has lain against your boat


## A ship that is after you and gets alongside sends her people over (developer, 2026-12-10: "any NPC can board").
const OWN_DECK := 32  ## collision layer 6: the deck of your own boat while strangers fight on it


func _watch_rails(delta: float) -> void:
	var p := _player()
	var near: Node3D = null
	if p and p.get("_boat"):
		for s: Node3D in get_tree().get_nodes_in_group("order_ship"):
			if s.fighting() and not s.disabled() and s.global_position.distance_to(p._boat.global_position) < s.hit_radius() + 22.0 and not boarding(s):
				near = s
	_alongside = _alongside + delta if near else 0.0
	if near and _alongside > float(preload("res://src/view/ship_temper.gd").get_(near, "boards", 4.0)):  # (the cruel are over your rail in a moment)
		_alongside = 0.0
		_grapple(p, near, true)


## Your crew comes up on deck with you (they help in a fight like any friend) and goes back aboard after.
## stay = they fight where they stand (a mutiny); else they have a spot aft of her crew.
func _crew_on_deck(p: Node3D, deck: Node3D, s: Node3D, stay := false) -> Array:
	var mates: Array = []
	for id: String in p.crew:
		for npc: Node in get_tree().get_nodes_in_group("npc"):
			# aboard, or already beside you (leaving your boat brings your crew ashore with you)
			if npc.id == id and not npc.knocked_out and (npc.aboard or (npc.following and npc.global_position.distance_to(p.global_position) < 40.0)):
				var stood: Vector3 = npc.global_position
				npc.set_meta("stood", stood)
				if npc.aboard:
					npc._set_aboard(false)
				if stay:
					npc.global_position = stood + Vector3.UP * 0.1
				else:
					npc.global_position = ShipModel.on_deck(s, 0.6 if mates.size() % 2 else -0.6, 0.68 - 0.05 * (mates.size() / 2)) + Vector3.UP * 0.15
				npc.following = true
				mates.append(npc)
	return mates


## A sailor who fights for their ship (the start island brute's fighting, no talk).
func _deckhand(k: int, at: Vector3) -> Dictionary:
	var t: Dictionary = _config.start.brute
	var stats: Dictionary = _config.person.duplicate(true)
	for key: String in t:
		if not key in ["node", "id", "traits", "coins", "barks", "yields"]:
			stats[key] = t[key]
	stats.erase("dialogue")
	stats.merge({"id": "deckhand_%d" % k, "name": "Sailor", "hidden_name": true, "island": "", "role": "sailor",
		"traits": {"bravery": 0.8, "aggression": 0.9, "kindness": 0.2, "curiosity": 0.2},
		"coins": 300 + k * 100, "home": [at.x, at.z], "home_y": at.y, "max_health": 60, "attack_damage": 8,
		"color": "#8a6a42", "barks": {"stranger": ["Repel boarders!", "Off our ship!"], "trouble": ["Get them!"], "friend": ["..."]}}, true)
	return stats


func _process(delta: float) -> void:
	_guns_left = [maxf(float(_guns_left[0]) - delta, 0.0), maxf(float(_guns_left[1]) - delta, 0.0)]
	if get_tree().paused:
		return
	_claim_adrift(delta)
	_rerig()
	_damage_smoke(delta)
	if not _volley.is_empty():
		var due: Array = []
		for v: Array in _volley:
			v[0] -= delta
			if v[0] <= 0.0:
				due.append(v)
		for v: Array in due:
			_volley.erase(v)
			v[1].call()
	if fight.is_empty():
		_watch_rails(delta)
		return
	var p := _player()
	if not is_instance_valid(fight.ship):  # she went down, or was called away, under your feet
		_end_fight(false)
		return
	var s: Node3D = fight.ship
	var standing: Array = fight.crew.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.out_of_it())
	if standing.size() < int(fight.up) and not standing.is_empty():  # one more is out of it: do the others go on?
		fight.up = standing.size()
		_strike(p, standing)
		standing = standing.filter(func(n: Node) -> bool: return not n.out_of_it())
	var fighting: Array = standing.filter(func(n: Node) -> bool: return n.action in ["attack_player", "block", "help_player", "fight_foe"])
	fight.age += delta
	var coming := standing.any(func(n: Node) -> bool: return Transit.moving(n)) or Transit.moving(p)  # (still on their way over: nothing has been decided)
	fight.calm = 0.0 if coming or not fighting.is_empty() else fight.calm + delta
	if coming:
		fight.age = 0.0
	if fight.get("mutiny", false):
		if standing.is_empty() or (fight.calm > YIELD_AFTER and fight.age > YIELD_AFTER + 1.0):
			mutiny_over(true)
		elif p.global_position.distance_to(s.global_position) > maxf(16.0, float(fight.deck.get_meta("long", 24.0)) * 0.7):
			mutiny_over(false)  # overboard: she sails without you
		return
	if standing.is_empty():
		_end_fight(true)
	elif fight.calm > YIELD_AFTER and fight.age > YIELD_AFTER + 1.0:
		SaveGame.say(tr("The crew backs off and gives up: nobody wants to fight you."))  # traits: the timid don't die for cargo
		for n: Node3D in standing:
			n.Mortal.give_up(n, p, true)
		_end_fight(true)
	elif p._boat != null or not Transit.moving(p) and p.global_position.distance_to(fight.deck.global_position) > maxf(16.0, float(fight.deck.get_meta("long", 24.0)) * 0.62):
		_end_fight(false)


const Mercy := preload("res://src/sim/mercy.gd")


## Too many of them are dead or on their knees: the rest lay their weapons down together (Mercy.strikes).
func _strike(p: Node3D, standing: Array) -> void:
	var s: Node3D = fight.ship
	var kind := "crew"
	if s.is_in_group("navy_patrol") or s.is_in_group("order_ship") and s.entry.kind == "marine":
		kind = "marine"
	elif s.is_in_group("order_ship") and str(s.entry.get("nature", "")) == "cruel":
		kind = "cruel"
	var first: Variant = fight.crew[0]
	if not Mercy.strikes(standing.size(), fight.crew.size(), not is_instance_valid(first) or first.out_of_it(), kind):
		return
	standing[0].Mortal._say(standing[0], "strike")
	for n: Node3D in standing:
		n.Mortal.give_up(n, p, true)


## You give in on a deck: it is lost (quarrels.gd). Mutineers put you off your own ship; a boarding crew takes your purse and what is in
## your hold; the Marines take you up on the price on your head. Then they let you go.
func you_yield(npc: Node3D) -> void:
	var p := _player()
	for n: Variant in fight.crew + fight.mates:
		if is_instance_valid(n) and not n.knocked_out:
			n.hunts = false
			n.foe = null
			n._windup_left = 0.0
			n.remove_meta("refused")
			n.set_meta("let_be", Time.get_ticks_msec() + 120000)
			n._set_action("idle")
	if fight.get("mutiny", false):
		mutiny_over(false)
		return
	var s: Node3D = fight.ship
	var boat: Variant = fight.boat
	var gen := _gen()
	var marine: bool = s.is_in_group("navy_patrol") or s.is_in_group("order_ship") and s.entry.kind == "marine"
	var took := 0
	if marine:
		load("res://src/view/quarrels.gd").surrender(npc)
	else:
		took = int(p.coins * 0.6)
		p.coins -= took
		var pirate: bool = s.is_in_group("order_ship") and gen != null and gen.order != null
		if pirate:
			gen.order.GivePurse(int(s.entry.id), float(took), "", 0.0)
		else:
			npc.coins += float(took)
		if pirate and is_instance_valid(boat) and boat.get("cargo") != null:
			for g: String in boat.cargo:
				gen.order.GivePurse(int(s.entry.id), 0.0, g, float(boat.cargo[g]))
			boat.cargo = {}
			boat.bought = {}
	if s.has_method("had_enough"):
		s.had_enough()
	_end_fight(false)
	if is_instance_valid(boat) and p._boat == null and boat.global_position.distance_to(p.global_position) < 120.0:
		if not Transit.shown():
			p.global_position = boat.global_position + Vector3.UP
		p._toggle_boat(boat)  # (over the rails on your own legs; too far off = you make your own way)
	if not marine:
		SaveGame.announce(tr("You gave in"), tr("They took %d coins and everything in your hold, and let you go.") % took)


## Your own crew against you, on your own deck (src/view/crew.gd decides when).
func mutiny(p: Node3D, rebels: Array) -> void:
	var her: Node3D = p._boat
	var own := ShipModel.model_of(her)
	if own == null or not fight.is_empty():
		return
	var deck := StaticBody3D.new()
	deck.name = "BoardingDeck"
	deck.collision_layer = OWN_DECK
	deck.collision_mask = 0
	_world().add_child(deck)
	var col := CollisionShape3D.new()
	col.shape = ShipModel.solid(own)
	deck.add_child(col)
	deck.global_transform = own.global_transform
	deck.set_meta("long", float(own.get_meta("length")))
	her.set_meta("calm", true)
	p.let_go_of_boat()  # (everybody starts from where they stand: you from the helm, they from their posts)
	p.global_position += Vector3.UP * 0.2
	her.moored = false
	for n: Node3D in rebels:
		var stood: Vector3 = n.global_position
		if stood.distance_to(her.global_position) > her.reach() + 4.0:  # (nobody has drawn them yet)
			stood = ShipModel.on_deck(her, 0.5, 0.4)
		n._set_aboard(false)
		n.set_meta("on_ship", true)
		n.global_position = stood + Vector3.UP * 0.15
		n._home = n.global_position
		n.collision_mask = (n.collision_mask & ~4) | OWN_DECK
		n.following = false
		n.island = ""
		n.hunts = true
		n.remove_meta("let_be")
		n.set_meta("mutineer", true)
		n.set_meta("struck_first", true)
		n.set_meta("refused", Time.get_ticks_msec() + 3600000)  # (no talking now: quarrels.gd)
		n._think_left = 1.0 + 0.3 * rebels.find(n)  # (a moment to see what is coming: they may stand right beside you)
	var mates := _crew_on_deck(p, deck, her, true)
	for m: Node3D in mates:
		m.collision_mask = (m.collision_mask & ~4) | OWN_DECK
	_was = her.global_transform
	fight = {"ship": her, "deck": deck, "crew": rebels, "boat": her, "calm": 0.0, "age": 0.0, "mates": mates, "mine": true, "field": her, "gone": false, "mutiny": true, "up": rebels.size()}
	SaveGame.announce(tr("Mutiny!"), tr("%d of your crew are taking the ship. %d stand with you.") % [rebels.size(), mates.size()])


func mutiny_over(won: bool) -> void:
	var p := _player()
	var f := fight
	fight = {}
	var errands := get_node("/root/Errands")
	for n: Variant in f.crew + f.mates:
		if is_instance_valid(n):
			n.collision_mask = (n.collision_mask & ~OWN_DECK) | 4
			n.hunts = false
			n.remove_meta("refused")
	for n: Variant in f.crew:
		if is_instance_valid(n) and won and not n.out_of_it():  # nobody left who wants to fight: they kneel
			n.Mortal.give_up(n, p, true)
	f.deck.queue_free()
	_dead_on_my_deck(f.ship, f.crew + f.mates)
	f.ship.remove_meta("calm")
	if not won:
		errands.mates.lost(p, f.crew)
		return
	errands.crew_carried(f.mates)
	p._toggle_boat(f.ship)  # (back to the wheel, on your own legs)
	errands.mates.put_down(f.crew)


func _end_fight(won: bool) -> void:
	var p := _player()
	var s: Variant = fight.ship  # (untyped: she may be gone)
	var at_her: Vector3 = s.global_position if is_instance_valid(s) else Vector3.INF
	var gen := _gen()
	for n: Variant in fight.mates:
		if is_instance_valid(n) and fight.mine:
			n.collision_mask = (n.collision_mask & ~OWN_DECK) | 4
	var life: Node = gen.get_node_or_null("ShipLife") if gen else null
	if is_instance_valid(fight.boat):  # those of yours who died: with you if it was on your deck, else hers carry them over the side
		_dead_on_my_deck(fight.boat if fight.mine else (s if is_instance_valid(s) else null), fight.mates)
	get_node("/root/Errands").crew_carried(fight.mates)
	var hers: Array = fight.crew.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	for n: Node3D in hers:
		if fight.mine:
			n.collision_mask = (n.collision_mask & ~OWN_DECK) | 4
	if fight.mine and is_instance_valid(s):  # those who fell on YOUR deck are not aboard HER: they hung in the air beside her and flew along (2026-12-30)
		hers = _clear_my_deck(s, hers)
	if life and is_instance_valid(s):  # they are still aboard, on their feet or not (2026-12-27: a crew was gone the moment you stepped off)
		life.back_aboard(s, hers, won)
		hers = []
	for n: Node3D in hers:
		var row: int = n.get_meta("row", -1)
		if n.dead:  # (she is gone from under them: the sea's)
			n.remove_meta("deckhand")
			get_node("/root/Errands").bodies.let_fall(n)
		elif life:
			life.adrift(n)  # (the ship is gone from under them: they swim, and make for land like anybody)
		else:
			n.queue_free()
	if is_instance_valid(fight.ship):
		fight.ship.remove_meta("calm")
		_walls(fight.ship, true)
	if is_instance_valid(fight.boat):
		fight.boat.remove_meta("calm")
	fight.deck.queue_free()
	var boat: Variant = fight.boat  # (untyped: she may be gone)
	fight = {}
	if not is_instance_valid(s):
		return
	if won:  # you stand on her deck, she is yours to search, sail or leave: back to your own ship you go yourself (E), while the lines hold
		_prize(p, s)
		if is_instance_valid(boat) and boat != s:
			for b: Node3D in get_tree().get_nodes_in_group("boat"):
				if b != boat and b.prize and b.global_position.distance_to(at_her) < 3.0:
					Transit.lash(boat, b, boat)
			SaveGame.say(tr("She is yours. E takes you back over to your own ship; at her wheel, E takes her."))
	else:
		s.hold_still(false)
		SaveGame.say(tr("You fall back. The ship sails on."))


## The prize: a merchant's cargo into your hold (what fits), or a pirate ship's plunder in coins. Your crew reacts.
## Your deck after the fight: who lives goes back over the rail, the dead lie there till your people carry them to the side. Returns
## those who are aboard their own ship again.
func _clear_my_deck(s: Node3D, theirs: Array) -> Array:
	var home: Array = []
	var k := 0
	for n: Node3D in theirs:
		k += 1
		if not n.dead:
			var spot: Vector3 = ShipModel.on_deck(s, 0.4 if k % 2 else -0.4, 0.3 + 0.05 * float(k % 8)) + Vector3.UP * 0.1
			Transit.go(n, [Transit.leg(spot, "jump", s)], 0.25 * k)
			home.append(n)
			continue
	_dead_on_my_deck(fight.boat, theirs)
	return home


## The dead lie where they fell, on that ship, and go where she goes, till somebody carries them to the rail (bodies.gd).
func _dead_on_my_deck(ship: Variant, people: Array) -> void:
	for n: Variant in people:
		if not is_instance_valid(n) or not n.dead or n.gone:
			continue
		n.remove_meta("deckhand")
		if not is_instance_valid(ship):
			get_node("/root/Errands").bodies.let_fall(n)
			continue
		get_node("/root/Errands").bodies.lift(n)
		n.set_meta("on_ship", true)
		if ship.get("souls") != null:
			ship.souls.append([n, ship.global_transform.affine_inverse() * n.global_position])
		else:
			var life: Node = _gen().get_node_or_null("ShipLife") if _gen() else null
			if life:
				life.lay(ship, n)


func _prize(p: Node3D, s: Node3D) -> void:
	var value: float = s.prize_value()
	var lawful: bool = s.is_in_group("merchant_ship") or s.is_in_group("traffic_ship") or s.is_in_group("navy_patrol") or (s.is_in_group("order_ship") and s.entry.kind == "marine")
	var captain: bool = s.is_in_group("order_ship") or s.is_in_group("pirate_ship") or s.is_in_group("navy_patrol")
	var got: String = s.give_up(p)
	SaveGame.say(got + _crew_reacts(p, value, lawful))
	p.deed_of_note("beat" if captain else "rob")  # ADR-007


## Your crew's own minds (traits + memory): the honest don't like robbing honest ships, the greedy love a fat prize,
## and everyone expects a share (SHARE of its value each). Paid = remembered well; not paid = remembered.
func _crew_reacts(p: Node3D, value: float, lawful: bool) -> String:
	var Traits := preload("res://src/sim/traits.gd")
	var Living := preload("res://src/sim/living.gd")
	var notes: Array = []
	for npc: Node in get_tree().get_nodes_in_group("npc"):
		if not npc.id in p.crew:
			continue
		var share := int(value * SHARE)
		if share > 0 and p.coins >= share:
			p.coins -= share
			npc.coins += float(share)
			npc.memory.remember("got_my_share", "player", 4.0)
			Living.write(npc, World.clock.minutes, "got my share of a prize: %d coins" % share)
		elif share > 0:
			npc.memory.remember("cheated_of_my_share", "player", -12.0)
			Living.write(npc, World.clock.minutes, "was cheated of my share of a prize")
			notes.append(tr("%s wanted a share you couldn't pay") % npc.display_name)
		if lawful and Traits.of(npc.traits, "honesty") >= 0.65:
			npc.memory.remember("made_me_rob_honest_folk", "player", -10.0)
			notes.append(tr("%s didn't like robbing honest sailors") % npc.display_name)
		if Traits.of(npc.traits, "greed") >= Traits.GREEDY and value >= 20000.0:
			npc.memory.remember("fat_prize", "player", 6.0)
	return ("  (" + "; ".join(notes) + ")") if not notes.is_empty() else ""


# ---------------------------------------------------------------- ships without a crew (developer, 2026-12-13)

var _prizes := 0
var _adrift := 0.0


## A ship whose crew is gone is not gone: she stays afloat, and whoever takes her helm sails her. The ship of the
## sea's data leaves; in her place is a boat like yours, with her class, looks and damage.
func abandon(ship: Node3D) -> Node3D:
	var model: Node3D = ShipModel.model_of(ship)
	if model == null:
		ship.queue_free()
		return null
	var kind: String = model.get_meta("kind")
	var cls: String = {"dinghy": "boat", "merchant": "brig"}.get(kind, kind)
	var boat: Node3D = load("res://src/view/boat/boat.tscn").instantiate()
	_prizes += 1
	boat.name = "Prize%d" % _prizes
	boat.position.y = -0.3
	boat.prize = true
	var marine: bool = ship.is_in_group("navy_patrol") or (ship.is_in_group("order_ship") and ship.entry.kind == "marine")
	boat.slot = ("marine_" if marine else "pirate_") + cls
	Fleet._world(get_tree()).add_child(boat, true)
	var at := ship.global_position
	boat.global_transform = Transform3D(ship.global_basis.orthonormalized(), Vector3(at.x, -0.3, at.z))
	boat.apply_class(cls, {})
	var pivot: Node3D = boat.get_node("Model")
	var dressed := pivot.get_node_or_null("Model")
	if dressed:
		pivot.remove_child(dressed)
		dressed.queue_free()
	model.get_parent().remove_child(model)  # her own planks and sails, not a new set
	pivot.add_child(model)
	model.name = "Model"
	boat._find_sails()
	boat._fit_hull()
	var share := 0.5
	if "max_hull" in ship:
		share = float(ship.hull) / float(ship.max_hull)
	elif "hull" in ship:
		share = float(ship.hull) / float(ship.get_script().get_script_constant_map().get("HULL", ship.get_script().get_script_constant_map().get("MAX_HULL", 100.0)))
	boat.hull = maxf(share, 0.2) * float(boat.stats.hull)
	var gen := _gen()
	boat.shot = int(ship.get_meta("shot", 0))
	if marine and ship.is_in_group("order_ship") and gen and gen.get("order"):  # (her share of the unit's shot stays in her)
		boat.shot = maxi(gen.order.TakeShot(true, int(ship.entry.id), int(gen.order.ShotLeft(true, int(ship.entry.id)) / maxi(int(ship.entry.get("hulls", 1)), 1))), 0)
	var life: Node = gen.get_node_or_null("ShipLife") if gen else null
	if life and life.crews.has(ship):  # the fallen stay on her deck
		var inv := boat.global_transform.affine_inverse()
		for n: Node3D in life.everybody(ship):
			n.set_physics_process(false)
			n.set_meta("on_ship", true)
			if not n.knocked_out:
				if n.has_meta("pirate_of") and ship.is_in_group("order_ship"):
					n.set_meta("crew_was", int(ship.entry.id))  # (counted where their crew came ashore: world_gen.gd count_dead)
				n.given_up = true  # (she is yours: they are your prisoners till you put them ashore)
				for m: String in ["captain_of", "mate_of", "pirate_of", "soldier_of", "officer_of", "deckhand"]:  # (their crew is no more: nobody's books but their island's)
					n.remove_meta(m)
				if n.has_meta("purse_of") and not str(n.get_meta("purse_of")) == "navy":
					n.set_meta("purse_of", str(n.home_island if n.home_island != "" else (gen.island_near(n.global_position) if gen else "")))
			if n.get("_rig") and not n.knocked_out:
				n._rig.stance("")
				n._rig.move(Vector3.ZERO, n.global_rotation.y)
				n._rig.loop("idle_foldarms")
			boat.souls.append([n, inv * n.global_position])
	if ship.is_in_group("order_ship") and ship.get_parent().has_method("lose"):
		ship.get_parent().lose(ship.key, true)  # (a beaten Marine unit has no ship until it gets another one: a new one stood in her place at once)
	ship.remove_from_group("hull")
	ship.remove_from_group("boardable")
	ship.queue_free()
	return boat


## Everyone on her is dead: the world's books hear she is lost to her owners, and she drifts.
func crewless(ship: Node3D) -> Node3D:
	var gen := _gen()
	var left := {"coins": 0, "hold": {}}  # what was in her stays in her
	if ship.is_in_group("order_ship") and gen:
		var now: float = get_node("/root/World").clock.minutes
		if ship.entry.kind == "pirate":
			left = gen.order.TakePurse(int(ship.entry.id))
			keep_shot(ship)
			gen.crew_beaten(int(ship.entry.id), " at sea")
			get_node("/root/Errands").on_crew_beaten(int(ship.entry.id))
		else:
			gen.order.UnitBeaten(int(ship.entry.id), now)
	elif "ship" in ship:
		left.hold[ship.ship.good] = int(ship.ship.amount)
		if gen and gen.get("order"):
			gen.order.Overboard(0, ship.ship.good, float(ship.ship.amount) - int(ship.ship.amount))
		ship.ship.robbed = true
		ship.ship.amount = 0.0
		ship._lost_to_owner()
	elif ship.has_method("lost_to_owner"):
		ship.lost_to_owner()
	var boat := abandon(ship)
	if boat:
		for g: String in left.hold:
			if int(left.hold[g]) > 0:
				boat.cargo[g] = int(left.hold[g])
		boat.chest = int(left.coins)
	return boat


## The balls of a crew whose ship is being taken stay aboard her (before the books close on the crew).
func keep_shot(ship: Node3D) -> void:
	var gen := _gen()
	if gen and gen.get("order"):
		ship.set_meta("shot", maxi(gen.order.TakeShot(false, int(ship.entry.id), 1 << 20), 0))


## E beside a ship with nobody at her helm: go over and take it.
func take_over(p: Node3D) -> bool:
	if p._boat == null or not fight.is_empty():
		return false
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if b != p._boat and b.sinking < 0.0 and b.ferry == "" and b.global_position.distance_to(p._boat.global_position) < b.reach() + p._boat.reach():
			var from: Vector3 = p.global_position
			var old: Node3D = p.let_go_of_boat()
			if not Transit.shown():
				p.global_position = b.global_position + Vector3.UP
				p._toggle_boat(b)
				return p._boat == b
			Transit.go(p, _over(from, b.deck.to_global(b.deck.clamp_to_deck(b.deck.to_local(from))), old, b), 0.0, p._toggle_boat.bind(b))  # to the rail, over, and to her wheel
			return true
	return false


## Anyone else may take a drifting ship too: a warship or pirate passing close puts a prize crew aboard.
func _claim_adrift(delta: float) -> void:
	_adrift -= delta
	if _adrift > 0.0:
		return
	_adrift = 2.0
	var p := _player()
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		b.look_for_hand(2.0)
		if not b.prize or b.driver or b.captor or b.hand or b.moored or b.sinking >= 0.0 or (p and p.global_position.distance_to(b.global_position) < 40.0):
			continue
		for s: Node3D in get_tree().get_nodes_in_group("order_ship"):
			if not s.disabled() and not boarding(s) and s.global_position.distance_to(b.global_position) < s.hit_radius() + b.hit_radius() + 22.0:  # (alongside: one of them goes over to her helm)
				b.captured_by(s)
				break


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
		var near: bool = (p._boat != null or out.has(fid)) and c.distance_to(Vector2(p.global_position.x, p.global_position.z)) < float(home.radius) + PIRATE_SIGHT
		if near and not out.has(fid):
			var ship := PirateShip.new()
			ship.name = "PirateShip"
			ship.crew_id = fid
			ship.crew_name = f.name
			ship.home = c
			ship.home_radius = float(home.radius)
			ship.home_name = home.name
			_world().add_child(ship)
			var start: Vector2 = c - (Vector2(p.global_position.x, p.global_position.z) - c).normalized() * (float(home.radius) + 160.0)  # (from behind her island: she stood there out of nothing)
			ship.global_position = Vector3(start.x, ship.WATER_Y, start.y)
		elif not near and out.has(fid) and not boarding(out[fid]) and not preload("res://src/view/sight.gd").watched(out[fid], out[fid].global_position):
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
				var lair: Dictionary = gen.ledger.get(f.home, {})  # they sell it at home, for what home can pay
				gen.Books.store(lair, ship.good, float(ship.amount))
				f.wealth += gen.Books.take(lair, float(ship.amount) * Market.price(gen.ledger.get(ship.from, {}), ship.good) * 0.5)
				ship.amount = 0.0


func _island(gen: Node, id: String) -> Dictionary:
	for i in gen.world.islands.size():
		if gen.world.islands[i].get("id", "gen_%d" % i) == id:
			return gen.world.islands[i]
	return {}


## A ship whose rigging chain shot cut (cannonball.gd) gets under way again when the time is up, unless she's being
## boarded, crippled or has struck.
func _rerig() -> void:
	for h: Node in get_tree().get_nodes_in_group("hull"):
		if h.has_meta("dismasted_until") and int(h.get_meta("dismasted_until")) <= Time.get_ticks_msec():
			h.remove_meta("dismasted_until")
			if not boarding(h) and not (h.has_method("disabled") and h.disabled()) and not (h.has_method("surrendered") and h.surrendered()):
				h.hold_still(false)


var _smoke_left := 0.0


## A ship that has taken a beating shows it: a thread of smoke, thicker the worse she is (the nearest few).
func _damage_smoke(delta: float) -> void:
	_smoke_left -= delta
	if _smoke_left > 0.0 or DisplayServer.get_name() == "headless":
		return
	_smoke_left = 0.35
	var p := _player()
	if p == null:
		return
	var n := 0
	for h: Node3D in get_tree().get_nodes_in_group("hull"):
		var share: float = hull_share(h)
		if share > 0.6 or n >= 5 or h == p.get("_boat") or h.global_position.distance_to(p.global_position) > 420.0:
			continue
		n += 1
		var at: Vector3 = h.global_position + h.global_basis.z * randf_range(-0.25, 0.25) * h.hit_radius() + Vector3.UP * 3.0
		Cannonball.puff(_world(), at, Vector3(randf_range(-0.8, 0.8), 4.0, randf_range(-0.8, 0.8)), Color(0.13, 0.12, 0.11, lerpf(0.5, 0.25, share / 0.6)), lerpf(4.0, 2.2, share / 0.6), 3.4, 0.12)


func hull_share(h: Node) -> float:
	if h.get("hull") == null:
		return 1.0
	var full: float = float(h.max_hull) if "max_hull" in h else (float(h.stats.hull) if h.get("stats") is Dictionary else float(h.get_script().get_script_constant_map().get("HULL", 100.0)))
	return float(h.hull) / maxf(full, 1.0)


## How fast a ship can still go with her rigging as it is (chain shot): 1 = whole.
func rigging(h: Node) -> float:
	return RIG_CUT if h.has_meta("rig_cut_until") and int(h.get_meta("rig_cut_until")) > Time.get_ticks_msec() else 1.0


const RIG_CUT := 0.45


## May this one come at you now? Whoever is new to the sea fights one ship at a time.
func may_engage(ship: Node3D) -> bool:
	var p := _player()
	if p == null or Progression.level_for(p.xp) >= 5:
		return true
	return not get_tree().get_nodes_in_group("order_ship").any(func(o: Node3D) -> bool: return o != ship and not o.is_queued_for_deletion() and o.engaged() and not o.disabled())


## How much of her speed the wind lets her make on this heading (0.7 close to it .. 1.1 with it on her side).
func _wind_share(ship: Node3D, fwd: Vector3) -> float:
	var wind: Vector2 = get_node("/root/World").wind_at(Vector2(ship.global_position.x, ship.global_position.z))
	if wind.length() < 0.05:
		return 0.85
	var along := wind.normalized().dot(Vector2(fwd.x, fwd.z))  # (1 = blown along, -1 = right against it)
	return 0.7 + 0.4 * (1.0 - absf(along - 0.1) if along > 0.1 else 1.0 + along - 0.1)


const ROOM := 0.62  ## two hulls keep at least this share of their two half lengths apart, middle to middle
var _hulls: Array = []
var _hulls_at := -1


## No ship sails through another (2026-12-27): whoever comes too close is eased aside, and the way she makes counts for nothing.
func give_way(ship: Node3D, delta: float) -> void:
	if delta <= 0.0 or boarding(ship):
		return
	var helm: Variant = ship.get("_helm")
	if helm and helm.speed > 0.8 and not ship.has_meta("way"):
		ship.rotation.y += _steer_clear(ship, -ship.global_basis.z) * preload("res://src/sim/helm.gd").rate(ship.hit_radius()) * 1.6 * delta
	var frame := Engine.get_physics_frames() / 20
	if frame != _hulls_at:
		_hulls_at = frame
		_hulls = get_tree().get_nodes_in_group("hull")
	var at := ship.global_position
	for o: Variant in _hulls:
		if not is_instance_valid(o) or o == ship or o.is_queued_for_deletion():
			continue
		var off: Vector3 = at - o.global_position
		off.y = 0.0
		var room: float = (ship.hit_radius() + o.hit_radius()) * ROOM
		var d := off.length()
		if d < room and ship.get("_helm") and o.get("_helm") and ship._helm.speed < 0.7 and o._helm.speed < 0.7:
			continue  # (both lie at their moorings)
		if d >= room or d > 60.0 or (o.get("captor") == ship):
			continue
		var out: Vector3 = off / d if d > 0.1 else ship.global_basis.x
		at += out * minf(room - d, (SHOVE if d > room * 0.7 else SHOVE * 3.0) * delta)  # (hull on hull: they scrape past each other)
	ship.global_position = at


const SHOVE := 1.6  ## m/s two hulls that touch are pressed apart


## Somebody at the helm sees another ship on the way ahead and gives her room in time: how far to turn (radians, 0 = the way is clear).
func _steer_clear(ship: Node3D, fwd: Vector3) -> float:
	var turn := 0.0
	var near := INF
	for o: Variant in _hulls:
		if not is_instance_valid(o) or o == ship or o.is_queued_for_deletion():
			continue
		var to: Vector3 = o.global_position - ship.global_position
		to.y = 0.0
		var room: float = (ship.hit_radius() + o.hit_radius()) * ROOM
		var d := to.length()
		if d > room + 45.0 or d >= near or fwd.dot(to) < 0.0:
			continue
		var beside := fwd.cross(to).y  # (+ = on her left)
		if absf(beside) < room * 1.15:
			near = d
			turn = (-1.0 if beside >= 0.0 else 1.0) * clampf(1.0 - (d - room) / 45.0, 0.25, 1.0)
	return turn


## How an enemy ship sails in a fight (2026-12-17, developer: "enhance and fix the in-ocean fighting"): she turns at
## her own rate (the bigger, the slower), closes in, then lies broadside on and circles you at gun range (which way:
## from her name), easing in or out to it. Returns whether her guns bear: you are in range and off her side, where
## the guns are (ships used to slide straight at you bow first and fire out of the bow). Her way is left in meta "way"
## (for lead()).
const TURN := 0.45  ## radians a second a small ship turns
const BEAR := 0.6  ## the guns bear within ~53 degrees of straight out over her side


func sail_at(ship: Node3D, target: Vector3, speed: float, fire_range: float, hit_r: float, delta: float) -> bool:
	var want := target - ship.global_position
	want.y = 0.0
	var dist := want.length()
	var to := want / maxf(dist, 0.01)
	var fwd := -ship.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else to
	var head := to
	if dist < fire_range + hit_r + 20.0:
		var circle := 1.0 if posmod(hash(String(ship.name)), 2) == 0 else -1.0
		head = (to.cross(Vector3.UP) * circle + to * clampf((dist - (fire_range * 0.7 + hit_r)) / 25.0, -0.6, 0.6)).normalized()
	if ship.has_method("_clear_way"):
		head = ship._clear_way(head)
	var rate := TURN / sqrt(maxf(hit_r / 8.0, 1.0))
	var clear := _steer_clear(ship, fwd)
	if clear != 0.0:
		head = fwd.rotated(Vector3.UP, clear * 1.2)
	fwd = fwd.rotated(Vector3.UP, clampf(fwd.signed_angle_to(head, Vector3.UP), -rate * delta, rate * delta))
	# She has weight: she gathers way and loses it (she was at full speed in one step), and the wind decides how much of it she makes.
	var before: float = (ship.get_meta("way") as Vector3).length() if ship.has_meta("way") else (maxf(float(ship._helm.speed), 0.0) if ship.get("_helm") else speed * 0.4)
	var want_way := speed * (0.75 if dist < fire_range + hit_r else 1.0) * rigging(ship) * _wind_share(ship, fwd)
	var way := move_toward(before, want_way, (1.6 if want_way > before else 2.2) * delta)
	var drift: Vector2 = get_node("/root/World").current_at(Vector2(ship.global_position.x, ship.global_position.z))
	ship.global_position += (fwd * way + Vector3(drift.x, 0.0, drift.y)) * delta
	ship.rotation = Vector3(0.0, atan2(-fwd.x, -fwd.z), 0.0)
	ship.set_meta("way", fwd * way)
	give_way(ship, delta)
	return dist < fire_range + hit_r and absf(fwd.dot(to)) < BEAR
