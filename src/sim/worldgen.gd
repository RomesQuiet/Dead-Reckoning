extends RefCounted
## World seed v0 (Phase 1.5 S7): seed -> extra islands, their props (island_builder.gd format) and their
## people (character stats, same format as data/npcs/*.json). Pure + deterministic: same seed = same world.
## Config: data/worldgen.json. The hand-made islands stay; generated ones fill the sea around them.


static func generate(seed: int, config: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var taken: Array = config.reserved.map(func(r: Array) -> Dictionary: return {"pos": Vector2(r[0], r[1]), "radius": float(r[2])})
	var islands: Array = []
	var props: Array = []
	var people: Array = []
	for i in rng.randi_range(config.island_count[0], config.island_count[1]):
		var spot := _free_spot(rng, config, taken)
		if spot.is_empty():
			break  # sea is full
		taken.append(spot)
		var template_id := _weighted(rng, config.templates)
		var t: Dictionary = config.templates[template_id]
		var island := {"name": _island_name(rng, config), "pos": [spot.pos.x, spot.pos.y], "radius": spot.radius, "template": template_id}
		islands.append(island)
		props.append({"type": "island", "name": "GenIsland%d" % i, "pos": island.pos, "radius": spot.radius, "color": t.ground})
		var houses := _houses(rng, spot, t, i)
		props += houses
		props += _trees(rng, spot, t, houses)
		var to_center: Vector2 = -spot.pos.normalized()  # dock points at the middle of the map, where you come from
		var a: Vector2 = spot.pos + to_center * (spot.radius - 1.0)
		var b: Vector2 = spot.pos + to_center * (spot.radius + 12.0)
		props.append({"type": "dock", "name": "GenDock%d" % i, "from": [a.x, a.y], "to": [b.x, b.y], "width": 2.5})
		for p in rng.randi_range(t.people[0], t.people[1]):
			people.append(_person(rng, config, t, island, houses, spot, people.size()))
	return {"seed": seed, "islands": islands, "props": props, "people": people}


static func _free_spot(rng: RandomNumberGenerator, config: Dictionary, taken: Array) -> Dictionary:
	for attempt in 300:
		var r := rng.randf_range(config.island_radius[0], config.island_radius[1])
		var limit: float = config.world_radius - r
		var pos := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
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


static func _houses(rng: RandomNumberGenerator, spot: Dictionary, t: Dictionary, island_i: int) -> Array:
	var out: Array = []
	var n := rng.randi_range(t.houses[0], t.houses[1])
	var start := rng.randf() * TAU
	for h in n:
		var angle := start + TAU * h / maxf(n, 1)
		var p: Vector2 = spot.pos + Vector2(cos(angle), sin(angle)) * spot.radius * 0.5
		var face := rad_to_deg(atan2(spot.pos.x - p.x, spot.pos.y - p.y))
		out.append({"type": "house", "name": "GenHouse%d_%d" % [island_i, h], "pos": [p.x, p.y], "size": [4, 3, 4], "rot": face,
			"color": ["#b08a64", "#b89f7a", "#93ab95", "#b8946a"][rng.randi() % 4], "roof": ["#b5523b", "#3b6fb5", "#6a4a8c"][rng.randi() % 3]})
	return out


static func _trees(rng: RandomNumberGenerator, spot: Dictionary, t: Dictionary, houses: Array) -> Array:
	var out: Array = []
	for k in rng.randi_range(t.trees[0], t.trees[1]):
		var p: Vector2 = spot.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, spot.radius * 0.85)
		var clear := true
		for h: Dictionary in houses:
			clear = clear and p.distance_to(Vector2(h.pos[0], h.pos[1])) > 4.5
		if clear:
			out.append({"type": "tree", "pos": [p.x, p.y]})
	return out


## A generated person: same stats format as data/npcs/*.json, plus "hidden_name" (shown as "Stranger"
## until they introduce themselves) and where they live.
static func _person(rng: RandomNumberGenerator, config: Dictionary, t: Dictionary, island: Dictionary, houses: Array, spot: Dictionary, index: int) -> Dictionary:
	var role: String = t.roles[rng.randi() % t.roles.size()]
	var r: Dictionary = config.roles[role]
	var stats: Dictionary = config.person.duplicate(true)
	var name := "%s %s" % [config.first_names[rng.randi() % config.first_names.size()], config.last_names[rng.randi() % config.last_names.size()]]
	var traits := {}
	for trait_name: String in ["bravery", "aggression", "kindness", "curiosity"]:
		var span: Array = r.traits[trait_name]
		traits[trait_name] = snappedf(rng.randf_range(span[0], span[1]), 0.01)
	var home: Vector2 = spot.pos + Vector2.from_angle(rng.randf() * TAU) * spot.radius * 0.3
	if not houses.is_empty():
		var h: Dictionary = houses[rng.randi() % houses.size()]
		home = Vector2(h.pos[0], h.pos[1]).move_toward(spot.pos, 3.0)  # in front of the house, toward the middle
	home += Vector2.from_angle(TAU * index / 7.0) * 1.8  # housemates never spawn inside each other
	var work: Vector2 = spot.pos + Vector2.from_angle(rng.randf() * TAU) * spot.radius * 0.6
	var start_work := rng.randi_range(6, 9)
	stats.merge({
		"id": "gen_%d" % index, "name": name, "hidden_name": true, "role": role, "island": island.name,
		"color": config.colors[rng.randi() % config.colors.size()], "model": config.models[rng.randi() % config.models.size()],
		"traits": traits, "coins": rng.randi_range(r.coins[0], r.coins[1]), "wage": r.wage,
		"grab_chance": r.get("grab_chance", 0.0), "knockdown_chance": r.get("knockdown_chance", 0.0),
		"barks": r.barks, "home": [home.x, home.y],
		"routine": [
			{"from": 12, "to": 13, "place": [home.x, home.y], "doing": "eat"},
			{"from": start_work, "to": start_work + 10, "place": [work.x, work.y], "doing": "work"},
			{"from": 21, "to": 6, "place": [home.x, home.y], "doing": "sleep"}
		],
		"talk": {"persona": "%s on %s in a pirate world. You are %s." % [r.about, island.name, _describe(traits)],
			"situation": "You are going about your day on %s." % island.name, "events": config.talk_events.duplicate(true)}
	})
	return stats


static func _describe(traits: Dictionary) -> String:
	var words: Array = []
	words.append("kind" if traits.kindness > 0.6 else ("cold" if traits.kindness < 0.3 else "fair"))
	words.append("hot-tempered" if traits.aggression > 0.6 else "calm")
	words.append("brave" if traits.bravery > 0.6 else ("timid" if traits.bravery < 0.3 else "careful"))
	if traits.curiosity > 0.6:
		words.append("curious")
	return ", ".join(words)
