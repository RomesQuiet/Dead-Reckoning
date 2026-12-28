extends RefCounted
## Ships that are given to you (2026-12-28, developer: "make ships able to be given to the player"), and making any ship you have your
## own. A given ship is real: she lies at a dock (a boat.gd with `prize`, like one you took), is saved, and can be sailed at once.
## At a dock's boat seller or a shipyard you make her your own: name, paint and fittings go on her, and your old ship stays in her
## place, with everything done to her: nothing is lost, and you can change back. Nothing comes from nowhere (ADR-009): a trader's
## ship is one less in the island's fleet, a Marine one is paid out of the treasury.

const Order := preload("res://src/sim/order.gd")
const ShipStyle := preload("res://src/sim/ship_style.gd")
const NEAR := 130.0  ## metres from the seller at which a ship of yours can be made your own
const THANKS_AFTER := 2  ## quests of people's own you have seen through before an island thinks of a ship
const FRIEND := 60.0  ## how much a trader must like you to part with one
const POSTS := {"lieutenant": "cutter", "captain": "brig", "vice_admiral": "frigate", "admiral": "frigate", "commander": "frigate"}


static func _gen(p: Node) -> Node:
	return p.get_tree().get_first_node_in_group("world_gen")


const DRY := 150.0  ## a metre too little water at a dock counts as this many metres further away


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


## The dock nearest to a place where a ship this long has water under her (null = none in the world).
static func dock_by(p: Node3D, at: Vector3, length := 20.0) -> Node3D:
	var best: Node3D = null
	var near := INF
	for d: Node3D in p.get_tree().get_nodes_in_group("dock"):
		var end: Vector3 = d.get_meta("to")
		var along: Vector3 = (end - (d.get_meta("from") as Vector3)).normalized()
		var across := along.cross(Vector3.UP) * 6.0
		var far := end.distance_to(at)
		if far < near:
			far += DRY * maxf(minf(_ground_under(p, end + across, along, length), _ground_under(p, end - across, along, length)) + 1.0, 0.0)
		if far < near:
			near = far
			best = d
	return best


## Lays a ship of this class at a dock, where there is most room. Returns her (null = no dock).
static func lay(p: Node3D, cls: String, dock: Node3D, slot := "") -> Node3D:
	var boats := p.get_tree().get_nodes_in_group("boat")
	if dock == null or boats.is_empty():
		return null
	var boat: Node3D = load("res://src/view/boat/boat.tscn").instantiate()
	var k := 1
	var home: Node = boats[0].get_parent()
	while home.has_node("Gift%d" % k):
		k += 1
	boat.name = "Gift%d" % k
	boat.prize = true
	boat.gift = true
	boat.slot = slot if slot != "" else ("boat_player" if cls == "boat" else "pirate_" + cls)
	home.add_child(boat)
	boat.apply_class(cls, {})
	var a: Vector3 = dock.get_meta("from")
	var b: Vector3 = dock.get_meta("to")
	var across := (b - a).cross(Vector3.UP).normalized()
	var length := float(Order.ship(cls).length)
	var best := b + across * 6.0
	var room := -INF
	var along := (b - a).normalized()
	for t: float in [1.0, 0.75, 0.5]:
		for side: float in [1.0, -1.0]:
			var at: Vector3 = a.lerp(b, t) + across * side * 6.0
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
	return boat


## A ship for you, at the dock nearest to `at`. from = who gives her, for the words.
static func give(p: Node3D, cls: String, from: String, at: Vector3, slot := "") -> Node3D:
	var dock := dock_by(p, at, float(Order.ship(cls).length))
	var boat := lay(p, cls, dock, slot)
	if boat == null:
		return null
	var saves := p.get_node("/root/SaveGame")
	saves.announce(p.tr("A ship for you"), p.tr("%s: a %s. She lies at the dock (the gold mark). Sail her, or make her your own ship at the dock's boat seller or a shipyard: your old one stays where she is.") % [from, p.tr(String(Order.ship(cls).label)).to_lower()])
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
	if not gen.order.NavyPays(cls):
		return false
	p.ships_given["navy:" + p.marine_post] = true
	return give(p, cls, p.tr("The Marines"), p.global_position, "marine_" + cls) != null


# ---------------------------------------------------------------- making her yours

## Ships of yours beside your own that lie near `at` (given or taken, nobody else on them).
static func here(p: Node3D, at: Vector3) -> Array:
	return p.get_tree().get_nodes_in_group("boat").filter(func(b: Node3D) -> bool:
		return b.prize and b.sinking < 0.0 and b.driver == null and b.captor == null and b.hand == null and b.souls.is_empty() and Order.ship(b.ship_class).has("player") and b.global_position.distance_to(at) < NEAR)


## She becomes your ship, and your old one takes her place, fittings, name, damage, cargo and all. False = not now.
static func make_mine(p: Node3D, boat: Node3D) -> bool:
	var mine: Node3D = null
	for b: Node3D in p.get_tree().get_nodes_in_group("boat"):
		if not b.prize:
			mine = b
	if mine == null or p._boat != null or mine.sinking >= 0.0 or not boat in here(p, boat.global_position):
		return false
	var old := {"class": p.ship_class, "upgrades": p.upgrades.duplicate(), "look": p.ship_look.duplicate(true)}
	var state: Array = [mine, boat].map(func(b: Node3D) -> Dictionary: return {"at": b.global_transform, "share": float(b.hull) / float(b.stats.hull), "moored": b.moored, "cargo": b.cargo.duplicate(), "bought": b.bought.duplicate()})
	p.ship_class = boat.ship_class
	p.upgrades = boat.kept.get("upgrades", {}).duplicate()
	var look: Dictionary = p.ship_look.duplicate(true)
	look.name = ""  # (the name stays with the ship that had it)
	p.ship_look = ShipStyle.clean(boat.kept.get("look", look))
	mine.apply_class(p.ship_class, p.upgrades, p.ship_style())
	boat.kept = {"upgrades": old.upgrades, "look": old.look}
	boat.slot = "boat_player" if old["class"] == "boat" else "pirate_" + str(old["class"])
	boat.gift = false
	boat.apply_class(old["class"], old.upgrades, ShipStyle.dressed(old.look, old.upgrades, null))
	for k in 2:
		var b: Node3D = [mine, boat][k]
		var s: Dictionary = state[1 - k]
		b.global_transform = s.at
		b.hull = maxf(float(s.share) * float(b.stats.hull), 1.0)
		b.moored = s.moored
		b.cargo = s.cargo
		b.bought = s.bought
		b._speed = 0.0
		b.velocity = Vector3.ZERO
		b.reset_physics_interpolation()
	return true
