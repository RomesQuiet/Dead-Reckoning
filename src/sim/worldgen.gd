extends RefCounted
const Traits := preload("res://src/sim/traits.gd")
## World seed (S7, M2.1): seed -> islands (+ the small start island in the real game), their props
## (island_builder.gd format) and their people (character stats, same format as data/npcs/*.json).
## Pure + deterministic: same seed = same world. Config: data/worldgen.json.

const Terrain := preload("res://src/sim/terrain.gd")


## with_start: also make the small start island at the origin (the real game). Without it (the test world)
## the hand-made starter islands sit around the origin and config.reserved keeps them clear.
static func generate(seed: int, config: Dictionary, with_start: bool = false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var islands: Array = []
	var props: Array = []
	var people: Array = []
	var start := {}
	var taken: Array = []
	if with_start:
		var sc: Dictionary = config.start
		var r := rng.randf_range(sc.radius[0], sc.radius[1])
		start = {"id": "start", "name": _island_name(rng, config), "pos": [0.0, 0.0], "radius": r, "template": "start",
			"seed": rng.randi(), "peak": rng.randf_range(sc.peak[0], sc.peak[1]),
			"towns": [{"pos": [0.0, 0.0], "radius": float(sc.town_radius), "height": 2.5}]}
		taken.append({"pos": Vector2.ZERO, "radius": r})
	else:
		taken = config.reserved.map(func(rr: Array) -> Dictionary: return {"pos": Vector2(rr[0], rr[1]), "radius": float(rr[2])})
	for i in rng.randi_range(config.island_count[0], config.island_count[1]):
		# With a start island, the first other island is close enough to see: that's where you sail first.
		var spot := _free_spot(rng, config, taken, config.start.first_island_within if with_start and i == 0 else [])
		if spot.is_empty():
			break  # sea is full
		taken.append(spot)
		var template_id := _weighted(rng, config.templates)
		var t: Dictionary = config.templates[template_id]
		var biome_id := _weighted(rng, config.biomes)
		var island := {"name": _island_name(rng, config), "pos": [spot.pos.x, spot.pos.y], "radius": spot.radius,
			"template": template_id, "biome": biome_id, "seed": rng.randi(),
			"peak": spot.radius * rng.randf_range(config.peak_share[0], config.peak_share[1]) * float(config.biomes[biome_id].peak_mult)}
		# The town faces the middle of the map (where you come from): on the coast, on flattened ground.
		var to_center: Vector2 = -spot.pos.normalized()
		var coast := _coast(Terrain.new([island]), spot.pos, to_center, spot.radius)
		var town_houses := rng.randi_range(t.town.houses[0], t.town.houses[1])
		var town_r := _town_radius(town_houses)
		var town_pos: Vector2 = coast - to_center * (town_r + 30.0)
		var bare := Terrain.new([island])  # the ground before any town flattens it
		island.towns = [{"pos": [town_pos.x, town_pos.y], "radius": town_r, "height": maxf(bare.height(town_pos.x, town_pos.y), 2.5), "kind": "town", "houses": town_houses}]
		island.dock = [coast.x, coast.y]
		island.culture = culture(config, biome_id, int(island.seed))
		island.culture_name = String(config.get("cultures", {}).get(island.culture, {}).get("name", ""))
		# Hamlets inland: more on bigger islands.
		var extra := int(round((spot.radius - 250.0) / float(config.settlement_every) * float(t.settlements) * rng.randf_range(0.7, 1.3)))
		for h in maxi(extra, 0):
			var hamlet := _hamlet_spot(rng, bare, island, t)
			if not hamlet.is_empty():
				island.towns.append(hamlet)
		islands.append(island)
		var dock_from: Vector2 = coast - to_center * 4.0
		var dock_to: Vector2 = coast + to_center * float(config.dock_length)
		props.append({"type": "dock", "name": "GenDock%d" % i, "from": [dock_from.x, dock_from.y], "to": [dock_to.x, dock_to.y], "width": 2.5})
		var first_here := people.size()
		for k in island.towns.size():
			var town: Dictionary = island.towns[k]
			var kind: Dictionary = t[town.kind]
			var at := Vector2(town.pos[0], town.pos[1])
			var houses := _houses(rng, at, float(town.radius), float(town.height), int(town.houses), "%d_%d" % [i, k], config.get("cultures", {}).get(island.culture, {}))
			props += houses
			if town.kind == "town":
				props += _square(rng, at, float(town.radius), float(town.height), kind, i, island.name)
				_for_sale(houses, island.name)
			var homes := houses.filter(func(h: Dictionary) -> bool: return not h.get("for_sale", false))
			for p in _household_count(rng, kind, homes.size()):
				var forced := "navigator" if i == 0 and k == 0 and p == 0 else ""
				people.append(_person(rng, config, kind, island, homes, at, float(town.radius), float(town.height), people.size(), forced))
		_families(rng, config, people, first_here)
	if with_start:
		var toward: Vector2 = Vector2(islands[0].pos[0], islands[0].pos[1]).normalized() if not islands.is_empty() else Vector2.RIGHT
		var extra := _start_contents(rng, config, start, toward)
		islands.push_front(start)
		props = extra.props + props
		people = extra.people + people
	_spread_homes(people)
	return {"seed": seed, "islands": islands, "props": props, "people": people}


## The start island's houses, trees, dock (pointing at the first island) and its two people:
## the mentor (StartMentor: explains things, gives the first job) and the brute (StartBrute).
static func _start_contents(rng: RandomNumberGenerator, config: Dictionary, start: Dictionary, toward: Vector2) -> Dictionary:
	var sc: Dictionary = config.start
	var town: Dictionary = start.towns[0]
	var ground := Terrain.new([start])
	var houses := _houses(rng, Vector2.ZERO, float(town.radius), float(town.height), rng.randi_range(sc.houses[0], sc.houses[1]), "start")
	_for_sale(houses, start.name)  # the last one: houses[0] is the mentor's
	var props: Array = houses.duplicate()
	var coast := _coast(ground, Vector2.ZERO, toward, float(start.radius))
	start.dock = [coast.x, coast.y]
	var dock_from: Vector2 = coast - toward * 4.0
	var dock_to: Vector2 = coast + toward * float(config.dock_length)
	props.append({"type": "dock", "name": "StartDock", "from": [dock_from.x, dock_from.y], "to": [dock_to.x, dock_to.y], "width": 2.5})
	props += _square(rng, Vector2.ZERO, float(town.radius), float(town.height), sc, 999, start.name)
	var people: Array = []
	var mentor := _role_person(rng, config, sc.mentor, start, houses[0].pos if not houses.is_empty() else [4.0, 0.0], float(town.height))
	mentor.routine = [{"from": 21, "to": 7, "place": mentor.home, "doing": "sleep"}, {"from": 7, "to": 21, "place": [mentor.home[0] * 0.5, mentor.home[1] * 0.5], "doing": "work"}]
	# The brute hangs around a real beach, away from the dock, and the mentor tells you which one and how far.
	var beach_dir: Vector2 = toward.rotated(2.2)
	var shore := _coast(ground, Vector2.ZERO, beach_dir, float(start.radius))
	while shore.length() > 10.0 and ground.height(shore.x, shore.y) < 0.8:  # back up onto dry sand
		shore -= beach_dir * 2.0
	mentor.vars = {"brute_where": "%s beach, about %d metres from the village" % [compass(beach_dir), int(round(shore.length() / 10.0)) * 10]}
	people.append(mentor)
	people.append(_role_person(rng, config, sc.brute, start, [shore.x, shore.y], maxf(ground.height(shore.x, shore.y), 0.5)))
	# Villagers: the island isn't empty (a trader first, so there's a shop).
	var homes := houses.slice(1).filter(func(h: Dictionary) -> bool: return not h.get("for_sale", false))
	for k in _household_count(rng, sc, homes.size()):
		people.append(_person(rng, config, sc, start, homes, Vector2.ZERO, float(town.radius), float(town.height), 9000 + k, "trader" if k == 0 else ""))
	return {"props": props, "people": people}


## Nobody's home spot overlaps another's (two bodies in one place get flung by the physics): any two on an
## island closer than HOME_GAP are pushed apart, their sleep/eat spots with them. Deterministic (fixed order).
const HOME_GAP := 1.2


static func _spread_homes(people: Array) -> void:
	for sweep in 4:
		var moved := false
		for i in people.size():
			for j in range(i + 1, people.size()):
				var a: Dictionary = people[i]
				var b: Dictionary = people[j]
				if a.get("island") != b.get("island"):
					continue
				var pa := Vector2(a.home[0], a.home[1])
				var pb := Vector2(b.home[0], b.home[1])
				var d := pa.distance_to(pb)
				if d >= HOME_GAP:
					continue
				var away := (pb - pa).normalized() if d > 0.01 else Vector2.from_angle(j * 2.39996)
				var to: Vector2 = pa + away * HOME_GAP
				for s: Dictionary in b.get("routine", []):
					if s.place[0] == b.home[0] and s.place[1] == b.home[1]:
						s.place = [to.x, to.y]
				b.home = [to.x, to.y]
				moved = true
		if not moved:
			return


## A character's stats for one of the many (a population row, src/bridge/PopulationBridge.cs Person()): the same
## kind of person _person() makes, from what the row already decided (name, role, traits, home, work).
static func background_stats(config: Dictionary, info: Dictionary) -> Dictionary:
	var r: Dictionary = config.roles.get(info.role, config.roles.fisher)
	var stats: Dictionary = config.person.duplicate(true)
	var home: Array = info.home
	var work: Array = info.work
	var start_work: int = info.start_work
	stats.merge({
		"id": info.id, "name": info.name, "hidden_name": true, "role": info.role, "island": info.island,
		"color": info.color, "model": info.model, "traits": info.traits.duplicate(), "coins": info.coins, "wage": r.wage,
		"navigation": 0.0, "grab_chance": r.get("grab_chance", 0.0), "knockdown_chance": r.get("knockdown_chance", 0.0),
		"produces": info.produces, "barks": r.barks, "home": home, "home_y": info.home_y, "family": info.family.duplicate(),
		"background": true,
		"routine": [
			{"from": 12, "to": 13, "place": home, "doing": "eat"},
			{"from": start_work, "to": start_work + 10, "place": work, "doing": "work"},
			{"from": 21, "to": 6, "place": home, "doing": "sleep"}
		],
		"talk": {"persona": "%s on %s in a pirate world. You are %s." % [r.about, info.island, Traits.describe(info.traits)],
			"situation": "You are going about your day on %s." % info.island, "events": _events(config, r)}
	}, true)
	return stats


## How many people live in `homes` houses: a household of per_house people each (at least people[0] if set).
static func _household_count(rng: RandomNumberGenerator, kind: Dictionary, homes: int) -> int:
	var n := int(round(homes * rng.randf_range(kind.per_house[0], kind.per_house[1])))
	return maxi(n, int(kind.get("people", [1])[0]))


## "north-east" etc. for a direction on the map (x = east, z = south: the map draws +z downwards).
static func compass(dir: Vector2) -> String:
	var names := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	var a := fposmod(rad_to_deg(atan2(dir.x, -dir.y)) + 22.5, 360.0)
	return names[int(a / 45.0) % 8]


## Neighbours become families (partners or siblings): the second takes the first's last name and moves in.
static func _families(rng: RandomNumberGenerator, config: Dictionary, people: Array, from: int) -> void:
	var i := from
	while i + 1 < people.size():
		if rng.randf() < float(config.family_chance):
			var a: Dictionary = people[i]
			var b: Dictionary = people[i + 1]
			var kind := "partner" if rng.randf() < 0.6 else "sibling"
			b.name = "%s %s" % [b.name.get_slice(" ", 0), a.name.get_slice(" ", 1)]
			b.home = [a.home[0] + 1.6, a.home[1] + 1.6]
			for s: Dictionary in b.routine:
				if s.doing in ["sleep", "eat"]:
					s.place = b.home
			a.family = [b.id]
			b.family = [a.id]
			a.family_role = kind
			b.family_role = kind
			i += 2
		else:
			i += 1


## "First Last": the first name follows the body (a model file starting with "Female" = a woman's name).
static func first_names_for(config: Dictionary, model: String) -> Array:
	var women: Array = config.get("female_first_names", [])
	return women if not women.is_empty() and model.get_file().begins_with("Female") else config.first_names


static func _full_name(rng: RandomNumberGenerator, config: Dictionary, model: String) -> String:
	return "%s %s" % [first_names_for(config, model)[rng.randi() % first_names_for(config, model).size()], config.last_names[rng.randi() % config.last_names.size()]]


## A person with a fixed role (start island): the role's data over the usual person base, a random name + traits.
static func _role_person(rng: RandomNumberGenerator, config: Dictionary, role: Dictionary, island: Dictionary, home: Array, ground_y: float) -> Dictionary:
	var stats: Dictionary = config.person.duplicate(true)
	for key: String in role:
		if not key in ["traits", "coins", "events", "about", "situation"]:
			stats[key] = role[key]
	var traits := {}
	for trait_name: String in Traits.ALL:
		var span: Array = role.traits.get(trait_name, [0.0, 1.0])
		traits[trait_name] = snappedf(rng.randf_range(span[0], span[1]), 0.01)
	stats.merge({"name": _full_name(rng, config, str(role.get("model", ""))),
		"hidden_name": true, "island": island.name, "color": config.colors[rng.randi() % config.colors.size()],
		"traits": traits, "coins": rng.randi_range(role.coins[0], role.coins[1]), "home": home, "home_y": ground_y}, true)
	if not role.get("talkable", true):
		stats.erase("dialogue")  # like the old Brawler: he doesn't chat, he fights
	if role.has("events"):
		stats.talk = {"persona": "%s on %s in a pirate world. You are %s." % [role.about, island.name, Traits.describe(traits)],
			"situation": role.situation, "events": role.events.duplicate(true)}
	return stats


## Walks from the island's middle toward `dir` until the ground drops into the sea.
static func _coast(ground: RefCounted, center: Vector2, dir: Vector2, radius: float) -> Vector2:
	var p := center
	for step in int(radius * 1.3 / 4.0):
		p = center + dir * step * 4.0
		if ground.height(p.x, p.y) < 0.3:
			return p
	return p


## edge_range [min, max]: the island's shore must be that many metres from the origin (the first island).
static func _free_spot(rng: RandomNumberGenerator, config: Dictionary, taken: Array, edge_range: Array = []) -> Dictionary:
	for attempt in 300:
		var r := rng.randf_range(config.island_radius[0], config.island_radius[1])
		var limit: float = config.world_radius - r
		var pos := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
		if not edge_range.is_empty():
			r = rng.randf_range(config.island_radius[0], config.island_radius[0] * 2.0)  # a modest first island
			pos = Vector2.from_angle(rng.randf() * TAU) * (taken[0].radius + rng.randf_range(edge_range[0], edge_range[1]) + r)
		if pos.length() > limit:
			continue
		var clear := true
		for o: Dictionary in taken:
			if pos.distance_to(o.pos) < r + o.radius + float(config.gap):
				clear = false
				break
		if clear:
			return {"pos": pos, "radius": r}
	return {}


static func _weighted(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var keys: Array = table.keys()
	keys.sort()  # dictionary order must not change the result
	var total := 0.0
	for k: String in keys:
		total += float(table[k].weight)
	var roll := rng.randf() * total
	for k: String in keys:
		roll -= float(table[k].weight)
		if roll <= 0.0:
			return k
	return keys[-1]


static func _island_name(rng: RandomNumberGenerator, config: Dictionary) -> String:
	var word := ""
	for s in rng.randi_range(2, 3):
		word += config.syllables[rng.randi() % config.syllables.size()]
	return "%s %s" % [word.capitalize(), config.island_suffix[rng.randi() % config.island_suffix.size()]]


## Houses in rings round the square (the inner ring first), each facing the middle.
## An island's culture (data/worldgen.json "cultures"): one that fits its biome, picked from its own seed (no rng
## draw, so the rest of the world stays the same). Diversity: whitewash, thatch, timber, adobe, blackstone...
static func culture(config: Dictionary, biome: String, island_seed: int) -> String:
	var all: Array = config.get("cultures", {}).keys().filter(func(k: String) -> bool: return not k.begins_with("_"))
	var fit: Array = all.filter(func(k: String) -> bool: return biome in config.cultures[k].get("biomes", []))
	var pool: Array = fit if not fit.is_empty() else all
	return pool[absi(island_seed) % pool.size()] if not pool.is_empty() else ""


static func _houses(rng: RandomNumberGenerator, town: Vector2, town_r: float, y: float, n: int, tag: String, look: Dictionary = {}) -> Array:
	var walls: Array = look.get("walls", ["#b08a64", "#b89f7a", "#93ab95", "#b8946a", "#c9b79a", "#9c7b5b"])
	var roofs: Array = look.get("roofs", ["#b5523b", "#3b6fb5", "#6a4a8c", "#5b7d3a", "#8c3b3b"])
	var out: Array = []
	var ring := town_r * 0.45
	var start := rng.randf() * TAU
	while out.size() < n:
		var fits := maxi(int(TAU * ring / 20.0), 1)  # about 20 m of street per house
		var here := mini(fits, n - out.size())
		for h in here:
			var angle := start + TAU * h / float(here) + rng.randf_range(-0.08, 0.08)
			var p: Vector2 = town + Vector2.from_angle(angle) * ring
			var face := rad_to_deg(atan2(town.x - p.x, town.y - p.y))
			var size := [rng.randi_range(9, 12), rng.randf_range(5.5, 7.0), rng.randi_range(9, 12)]  # rooms you walk into (island_builder.gd)
			out.append({"type": "house", "name": "GenHouse%s_%d" % [tag, out.size()], "pos": [p.x, p.y], "y": y, "size": size, "rot": face,
				"color": walls[rng.randi() % walls.size()], "roof": roofs[rng.randi() % roofs.size()]})
		ring += 15.0
		start += 0.4
	return out


## Phase 1.6 D6: a town's last house stands empty, for sale (a sign by its door). Nobody lives there.
static func _for_sale(houses: Array, island_name: String) -> void:
	if houses.size() >= 2:
		houses[-1].for_sale = true
		houses[-1].island = island_name


## A town's square: market stalls round a well, and the notice board (wanted posters, D5).
static func _square(rng: RandomNumberGenerator, town: Vector2, town_r: float, y: float, kind: Dictionary, island_i: int, island_name: String) -> Array:
	var well: Vector2 = town + Vector2(town_r * 0.12, town_r * 0.12)  # the very middle stays free: you arrive there
	var board: Vector2 = town + Vector2(-town_r * 0.12, town_r * 0.12)
	var out: Array = [{"type": "tower", "name": "GenWell%d" % island_i, "pos": [well.x, well.y], "y": y, "radius": 0.9, "height": 0.9, "color": "#8a8a80", "roof": "#6b4423"},
		{"type": "board", "name": "GenBoard%d" % island_i, "pos": [board.x, board.y], "y": y, "rot": rad_to_deg(atan2(town.x - board.x, town.y - board.y)), "island": island_name}]
	var n := rng.randi_range(kind.stalls[0], kind.stalls[1])
	for k in n:
		var p: Vector2 = town + Vector2.from_angle(TAU * k / maxf(n, 1) + 0.6) * town_r * 0.22
		out.append({"type": "stall", "name": "GenStall%d_%d" % [island_i, k], "pos": [p.x, p.y], "y": y, "size": [3.2, 2.4, 2.0],
			"rot": rad_to_deg(atan2(town.x - p.x, town.y - p.y)), "color": "#9c7b5b", "roof": ["#c0392b", "#e0b040", "#2980b9", "#ecf0f1"][rng.randi() % 4]})
	return out


## Room for this many houses: the square plus rings of them.
static func _town_radius(houses: int) -> float:
	return 26.0 + 4.5 * houses  # real scale: a plaza ~25 m across, 20 m of street per house


## An inland spot for a hamlet: on dry, not too high ground, away from the island's other settlements.
static func _hamlet_spot(rng: RandomNumberGenerator, ground: RefCounted, island: Dictionary, t: Dictionary) -> Dictionary:
	var center := Vector2(island.pos[0], island.pos[1])
	var houses := rng.randi_range(t.hamlet.houses[0], t.hamlet.houses[1])
	var r := _town_radius(houses)
	for attempt in 40:
		var p: Vector2 = center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, float(island.radius) * 0.7)
		var h: float = ground.height(p.x, p.y)
		if h < 3.0 or h > 1.5 + float(island.peak) * 0.6:
			continue
		var clear := true
		for o: Dictionary in island.towns:
			if p.distance_to(Vector2(o.pos[0], o.pos[1])) < r + float(o.radius) + 120.0:
				clear = false
		if clear:
			return {"pos": [p.x, p.y], "radius": r, "height": h, "kind": "hamlet", "houses": houses}
	return {}


## A generated person: same stats format as data/npcs/*.json, plus "hidden_name" (shown as "Stranger"
## until they introduce themselves) and where they live.
static func _person(rng: RandomNumberGenerator, config: Dictionary, t: Dictionary, island: Dictionary, houses: Array, town: Vector2, town_r: float, ground_y: float, index: int, forced: String = "") -> Dictionary:
	var role: String = t.roles[rng.randi() % t.roles.size()]
	if forced != "":
		role = forced  # every world has a navigator on its first island (hire them: dialogue "Join my crew")
	var r: Dictionary = config.roles[role]
	var stats: Dictionary = config.person.duplicate(true)
	var first_draw := rng.randi()
	var last_draw := rng.randi()
	var traits := {}
	for trait_name: String in Traits.ALL:
		var span: Array = r.traits.get(trait_name, [0.0, 1.0])  # data/worldgen.json roles; a missing one = anything
		traits[trait_name] = snappedf(rng.randf_range(span[0], span[1]), 0.01)
	var home: Vector2 = town + Vector2.from_angle(TAU * index * 0.382) * town_r * 0.3  # no houses: spread round the square
	if not houses.is_empty():
		var h: Dictionary = houses[rng.randi() % houses.size()]
		var door: Vector2 = Vector2(h.pos[0], h.pos[1]).move_toward(town, 8.5)  # in front of its door, toward the square (houses are up to 12 m deep)
		var slot: int = h.get("_residents", 0)  # each housemate their own spot along the front: 0, +1.4, -1.4, +2.8...
		h._residents = slot + 1
		var side: Vector2 = (town - door).normalized().orthogonal()
		home = door + side * 1.4 * ceilf(slot / 2.0) * (1.0 if slot % 2 == 1 else -1.0)
	var work: Vector2 = town + Vector2.from_angle(rng.randf() * TAU) * town_r * 0.8  # town ground is flat
	var start_work := rng.randi_range(6, 9)
	stats.merge({
		"id": "gen_%d" % index, "hidden_name": true, "role": role, "island": island.name,
		"color": config.colors[rng.randi() % config.colors.size()], "model": config.models[rng.randi() % config.models.size()],
		"traits": traits, "coins": rng.randi_range(r.coins[0], r.coins[1]), "wage": r.wage,
		"navigation": snappedf(rng.randf_range(r.navigation[0], r.navigation[1]), 0.01) if r.has("navigation") else 0.0,
		"grab_chance": r.get("grab_chance", 0.0), "knockdown_chance": r.get("knockdown_chance", 0.0), "produces": r.get("produces", ""),
		"barks": r.barks, "home": [home.x, home.y], "home_y": ground_y,
		"routine": [
			{"from": 12, "to": 13, "place": [home.x, home.y], "doing": "eat"},
			{"from": start_work, "to": start_work + 10, "place": [work.x, work.y], "doing": "work"},
			{"from": 21, "to": 6, "place": [home.x, home.y], "doing": "sleep"}
		],
		"talk": {"persona": "%s on %s in a pirate world. You are %s." % [r.about, island.name, Traits.describe(traits)],
			"situation": "You are going about your day on %s." % island.name, "events": _events(config, r)}
	})
	var firsts := first_names_for(config, stats.model)
	stats.name = "%s %s" % [firsts[first_draw % firsts.size()], config.last_names[last_draw % config.last_names.size()]]
	return stats


## The AI-talk events a person reacts to: everyone's + their role's (a navigator can be asked to join the crew).
static func _events(config: Dictionary, role: Dictionary) -> Dictionary:
	var events: Dictionary = config.talk_events.duplicate(true)
	events.merge(role.get("talk_events", {}).duplicate(true))
	return events

