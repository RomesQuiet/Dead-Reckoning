extends RefCounted
## Factions (M2.2 v1): the world government and its navy, kingdoms, pirate crews, a rebel movement.
## Made from the seed; who rules each island lives in the Ledger region ("control" = faction id).
## Each day (rules, not the AI): taxes and recruiting, pirate raids, the navy hunting pirates, rebellions
## growing out of unrest, kingdoms annexing independent islands. Results become regional news.
## Pure + deterministic. Data: data/factions.json.

## state = {"factions": {id: faction}} ; faction = {id, kind, name, leader, color, strength, wealth, home, relations: {id: -100..100}}


static func create(seed: int, islands: Array, regions: Dictionary, config: Dictionary, names: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 4242
	var factions := {}
	var free: Array = []  # island ids nobody rules yet (never the start island: you begin somewhere free)
	for isl: Dictionary in islands:
		var id: String = isl.get("id", "gen_%d" % islands.find(isl))
		if id != "start" and regions.has(id):
			free.append(id)
	free.sort_custom(func(a: String, b: String) -> bool: return regions[a].population > regions[b].population)
	var kinds: Dictionary = config.kinds
	# The world government rules the most populous island; its navy is based there.
	var capital: String = free.pop_front() if not free.is_empty() else ""
	factions.government = _make(rng, "government", kinds.government.label, kinds.government, capital, names)
	factions.navy = _make(rng, "navy", kinds.navy.label, kinds.navy, capital, names)
	if capital != "":
		regions[capital].control = "government"
	# Kingdoms: a seat and its nearest free islands.
	for k in rng.randi_range(config.kingdoms[0], config.kingdoms[1]):
		if free.is_empty():
			break
		var seat: String = free.pop_at(rng.randi() % free.size())
		var f := _make(rng, "kingdom_%d" % k, kinds.kingdom.label % regions[seat].name.get_slice(" ", 0), kinds.kingdom, seat, names)
		f.kind = "kingdom"
		f.color = kinds.kingdom.color[k % kinds.kingdom.color.size()]
		factions[f.id] = f
		regions[seat].control = f.id
		var more := rng.randi_range(config.kingdom_islands[0], config.kingdom_islands[1]) - 1
		for m in more:
			if free.is_empty():
				break
			var nearest := _nearest(islands, seat, free)
			free.erase(nearest)
			regions[nearest].control = f.id
	# Pirate crews: each holds a small island as a hideout (outposts first).
	free.sort_custom(func(a: String, b: String) -> bool: return regions[a].population < regions[b].population)
	for c in rng.randi_range(config.pirate_crews[0], config.pirate_crews[1]):
		var crew_name: String = kinds.pirates.label % [config.pirate_adjectives[rng.randi() % config.pirate_adjectives.size()], config.pirate_nouns[rng.randi() % config.pirate_nouns.size()]]
		var base: String = free.pop_front() if not free.is_empty() else ""
		var f := _make(rng, "pirates_%d" % c, crew_name, kinds.pirates, base, names)
		f.kind = "pirates"
		factions[f.id] = f
		if base != "":
			regions[base].control = f.id
	factions.rebels = _make(rng, "rebels", kinds.rebels.label % config.rebel_words[rng.randi() % config.rebel_words.size()], kinds.rebels, "", names)
	# Relations from the kind pair.
	for a: String in factions:
		for b: String in factions:
			if a != b:
				factions[a].relations[b] = _relation(rng, factions[a].kind, factions[b].kind, config.relations)
	for a: String in factions:  # make them symmetric
		for b: String in factions:
			if a < b:
				factions[b].relations[a] = factions[a].relations[b]
	return {"factions": factions}


static func _make(rng: RandomNumberGenerator, id: String, label: String, kind: Dictionary, home: String, names: Dictionary) -> Dictionary:
	return {"id": id, "kind": id, "name": label, "color": kind.color if kind.color is String else kind.color[0],
		"leader": "%s %s" % [names.first_names[rng.randi() % names.first_names.size()], names.last_names[rng.randi() % names.last_names.size()]],
		"strength": rng.randf_range(kind.strength[0], kind.strength[1]), "wealth": rng.randf_range(kind.wealth[0], kind.wealth[1]),
		"home": home, "relations": {}}


static func _relation(rng: RandomNumberGenerator, a: String, b: String, table: Dictionary) -> float:
	var key := "%s-%s" % [a, b] if a <= b else "%s-%s" % [b, a]
	var v: Variant = table.get(key, 0)
	return rng.randf_range(v[0], v[1]) if v is Array else float(v)


static func _nearest(islands: Array, from_id: String, candidates: Array) -> String:
	var from := Vector2.ZERO
	var pos := {}
	for i in islands.size():
		var id: String = islands[i].get("id", "gen_%d" % i)
		pos[id] = Vector2(islands[i].pos[0], islands[i].pos[1])
	from = pos[from_id]
	var best: String = candidates[0]
	for c: String in candidates:
		if pos[c].distance_to(from) < pos[best].distance_to(from):
			best = c
	return best


static func relation(state: Dictionary, a: String, b: String) -> float:
	if a == "" or b == "" or not state.factions.has(a):
		return 0.0
	if a == b:
		return 100.0
	return float(state.factions[a].relations.get(b, 0.0))


## Islands a faction rules.
static func holdings(regions: Dictionary, faction_id: String) -> Array:
	return regions.values().filter(func(r: Dictionary) -> bool: return r.control == faction_id)


## One `days` step of politics. Returns events [{kind, ...}] (also written as regional news).
static func step(state: Dictionary, regions: Dictionary, days: float, minutes: float, rng: RandomNumberGenerator, config: Dictionary) -> Array:
	var events: Array = []
	var f_ids: Array = state.factions.keys()
	f_ids.sort()
	var r_ids: Array = regions.keys()
	r_ids.sort()
	# Money and men: taxes from the islands you rule (they grumble), recruits from wealth, upkeep.
	for fid: String in f_ids:
		var f: Dictionary = state.factions[fid]
		for r: Dictionary in holdings(regions, fid):
			var tax: float = r.population * r.wealth * float(config.tax) * days
			f.wealth += tax
			r.wealth = maxf(r.wealth - tax / maxf(r.population, 1.0), 0.5)
			r.mood = clampf(r.mood - float(config.tax_mood) * days, 0.0, 1.0)
		if fid == "navy":  # the government pays for its navy
			var grant: float = state.factions.government.wealth * 0.01 * days
			state.factions.government.wealth -= grant
			f.wealth += grant
		var recruits: float = f.wealth * float(config.recruit) * days
		f.wealth -= recruits * 5.0
		f.strength += recruits
		f.wealth -= f.strength * float(config.upkeep) * days
		if f.wealth < 0.0:
			f.strength = maxf(f.strength * (1.0 - 0.05 * days), 0.0)  # unpaid fighters leave
			f.wealth = 0.0
	# Pirates raid rich, badly defended islands; the navy may drive them off.
	for fid: String in f_ids:
		var crew: Dictionary = state.factions[fid]
		if crew.kind != "pirates" or crew.strength < 5.0 or rng.randf() > float(config.raid_chance) * days:
			continue
		var target := _raid_target(state, regions, r_ids, fid)
		if target.is_empty():
			continue
		var defence: float = _garrison(state, regions, target) + state.factions.navy.strength * 0.05
		if crew.strength * rng.randf_range(0.5, 1.5) > defence:
			var food: float = target.food * 0.1
			var coins: float = target.wealth * target.population * 0.05
			target.food -= food
			target.wealth *= 0.95
			target.mood = clampf(target.mood - 0.1, 0.0, 1.0)
			crew.wealth += coins
			crew.strength *= 0.97
			_news(target, minutes, "raid", "%s raided %s and sailed off with food and coin." % [crew.name.capitalize(), target.name])
			events.append({"kind": "raid", "by": fid, "on": target.id, "won": true})
		else:
			crew.strength *= 0.85
			_news(target, minutes, "raid", "%s tried to raid %s but were driven off." % [crew.name.capitalize(), target.name])
			events.append({"kind": "raid", "by": fid, "on": target.id, "won": false})
	# The navy hunts the strongest crew.
	var navy: Dictionary = state.factions.navy
	if rng.randf() < float(config.hunt_chance) * days:
		var prey: Dictionary = {}
		for fid: String in f_ids:
			var f: Dictionary = state.factions[fid]
			if f.kind == "pirates" and f.strength > 5.0 and (prey.is_empty() or f.strength > prey.strength):
				prey = f
		if not prey.is_empty():
			var won: bool = navy.strength * 0.2 * rng.randf_range(0.5, 1.5) > prey.strength
			if won:
				prey.strength *= 0.6
				prey.wealth *= 0.7
			else:
				navy.strength = maxf(navy.strength - prey.strength * 0.3, 0.0)
			if prey.home != "" and regions.has(prey.home):
				_news(regions[prey.home], minutes, "hunt", ("The navy smashed %s's ships." if won else "%s beat off a navy squadron.") % prey.name.capitalize())
			events.append({"kind": "hunt", "on": prey.id, "won": won})
	# Rebellion: unrest feeds rebel support; when it outgrows the garrison, the island falls to the rebels.
	var rebels: Dictionary = state.factions.rebels
	for rid: String in r_ids:
		var r: Dictionary = regions[rid]
		if rid == "start" or r.control == "rebels":
			continue
		var support: float = r.get("rebel_support", 0.0)
		support = support + r.population * float(config.rebel_recruit) * days if r.unrest else support * (1.0 - 0.1 * days)
		r.rebel_support = maxf(support, 0.0)
		if r.unrest and r.rebel_support > maxf(_garrison(state, regions, r), 5.0):
			var old: String = r.control
			r.control = "rebels"
			rebels.strength += r.rebel_support
			r.rebel_support = 0.0
			r.mood = clampf(r.mood + 0.2, 0.0, 1.0)  # hope, for now
			_news(r, minutes, "revolt", "Rebels have taken %s!" % r.name)
			events.append({"kind": "revolt", "on": rid, "from": old})
	# Strong kingdoms annex independent islands nearby.
	for fid: String in f_ids:
		var k: Dictionary = state.factions[fid]
		if k.kind != "kingdom" or rng.randf() > float(config.annex_chance) * days:
			continue
		for rid: String in r_ids:
			var r: Dictionary = regions[rid]
			if r.control == "independent" and rid != "start" and k.strength > r.population * 0.05 + 20.0:
				r.control = fid
				_news(r, minutes, "annexed", "%s now flies the flag of the %s." % [r.name, k.name])
				events.append({"kind": "annex", "by": fid, "on": rid})
				break
	return events


static func _raid_target(state: Dictionary, regions: Dictionary, r_ids: Array, crew_id: String) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 0.0
	for rid: String in r_ids:
		var r: Dictionary = regions[rid]
		if r.control == crew_id or r.population <= 0:
			continue
		var score: float = r.wealth * r.population / maxf(_garrison(state, regions, r) + 10.0, 1.0)
		if score > best_score:
			best = r
			best_score = score
	return best


## Fighters guarding a region: its ruler's strength spread over everything it rules.
static func _garrison(state: Dictionary, regions: Dictionary, r: Dictionary) -> float:
	if not state.factions.has(r.control):
		return 0.0
	var f: Dictionary = state.factions[r.control]
	return f.strength / maxf(holdings(regions, f.id).size(), 1.0)


## Your title in a faction you've joined, from your reputation with it ("" below the first rank).
static func rank(config: Dictionary, faction: Dictionary, reputation: float) -> String:
	var ranks: Array = config.kinds[faction.kind if faction.kind in config.kinds else faction.id].ranks
	var title := ""
	for r: Array in ranks:
		if reputation >= r[0]:
			title = r[1]
	return title


## "" if they'd take you in; otherwise why not. Every path is hard: you need a name with them first.
static func join_refusal(config: Dictionary, state: Dictionary, faction_id: String, reputation: float, member_of: Array) -> String:
	for other: String in member_of:
		if other == faction_id:
			return "You're already one of us."
		if relation(state, faction_id, other) < -50.0:
			return "We don't take your kind. Not while you run with %s." % state.factions[other].name
	if reputation < float(config.join_reputation):
		return "Nobody knows your name here. Prove yourself first: fight our enemies, help our people."
	return ""


static func _news(r: Dictionary, minutes: float, kind: String, text: String) -> void:
	for n: Dictionary in r.news:
		if n.kind == kind and minutes - float(n.minutes) < 1440.0:
			return
	r.news.append({"minutes": minutes, "kind": kind, "text": text})
	if r.news.size() > 6:
		r.news.pop_front()
