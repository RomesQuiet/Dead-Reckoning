extends "res://tests/test_base.gd"
## People and the land (ADR-013): named things that are really there, what each knows, their walks, what happened and who has heard,
## the past told on arrival, forgetting, directions, chains to places, saving.

const Land := preload("res://src/sim/land.gd")
const ChainGen := preload("res://src/sim/chain_gen.gd")
const Memory := preload("res://src/sim/memory.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await wait(120)
	var land: Node = gen.get_node("Land")
	var world: Node = root.get_node("World")
	var some := 0
	for i in 3:
		var all: Array = land.name_now(i)
		some = maxi(some, all.size())
		var isl: Dictionary = gen.world.islands[i]
		check(all.size() >= 3 and all.all(func(f: Dictionary) -> bool: return str(f.name) != "" and not str(f.name).contains("{") and absf(gen.terrain.terrain.height(f.pos.x, f.pos.z) - f.pos.y) < 1.5), "%s: %d named things, on the ground" % [isl.name, all.size()])
		if i == 0:
			print("  ", ", ".join(all.map(func(f: Dictionary) -> String: return "%s (%s)" % [f.name, f.kind])))
	var all: Array = land.of[0]
	check(all == Land.make(int(gen.world.seed), 0, gen.world.islands[0], gen.terrain.terrain, gen.terrain._biomes[0], gen.get_node("Places").of[0], gen.get_node("Places").family_names(gen.world.islands[0])), "the same names every time")
	var trees: Array = all.filter(func(f: Dictionary) -> bool: return f.kind == "tree")
	for f: Dictionary in trees:
		var origin := Vector2(floorf(f.at.x / 64.0), floorf(f.at.z / 64.0)) * 64.0
		check(Land.Flora.scatter(gen.terrain.terrain, 0, gen.terrain._biomes[0], origin, 64.0).any(func(p: Dictionary) -> bool: return absf(p.x - f.at.x) < 0.01 and absf(p.z - f.at.z) < 0.01), "%s is a tree that grows there" % f.name)
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.role not in ["soldier", "mentor", "trader"] and n.island == gen.world.islands[0].name)
	check(folk.size() >= 3, "islanders")
	var n: Node3D = folk[0]
	check(not land.known(n).is_empty() and land.known(n) == land.known(n), "%s knows %d of them" % [n.real_name, land.known(n).size()])
	check(Land.known(all, "x", Vector2(gen.world.islands[0].pos[0], gen.world.islands[0].pos[1]), "navigator", {"curiosity": 1.0}).size() >= Land.known(all, "x", Vector2(gen.world.islands[0].pos[0], gen.world.islands[0].pos[1]), "farmer", {"curiosity": 0.0}).size(), "a navigator knows more than a farmer who never asks")
	var fond := {}
	for o: Node3D in folk:
		fond = land.haunt(o)
		if not fond.is_empty():
			n = o
			break
	check(not fond.is_empty(), "%s is fond of %s: \"%s\"" % [n.real_name, fond.get("name", "?"), Land.why(n.id, fond) if not fond.is_empty() else ""])
	# a walk there
	land.set_process(false)
	n.doing = "work"
	land.send(n, fond, 60.0)
	check(n.on_errand and Vector2(n._home.x - fond.pos.x, n._home.z - fond.pos.z).length() < 0.1, "they set out for it")
	n.global_position = fond.pos + Vector3(0.5, 0.4, 0)
	n.action = "idle"
	land._walk(n)
	check(n.pastime.kind == "haunt", "and spend a while there")
	n.get_meta("outing").until = -1.0
	land._walk(n)
	check(not n.has_meta("outing") and not n.on_errand, "then go home")

	# what happened, who knows
	land.happened = {}
	var isl: String = gen.world.islands[0].name
	var at: Vector3 = folk[1].global_position
	land.note("kill", at, "Tom Marlow", false, [folk[1]])
	var e: Dictionary = land.happened[isl][0]
	check(land.knows(folk[1], e) and not land.knows(folk[2], e), "who was there knows, who wasn't doesn't")
	var said: String = land.pass_on(folk[1], [folk[1], folk[2]])
	check(land.knows(folk[2], e) and said.contains("Tom Marlow"), "until told: \"%s\"" % said)
	check(land.pass_on(folk[1], [folk[1], folk[2]]) == "", "nobody tells it twice")
	check(land.shuns(folk[1], at) and not land.shuns(folk[0], at + Vector3(30, 0, 0)), "they keep off the spot")
	check(land.ai_note(folk[2]).contains("Tom Marlow"), "and can speak of it")
	var chain := {}
	e.kin = [folk[2].id]
	var facts: Dictionary = root.get_node("Errands").QuestWorld.chain_facts(root.get_node("Errands"), folk[2])
	check(facts.has("dead") and facts.has("spot"), "their quests can be about it (%s)" % str(facts.get("dead", {})))
	for s in 60:
		var words: Dictionary = root.get_node("Errands").QuestWorld.grammar()
		chain = ChainGen.make({"giver": "A", "home": isl, "near": [], "crews": {}, "dead": facts.get("dead", {})}, s, words)
		if chain.motive == "mourn":
			break
	check(chain.get("motive") == "mourn" and chain.steps[0].kind == "place" and [chain.offer, chain.title, chain.steps[0].text, chain.steps[0].after].all(func(t: String) -> bool: return not t.contains("{")), "\"%s\"" % chain.get("offer", ""))
	# walking a place step
	var errands: Node = root.get_node("Errands")
	chain.merge({"giver": folk[2].id, "giver_name": folk[2].real_name, "step": 0})
	player.chains[folk[2].id] = chain
	errands.QuestWorld._make_step(errands, chain)
	check(errands.QuestWorld.markers(player).any(func(m: Dictionary) -> bool: return Vector2(m.pos.x - at.x, m.pos.z - at.z).length() < 0.1), "marked")
	var saved: Dictionary = player.save_state()
	player.load_state(JSON.parse_string(JSON.stringify(saved)))
	check(player.chains.has(folk[2].id) and player.asks.has("chain_" + folk[2].id), "a place step survives a save")
	player.global_position = at + Vector3(2, 0.3, 0)
	errands.QuestWorld._chains_tick(errands, player)
	check(int(player.chains[folk[2].id].step) == 1, "you were there: on to the next step")
	player.chains.clear()
	player.asks.erase("chain_" + folk[2].id)

	# leaving, coming back, forgetting
	e.knows = ["a", "b", "c"]
	land._summarise(isl)
	check(e.knows.is_empty() and e.word > 0.1, "you leave: names go, how far word got stays (%.2f)" % e.word)
	world.clock.minutes += 2 * 1440.0
	land._arrive(isl)
	check(e.word >= 0.59, "two days later most have heard (%.2f)" % e.word)
	land.note("fight", at, "", true, [])
	land.forget(world.clock.minutes + 6 * 1440.0)
	check(land.happened[isl].size() == 2, "yours is still talked of after six days")
	land.forget(world.clock.minutes + 40 * 1440.0)
	check(land.happened.is_empty(), "in the end nobody speaks of it")

	# the past, told when you come
	var made := 0
	for i in mini(gen.world.islands.size(), 8):
		if i > 2:
			continue
		var name: String = gen.world.islands[i].name
		land.told_to[name] = world.clock.day() - 10
		var heads: float = float(gen.ledger.get(gen.world.islands[i].get("id", "gen_%d" % i), {}).get("population", 0.0))
		land._past(i)
		var list: Array = land.happened.get(name, [])
		made += list.size()
		for q: Dictionary in list:
			check(q.event in land.KINDS and float(q.minutes) < world.clock.minutes and (q.event != "pirates" or not gen.order.CrewInfo(int(q.crew)).is_empty()), "%s: %s%s" % [name, q.event, (" of " + str(q.who)) if q.who != "" else ""])
		check(float(gen.ledger.get(gen.world.islands[i].get("id", "gen_%d" % i), {}).get("population", 0.0)) == heads, "and the books are as they were")
		var again: int = list.size()
		land._past(i)
		check(land.happened.get(name, []).size() == again, "told once")
	check(made > 0, "something always happened somewhere (%d)" % made)
	var state: Variant = JSON.parse_string(JSON.stringify(land.save_state()))
	var before := JSON.stringify(land.save_state())
	land.load_state(state)
	check(JSON.stringify(land.save_state()).length() == before.length() or land.happened.size() == state.all.size(), "saved and loaded")
	land.load_state({"all": {"X": [{"event": "nonsense"}, 5]}, "told_to": 3})
	check(land.happened.is_empty(), "nonsense in a save is let go")
	land.name_now(0)
	check(gen.directions(all[0].pos + Vector3(200, 0, 0), all[0].pos + Vector3(3, 0, 0)).contains("by ") or gen.street_at(all[0].pos + Vector3(3, 0, 0)) != "", "directions go by what stands there: %s" % gen.directions(all[0].pos + Vector3(200, 0, 0), all[0].pos + Vector3(3, 0, 0)))

	# memories wear off
	var m := Memory.new()
	m.now = 0.0
	m.remember("small", "bob", -5.0)
	m.remember("small", "player", 5.0)
	m.remember("great", "player", -60.0)
	m.remember("family", "ann", 40.0)
	m.now = 15 * 1440.0
	m.tidy()
	check(not m.has_about("small", "bob") and m.has_about("small", "player"), "after two weeks a trifle between neighbours is gone, one with you is not")
	m.now = 60 * 1440.0
	m.tidy()
	check(not m.has_about("small", "player") and m.has("great") and m.has("family"), "after two months only what mattered")
