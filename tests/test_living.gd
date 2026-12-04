extends "res://tests/test_base.gd"
## M2.3 Living sim v1: meals cost money, broke people borrow and pay back, islanders chat / gossip / argue /
## fight, far-away islands keep living, and what people say (dialogue + AI) comes from their simulated day.

const Living := preload("res://src/sim/living.gd")
const Memory := preload("res://src/sim/memory.gd")
const NpcTalk := preload("res://src/sim/npc_talk.gd")


func _person(id: String, role: String, coins: float, traits: Dictionary) -> Living.Person:
	var p := Living.Person.new()
	p.id = id
	p.real_name = id.capitalize()
	p.island = "Testa Isle"
	p.role = role
	p.coins = coins * 50.0  # (the x50 money scale: test amounts are written in the old units)
	p.traits = traits
	p.memory = Memory.new()
	p.memory.now = 600.0
	return p


func run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var kind := {"kindness": 0.9, "aggression": 0.0, "bravery": 0.4}

	# Money: meals are bought from the island's trader.
	var ana := _person("ana", "fisher", 10, kind)
	var vera := _person("vera", "trader", 50, kind)
	ana.doing = "eat"
	Living.step([ana, vera], 720.0, 0.1, rng)
	check(ana.coins == 350.0 and vera.coins == 2650.0 and ana.life_log[-1].text == "bought a meal from Vera", "a meal costs 150 coins, paid to the trader")
	Living.step([ana, vera], 730.0, 0.1, rng)
	check(ana.coins == 350.0, "one meal a day")

	# Broke: a friend lends; you pay back once you can.
	var bram := _person("bram", "farmer", 0, kind)
	bram.doing = "eat"
	vera.memory.remember("chatted", "bram", 20)
	Living.step([bram, vera], 720.0, 0.1, rng)
	check(bram.debts.get("vera") == 150.0 and vera.life_log[-1].text.begins_with("lent Bram"), "broke Bram borrows 150 coins from Vera, who likes him")
	bram.coins = 1000.0
	bram.doing = "work"
	Living.step([bram, vera], 900.0, 0.1, rng)
	check(bram.debts.is_empty() and bram.coins == 850.0 and vera.memory.has_about("paid_me_back", "bram"), "with money again he pays her back")
	var joss := _person("joss", "thug", 0, {"kindness": 0.1, "aggression": 0.9})
	joss.doing = "eat"
	Living.step([joss, vera], 720.0, 0.1, rng)
	check(joss.debts.is_empty() and joss.life_log[-1].text.contains("went hungry"), "nobody lends to someone they don't like: he goes hungry")

	# Meetings: kind people chat and swap gossip; enemies with a temper fight.
	var cora := _person("cora", "fisher", 5, kind)
	ana.memory.remember("saved_me", "player", 30)
	var met := Living.meet(ana, cora, 800.0, rng)
	check(met.get("kind") == "chat" and cora.memory.opinion_of("ana") > 0.0, "two kind people chat and like each other more")
	check(cora.memory.has_about("heard_saved_me", "player"), "...and Ana tells Cora what you did (gossip about you spreads)")
	var kai := _person("kai", "thug", 20, {"kindness": 0.0, "aggression": 1.0, "bravery": 1.0})
	var otto := _person("otto", "thug", 20, {"kindness": 0.0, "aggression": 0.9, "bravery": 0.1})
	kai.memory.remember("insulted", "otto", -40)
	otto.memory.remember("insulted", "kai", -40)
	var fights := 0
	for i in 10:
		fights += 1 if Living.meet(kai, otto, 800.0, rng).get("kind") == "fight" else 0
	check(fights > 0 and kai.coins + otto.coins == 2000.0, "enemies with a temper fight; the loser loses coins to the winner (%d fights)" % fights)

	# What they say comes from their day.
	check(Living.news_line(bram, 900.0).begins_with("I paid Vera back"), "news line: \"%s\"" % Living.news_line(bram, 900.0))
	var body := NpcTalk.reply_request({"persona": "a fisher.", "situation": "Fishing.", "events": {}}, "Bram", bram.memory,
		{"rules": "Be short.", "memory_text": {}, "history_turns": 2, "reply_tokens": 40}, [], "How was your day?", "asks_news", Living.day_text(bram, 900.0))
	check(body.messages[-1].content.contains("Your own day") and body.messages[-1].content.contains("paid Vera back"), "the AI is told about their real day")
	var hello := NpcTalk.reply_request({"persona": "a fisher.", "situation": "Fishing.", "events": {}}, "Bram", bram.memory,
		{"rules": "Be short.", "memory_text": {}, "history_turns": 2, "reply_tokens": 40}, [], "Where do you live?", "none", Living.day_text(bram, 900.0), "", " You live on Tar Lane in Saluport.")
	check(hello.messages[-1].content.contains("Tar Lane") and not hello.messages[-1].content.contains("Your own day"), "their street (and why they came) is told with every line; their day only when asked for news")

	# In the world: a whole day passes, and every island lives, near or far (people far away are frozen bodies).
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	await wait(30)
	var people: Array = gen._people
	var far: Array = people.filter(func(n: Node) -> bool: return not n.is_physics_processing())
	check(not far.is_empty(), "%d of %d generated people are far away (frozen bodies)" % [far.size(), people.size()])
	var coins_before := far.map(func(n: Node) -> float: return n.coins)
	for h in 24:
		world.clock.minutes += 60.0
		gen.live()
	var with_log := people.filter(func(n: Node) -> bool: return not n.life_log.is_empty())
	var changed := 0
	for i in far.size():
		changed += 1 if far[i].coins != coins_before[i] else 0
	check(with_log.size() >= people.size() / 2, "after a day most people have lived something (%d of %d have diary entries)" % [with_log.size(), people.size()])
	check(changed > 0, "far-away people earned and spent money without you there (%d changed)" % changed)
	var someone: Node = with_log[0]
	print("  e.g. %s's day: %s" % [someone.real_name, ", ".join(someone.life_log.map(func(e: Dictionary) -> String: return e.text))])

	# It's saved, and they tell you about it.
	var saves: Node = root.get_node("SaveGame")
	var log_before: Array = someone.life_log.duplicate(true)
	saves.save_game()
	someone.life_log.clear()
	saves.load_game()
	await wait(2)
	var again: Node = gen.get_node(str(someone.name))
	check(again.life_log.size() == log_before.size(), "their diary survives save/load")
	Living.write(again, world.clock.minutes, "argued with Kai Hook", "x")
	again.memory.remember("met", "player", 1)
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(again)
	check(box.get_node("Box/Label").text.contains("I argued with Kai Hook earlier."), "talking to them, they mention their day: \"%s\"" % box.get_node("Box/Label").text.get_slice("\n", 0))
	box.close()
