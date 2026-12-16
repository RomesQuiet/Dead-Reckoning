extends RefCounted
## Quests the world gives besides a person's own ask (ROADMAP "Quests and mysteries", 2026-12-14):
##   Q2 notice-board work: wanted crews and rough locals the island's law will pay for, with a deadline.
##   Q4 treasure maps: a spot on land or a wreck on the sea floor, with a clue; got from beaten crews or a board.
##   Q5 bounty hunters (One Piece style): once your bounty is known where you stand, people come for it.
##   Q6 Marine posts: each base/fortress/HQ keeps a pay chest and stores you can take or burn.
## Board jobs live in player.asks like a person's (src/sim/asks.gd terms, failing, the log); the giver is the board.
## Static: called from Errands (src/view/errands.gd) with the nodes it needs. Info rule: a board posts only what its
## island knows (posters = gen.board_posters); hunters come only where your bounty is known (gen.known_at).

const Asks := preload("res://src/sim/asks.gd")
const Sfx := preload("res://src/view/sfx.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")

const BOARD_JOBS := 3
const WANTED_HOURS := 168.0  ## a week to beat a wanted crew
const ROUGH_PAY := 300
const MAP_PRICE := 500  ## a treasure rumour on a board
const MAP_NEAR := 30.0  ## the chest shows when you're this near the spot
const HUNT_MIN := 200.0  ## known bounty (all sides) before anyone hunts you
const HUNT_EVERY := 1440.0  ## at most once a game day; sooner the bigger your head (see hunt_gap)
const FORT_NEAR := 220.0
const FORT_PAY := {"base": 1500, "fortress": 4000, "hq": 12000}

static var _chests := {}  ## map key -> chest node
static var _forts := {}  ## site key -> [chest, stores]


# ---------------------------------------------------------------- Q2 notice boards

## Jobs on a board today: [{kind, giver, giver_name, target?, crew?, text, hours, no_kill, pay}].
static func board_jobs(errands: Node, island: String) -> Array:
	var gen: Node = errands._gen()
	var p: Node = errands._player()
	var out: Array = []
	var giver := "board:%s:" % island
	for c: Dictionary in gen.board_posters(island):
		if c.has("id") and out.size() < 2:
			out.append({"kind": "wanted", "crew": int(c.id), "target_name": "%s %s" % [c.title, String(c.name).capitalize()],
				"pay": int(clampf(float(c.bounty), 500.0, 50000.0)), "hours": WANTED_HOURS, "giver": giver + "crew%d" % int(c.id),
				"text": "WANTED: %s, captain of %s. Beat their crew." % [c.title, String(c.name).capitalize()]})
	for n: Node in errands._folk_on(island):
		if out.size() >= BOARD_JOBS - 1:
			break
		if not n.knocked_out and (n.role in ["thug", "pirate"] or float(n.traits.get("aggression", 0.0)) >= Asks.ROUGH) and n.faction == "":
			out.append({"kind": "bully", "target": n.id, "target_name": n.real_name, "pay": ROUGH_PAY, "hours": 48.0, "no_kill": true,
				"giver": giver + n.id, "text": "Trouble-maker %s. Bring them down, alive." % n.real_name,
				"target_where": errands._where_lives(n, n)})
	for job: Dictionary in out:
		job.giver_name = "Notices of %s" % island
		job.board = island
	return out.filter(func(j: Dictionary) -> bool: return not p.asks.has(j.giver))


## The board's menu lines: take a job, claim a reward, buy a treasure rumour.
static func board_choices(errands: Node, island: String) -> Array:
	var p: Node = errands._player()
	var out: Array = []
	for g: String in p.asks:
		var a: Dictionary = p.asks[g]
		if a.get("board") == island and a.state in ["done", "collected"]:
			out.append({"text": errands.tr("Claim the reward: %s (%d coins)") % [a.target_name, int(a.pay)], "call": claim.bind(errands, g)})
	for job: Dictionary in board_jobs(errands, island):
		out.append({"text": "%s  [%s]" % [errands.tr(job.text), errands.terms_text(job)], "call": take_job.bind(errands, job)})
	if p.coins >= MAP_PRICE:
		out.append({"text": errands.tr("Buy a treasure rumour (%d coins).") % MAP_PRICE, "call": buy_map.bind(errands, island)})
	return out


static func take_job(errands: Node, job: Dictionary) -> void:
	var p: Node = errands._player()
	job.deadline = errands.get_node("/root/World").clock.minutes + float(job.hours) * 60.0
	job.state = "open"
	p.asks[job.giver] = job
	errands._box().close()
	errands.get_node("/root/SaveGame").announce(errands.tr("Job taken"), "%s\n%s" % [errands.tr(job.text), errands.terms_text(job)])
	Sfx.ui(errands.get_tree(), "select_001")


static func claim(errands: Node, giver: String) -> void:
	var p: Node = errands._player()
	var a: Dictionary = p.asks[giver]
	p.asks.erase(giver)
	p.coins += int(a.pay)
	var law: String = errands.law_of(a.board)
	if law != "":
		p.change_reputation(law, 6.0)
	p.gain_xp("board_job")
	errands._box().close()
	success(errands, errands.tr("Job done"), errands.tr("%s: +%d coins") % [a.target_name, int(a.pay)])


## A crew the player beat (sunk, boarded, all down): wanted jobs on it are done; a captain's chart may turn up.
static func on_crew_beaten(errands: Node, crew: int) -> void:
	var p: Node = errands._player()
	if p == null:
		return
	for g: String in p.asks:
		var a: Dictionary = p.asks[g]
		if a.kind == "wanted" and int(a.crew) == crew and a.state == "open":
			a.state = "done"
			errands.get_node("/root/SaveGame").announce(errands.tr("Wanted crew beaten"), errands.tr("Claim the reward at the notices of %s.") % a.board)
	if posmod(hash(["chart", crew]), 2) == 0:
		give_map(errands, "crew%d_%d" % [crew, int(errands.get_node("/root/World").clock.minutes)], errands.tr("in the captain's sea chest"))


# ---------------------------------------------------------------- Q3 the moment

static func success(errands: Node, title: String, text: String) -> void:
	errands.get_node("/root/SaveGame").announce(title, text)
	Sfx.ui(errands.get_tree(), "confirmation_001")


# ---------------------------------------------------------------- Q4 treasure maps

static func buy_map(errands: Node, island: String) -> void:
	var p: Node = errands._player()
	p.coins -= MAP_PRICE
	errands._box().close()
	give_map(errands, "board_%s_%d" % [island, int(errands.get_node("/root/World").clock.minutes)], errands.tr("from a sailor's rumour"))


## A new map: land treasure or a wreck, from the key (same key = same spot). Kept in player.maps (saved).
static func give_map(errands: Node, key: String, source: String) -> void:
	var m := make_map(errands._gen(), key)
	if m.is_empty():
		return
	errands._player().maps.append(m)
	success(errands, errands.tr("Treasure map"), "%s (%s)" % [m.clue, source])


static func make_map(gen: Node, key: String) -> Dictionary:
	var islands: Array = gen.world.islands
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([gen.world.get("seed", 0), "map", key])
	for _try in 40:
		var i := rng.randi_range(1, islands.size() - 1)
		var isl: Dictionary = islands[i]
		var c := Vector2(isl.pos[0], isl.pos[1])
		var a := rng.randf() * TAU
		var wreck := rng.randf() < 0.35
		var at := Vector2.ZERO
		var h := 0.0
		if wreck:  # out from the shore until the floor is 4-14 m down: a diver's depth
			for k in 40:
				at = c + Vector2.from_angle(a) * (float(isl.radius) * 0.8 + k * 25.0)
				h = gen.terrain.terrain.height(at.x, at.y)
				if h < -4.0:
					break
			if h > -4.0 or h < -14.0:
				continue
		else:
			at = c + Vector2.from_angle(a) * float(isl.radius) * rng.randf_range(0.2, 0.7)
			h = gen.terrain.terrain.height(at.x, at.y)
			if h < 2.0 or gen.terrain.terrain.water_at(at.x, at.y) > h:
				continue
		var town: Dictionary = isl.towns[0] if not isl.get("towns", []).is_empty() else {"pos": isl.pos, "name": isl.name}
		var d := at - Vector2(town.pos[0], town.pos[1])
		var clue := ("The wreck of the %s lies off %s, about %d metres %s of %s. Dive for her." if wreck else "On %s: about %d metres %s of %s, dig where the X is.")
		var where: String = town.get("name", isl.name)
		var text: String = clue % ([_ship_name(rng), isl.name, int(round(d.length() / 10.0)) * 10, WorldGen.compass(d), where] if wreck else [isl.name, int(round(d.length() / 10.0)) * 10, WorldGen.compass(d), where])
		return {"key": "map_" + key, "island": isl.name, "x": at.x, "z": at.y, "y": h, "wreck": wreck, "clue": text}
	return {}


static func _ship_name(rng: RandomNumberGenerator) -> String:
	var a := ["Grey", "Silent", "Golden", "Black", "Last", "Drowned", "Wandering", "Crimson"]
	var b := ["Gull", "Widow", "Crown", "Promise", "Lantern", "Serpent", "Mary", "Fortune"]
	return "%s %s" % [a[rng.randi() % a.size()], b[rng.randi() % b.size()]]


static func _maps_tick(errands: Node, p: Node3D) -> void:
	var raids: Node = errands._gen().get_node_or_null("OrderShips/Raids")
	for m: Dictionary in p.maps.duplicate():
		if m.key in p.dug:
			p.maps.erase(m)
			_chests.erase(m.key)
			p.gain_xp("treasure")
			success(errands, errands.tr("Treasure found!"), m.clue)
			continue
		var near := Vector2(p.global_position.x - m.x, p.global_position.z - m.z).length() < MAP_NEAR
		if near and raids and not is_instance_valid(_chests.get(m.key)):
			_chests[m.key] = raids._chest(Vector3(m.x, float(m.get("y", 0.0)), m.z), m.key)


## For the HUD and map: where your maps point (the map IS what you were told).
static func markers(p: Node) -> Array:
	var out: Array = []
	for m: Dictionary in p.maps:
		out.append({"name": "X", "pos": Vector3(m.x, float(m.get("y", 0.0)), m.z)})
	for g: String in p.asks:
		var a: Dictionary = p.asks[g]
		if a.get("kind") == "delivery" and a.get("state") == "open":  # (2026-12-16) a contract: the island's dock town
			for isl: Dictionary in p.get_tree().get_first_node_in_group("world_gen").world.islands:
				if isl.name == a.to and not isl.get("towns", []).is_empty():
					out.append({"name": p.tr("Deliver: %s") % a.to, "pos": Vector3(isl.towns[0].pos[0], 0.0, isl.towns[0].pos[1])})
		if a.get("state") == "open" and a.has("target"):
			for n: Node3D in p.get_tree().get_nodes_in_group("npc"):
				if n.id == a.target and not n.dead:
					out.append({"name": a.get("target_name", "?"), "pos": n._home})
	return out


# ---------------------------------------------------------------- Q5 bounty hunters

## Game minutes between hunts: a day at the start, down to a quarter of one for a huge head.
static func hunt_gap(bounty: float) -> float:
	return HUNT_EVERY * clampf(2000.0 / maxf(bounty, 1.0), 0.25, 1.0)


## How strong each hunter is (character power): a small head gets dock toughs, a big one gets killers.
static func hunter_power(bounty: float) -> float:
	return clampf(4.0 + bounty / 400.0, 4.0, 80.0)


static func _hunt_tick(errands: Node, p: Node3D) -> void:
	var gen: Node = errands._gen()
	if p._boat != null or gen.island_on(p.global_position) == "":
		return
	var raids: Node = gen.get_node_or_null("OrderShips/Raids")
	if raids == null:
		return
	var bounty := 0.0
	for f: String in gen.known_at(gen.island_on(p.global_position)).bounty:
		bounty += float(gen.known_at(gen.island_on(p.global_position)).bounty[f])
	var now: float = errands.get_node("/root/World").clock.minutes
	if bounty < HUNT_MIN or now - p.hunted_at < hunt_gap(bounty):
		return
	for key: String in raids.parties:
		if raids.parties[key].task == "hunt":
			return
	var a := Vector2.from_angle(float(posmod(hash([now, "hunt"]), 628)) / 100.0) * 45.0
	var spot := Vector2(p.global_position.x, p.global_position.z) + a
	if gen.terrain.terrain.height(spot.x, spot.y) < 0.5:
		return  # sea there: try again next second
	p.hunted_at = now
	var leader: String = ["Iron", "Red", "Mad", "Black", "Silver", "Laughing"][posmod(hash([now, "a"]), 6)] + " " + ["Jack", "Rosa", "Bram", "Nell", "Tomas", "Ada"][posmod(hash([now, "b"]), 6)]
	var party: Dictionary = raids.spawn("hunt_%d" % int(now), {"id": -1, "name": leader, "nature": "cruel"}, "hunt", spot)
	for n: Node in party.bodies:
		n.remove_meta("pirate_of")
		n._stats.faction_label = "Bounty hunter"
		n.power = hunter_power(bounty)
	errands.get_node("/root/SaveGame").announce(errands.tr("Bounty hunters!"), errands.tr("%s's hunters heard of the %d coins on your head.") % [leader, int(bounty)])
	Sfx.ui(errands.get_tree(), "back_001")


# ---------------------------------------------------------------- Q6 Marine posts

static func _forts_tick(errands: Node, p: Node3D) -> void:
	var gen: Node = errands._gen()
	var name: String = gen.island_on(p.global_position)
	var i: int = gen.island_index(name) if name != "" else -1
	if i < 0:
		return
	var sites: Array = gen.world.islands[i].get("sites", [])
	for s in sites.size():
		var site: Dictionary = sites[s]
		if not FORT_PAY.has(site.kind):
			continue
		var key := "fort_%d_%d" % [i, s]
		var at := Vector2(site.pos[0], site.pos[1])
		if at.distance_to(Vector2(p.global_position.x, p.global_position.z)) > FORT_NEAR or _forts.has(key) and is_instance_valid(_forts[key][0]):
			continue
		var taken: Dictionary = p.forts.get(key, {})
		var dir := Vector2(site.dir[0], site.dir[1]).normalized()
		var nodes: Array = []
		for part: Array in [["fort_chest", dir * 3.0, "#3a2a1a"], ["stores", -dir * 3.0, "#7a6a48"]]:
			if taken.get(part[0], false):
				nodes.append(null)
				continue
			var n := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.0, 0.6, 0.7) if part[0] == "fort_chest" else Vector3(1.6, 1.2, 1.2)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(part[2])
			box.material = mat
			n.mesh = box
			n.add_to_group("interactable")
			n.set_meta("kind", part[0])
			n.set_meta("fort", key)
			n.set_meta("fort_kind", site.kind)
			n.set_meta("island", name)
			gen.add_child(n)
			var spot: Vector2 = at + part[1]
			n.global_position = Vector3(spot.x, gen.terrain.terrain.height(spot.x, spot.y) + box.size.y / 2.0, spot.y)
			nodes.append(n)
		_forts[key] = nodes if nodes.any(func(n: Variant) -> bool: return n != null) else [Node3D.new()]


## E on a Marine pay chest or stores. Seen = the Marines know (bounty); both = the post is raided.
static func use_fort(errands: Node, n: Node3D) -> void:
	var p: Node = errands._player()
	var key: String = n.get_meta("fort")
	var what: String = n.get_meta("kind")
	var t: Dictionary = p.forts.get(key, {})
	t[what] = true
	p.forts[key] = t
	var seen: bool = errands._seen_doing(n)
	if what == "fort_chest":
		var pay: int = FORT_PAY[n.get_meta("fort_kind")]
		p.coins += pay
		errands.get_node("/root/SaveGame").say(errands.tr("The Marines' pay chest: %d coins.") % pay)
	else:
		errands.get_node("/root/SaveGame").say(errands.tr("You set the stores alight."))
		Sfx.at(n, ["chop"])
	if seen:
		p.change_reputation("navy", -25.0)
	n.queue_free()
	if t.get("fort_chest", false) and t.get("stores", false):
		p.gain_xp("fort")
		p.deed_of_note("rob")
		var r: Dictionary = errands._region_named(n.get_meta("island"))
		if r.has("news"):
			r.news.append({"minutes": errands.get_node("/root/World").clock.minutes, "kind": "battle", "text": "The Marine post on %s was raided: pay taken, stores burnt." % n.get_meta("island")})
		success(errands, errands.tr("Marine post raided"), errands.tr("Pay taken, stores burnt. Word will spread."))


# ---------------------------------------------------------------- once a second, from Errands

static func tick(errands: Node, p: Node3D) -> void:
	_maps_tick(errands, p)
	_hunt_tick(errands, p)
	_forts_tick(errands, p)
