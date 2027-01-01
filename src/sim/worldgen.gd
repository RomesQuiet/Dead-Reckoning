extends RefCounted
const Traits := preload("res://src/sim/traits.gd")
## World seed (S7, M2.1): seed -> islands (+ the small start island in the real game), their props
## (island_builder.gd format) and their people (character stats, same format as data/npcs/*.json).
## Pure + deterministic: same seed = same world. Config: data/worldgen.json.

const Terrain := preload("res://src/sim/terrain.gd")
const TownPlan := preload("res://src/sim/town_plan.gd")
## Bump whenever the same seed makes a different world (islands, towns, people's rows): saves remember it, and a save
## from another builder keeps only you (save_game.gd), since its places and people no longer line up.
## 2 = water + rivers through towns + people made per island (2026-12-04).
const BUILDER := 17  ## 17: rolling town ground, crowns, crooked houses, knolls on the land (2027-01-01); 16: more islands, bigger settlements (2026-12-30); 15: houses with wings, L and T footprints (2026-12-14); 14: softer crags (2026-12-14); 13: crags and gullies on high ground (2026-12-14); 12: lower, less sheer tablelands (2026-12-13); 11: two river channels side by side keep the higher one's banks (2026-12-12); 10: rivers follow the ground down mountainsides (no hanging rivers, falls only at cliffs; 2026-12-12); 9: more docks, benches in squares (2026-12-10); 7: islands twice as far apart in a 100 km sea (2026-12-10); 6: every island's captain keeps one island, so some gain a Marine base (2026-12-08); 5: finer terrain (fine bumps, more ridge octaves; 2026-12-06); 4: islands 1.5x, 2.5x apart, cities up to 375 houses (2026-12-06); 3: Marine bases, fortresses, HQ and shipyards flatten their ground (ADR-005)


## with_start: also make the small start island at the origin (the real game). Without it (the test world)
## the hand-made starter islands sit around the origin and config.reserved keeps them clear.
static func generate(seed: int, config: Dictionary, with_start: bool = false, progress: Callable = Callable()) -> Dictionary:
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
	var count := rng.randi_range(config.island_count[0], config.island_count[1])
	for i in count:
		if progress.is_valid():
			progress.call(float(i) / count)
		# With a start island, the first other island is close enough to see: that's where you sail first.
		var spot := _free_spot(rng, config, taken, config.start.first_island_within if with_start and i == 0 else [])
		if spot.is_empty():
			break  # sea is full
		taken.append(spot)
		# The island's size class picks which kinds of island it can be: an islet is wild or deserted, a city needs room.
		var fits := {}
		for id: String in config.templates:
			var tt: Dictionary = config.templates[id]
			if spot.size in tt.get("sizes", [spot.size]) and (i != 0 or tt.get("first", true)):
				fits[id] = tt
		var template_id := _weighted(rng, fits if not fits.is_empty() else config.templates)
		var t: Dictionary = config.templates[template_id]
		var biome_id := _weighted(rng, config.biomes)
		var island := {"name": _island_name(rng, config), "pos": [spot.pos.x, spot.pos.y], "radius": spot.radius, "size": spot.size,
			"template": template_id, "biome": biome_id, "seed": rng.randi(),
			"peak": spot.radius * rng.randf_range(config.peak_share[0], config.peak_share[1]) * float(config.biomes[biome_id].peak_mult)}
		# The town faces the middle of the map (where you come from): on the coast, on flattened ground.
		var to_center: Vector2 = -spot.pos.normalized()
		var coast := _coast(Terrain.new([island]), spot.pos, to_center, spot.radius)  # (before the rivers: a river isn't the coast)
		var water := Terrain.new([island]).plan_water(0)  # rivers + lakes first: towns are placed round them
		island.rivers = water.rivers
		island.lakes = water.lakes
		var town_houses := bigger(rng.randi_range(t.town.houses[0], t.town.houses[1]))
		var town_r := _town_radius(town_houses)
		var town_pos: Vector2 = coast - to_center * (town_r + 30.0)
		var bare := Terrain.new([island])  # the ground before any town flattens it
		island.towns = [{"pos": [town_pos.x, town_pos.y], "radius": town_r, "height": maxf(bare.height(town_pos.x, town_pos.y), 2.5), "kind": t.town.get("kind", "town"), "houses": town_houses, "exits": [to_center]}]
		island.dock = [coast.x, coast.y]
		island.culture = culture(config, biome_id, int(island.seed))
		island.culture_name = String(config.get("cultures", {}).get(island.culture, {}).get("name", ""))
		islands.append(island)
		var dock_from: Vector2 = coast - to_center * 4.0
		var dock_to: Vector2 = coast + to_center * float(config.dock_length)
		props.append({"type": "dock", "name": "GenDock%d" % i, "from": [dock_from.x, dock_from.y], "to": [dock_to.x, dock_to.y], "width": 2.5})
		var look: Dictionary = config.get("cultures", {}).get(island.culture, {})
		var main_houses := _lay_out(rng, config, island.towns[0], "%d_0" % i, look, props, -to_center, bare, island)
		# Other settlements inland, now the town has its final size: more on bigger islands, hamlets to towns.
		var extra := int(round((spot.radius - 250.0) / float(config.settlement_every) * float(t.settlements) * rng.randf_range(0.7, 1.3)))
		for h in maxi(extra, 0):
			var size_class: String = _weighted_n(rng, t.get("settlement_sizes", {"hamlet": 1}))
			var hamlet := _hamlet_spot(rng, bare, island, config.settlement_classes[size_class])
			if not hamlet.is_empty():
				island.towns.append(hamlet)
		var first_here := people.size()
		for k in island.towns.size():
			var town: Dictionary = island.towns[k]
			var kind: Dictionary = t[town.kind]
			var houses: Array = main_houses if k == 0 else _lay_out(rng, config, town, "%d_%d" % [i, k], look, props, Vector2.ZERO, null, island)
			var at := Vector2(town.pos[0], town.pos[1])
			if town.kind == "town":
				props += _square(rng, at, float(town.height), kind, "%d_%d" % [i, k], island.name, float(config.towns.square_radius), houses.size(), str(island.culture))
				_for_sale(houses, island.name)
			var homes := houses.filter(func(h: Dictionary) -> bool: return not h.get("for_sale", false))
			for p in _household_count(rng, kind, homes.size()):
				if people.size() - first_here >= int(config.get("named_per_island", 24)):
					break  # the rest live as population rows (bodies near you): a body each at load cost 80 ms per person
				var forced := "navigator" if i == 0 and k == 0 and p == 0 else ""
				people.append(_person(rng, config, kind, island, homes, town, people.size(), forced))
		Terrain.trim_water(island)  # no river runs through a town, no lake sits in one
		island.wharves = _wharves(island, float(config.dock_length), i, props)
		_families(rng, config, people, first_here)
	if with_start:
		var toward: Vector2 = Vector2(islands[0].pos[0], islands[0].pos[1]).normalized() if not islands.is_empty() else Vector2.RIGHT
		var extra := _start_contents(rng, config, start, toward)
		islands.push_front(start)
		props = extra.props + props
		people = extra.people + people
	_spread_homes(people)
	for person: Dictionary in people:
		person.erase("_house")
	return {"seed": seed, "islands": islands, "props": props, "people": people}


## The start island's houses, trees, dock (pointing at the first island) and its two people:
## the mentor (StartMentor: explains things, gives the first job) and the brute (StartBrute).
static func _start_contents(rng: RandomNumberGenerator, config: Dictionary, start: Dictionary, toward: Vector2) -> Dictionary:
	var sc: Dictionary = config.start
	var town: Dictionary = start.towns[0]
	var ground := Terrain.new([start])
	town.houses = rng.randi_range(sc.houses[0], sc.houses[1])
	town.kind = "town"
	var props: Array = []
	town.exits = [toward]  # the main road runs down to the dock
	var houses := _lay_out(rng, config, town, "start", {}, props)
	_for_sale(houses, start.name)  # the last one: houses[0] is the mentor's
	var coast := _coast(ground, Vector2.ZERO, toward, float(start.radius))
	start.dock = [coast.x, coast.y]
	var dock_from: Vector2 = coast - toward * 4.0
	var dock_to: Vector2 = coast + toward * float(config.dock_length)
	props.append({"type": "dock", "name": "StartDock", "from": [dock_from.x, dock_from.y], "to": [dock_to.x, dock_to.y], "width": 2.5})
	props += _square(rng, Vector2.ZERO, float(town.height), sc, "999", start.name, float(config.towns.square_radius), houses.size())
	var people: Array = []
	var mentor_home: Vector2 = door_spot(houses[0], 0) if not houses.is_empty() else Vector2(4.0, 0.0)
	var mentor := _role_person(rng, config, sc.mentor, start, [mentor_home.x, mentor_home.y], TownPlan.ground_y(town, mentor_home))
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
		people.append(_person(rng, config, sc, start, homes, town, 9000 + k, "trader" if k == 0 else ""))
	return {"props": props, "people": people}


## Nobody's home spot overlaps another's (two bodies in one place get flung by the physics): any two on an
## island closer than HOME_GAP are pushed apart, their sleep/eat spots with them. Deterministic (fixed order).
const HOME_GAP := 1.2


static func _spread_homes(people: Array) -> void:
	# One pass: each person, in order, takes the nearest free spot round their home (a spiral), so pushes never swing back and forth.
	var placed := {}  # island -> Array[Vector2]
	var houses := {}  # island -> the lived-in houses (a spot must never be inside one)
	for b: Dictionary in people:
		if b.has("_house"):
			var hs: Array = houses.get_or_add(str(b.get("island", "")), [])
			if not hs.has(b._house):
				hs.append(b._house)
	for b: Dictionary in people:
		var isl: String = str(b.get("island", ""))
		var taken: Array = placed.get_or_add(isl, [])
		var home := Vector2(b.home[0], b.home[1])
		var to := home
		var k := 0
		var in_house := func(p: Vector2) -> bool:
			return houses.get(isl, []).any(func(h: Dictionary) -> bool: return _inside_house(h, p))
		while k < 400 and (taken.any(func(t: Vector2) -> bool: return t.distance_to(to) < HOME_GAP) or (k > 0 and in_house.call(to))):
			k += 1
			to = home + Vector2.from_angle(k * 2.39996) * HOME_GAP * 0.5 * sqrt(float(k))
		taken.append(to)
		if to != home:
			for s: Dictionary in b.get("routine", []):
				if s.place[0] == b.home[0] and s.place[1] == b.home[1]:
					s.place = [to.x, to.y]
			b.home = [to.x, to.y]


## Is `p` inside house `h` (its footprint plus 0.6 m)?
static func _inside_house(h: Dictionary, p: Vector2) -> bool:
	var d := p - Vector2(h.pos[0], h.pos[1])
	if d.length() > 12.0:
		return false
	var front := Vector2(sin(deg_to_rad(float(h.rot))), cos(deg_to_rad(float(h.rot))))
	return absf(d.dot(front)) < float(h.size[2]) / 2.0 + 0.6 and absf(d.dot(front.orthogonal())) < float(h.size[0]) / 2.0 + 0.6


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
		"background": true, "stroll": true,
		"routine": [
			{"from": 12, "to": 13, "place": home, "doing": "eat"},
			{"from": start_work, "to": start_work + 10, "place": work, "doing": "work"},
			{"from": start_work + 10, "to": 21, "place": _promenade(home, work), "doing": "stroll"},
			{"from": 21, "to": 6, "place": home, "doing": "sleep"}
		],
		"talk": {"persona": "%s on %s in the age of sail (ships, swords, coins and lanterns; no phones, computers or machines). You are %s." % [r.about, info.island, Traits.describe(info.traits)],
			"situation": "You are going about your day on %s." % info.island, "events": _events(config, r)}
	}, true)
	return stats


## After work people walk part of the way home and linger there (a visible evening walk between work and home).
static func _promenade(home: Array, work: Array) -> Array:
	var way := Vector2(home[0], home[1]) - Vector2(work[0], work[1])
	var share := minf(0.6, 60.0 / maxf(way.length(), 1.0))  # (some live in the next village: not half a day's march)
	return [float(work[0]) + way.x * share, float(work[1]) + way.y * share]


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
			var moved_to: Vector2 = Vector2(a.home[0] + 1.6, a.home[1] + 1.6)
			if a.has("_house"):  # beside their partner at the same door (never into the wall behind it)
				var h: Dictionary = a._house
				moved_to = door_spot(h, h._residents)
				h._residents += 1
			b.home = [moved_to.x, moved_to.y]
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
		stats.talk = {"persona": "%s on %s in the age of sail (ships, swords, coins and lanterns; no phones, computers or machines). You are %s." % [role.about, island.name, Traits.describe(traits)],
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
	var size: String = config.first_island if not edge_range.is_empty() else _weighted(rng, config.island_sizes)  # a modest first island
	var span: Array = config.island_sizes[size].radius
	for attempt in 300:  # the size stays: only the spot is retried (redrawing it each try left the sea full of islets)
		var r := rng.randf_range(span[0], span[1])
		var limit: float = config.world_radius - r
		var pos := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
		if not edge_range.is_empty():
			pos = Vector2.from_angle(rng.randf() * TAU) * (taken[0].radius + rng.randf_range(edge_range[0], edge_range[1]) + r)
		if pos.length() > limit:
			continue
		var clear := true
		for o: Dictionary in taken:
			if pos.distance_to(o.pos) < r + o.radius + float(config.gap):
				clear = false
				break
		if clear:
			return {"pos": pos, "radius": r, "size": size}
	return {}


## A weighted pick from {name: weight}.
static func _weighted_n(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var wrapped := {}
	for k: String in table:
		wrapped[k] = {"weight": table[k]}
	return _weighted(rng, wrapped)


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


## An island's culture (data/worldgen.json "cultures"): one that fits its biome, picked from its own seed (no rng
## draw, so the rest of the world stays the same). Diversity: whitewash, thatch, timber, adobe, blackstone...
static func culture(config: Dictionary, biome: String, island_seed: int) -> String:
	var all: Array = config.get("cultures", {}).keys().filter(func(k: String) -> bool: return not k.begins_with("_"))
	var fit: Array = all.filter(func(k: String) -> bool: return biome in config.cultures[k].get("biomes", []))
	var pool: Array = fit if not fit.is_empty() else all
	return pool[absi(island_seed) % pool.size()] if not pool.is_empty() else ""


## A settlement's streets, signs and houses (src/sim/town_plan.gd), added to `props`; the town remembers its plan,
## street names, districts and street spots (where people stand about). Returns the houses, nearest the middle first.
## inland + bare (the coastal town): if the town came out bigger than planned (walls, a crowded network), it moves
## inland by as much, so its flattened ground still stops at the shore and the dock.
static func _lay_out(rng: RandomNumberGenerator, config: Dictionary, town: Dictionary, tag: String, look: Dictionary, props: Array, inland := Vector2.ZERO, bare: RefCounted = null, island: Dictionary = {}) -> Array:
	var at := Vector2(town.pos[0], town.pos[1])
	var r0 := float(town.radius)
	var plan := TownPlan.make(rng, config.towns, look, at, float(town.radius), float(town.height), int(town.houses), town.get("kind", "town") == "town", tag, town.get("exits", []))
	town.erase("exits")
	if inland != Vector2.ZERO and float(plan.radius) > r0 + 0.5:
		var delta: Vector2 = inland * (float(plan.radius) - r0)
		var base := float(town.height)
		town.pos = [at.x + delta.x, at.y + delta.y]
		TownPlan.shift(plan, delta, maxf(bare.height(town.pos[0], town.pos[1]), 2.5) - base)
	town.plan = plan.plan
	town.walled = plan.walled
	town.gates = plan.gates
	town.hill = plan.hill
	town.height = plan.height
	town.crown = plan.crown
	town.radius = plan.radius
	town.square_r = plan.square_r
	town.rank = TownPlan.rank(config.towns, int(town.houses))
	town.name = _town_name(rng, config, town.rank)
	town.streets = plan.street_names
	town.districts = plan.districts
	town.spots = plan.spots
	town.streets_key = tag  # world_gen.street_at() finds its streets by this
	if island.has("rivers"):
		_river_through(island, town, plan, tag)
	props.append_array(plan.streets)
	props.append_array(plan.signs)
	props.append_array(plan.walls)
	props.append_array(plan.houses)
	if not plan.landmark.is_empty():  # what you know this place by, seen from far off
		var at_mark := Vector2(plan.landmark[0], plan.landmark[1])
		var pick := absi(hash([town.name, tag]))
		props.append({"type": "landmark", "name": "Landmark%s" % tag, "kind": "monument", "seed": pick, "pos": plan.landmark,
			"y": TownPlan.ground_y(town, at_mark), "rot": float(pick % 360), "grow": 1.0 + 0.05 * (pick / 7 % 9), "radius": 4.8 * (1.0 + 0.05 * (pick / 7 % 9)), "roof": "#7c7568", "town": tag, "of": str(town.name)})
	return plan.houses


## A river that meets a settlement runs on through it when its course keeps clear of the middle (the square, where
## you arrive): its water RIVER_BELOW_TOWN under the streets (and still flowing downhill), no house or street spot in
## it, a bridge where a street crosses it. Otherwise Terrain.trim_water stops it at the edge.
static func _river_through(island: Dictionary, town: Dictionary, plan: Dictionary, tag: String) -> void:
	var c := Vector2(town.pos[0], town.pos[1])
	var reach := float(town.radius) * 1.6
	var middle := float(town.get("square_r", 0.0)) + 8.0
	var through: Array = town.get("rivers_through", [])
	for ri in island.rivers.size():
		var pts: Array = island.rivers[ri].pts
		var near := false
		var clear := true
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1])
			var b := Vector2(pts[k + 1][0], pts[k + 1][1])
			var d := c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b))
			near = near or d < reach
			clear = clear and d > middle + float(pts[k][3]) * 0.5
		if not near or not clear:
			continue
		var segs: Array = []  # the river's stretches in this town: [a, b, half width + bank]
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1])
			var b := Vector2(pts[k + 1][0], pts[k + 1][1])
			if c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b)) < reach + 40.0:
				segs.append([a, b, maxf(float(pts[k][3]), float(pts[k + 1][3])) * 0.5 + Terrain.TOWN_BANK])
		var wet := func(p: Vector2, pad: float) -> bool:
			for s: Array in segs:
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) < float(s[2]) + pad:
					return true
			return false
		var dry: Array = plan.houses.filter(func(h: Dictionary) -> bool: return not wet.call(Vector2(h.pos[0], h.pos[1]), Vector2(h.size[0], h.size[2]).length() / 2.0 + 1.0))
		if dry.size() * 2 < plan.houses.size():
			continue  # it would wash away most of the place: it stops at the edge instead (trim_water)
		through.append(ri)
		for k in pts.size():  # under the streets...
			var p := Vector2(pts[k][0], pts[k][1])
			var d := c.distance_to(p)
			if d < reach:
				var flat := 1.0 - smoothstep(float(town.radius), reach, d)
				pts[k][2] = maxf(minf(float(pts[k][2]), lerpf(float(pts[k][2]), TownPlan.ground_y(town, p) - Terrain.RIVER_BELOW_TOWN, flat)), Terrain.WATER_LEVEL)
		for k in range(1, pts.size()):  # ...and still downhill
			pts[k][2] = minf(float(pts[k][2]), float(pts[k - 1][2]))
		plan.houses = dry
		plan.signs = plan.signs.filter(func(g: Dictionary) -> bool: return not wet.call(Vector2(g.pos[0], g.pos[1]), 0.5))
		town.spots = town.spots.filter(func(q: Array) -> bool: return not wet.call(Vector2(q[0], q[1]), 1.5))
		var bridges: Array = []
		for st: Dictionary in plan.streets:  # a bridge where a street crosses
			if st.type != "path":
				continue
			var sa := Vector2(st.from[0], st.from[1])
			var sb := Vector2(st.to[0], st.to[1])
			for s: Array in segs:
				var x: Variant = Geometry2D.segment_intersects_segment(sa, sb, s[0], s[1])
				if x == null:
					continue
				var along := (sb - sa).normalized()
				var flow: Vector2 = (s[1] - s[0]).normalized()
				var span := (float(s[2]) * 2.0 + 2.0) / maxf(absf(along.cross(flow)), 0.35)  # longer when it crosses at a slant
				var t := sa.distance_to(x) / maxf(sa.distance_to(sb), 0.01)
				var y := lerpf(float(st.get("y", town.height)), float(st.get("y2", st.get("y", town.height))), t)
				var from: Vector2 = x - along * span / 2.0
				var to: Vector2 = x + along * span / 2.0
				bridges.append({"type": "bridge", "name": "Bridge%s_%d_%d" % [tag, ri, bridges.size()], "from": [from.x, from.y], "to": [to.x, to.y],
					"width": float(st.width) + 1.0, "y": y, "street": st.get("street", "")})
		if bridges.is_empty():  # no street happens to cross it: a footbridge at the river's nearest point to the square (a town split in two needs one)
			var best := INF
			var at := Vector2.ZERO
			var flow := Vector2.RIGHT
			var half := 1.0
			var water := 0.0
			for k in pts.size() - 1:
				var a := Vector2(pts[k][0], pts[k][1])
				var b := Vector2(pts[k + 1][0], pts[k + 1][1])
				var q := Geometry2D.get_closest_point_to_segment(c, a, b)
				if c.distance_to(q) < best:
					best = c.distance_to(q)
					at = q
					flow = (b - a).normalized()
					half = maxf(float(pts[k][3]), float(pts[k + 1][3])) * 0.5 + Terrain.TOWN_BANK
					water = lerpf(float(pts[k][2]), float(pts[k + 1][2]), a.distance_to(q) / maxf(a.distance_to(b), 0.01))
			if best < INF:
				var across := flow.orthogonal()
				var span := half * 2.0 + 2.0
				bridges.append({"type": "bridge", "name": "Bridge%s_%d_0" % [tag, ri], "from": [(at - across * span / 2.0).x, (at - across * span / 2.0).y],
					"to": [(at + across * span / 2.0).x, (at + across * span / 2.0).y], "width": 2.5, "y": water + 1.4, "street": ""})  # (the deck 1.4 m over THIS water: the ground there is not the town's flat)
		plan.streets.append_array(bridges)
	town.rivers_through = through


## Where someone living in house `h` stands outside: in front of its door (local +Z), housemates beside and behind.
static func door_spot(h: Dictionary, slot: int) -> Vector2:
	var front := Vector2(sin(deg_to_rad(float(h.rot))), cos(deg_to_rad(float(h.rot))))
	# Three abreast, one row behind another, right before the door (a house is at least 4.6 m wide: never in front of a neighbour's).
	var out := 1.6 + 1.25 * (slot / 3)
	var col: float = [0.0, 1.3, -1.3][slot % 3]
	return Vector2(h.pos[0], h.pos[1]) + front * (float(h.size[2]) / 2.0 + out) + front.orthogonal() * col


## Phase 1.6 D6: a town's last house stands empty, for sale (a sign by its door). Nobody lives there.
static func _for_sale(houses: Array, island_name: String) -> void:
	if houses.size() >= 2:
		houses[-1].for_sale = true
		houses[-1].island = island_name


## A town's square: market stalls round a well, and the notice board (wanted posters, D5).
static func _square(rng: RandomNumberGenerator, town: Vector2, y: float, kind: Dictionary, tag: String, island_name: String, sq: float, houses: int, people := "") -> Array:
	var well: Vector2 = town + Vector2(sq * 0.3, sq * 0.3)  # the very middle stays free: you arrive there
	var board: Vector2 = town + Vector2(-sq * 0.3, sq * 0.3)
	var out: Array = [{"type": "tower", "name": "GenWell%s" % tag, "pos": [well.x, well.y], "y": y, "radius": 0.9, "height": 0.9, "color": "#8a8a80", "roof": "#6b4423", "houses": houses, "culture": people},
		{"type": "board", "name": "GenBoard%s" % tag, "pos": [board.x, board.y], "y": y, "rot": rad_to_deg(atan2(town.x - board.x, town.y - board.y)), "island": island_name}]
	var n := mini(rng.randi_range(kind.stalls[0], kind.stalls[1]), 1 + houses / 5)  # a village's square: a stall or two
	for k in n:
		var p: Vector2 = town + Vector2.from_angle(TAU * k / maxf(n, 1) + 0.6) * sq * 0.68
		if p.distance_to(well) < 6.0:  # (in a small square the first stall stood in the fountain)
			p = well + (p - well).normalized() * 6.0
		out.append({"type": "stall", "name": "GenStall%s_%d" % [tag, k], "pos": [p.x, p.y], "y": y, "size": [3.2, 2.4, 2.0],
			"rot": rad_to_deg(atan2(town.x - p.x, town.y - p.y)), "color": "#9c7b5b", "roof": ["#8e4a3c", "#ab8c50", "#4f6b7a", "#d3c8b2"][rng.randi() % 4]})
	for k in 4:  # benches round the square, facing the middle
		var p: Vector2 = town + Vector2.from_angle(TAU * k / 4.0 + 0.6 + TAU / 8.0) * sq * 0.84
		out.append({"type": "bench", "name": "GenBench%s_%d" % [tag, k], "pos": [p.x, p.y], "y": y, "rot": rad_to_deg(atan2(town.x - p.x, town.y - p.y))})
	return out


## More docks than the one by the town: below each settlement's stretch of coast and on the far side of the island,
## where there's a low beach with the sea in front. Boats are sold at every one (island_builder, errands.gd).
static func _wharves(island: Dictionary, dock_length: float, tag: int, props: Array) -> Array:
	var ground := Terrain.new([island])
	var c := Vector2(island.pos[0], island.pos[1])
	var taken: Array[Vector2] = [Vector2(island.dock[0], island.dock[1])]
	var dirs: Array[Vector2] = [(c - taken[0]).normalized()]
	for k in range(1, island.towns.size()):
		dirs.append((Vector2(island.towns[k].pos[0], island.towns[k].pos[1]) - c).normalized())
	for turn: float in [PI / 2.0, -PI / 2.0]:
		dirs.append((taken[0] - c).normalized().rotated(turn))
	var out: Array = []
	for dir: Vector2 in dirs:
		if out.size() >= 3:
			break
		var coast := _coast(ground, c, dir, float(island.radius))
		var inland := ground.height(coast.x - dir.x * 10.0, coast.y - dir.y * 10.0)
		if taken.any(func(o: Vector2) -> bool: return o.distance_to(coast) < 250.0) or inland > 5.0 or inland < 0.3:
			continue
		if [30.0, dock_length, 90.0].any(func(d: float) -> bool: return ground.height(coast.x + dir.x * d, coast.y + dir.y * d) > -0.5):
			continue  # (a pool or a creek, not the open sea; or a dock that would end on a sandbar)
		taken.append(coast)
		var from := coast - dir * 4.0
		var to := coast + dir * dock_length
		props.append({"type": "dock", "name": "GenWharf%d_%d" % [tag, out.size()], "from": [from.x, from.y], "to": [to.x, to.y], "width": 2.5})
		out.append([coast.x, coast.y])
	return out


## Room for this many houses: the square plus ~170 m2 a house (its lot and its share of the streets), with slack.
static func _town_radius(houses: int) -> float:
	return 24.0 + 1.7 * sqrt(houses * 170.0 / PI)  # 10 houses: 63 m, 60: 121 m, 150: 177 m


## A settlement's name: a made-up word and an ending that fits its size ("Korvaton", "Saluport City").
static func _town_name(rng: RandomNumberGenerator, config: Dictionary, rank: String) -> String:
	var word := ""
	for s in rng.randi_range(2, 3):
		word += config.syllables[rng.randi() % config.syllables.size()]
	var ends: Array = config.towns.settlement_words.get(rank, [""])
	return word.capitalize() + String(ends[rng.randi() % ends.size()])


## An inland spot for a hamlet: on dry, not too high ground, away from the island's other settlements.
## Settlements grew by 25 to 100% (developer, 2026-12-30): a hamlet doubles, the biggest city gains a quarter.
static func bigger(houses: int) -> int:
	return int(round(houses * lerpf(2.0, 1.25, clampf((houses - 6) / 150.0, 0.0, 1.0))))


static func _hamlet_spot(rng: RandomNumberGenerator, ground: RefCounted, island: Dictionary, size: Dictionary) -> Dictionary:
	var center := Vector2(island.pos[0], island.pos[1])
	var houses := bigger(rng.randi_range(size.houses[0], size.houses[1]))
	var r := _town_radius(houses)
	for attempt in 40:
		var p: Vector2 = center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, float(island.radius) * 0.7)
		var h: float = ground.height(p.x, p.y)
		if h < 3.0 or h > 1.5 + float(island.peak) * 0.6 or ground.water_at(p.x, p.y) > h - 1.0:
			continue  # (not in a lake or a river either)
		var clear := true
		for o: Dictionary in island.towns:  # flattened grounds (1.6 radii, a town may still grow) never meet
			if p.distance_to(Vector2(o.pos[0], o.pos[1])) < (r * 1.4 + 14.0 + float(o.radius)) * 1.6 + 20.0:
				clear = false
		if clear:
			return {"pos": [p.x, p.y], "radius": r, "height": h, "kind": size.kind, "houses": houses}
	return {}


## A generated person: same stats format as data/npcs/*.json, plus "hidden_name" (shown as "Stranger"
## until they introduce themselves) and where they live.
static func _person(rng: RandomNumberGenerator, config: Dictionary, t: Dictionary, island: Dictionary, houses: Array, settlement: Dictionary, index: int, forced: String = "") -> Dictionary:
	var town := Vector2(settlement.pos[0], settlement.pos[1])
	var town_r: float = settlement.radius
	var ground_y: float = settlement.height
	var house_y := INF  # the floor of the house they sleep in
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
		var fewest: int = houses.map(func(x: Dictionary) -> int: return x.get("_residents", 0)).min()
		var free: Array = houses.filter(func(x: Dictionary) -> bool: return x.get("_residents", 0) == fewest)  # households spread over the houses
		var h: Dictionary = free[rng.randi() % free.size()]
		var slot: int = h.get("_residents", 0)  # each housemate their own spot along the front: 0, +1.4, -1.4, +2.8...
		h._residents = slot + 1
		home = door_spot(h, slot)
		house_y = float(h.get("y", ground_y))
		stats._house = h  # (generate() removes it: only _families needs it)
	var spots: Array = settlement.get("spots", [])
	var work_draw := rng.randf()
	var work: Vector2 = town + Vector2.from_angle(work_draw * TAU) * town_r * 0.8  # town ground is flat
	if not spots.is_empty():
		work = Vector2(spots[int(work_draw * spots.size()) % spots.size()][0], spots[int(work_draw * spots.size()) % spots.size()][1])  # out on a street
	var start_work := rng.randi_range(6, 9)
	stats.merge({
		"id": "gen_%d" % index, "hidden_name": true, "role": role, "island": island.name,
		"color": config.colors[rng.randi() % config.colors.size()], "model": config.models[rng.randi() % config.models.size()],
		"traits": traits, "coins": rng.randi_range(r.coins[0], r.coins[1]), "wage": r.wage,
		"navigation": snappedf(rng.randf_range(r.navigation[0], r.navigation[1]), 0.01) if r.has("navigation") else 0.0,
		"grab_chance": r.get("grab_chance", 0.0), "knockdown_chance": r.get("knockdown_chance", 0.0), "produces": r.get("produces", ""),
		"barks": r.barks, "home": [home.x, home.y], "home_y": house_y if house_y < INF else TownPlan.ground_y(settlement, home),
		"stroll": true,
		"routine": [
			{"from": 12, "to": 13, "place": [home.x, home.y], "doing": "eat"},
			{"from": start_work, "to": start_work + 10, "place": [work.x, work.y], "doing": "work"},
			{"from": start_work + 10, "to": 21, "place": _promenade([home.x, home.y], [work.x, work.y]), "doing": "stroll"},
			{"from": 21, "to": 6, "place": [home.x, home.y], "doing": "sleep"}
		],
		"talk": {"persona": "%s on %s in the age of sail (ships, swords, coins and lanterns; no phones, computers or machines). You are %s." % [r.about, island.name, Traits.describe(traits)],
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

