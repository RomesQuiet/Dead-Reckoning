extends RefCounted
## Bounty hunters (One Piece style): once your bounty is known where you stand, and where they lie, a real crew sails for you (ADR-023,
## law 3: nobody is there the moment they are chosen). Their ship goes by the order's own clock; then they land, and walk to you.
## player.hunt {crew, island, price, ashore: when they have walked up from the sea}, saved. Static (called from quest_world.gd).

const Order := preload("res://src/sim/order.gd")
const Sfx := preload("res://src/view/sfx.gd")
const MIN := 200.0  ## known bounty (all sides) before anyone hunts you
const EVERY := 1440.0  ## at most once a game day; sooner the bigger your head
const REACH := 30000.0  ## how far off a crew may lie that comes for it
const PACE := 2.5  ## m a game minute on foot


## Game minutes between hunts: a day at the start, down to a quarter of one for a huge head.
static func gap(bounty: float) -> float:
	return EVERY * clampf(2000.0 / maxf(bounty, 1.0), 0.25, 1.0)


## How strong each hunter is (character power): a small head gets dock toughs, a big one gets killers.
static func power(bounty: float) -> float:
	return clampf(4.0 + bounty / 400.0, 4.0, 80.0)


static func known(gen: Node, island: String) -> float:
	var sum := 0.0
	for x: Variant in gen.known_at(island).get("bounty", {}).values():
		sum += float(x)
	return sum


## Who comes for the price on your head (ADR-009: nobody from nowhere): a real crew within a day's sail where your name is known, those with a
## letter of marque first, then the greedy, then the cruel. Not yours, not one lying beaten.
static func who(gen: Node, p: Node3D) -> Dictionary:
	var best := {}
	var score := -INF
	for e: Dictionary in gen.order.Drawable(p.global_position.x, p.global_position.z, REACH, gen.get_node("/root/World").clock.minutes, 200, -1):
		if e.kind != "pirate" or str(e.ship) == "" or int(e.to) >= 0 or int(e.id) == int(p.pirate_crew) or (str(e.get("faction", "")) != "" and e.faction in p.member_of):
			continue
		if int(e.island) < 0 or known(gen, gen.world.islands[int(e.island)].name) < MIN:
			continue
		var s := (3.0 if e.get("corsair", false) else 0.0) + (2.0 if e.nature == "greedy" else (1.0 if e.nature == "cruel" else -5.0)) + float(posmod(hash([int(e.id), int(p.xp)]), 100)) / 100.0
		if s > score and s > 0.0:
			score = s
			best = e
	return best


static func tick(errands: Node, p: Node3D) -> void:
	var gen: Node = errands._gen()
	var raids: Node = gen.get_node_or_null("OrderShips/Raids")
	var here: String = gen.island_on(p.global_position)
	if raids == null or gen.order == null or p._boat != null or here == "":
		return
	var now: float = errands.get_node("/root/World").clock.minutes
	var bounty := known(gen, here)
	if not p.hunt.is_empty():
		_on_the_way(errands, gen, raids, p, here, now)
		return
	if bounty < MIN or now - p.hunted_at < gap(bounty) or raids.parties.values().any(func(q: Dictionary) -> bool: return q.task == "hunt"):
		return
	var crew := who(gen, p)
	if crew.is_empty():
		p.hunted_at = now - gap(bounty) * 0.8  # (nobody about who would: somebody may hear of it later)
		return
	p.hunt = {"crew": int(crew.id), "island": here, "price": int(bounty), "ashore": -1.0}
	gen.order.SendCrew(int(crew.id), gen.island_index(here), now)


static func _on_the_way(errands: Node, gen: Node, raids: Node, p: Node3D, here: String, now: float) -> void:
	var crew: Dictionary = gen.order.CrewInfo(int(p.hunt.crew))
	if crew.is_empty() or str(crew.ship) == "" or known(gen, here) < MIN:  # (beaten on the way, or the price is off your head)
		p.hunt = {}
		p.hunted_at = now
		return
	if here != str(p.hunt.island):  # (you have gone; they follow the word of you)
		if gen.order.CrewAt(int(p.hunt.crew), gen.island_index(str(p.hunt.island)), now):
			p.hunt.merge({"island": here, "ashore": -1.0}, true)
			gen.order.SendCrew(int(p.hunt.crew), gen.island_index(here), now)
		return
	if not gen.order.CrewAt(int(p.hunt.crew), gen.island_index(here), now):
		if int(crew.to) < 0:  # (something held them up: they set out again)
			gen.order.SendCrew(int(p.hunt.crew), gen.island_index(here), now)
		return
	var shore: Array = raids.shore_off(Vector2(p.global_position.x, p.global_position.z))
	if float(p.hunt.ashore) < 0.0:
		var isl: Dictionary = gen.world.islands[gen.island_index(here)]
		var inland := maxf(float(isl.radius) - Vector2(isl.pos[0] - p.global_position.x, isl.pos[1] - p.global_position.z).length(), 0.0)
		p.hunt.ashore = now + (0.0 if not shore.is_empty() else inland / PACE)
	if now < float(p.hunt.ashore):
		return
	_land(errands, gen, raids, p, crew, shore, now)


## They step ashore on the beach nearest you, or come up from it round a corner.
static func _land(errands: Node, gen: Node, raids: Node, p: Node3D, crew: Dictionary, shore: Array, now: float) -> void:
	var spot := Vector2.INF
	if not shore.is_empty():
		spot = (shore[0] as Vector2) - (shore[1] as Vector2) * 7.0
	else:
		spot = Vector2(p.global_position.x, p.global_position.z) + Vector2.from_angle(float(posmod(hash([now, "hunt"]), 628)) / 100.0) * (70.0 + float(posmod(hash([now, "far"]), 40)))
	if gen.terrain.terrain.height(spot.x, spot.y) < 0.3 or not gen.ground_ready(spot.x, spot.y) and DisplayServer.get_name() != "headless":
		return  # (no ground there: try again next second, from another side)
	if shore.is_empty() and not errands.QuestWorld.unseen(p, spot):
		return  # (nobody stands there of a sudden before your eyes)
	if not shore.is_empty() and raids.Transit.shown() and raids._comes_from(shore[0], shore[1], int(crew.id)) == Vector2.INF:
		return
	var bounty := float(p.hunt.price)
	p.hunt = {}
	p.hunted_at = now
	var party: Dictionary = raids.spawn("hunt_%d" % int(now), {"id": int(crew.id), "name": str(crew.name), "nature": str(crew.nature), "members": int(crew.members), "price": int(bounty), "island": gen.island_index(gen.island_on(p.global_position))}, "hunt", spot)
	var each: float = Order.fighters(int(crew.members), float(crew.power))[1]
	for n: Node in party.bodies:
		n._stats.faction_label = "Bounty hunter"
		n.power = clampf(each, power(MIN), power(bounty) * 1.5)
	errands.get_node("/root/SaveGame").announce(errands.tr("Bounty hunters!"), errands.tr("%s of %s heard of the %d coins on your head.") % [str(crew.captain.title), str(crew.name).capitalize(), int(bounty)])
	Sfx.ui(errands.get_tree(), "back_001")


static func clean(d: Variant) -> Dictionary:
	if not d is Dictionary or not d.get("island") is String:
		return {}
	for k: String in ["crew", "price", "ashore"]:
		if not (d.get(k) is float or d.get(k) is int):
			return {}
	return {"crew": int(d.crew), "island": d.island, "price": int(d.price), "ashore": float(d.ashore)}
