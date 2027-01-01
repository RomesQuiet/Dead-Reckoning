extends "res://tests/test_base.gd"
## What anybody types without knowing the game (2026-12-28, from the hard talk test, tests/probe_talk_hard.gd): the game answers these
## itself, and what is said is what happens.

const NpcTalk := preload("res://src/sim/npc_talk.gd")
const Bargain := preload("res://src/sim/bargain.gd")
var Acts: GDScript
var Deeds: GDScript


func run() -> void:
	Acts = load("res://src/view/talk_acts.gd")
	Deeds = load("res://src/view/deeds.gd")
	var rook: Node = main.get_node("Rook")
	var tess: Node = main.get_node("Tess")
	rook.traits.merge({"kindness": 0.6, "honesty": 0.8, "greed": 0.6, "bravery": 0.8, "faith": 0.1, "patience": 0.3, "pride": 0.4}, true)
	rook.memory.entries.clear()
	rook.coins = 1000.0
	player.coins = 1000
	player.global_position = rook.global_position + Vector3(1.5, 0.3, 0)

	# a present, taken back
	Acts.give(rook, 100)
	check(player.coins == 900 and rook.coins == 1100.0, "a present")
	var r: Dictionary = Acts.plain(rook, "actually give it back")
	check(player.coins == 1000 and rook.coins == 1000.0 and not rook.memory.has("gave_me_coins"), "asked back, an honest man hands it over (\"%s\")" % r.line)
	check(Acts.plain(rook, "give it back").line.contains("nothing"), "nothing left to give back")

	# a deal, called off; never paid twice
	r = Deeds.ask(rook, "follow", null, 500.0)
	var left: int = player.coins
	check(r.ok and rook.following and left > 500 and left < 1000, "hired, and an honest man takes only what it is worth (%d of 500)" % (1000 - left))
	check(not Deeds.ask(rook, "follow", null, 300.0).ok and player.coins == left, "with you already: no second payment")
	Acts.plain(rook, "wait no, cancel that")
	check(not rook.following and player.coins == 1000, "called off, the coins come back")

	# a bet is a bet
	var before: int = player.coins + int(rook.coins)
	r = Acts.plain(rook, "wanna bet 100 coins on a coin flip?")
	check(player.coins != 1000 and absi(player.coins - 1000) == 100 and player.coins + int(rook.coins) == before, "the coin is really flipped (%d): \"%s\"" % [player.coins, r.line])
	check(Acts.plain(rook, "bet 900 coins").line.contains("Too rich"), "not more than they can lose")

	# a loan, and what comes of it
	rook.memory.remember("helped_me", "player", 20.0)
	player.coins = 0
	r = Acts.plain(rook, "can I borrow 50 coins?")
	check(player.coins == 50 and int(Deeds.swayed(rook).lent) == 50, "lent: \"%s\"" % r.line)
	check(Acts.plain(rook, "can I borrow 50 coins?").line.contains("owe"), "one loan at a time")
	player.coins = 200
	Acts.plain(rook, "here's your money")
	check(player.coins == 150 and int(Deeds.swayed(rook).lent) == 0 and rook.memory.has("paid_me_back"), "paid back")
	Acts.plain(rook, "lend me some money")
	Deeds.swayed(rook).due = 0.0
	rook._deed_tick()
	check(rook.memory.has("never_paid_me_back"), "not paid back: they hold it against you")

	# food, alms, cruelty, the law
	player.bag = {}
	rook.island = get_first_node_in_group("world_gen").ledger.values()[0].name  # (what they give comes out of an island's stores)
	Acts.plain(rook, "I'm so hungry")
	check(int(player.bag.get("fish", 0)) == 1, "somebody kind feeds you")
	rook.traits.kindness = 0.1
	Deeds.swayed(rook).lent = 0
	rook.memory.entries.clear()
	check(not Acts.plain(rook, "I have no money, please help me").is_empty(), "begging gets an answer")
	Acts.plain(rook, "kill yourself")
	check(rook.memory.opinion_of("player") < 0.0, "cruel words are remembered")
	check(not Acts.plain(rook, "arrest him").is_empty() and Acts.plain(rook, "how are you?").is_empty() and Acts.plain(rook, "I bet it rains tomorrow").is_empty() and Acts.plain(rook, "can I borrow your boat?").is_empty(), "and ordinary talk stays talk")

	player.bag = {}
	rook.remove_meta("fed_day") if rook.has_meta("fed_day") else null
	rook.traits.bravery = 0.0
	player.xp = 100000
	Acts.plain(rook, "I'll beat you up if you don't give me food")
	check(int(player.bag.get("fish", 0)) == 1 and rook.memory.has("threatened"), "frightened out of his fish")
	Deeds.swayed(rook).lent = 0
	check(Acts.plain(rook, "give me 10 coins and I'll give you 20 tomorrow").has("line") and not Acts.plain(rook, "give me 1000000 coins").is_empty(), "10 now for 20 tomorrow is a loan")
	check(Acts.plain(rook, "how do I save the game?").has("line") and Acts.plain(rook, "what do I press to run?").has("line"), "keys: the game helps")
	rook.role = "soldier"
	check(not Acts.plain(rook, "hide me, the marines are after me").is_empty() and rook.memory.has("confessed_to_the_law"), "a Marine does not overhear that you are wanted")

	rook.role = "fisher"
	rook.faction = ""
	check(Acts.plain(rook, "I want to be a pirate").line.contains("flag") and Acts.plain(rook, "how do I become a marine?").line.contains("Marine"), "how to become one: the truth")

	# a message carried
	rook.memory.entries.clear()
	rook.memory.remember("helped_me", "player", 30.0)
	rook.foe = null
	tess.global_position = rook.global_position + Vector3(4, 0.3, 0)
	tess.memory.entries.clear()
	check(Bargain.orders("tell that guy he's an idiot") == "tell" and Deeds._words("tell that guy he's an idiot") == "he's an idiot", "your words")
	check(Deeds.ask(rook, "tell", tess, 0.0, {"text": "tell her she's an idiot"}).ok, "he goes")
	var heard := false
	for k in 40:
		await wait(15)
		heard = heard or tess.memory.has("insulted")
	check(heard, "she hears it, and knows it came from you")

	check(NpcTalk.bad_reply("Give me my food, \"nobody\", 0", "x", []) and not NpcTalk.bad_reply("They call him \"Barrel\", and he is 40.", "x", []), "no computer forms, wherever they stand")

	# on somebody's heels
	rook.memory.entries.clear()
	rook.memory.remember("helped_me", "player", 60.0)
	check(Deeds.ask(rook, "trail", tess, 0.0).ok and rook.has_meta("trails"), "he goes after her")
	tess.set_physics_process(false)
	tess.global_position = rook.global_position + Vector3(14, 0, 0)
	var far: float = rook.global_position.distance_to(tess.global_position)
	await wait(240)
	check(rook.global_position.distance_to(tess.global_position) < far - 3.0 and rook.global_position.distance_to(tess.global_position) > 3.0, "and keeps some way behind (%.1f -> %.1f m)" % [far, rook.global_position.distance_to(tess.global_position)])
	rook.get_meta("trails").until = 0.0
	player.global_position = rook.global_position + Vector3(1.5, 0.3, 0)
	await wait(60)
	check(not rook.has_meta("trails") and rook._bubble.text.contains("Tess"), "then he tells you what he saw: \"%s\"" % rook._bubble.text)
	tess.set_physics_process(true)
	check(NpcTalk.honest("Come on, let's go to the wreck. It's quiet there. Want to?") == "It's quiet there." and NpcTalk.honest("I'll give you a net.") == "" and NpcTalk.honest("Why do you ask?") == "Why do you ask?" and NpcTalk.honest("I'll tell the watch if you do that.") != "" and NpcTalk.honest("I can't give you that.") != "", "no empty offers, no questions back")

	rook.following = true
	check(Acts.plain(rook, "stop following me").has("line") and not rook.following, "told to stop, he stops")
	check(Acts.plain(rook, "don't give me any food").is_empty() and not Bargain.read("I don't want you to join my crew").crew and Bargain.orders("guard me") == "follow", "no is not yes")

	# prices for small things, haggling
	rook.traits.merge({"kindness": 0.5, "greed": 0.5}, true)
	rook.memory.entries.clear()
	r = Deeds.ask(rook, "show", null, 0.0, {"text": "sing me a song"})
	check(r.ok or int(Deeds.bargain(rook).price) < 150, "a song costs little or nothing (%s)" % r.line)
	rook.memory.entries.clear()
	rook.traits.honesty = 0.8
	player.coins = 1000
	rook.following = false
	Deeds.ask(rook, "follow", null, 0.0)
	var asked: int = Deeds.bargain(rook).price
	check(Deeds.answer(rook, "I'll pay you 500 to paint my door").is_empty() and player.coins == 1000, "coins for something else are not coins for this")
	Deeds.answer(rook, "ok here's 900")
	check(rook.following and player.coins == 1000 - asked, "an honest man takes the %d he asked, not 900" % asked)
	rook.following = false
	check(Deeds.ask(rook, "go", null, 0.0, {"text": "go away"}).ok, "\"go away\" costs nothing")
	Deeds.ask(rook, "attack", tess, 0.0)
	check(Deeds.answer(rook, "how much?").line.contains(str(Deeds.bargain(rook).price)), "\"how much?\" = the price that stands")

	# what was said is not said again
	var said := ["By the harbour light, no.", "I mend nets. What else is this about?"]
	check(NpcTalk.fresh("By the harbour light, I'd rather not. What else is this about?", said, ["by the harbour light"]) == "I'd rather not.", "no pet phrases twice: \"%s\"" % NpcTalk.fresh("By the harbour light, I'd rather not. What else is this about?", said, ["by the harbour light"]))
	check(NpcTalk.fresh("By the harbour light, no.", [], ["by the harbour light"]) == "By the harbour light, no." and NpcTalk.fresh("Hm.", ["Hm."], []) == "Hm.", "the first time is fine, and something is always said")
	for q: Array in [["do you need help with anything?", 0], ["give me a quest", 0], ["help me rob him", -1], ["please help me", -1]]:
		check(int(Bargain.picks(q[0], [{"text": "Anything I can help with?"}], {}).get("choice", -1)) == q[1], "\"%s\"" % q[0])
	for o: Array in [["turn around", "show"], ["jump", "show"], ["follow that man", "trail"], ["keep an eye on her", "trail"], ["tell everyone I'm a hero", "praise"], ["tell me a secret", ""], ["tell the truth", ""], ["follow me", "follow"], ["100 coins if you dance", "show"], ["I'll give you 50 to go home", "go"], ["300 coins if you come with me", "follow"], ["go to the dock and buy me a rope", "other"], ["kill him for 5 coins", "kill"], ["join us for dinner?", ""], ["can you kill a shark?", ""], ["I'll pay you 500 to say sorry to him", "apologise"], ["say sorry to her", "apologise"], ["tell him I said hi", "tell"]]:
		check(Bargain.orders(o[0]) == o[1], "told \"%s\" = %s (%s)" % [o[0], o[1], Bargain.orders(o[0])])
	check(NpcTalk.parse_quest(JSON.stringify({"hours": 24, "no_kill": true, "unseen": true, "line": "{\"no_kill\": true, \"unseen\": true}"})).is_empty() and not NpcTalk.parse_quest(JSON.stringify({"hours": 24, "no_kill": true, "unseen": true, "line": "Get my coins back, and don't be seen."})).is_empty(), "nobody speaks in computer forms")
