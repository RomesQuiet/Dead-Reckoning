extends "res://tests/test_base.gd"
## People remember what was done to them, and ask you to do something about it (2026-12-26): real crews, real days; the same
## victims every time; a quest about THAT crew; it is settled when you settle it; and it counts when it was you.

const Wrongs := preload("res://src/view/wrongs.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var errands: Node = root.get_node("Errands")
	var world := root.get_node("World")
	var QuestWorld: GDScript = load("res://src/view/quest_world.gd")
	await wait(30)
	# the world's own books make wrongs
	var made := 0
	for d in 12:
		world.clock.minutes += 1440.0
		gen._order_news(gen.order.AdvanceWorld(world.clock.minutes, d, 0.0, false, gen.ledger, gen.shipments, ""))
		for w: Dictionary in gen.order.TakeWrongs():
			made += 1
			Wrongs.note(gen, gen.world.islands[int(w.island)].name, w)
			check(gen.order.CrewInfo(int(w.crew)).get("name", w.name) == w.name, "it was a real crew") if made == 1 else null
	check(made > 5 and gen.wrongs.size() > 2, "in twelve days crews wronged people on %d islands (%d times)" % [gen.wrongs.size(), made])

	# on your island: some carry it, always the same ones
	var crew := {}
	for e: Dictionary in gen.order.Nearby(0.0, 0.0, 400000.0, world.clock.minutes):
		if e.kind == "pirate" and not e.corsair and e.tier == "small":
			crew = e
			break
	var home := ""
	var folk: Array = []
	for n: Node in get_nodes_in_group("npc"):
		if n.island != "" and not str(n.name).begins_with("Start"):
			home = n.island if home == "" else home
	for n: Node in gen._people:
		if is_instance_valid(n) and n.island == home:
			folk.append(n)
	gen.wrongs = {}
	var victims: Array = []
	for k in 12:  # (a hamlet of a dozen: who suffers is chance; a day on which somebody does)
		gen.wrongs = {}
		Wrongs.note(gen, home, {"kind": "raid", "crew": int(crew.id), "name": str(crew.name), "captain": str(crew.captain.name), "minutes": world.clock.minutes - 1440.0 - k})
		victims = folk.filter(func(n: Node) -> bool: return not Wrongs.of(gen, n).is_empty())
		if victims.size() >= 2:
			break
	var again: Array = folk.filter(func(n: Node) -> bool: return not Wrongs.of(gen, n).is_empty())
	check(victims.size() > 0 and victims.size() < folk.size() and victims == again, "%d of %d people of %s carry it, always the same" % [victims.size(), folk.size(), home])
	var v: Node = victims[0]
	Wrongs.carry(v, Wrongs.of(gen, v))
	Wrongs.carry(v, Wrongs.of(gen, v))
	check(v.memory.opinion_of("crew:%d" % int(crew.id)) < -20.0 and v.life_log.filter(func(e: Dictionary) -> bool: return str(e.text).contains(str(crew.name).substr(4))).size() == 1, "they remember who (\"%s\")" % v.life_log[-1].text)
	var line := Wrongs.says(gen, v)
	check(line != "" and not line.contains("{"), "and say so: \"%s\"" % line)
	check(Wrongs.ai_note(gen, v).contains(home) and not Wrongs.ai_note(gen, v).contains("{"), "the AI is told")

	# the quest: a story about it (src/view/stories.gd)
	var S: Node = errands.stories
	S.forget()
	var about: Array = S.sparks(home).filter(func(sp: Dictionary) -> bool: return int(sp.crew) == int(crew.id))
	check(about.size() == 1 and S._who(about[0].giver) in victims, "one of its victims has a story to tell of it (%d events)" % S.sparks(home).size())
	errands.on_crew_beaten(int(crew.id))
	QuestWorld.tick(errands, player)
	check(Wrongs.of(gen, v).get("settled", false) and Wrongs.says(gen, v) != line and v.memory.has("avenged_me"), "the others hear of it too: \"%s\"" % Wrongs.says(gen, v))

	# saved
	var st: Dictionary = gen.order_state()
	gen.wrongs = {}
	gen.load_order(JSON.parse_string(JSON.stringify(st)))
	check(gen.wrongs.has(home) and int(gen.wrongs[home][0].crew) == int(crew.id), "wrongs are saved")
	check(Wrongs.clean({"X": [{"kind": "nonsense"}, 4], 5: []}) == {"X": []}, "a tampered save can't break them")

	# it was you
	gen.wrongs = {}
	for n: Node in folk:
		n.remove_meta("wrong") if n.has_meta("wrong") else null
	var hurt: Array = []
	for k in 12:
		gen.wrongs = {}
		Wrongs.note(gen, home, {"kind": "ruin", "crew": -1, "name": "you", "minutes": world.clock.minutes - 100.0 - k})
		hurt = folk.filter(func(n: Node) -> bool: return not Wrongs.of(gen, n).is_empty() and n.id != v.id)
		if not hurt.is_empty():
			break
	check(hurt.size() > 0, "and when it was you, somebody carries that (%d)" % hurt.size())
	if hurt.size() > 0:
		Wrongs.carry(hurt[0], Wrongs.of(gen, hurt[0]))
		S.forget()
		check(hurt[0].memory.opinion_of("player") < -20.0 and S.sparks(home).any(func(sp: Dictionary) -> bool: return sp.spark == "yours"), "they hate you for it, and somebody hires you to find out who it was")
