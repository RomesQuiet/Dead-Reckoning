extends RefCounted
## Factions (M2.2 v1): the world government and its navy, kingdoms, pirate crews, a rebel movement.
## Made from the seed; who rules each island lives in the Ledger region ("control" = faction id).
## Each day (rules, not the AI): taxes and recruiting, pirate raids, the navy hunting pirates, rebellions
## growing out of unrest, kingdoms annexing independent islands. Results become regional news.
## The daily rules (create, step) are C# since Phase 1.7 C2 (csharp/Sim/Factions.cs); the lookups the game's
## menus use stay here. Data: data/factions.json.

## state = {"factions": {id: faction}} ; faction = {id, kind, name, leader, color, strength, wealth, home, relations: {id: -100..100}}


static var _cs: RefCounted


static func _bridge() -> RefCounted:
	if _cs == null:
		_cs = load("res://src/bridge/FactionsBridge.cs").new()
	return _cs


## The factions of a new world (sets each region's "control"). Rules: csharp/Sim/Factions.cs (Phase 1.7 C2).
static func create(seed: int, islands: Array, regions: Dictionary, config: Dictionary, names: Dictionary) -> Dictionary:
	return _bridge().Create(seed, islands, regions, config, names)


static func relation(state: Dictionary, a: String, b: String) -> float:
	if a == "" or b == "" or not state.factions.has(a):
		return 0.0
	if a == b:
		return 100.0
	return float(state.factions[a].relations.get(b, 0.0))


## Islands a faction rules.
static func holdings(regions: Dictionary, faction_id: String) -> Array:
	return regions.values().filter(func(r: Dictionary) -> bool: return r.control == faction_id)


## One `days` step of politics. Returns events [{kind, ...}] (also written as regional news). C#.
static func step(state: Dictionary, regions: Dictionary, days: float, minutes: float, rng: RandomNumberGenerator, config: Dictionary) -> Array:
	var b := _bridge()
	if _rules_of != config.hash():
		_rules_of = config.hash()
		b.Rules(config)
	var out: Array = bytes_to_var(b.Step(var_to_bytes(state.factions.values()), var_to_bytes(regions.values()), days, minutes, rng.state))
	rng.state = out[0]
	for k: Array in [[state.factions.values(), out[1]], [regions.values(), out[2]]]:
		for i in k[0].size():
			k[0][i].merge(k[1][i], true)
	return out[3]


static var _rules_of := 0  ## which rules (their hash) the C# side has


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
