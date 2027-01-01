extends RefCounted
## Ships that are given to you (2026-12-28, developer: "make ships able to be given to the player"), and making any ship you have your
## own. A given ship is real: she lies at a dock (a boat.gd with `prize`, like one you took) or is sailed in by one of the givers' people
## while you look on, is saved, and can be sailed at once. At a dock's boat seller or a shipyard you make her your own: that is papers
## only (src/view/fleet.gd): no ship moves or changes, your old one stays where she lies, and you can change back. Nothing comes from nowhere (ADR-009): a trader's
## ship is one less in the island's fleet, a Marine one is one of
## their own, or is laid down for you in a yard and paid out of the treasury.

const Order := preload("res://src/sim/order.gd")
const Fleet := preload("res://src/view/fleet.gd")
const NEAR := 130.0  ## metres from the seller at which a ship of yours can be made your own
const THANKS_AFTER := 2  ## quests of people's own you have seen through before an island thinks of a ship
const FRIEND := 60.0  ## how much a trader must like you to part with one
const POSTS := {"lieutenant": "cutter", "captain": "brig", "vice_admiral": "frigate", "admiral": "frigate", "commander": "frigate"}


static func _gen(p: Node) -> Node:
	return p.get_tree().get_first_node_in_group("world_gen")


const DRY := 8000.0  ## a metre too little water at a dock counts as this many metres further away (at 150 she was laid aground in a hand of water)


## The highest ground under a ship of this length lying at `at` (metres; the sea stands at -0.4).
static func _ground_under(p: Node, at: Vector3, along: Vector3, length: float) -> float:
	var gen := _gen(p)
	if gen == null or gen.get("terrain") == null or gen.terrain.terrain == null:
		return -10.0
	var top := -INF
	for k: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
		var q := at + along * length * k
		top = maxf(top, gen.terrain.terrain.height(q.x, q.z))
	return top


## How far from the middle of the dock she will lie (fleet.gd berth_at: looked at two metres further out, the water seemed deeper than it is).
static func _off(dock: Node3D, length: float) -> float:
	return float(dock.get_meta("width", 2.5)) / 2.0 + maxf(2.8, length * 0.25) / 2.0 + 0.4


## The dock nearest to a place where a ship this long has water under her (null = none in the world).
static func dock_by(p: Node3D, at: Vector3, length := 20.0) -> Node3D:
	var best: Node3D = null
	var near := INF
	for d: Node3D in p.get_tree().get_nodes_in_group("dock"):
		var end: Vector3 = d.get_meta("to")
		var along: Vector3 = (end - (d.get_meta("from") as Vector3)).normalized()
		var across := along.cross(Vector3.UP).normalized() * _off(d, length)
		var far := end.distance_to(at)
		if far < near:
			far += DRY * maxf(minf(_ground_under(p, end + across, along, length), _ground_under(p, end - across, along, length)) + 1.0, 0.0)
		if far < near:
			near = far
			best = d
	return best


## Lays a ship of this class at a dock, where there is most room. Returns her (null = no dock). If you are looking at that dock she is
## sailed in by somebody instead (`from_isle` = whose people): she is on her way when this returns.
static func lay(p: Node3D, cls: String, dock: Node3D, slot := "", from_isle := "") -> Node3D:
	var boats := p.get_tree().get_nodes_in_group("boat")
	if dock == null:
		return null
	var boat := Fleet.make(p.get_tree(), cls, slot, "Gift")
	boat.gift = true
	var a: Vector3 = dock.get_meta("from")
	var b: Vector3 = dock.get_meta("to")
	var across := (b - a).cross(Vector3.UP).normalized()
	var length := float(Order.ship(cls).length)
	var off := _off(dock, length)
	var best := b + across * off
	var room := -INF
	var along := (b - a).normalized()
	for t: float in [1.0, 0.75, 0.5]:
		for side: float in [1.0, -1.0]:
			var at: Vector3 = a.lerp(b, t) + across * side * off
			var free := 60.0 - 40.0 * maxf(_ground_under(p, at, along, length) + 1.0, 0.0)  # (shallow water is no room)
			for o: Node3D in boats:
				if (o.global_position - b).dot(across) * side < 0.0:
					continue  # (on the other side of the planks: in nobody's way, and the end of the dock is where the water is deep)
				free = minf(free, 60.0 + minf(Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length() - (float(Order.ship(o.ship_class).length) + length) * 0.5, 0.0) * 3.0)
			if free > room + 0.5:
				room = free
				best = at
	boat.global_position = Vector3(best.x, boat.global_position.y, best.z)
	p.moor_at_dock(boat, dock)
	boat.reset_physics_interpolation()
	var gen := _gen(p)
	var isle := from_isle if from_isle != "" else (str(gen.island_near(b)) if gen else "")
	boat.lay_in_shot(p.get_node("/root/Errands")._region_named(isle), boat.shot_room(), 0.1)  # (what that island can spare for her guns)
	Fleet.bring(p, boat, dock, isle)
	return boat


## A ship for you, at the dock nearest to `at`. from = who gives her, for the words.
static func give(p: Node3D, cls: String, from: String, at: Vector3, slot := "") -> Node3D:
	var dock := dock_by(p, at, float(Order.ship(cls).length))
	var boat := lay(p, cls, dock, slot)
	if boat == null:
		return null
	var saves := p.get_node("/root/SaveGame")
	saves.announce(p.tr("A ship for you"), (p.tr("%s: a %s. She lies at the dock (the gold mark).") if boat.moored else p.tr("%s: a %s. Somebody is bringing her in to the dock (the gold mark).")) % [from, p.tr(String(Order.ship(cls).label)).to_lower()] + " " + p.tr("Sail her, or make her your own ship at the dock's boat seller or a shipyard: your old one stays where she is."))
	saves.auto.ask("ship")
	preload("res://src/view/sfx.gd").ui(p.get_tree(), "confirmation_001")
	return boat


# ---------------------------------------------------------------- who gives one

## A trader who likes you well may part with one: {"ok", "line"}.
static func ask(p: Node3D, npc: Node) -> Dictionary:
	var gen := _gen(p)
	var i: int = gen.island_index(str(npc.island)) if gen else -1
	var fleet := int(gen.order.Haven(i).get("traders", 0)) if gen and gen.order and i >= 0 else 0
	if p.ships_given.has("island:" + str(npc.island)):
		return {"ok": false, "line": "I gave you one already. Ships don't grow on trees. Well, they do, but slowly."}
	if npc.memory.opinion_of("player") < FRIEND:
		return {"ok": false, "line": "A ship? I like you, but not that much. Do some more for us and ask me again."}
	if fleet < 2:
		return {"ok": false, "line": "I would, but there is hardly a ship left on this island. We need every one."}
	_from_island(p, npc, i)
	return {"ok": true, "line": "You know what? Take the sloop at the dock. You've earned her, and I know she's in good hands."}


static func _from_island(p: Node3D, npc: Node, i: int) -> void:
	p.ships_given["island:" + str(npc.island)] = true
	_gen(p).order.BoatLost(i, false)
	npc.memory.remember("gave_a_ship", "player", 1.0)
	give(p, "sloop", npc.real_name, npc.global_position)


## You have seen a quest of somebody's through (quest_world.chain_done): an island that owes you much gives what it has.
static func thanks(p: Node3D, npc: Node) -> bool:
	var gen := _gen(p)
	if gen == null or gen.order == null or p.chains_done.size() < THANKS_AFTER or p.ships_given.has("island:" + str(npc.island)) or p.ship_class != "boat":
		return false
	var i: int = gen.island_index(str(npc.island))
	if i < 0 or int(gen.order.Haven(i).get("traders", 0)) < 2:
		return false
	_from_island(p, npc, i)
	return true


## A Marine officer gets a ship with the post, once for each post, as soon as the treasury can pay for her.
static func navy(p: Node3D) -> bool:
	var cls: String = POSTS.get(p.marine_post, "")
	var gen := _gen(p)
	if cls == "" or gen == null or gen.order == null or p.ships_given.has("navy:" + p.marine_post):
		return false
	var near: int = gen.island_index(gen.island_near(p.global_position))
	var ready: String = gen.order.OfficerShipReady()
	if ready != "":  # (the one laid down for you is off the slip)
		cls = ready
	else:  # one of theirs, or a new keel
		var deal: Dictionary = gen.order.OfficerShip(cls, near)
		if deal.how == "laid":
			var isle: Dictionary = gen.world.islands[int(deal.island)]
			gen.Books.give(gen.ledger.get(isle.get("id", "gen_%d" % int(deal.island)), {}), float(deal.cost))
			p.get_node("/root/SaveGame").announce(p.tr("A ship is being built for you"), p.tr("The Marines have a %s laid down for you at %s. You hear when she is ready.") % [p.tr(String(Order.ship(cls).label)).to_lower(), isle.name])
		if deal.how != "hull":
			return false
	p.ships_given["navy:" + p.marine_post] = true
	return give(p, cls, p.tr("The Marines"), p.global_position, "marine_" + cls) != null


# ---------------------------------------------------------------- making her yours

## Ships of yours beside your own that lie near `at` (given or taken, nobody else on them).
static func here(p: Node3D, at: Vector3) -> Array:
	return p.get_tree().get_nodes_in_group("boat").filter(func(b: Node3D) -> bool:
		return b.prize and b.ferry == "" and b.sinking < 0.0 and b.driver == null and b.captor == null and b.hand == null and b.souls.is_empty() and Order.ship(b.ship_class).has("player") and b.global_position.distance_to(at) < NEAR)


## She becomes your ship, and your old one takes her place, fittings, name, damage, cargo and all. False = not now.
## Her papers are yours; your old ship stays where she lies, fittings, name, damage, cargo and all. False = not now.
static func make_mine(p: Node3D, boat: Node3D) -> bool:
	var mine := Fleet.own(p.get_tree())
	if p._boat != null or mine != null and mine.sinking >= 0.0 or not boat in here(p, boat.global_position):
		return false
	Fleet.make_own(p, boat)
	return true


