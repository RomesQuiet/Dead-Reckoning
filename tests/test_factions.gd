extends "res://tests/test_base.gd"
## M2.2 factions v1: the world government + navy, kingdoms, pirate crews, rebels. Islands get rulers; daily
## politics (taxes, raids, navy hunts, revolts, annexing); members among the people; your reputation follows
## the information rule; joining is earned, never picked.

const Factions := preload("res://src/sim/factions.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Data := preload("res://src/sim/data.gd")


func run() -> void:
	var wcfg := Data.load_json("res://data/worldgen.json")
	var fcfg := Data.load_json("res://data/factions.json")
	var world := WorldGen.generate(42, wcfg, true)
	var regions := Ledger.create(world.islands, wcfg, 42)
	var state := Factions.create(42, world.islands, regions, fcfg, wcfg)
	var f: Dictionary = state.factions
	var kingdoms := f.values().filter(func(x: Dictionary) -> bool: return x.kind == "kingdom")
	var crews := f.values().filter(func(x: Dictionary) -> bool: return x.kind == "pirates")
	check(f.has("government") and f.has("navy") and f.has("rebels") and kingdoms.size() >= 2 and crews.size() >= 2, "a world government, its navy, %d kingdoms, %d pirate crews and a rebel movement" % [kingdoms.size(), crews.size()])
	print("  e.g. %s, %s, %s (leader %s)" % [kingdoms[0].name, crews[0].name, f.rebels.name, crews[0].leader])
	var state2 := Factions.create(42, world.islands, Ledger.create(world.islands, wcfg, 42), fcfg, wcfg)
	check(JSON.stringify(state) == JSON.stringify(state2), "same seed = same factions")
	check(regions.start.control == "independent", "the start island is free (you begin outside anyone's rule)")
	var ruled := regions.values().filter(func(r: Dictionary) -> bool: return r.control != "independent")
	check(ruled.size() >= 4 and Factions.holdings(regions, "government").size() == 1, "islands have rulers (%d of %d); the government rules one" % [ruled.size(), regions.size()])
	check(Factions.relation(state, "navy", crews[0].id) < -50.0 and Factions.relation(state, "government", "navy") == 100.0 and Factions.relation(state, kingdoms[0].id, "navy") > 0.0, "the navy hunts pirates, serves the government and backs the kingdoms")

	# Politics run on their own.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var events: Array = []
	for d in 30:
		events += Factions.step(state, regions, 1.0, d * 1440.0, rng, fcfg)
	var kinds := {}
	for e: Dictionary in events:
		kinds[e.kind] = kinds.get(e.kind, 0) + 1
	check(kinds.get("raid", 0) > 0 and kinds.get("hunt", 0) > 0, "a month of politics: pirates raid, the navy hunts them (%s)" % str(kinds))
	var news: Array = regions.values().reduce(func(acc: Array, r: Dictionary) -> Array: return acc + r.news, [])
	check(news.any(func(n: Dictionary) -> bool: return n.kind == "raid"), "raids are island news: \"%s\"" % news.filter(func(n: Dictionary) -> bool: return n.kind == "raid")[0].text if news.any(func(n: Dictionary) -> bool: return n.kind == "raid") else "-")
	# Revolt: an angry island with a weak garrison falls to the rebels.
	var target: Dictionary = ruled[0]
	target.unrest = true
	target.mood = 0.1
	target.population = 5000
	state.factions[target.control].strength = 1.0
	Factions.step(state, regions, 1.0, 50000.0, rng, fcfg)
	check(target.control == "rebels" and target.news.any(func(n: Dictionary) -> bool: return n.kind == "revolt"), "unrest + a weak garrison = the rebels take %s" % target.name)
	check(Factions.join_refusal(fcfg, state, "navy", 0.0, []) != "", "you can't just join: \"%s\"" % Factions.join_refusal(fcfg, state, "navy", 0.0, []))
	check(Factions.join_refusal(fcfg, state, "navy", 30.0, [crews[0].id]) != "", "...nor serve two enemies")
	check(Factions.join_refusal(fcfg, state, "navy", 30.0, []) == "" and Factions.rank(fcfg, f.navy, 30.0) == "Recruit" and Factions.rank(fcfg, f.navy, 130.0) == "Officer", "with a name, they take you; rank grows with reputation")

	# In the world: members among the people, reputation by the information rule.
	var gen: Node = main.get_node("Generated")
	await wait(20)
	var members: Array = gen._people.filter(func(n: Node) -> bool: return n.faction != "")
	check(members.size() >= 2, "some islanders serve factions (%d): %s" % [members.size(), ", ".join(members.map(func(n: Node) -> String: return n._stats.faction_label)).substr(0, 120)])
	var victim: Node = members[0]
	var foe_faction := ""
	for fid: String in gen.politics.factions:
		if Factions.relation(gen.politics, fid, victim.faction) < -50.0:
			foe_faction = fid
	victim.set_physics_process(false)
	player.global_position = victim.global_position + Vector3(2, 0, 0)
	player.reputation.clear()
	victim.take_hit(9999, player.global_position, 0.0, "player")
	await wait(2)
	check(player.reputation.get(victim.faction, 0.0) < 0.0, "beat up a %s: their faction hears it from them (%+d)" % [victim._stats.faction_label, int(player.reputation.get(victim.faction, 0.0))])
	check(player.reputation.get(foe_faction, 0.0) == 0.0, "their enemies give you no credit: none of theirs saw it")
	# A witness from the enemy side gives credit.
	var witness: Node = null
	for n: Node in members:
		if n != victim and Factions.relation(gen.politics, n.faction, victim.faction) < -50.0:
			witness = n
	victim._get_up(victim._home)
	if witness:
		witness.set_physics_process(false)
		witness.global_position = victim.global_position + Vector3(5, 0, 0)
		victim.take_hit(9999, player.global_position, 0.0, "player")
		await wait(2)
		check(player.reputation.get(witness.faction, 0.0) > 0.0, "when one of their enemies SEES it, that faction respects you (%+d)" % int(player.reputation.get(witness.faction, 0.0)))
	# Joining in a conversation: refused without a name, accepted with one.
	victim._get_up(victim._home)
	var box: Node = get_first_node_in_group("dialogue_box")
	player.reputation[victim.faction] = 0.0
	box.open(victim)
	var join_i: int = box._choices.map(func(c: Dictionary) -> String: return c.get("action", "")).find("join")
	check(join_i >= 0, "talking to a member, you can ask to join")
	box.choose(join_i)
	check(not victim.faction in player.member_of and victim._bubble.text.contains("Prove yourself"), "with no name they turn you away: \"%s\"" % victim._bubble.text)
	player.reputation[victim.faction] = 30.0
	box.open(victim)
	box.choose(join_i)
	check(victim.faction in player.member_of, "with a name they take you in (%s)" % saves_message())
	# Saved.
	var saves: Node = root.get_node("SaveGame")
	var before := JSON.stringify(gen.politics)
	saves.save_game()
	player.member_of.clear()
	for x: Dictionary in gen.politics.factions.values():
		x.strength = 0.0
	saves.load_game()
	check(JSON.stringify(gen.politics) == before and victim.faction in player.member_of, "factions, your reputation and memberships survive save/load")


func saves_message() -> String:
	return root.get_node("SaveGame").message
