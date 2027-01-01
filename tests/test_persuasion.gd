extends "res://tests/test_base.gd"
## Talking someone into a deed (developer, 2026-12-13): personality decides, a big prize can tip it, some asks are never
## taken; a yes is carried out for real (they go after the target, finish them, bring you the loot).

const Persuasion := preload("res://src/sim/persuasion.gd")
const Traits := preload("res://src/sim/traits.gd")
const NpcTalk := preload("res://src/sim/npc_talk.gd")


func run() -> void:
	# --- the rules (pure) ---
	var timid := {"bravery": 0.1, "aggression": 0.1, "kindness": 0.5, "honesty": 0.5, "greed": 0.6, "loyalty": 0.5, "faith": 0.4, "cunning": 0.2}
	var neighbour := {"deed": "kill", "offer": 0.0, "purse": 500.0, "like": 10.0, "target_like": 5.0, "strength": 1.0}
	var r := Persuasion.judge(timid, neighbour)
	check(not r.ok and not r.never and r.price > 0, "a timid man won't kill his neighbour for nothing, but names a price (%d coins)" % r.price)
	var paid := neighbour.duplicate()
	paid.offer = float(r.price)
	check(Persuasion.judge(timid, paid).ok, "offer the great prize (%d coins) and there it is" % r.price)
	paid.offer = float(r.price) * 0.5
	check(not Persuasion.judge(timid, paid).ok, "half of it is not enough")
	var saint := timid.duplicate()
	saint.kindness = 0.95
	check(Persuasion.judge(saint, paid).never, "a very kind soul never kills for coins, whatever you pay")
	var talked := paid.duplicate()
	talked.moved = 4.0
	check(Persuasion.judge(saint, talked).ok, "...but enough good words bring even a saint there")
	var fam := neighbour.duplicate()
	fam.family = true
	fam.offer = 1e9
	check(Persuasion.judge({"greed": 1.0, "kindness": 0.0, "aggression": 1.0, "bravery": 1.0}, fam).never, "nobody harms their own family for any sum")
	var brute := {"bravery": 0.9, "aggression": 0.9, "kindness": 0.1, "honesty": 0.3, "greed": 0.5, "loyalty": 0.5, "faith": 0.1}
	var beat := {"deed": "attack", "offer": 0.0, "purse": 500.0, "like": 35.0, "target_like": -30.0, "strength": 1.0}
	check(Persuasion.judge(brute, beat).ok, "a hot-headed friend beats up someone he dislikes for free")
	var sly := brute.duplicate()
	sly.cunning = 1.0
	var plain := brute.duplicate()
	plain.cunning = 0.0
	var dear := {"deed": "kill", "offer": 0.0, "purse": 500.0, "like": 0.0, "target_like": 0.0, "strength": 1.0}
	check(Persuasion.judge(sly, dear).price > Persuasion.judge(plain, dear).price, "the sly ask more (%d vs %d)" % [Persuasion.judge(sly, dear).price, Persuasion.judge(plain, dear).price])
	var spooked := timid.duplicate()
	spooked.superstition = 1.0
	spooked.bravery = 0.6
	var rob := {"deed": "rob", "offer": 300.0, "purse": 500.0, "like": 20.0, "target_like": -10.0, "strength": 1.0}
	var by_night := rob.duplicate()
	by_night.night = true
	check(Persuasion.judge(spooked, by_night).score < Persuasion.judge(spooked, rob).score, "the superstitious balk at dark deeds at night")
	check(Persuasion.judge(brute, {"deed": "follow", "offer": 0.0, "purse": 500.0, "like": -45.0}).never, "someone who hates you does nothing for you for coins")
	# nobody is out of reach: whoever they are, some way of talking works on them, and the worst ask of all takes days, not years
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var worst := 0
	var least := INF
	for k in 400:
		var who := {}
		for name_: String in ["bravery", "aggression", "kindness", "curiosity", "greed", "honesty", "loyalty", "pride", "faith", "cunning", "patience", "ambition", "superstition"]:
			who[name_] = float(dice.randi_range(0, 4)) / 4.0
		var day_gain := 0.0
		for way: String in Persuasion.WAYS:
			day_gain += maxf(Persuasion.sway(who, way, {"like": -45.0, "strength": 1.0}), 0.0)
		least = minf(least, day_gain)
		var need: float = -Persuasion.judge(who, {"deed": "kill", "purse": 500.0, "like": -45.0, "target_like": 40.0, "family": true, "strength": 1.0}).score
		worst = maxi(worst, ceili(need / day_gain))
	check(least > 0.2, "everybody can be moved by something (at least %.2f a day)" % least)
	check(worst > 2 and worst < 45, "killing their own family for somebody they hate: %d days of talking at the very worst" % worst)
	check(Persuasion.sway({"pride": 1.0}, "flatter", {}) > Persuasion.sway({"pride": 0.0}, "flatter", {}) and Persuasion.sway({"bravery": 1.0}, "frighten", {"strength": 1.0}) < 0.0, "the proud take praise, the brave take no threats")
	var Bargain_ := preload("res://src/sim/bargain.gd")
	for said: Array in [["Do it or else", "frighten"], ["The marines ordered it", "lie"], ["Do it for me, my friend", "friend"], ["Please, I beg you", "pity"], ["You're the bravest here", "flatter"], ["Because he deserves it", "reason"], ["What's the weather like?", ""], ["I'll give you 300", ""]]:
		check(Bargain_.argues(said[0]) == said[1], "\"%s\" = %s" % said)

	# --- the newer deeds, and being traced (pure) ---
	check(not Persuasion.judge(brute, {"deed": "steal", "offer": 1e9, "family": true}).ok, "nobody steals from their own family")
	check(Persuasion.judge(timid, {"deed": "apologise", "offer": 100.0, "purse": 500.0, "like": 20.0}).ok, "anyone friendly will carry an apology for a coin")
	check(Persuasion.talks({"loyalty": 0.1, "bravery": 0.1, "honesty": 0.9, "cunning": 0.1}, 0.0), "a timid honest hand gives your name when caught")
	check(not Persuasion.talks({"loyalty": 0.9, "bravery": 0.9, "honesty": 0.2, "cunning": 0.6}, 30.0), "a loyal brave friend holds their tongue")
	check(Persuasion.noticed({"cunning": 0.0}, {"cunning": 1.0, "energy": 1.0}, false) and not Persuasion.noticed({"cunning": 0.9}, {"cunning": 0.2, "energy": 0.2}, true), "a clumsy thief is felt, a sly one at night isn't")

	for said: Array in [["Wait here for me, will you?", "wait"], ["Go to the dock and stay there.", "go"], ["Dance for me!", "show"], ["Give me your money.", "give"], ["Can you go home now?", "go"], ["Go talk to that man next to you so he doesn't see me.", "distract"],
			["Look the other way while I take something.", "look_away"], ["Forget what I did to you, alright?", "forgive"], ["Make peace with him.", "reconcile"], ["Never speak to that man again.", "shun"], ["Please, kneel", "show"], ["Kill the one next to you.", "kill"], ["Go and beat up that fisherman for me", "attack"], ["Rob him and I'll give you half", "rob"], ["Don't kill me!", ""], ["Kill me then", ""], ["Hurt me and you'll regret it", ""], ["Bring her here", "fetch"],
			["I want to go to the dock", ""], ["Do you dance?", ""], ["Where can I sit down?", ""], ["Give me a moment", ""], ["Can I go home?", ""], ["I wait here every day", ""], ["You sing well", ""]]:
		check(Bargain_.orders(said[0]) == said[1], "told: \"%s\" = %s (%s)" % [said[0], said[1], Bargain_.orders(said[0])])

	# --- the extra traits: the same every time, from the name and job ---
	var a := Traits.complete({}, "Ana Hook", "hermit")
	var b := Traits.complete({}, "Ana Hook", "hermit")
	check(a == b and a.size() == Traits.EXTRA.size() and a.sociability <= 0.3, "extra traits come from the name and job (a hermit is solitary: %.2f)" % a.sociability)
	var mira: Node = main.get_node("Mira")
	check(mira.traits.has("faith") and mira.traits.has("energy"), "every character has the extra traits")

	# --- the AI only extracts what was asked ---
	var names := ["Rook", "Tess"]
	check(NpcTalk.with_deeds({"events": {}}).events.has("asks_deed"), "anyone can be asked for a deed in your own words")

	# --- a yes is carried out ---
	var rook: Node = main.get_node("Rook")
	var tess: Node = main.get_node("Tess")
	await remove_npcs(["Rook", "Tess"])
	rook.traits.merge({"bravery": 0.95, "aggression": 0.9, "kindness": 0.05, "faith": 0.0, "greed": 0.9, "superstition": 0.0, "honesty": 0.2}, true)
	tess.traits.merge({"bravery": 0.1}, true)
	tess.coins = 400.0
	rook.power = 4.0
	var at: Vector3 = rook.global_position
	tess.global_position = at + Vector3(2.5, 0.5, 0)
	tess._home = tess.global_position
	player.global_position = at + Vector3(0, 0.5, 8)
	player.coins = 5000
	var Deeds: GDScript = load("res://src/view/deeds.gd")
	var res: Dictionary = Deeds.ask(rook, "rob", tess, 2000.0)
	check(res.ok and rook.foe == tess and tess.fright == rook and player.coins == 3000, "paid 2000, Rook goes after Tess (she is timid: she runs)")
	var t := 0
	while not tess.out_of_it() and t < 60 * 40:
		await wait(30)
		t += 30
	check(tess.out_of_it(), "he catches her, and she gives in (%.1f s, dead: %s)" % [t / 60.0, tess.dead])
	await wait(120)
	check(not rook.has_meta("deed") and rook.has_meta("loot") and tess.coins < 400.0, "he takes her purse")
	var before: int = player.coins
	player.global_position = rook.global_position + Vector3(1.0, 0.3, 0)
	await wait(180)
	check(player.coins > before and not rook.has_meta("loot"), "and hands you the loot when you're near (+%d)" % (player.coins - before))

	# --- anything at all: words instead of coins, and the new things to ask ---
	var World_: Node = root.get_node("World")
	revive(rook, rook.global_position)
	rook.memory.entries.clear()
	rook.remove_meta("swayed") if rook.has_meta("swayed") else null
	rook.remove_meta("bargain") if rook.has_meta("bargain") else null
	rook.coins = 300.0
	player.coins = 1000
	var no: Dictionary = Deeds.ask(rook, "give", null, 0.0)
	check(not no.ok and not Deeds.bargain(rook).is_empty(), "his purse, just like that? No, but it is on the table (\"%s\")" % no.line)
	var days := 0
	var got := {"ok": false}
	while not got.ok and days < 20:
		for way: String in Persuasion.WAYS:
			if not got.ok and not Deeds.bargain(rook).is_empty() and Persuasion.sway(rook.traits, way, {"like": rook.memory.opinion_of("player")}) > 0.0:
				got = Deeds.sway(rook, way)
		if not got.ok:
			World_.clock.minutes += 1440.0
			Deeds.ask(rook, "give", null, 0.0)
			days += 1
	check(got.ok and player.coins == 1150 and is_equal_approx(rook.coins, 150.0), "%d days of talking later he hands you half his purse" % days)
	check(not Deeds.ask(rook, "give", null, 0.0).ok, "once is enough")
	rook.memory.entries.clear()
	rook.memory.remember("saved_me", "player", 60.0)
	check(Deeds.ask(rook, "wait", null, 0.0).ok and rook.has_meta("outing"), "wait here")
	check(Deeds.ask(rook, "show", null, 0.0, {"text": "dance for me"}).ok and rook.pastime.kind == "show", "dance")
	check(Deeds.ask(rook, "go", null, 0.0, {"text": "go home"}).ok, "go home")
	rook.memory.remember("robbed_me", tess.id, -40.0)
	tess.memory.entries.clear()
	check(Deeds.ask(rook, "reconcile", tess, 0.0).ok and rook.memory.opinion_of(tess.id) > 0.0, "make peace with Tess")
	var blind: Dictionary = Deeds.ask(rook, "look_away", null, 5000.0)
	check(blind.ok and player.stealth.seen_by(rook) == 0.0, "look the other way")
	rook.memory.entries.clear()
	rook.memory.remember("robbed_me", "player", -20.0)
	Deeds.start(rook, "forgive", null)
	check(rook.memory.opinion_of("player") == 0.0, "forgiven")
	var state: Dictionary = rook.save_state()
	check(state.swayed.has("used") and not state.swayed.used.is_empty(), "what your words did is saved")
	check(not Deeds.ask(rook, "other", null, 0.0, {"text": "build me a castle"}).ok, "what nobody can do is said honestly")
	var box: Node = get_first_node_in_group("dialogue_box")
	rook.traits.pride = 0.5
	rook.remove_meta("swayed")
	rook.memory.entries.clear()
	Deeds._decide(box, rook, "betray", null, 0.0, {}) if rook.faction != "" else Deeds._decide(box, rook, "rob", tess, 0.0, {})
	check(box._choices.size() >= 6 and box._menu_text.contains("○"), "a no opens the haggling: %s" % box._menu_text)
	print(box._choices.map(func(c: Dictionary) -> String: return c.text), " / ", box.last_line)
	box.close()
	for page: Array in Deeds.PAGES:
		Deeds._page(box, rook, page[1])
		check(box._choices.size() >= 5, "page \"%s\"" % page[0])
	box.close()
	rook.remove_meta("blind_until")
	rook.remove_meta("outing") if rook.has_meta("outing") else null
	rook.pastime.stop(rook)
	rook._update_routine()

	# --- quiet errands: walk over, do it, come back ---
	await wait(30)
	revive(tess, tess.global_position)
	tess.fright = null
	tess.foe = null
	rook.foe = null
	rook.traits.merge({"cunning": 1.0}, true)
	tess.traits.merge({"cunning": 0.0, "energy": 0.0}, true)
	tess.global_position = rook.global_position + Vector3(4.0, 0.3, 0)
	player.global_position = rook.global_position + Vector3(0, 0.3, 9)
	tess.weapon = "knife"  # (there must be something to take: ADR-020)
	Deeds.start(rook, "steal", tess)
	t = 0
	while not rook.has_meta("loot_item") and t < 60 * 20:
		await wait(30)
		t += 30
	check(rook.has_meta("loot_item") and tess.foe != rook, "he lifts something off her without being felt")
	var had: int = player.bag.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	player.global_position = rook.global_position + Vector3(1.0, 0.3, 0)
	await wait(180)
	check(player.bag.values().reduce(func(a: int, b: int) -> int: return a + b, 0) == had + 1, "and you get it")

	# --- your cargo sailed off and sold ---
	var boat: Node3D = main.get_tree().get_first_node_in_group("boat")
	boat.cargo = {}
	check(Deeds.boat_with_cargo(player) == null, "an empty hold is nothing to sail with")
	var gen: Node = main.get_tree().get_first_node_in_group("world_gen")
	var region_id: String = gen.ledger.keys()[1]
	var region: Dictionary = gen.ledger[region_id]
	player.voyages = [{"who": String(rook.name), "name": "Rook", "port": region.name, "region": region_id, "due": 0.0, "cargo": {"iron": 5}, "cut": 0.2}]
	rook.join_crew()
	var saved: Dictionary = player.save_state()
	check(saved.voyages.size() == 1, "a voyage is saved")
	var Books: GDScript = load("res://src/sim/books.gd")
	var purse: float = Books.purse(region)
	var iron: float = Books.stock(region, "iron")
	var his: float = rook.coins
	var mine: int = player.coins
	Deeds.voyages_tick(player)
	var share: int = int(player.voyages[0].get("share", 0)) if not player.voyages.is_empty() else 0
	check(share > 0 and not rook.aboard and is_equal_approx(rook.coins, his + share) and player.coins == mine and absf(purse - Books.purse(region) - share) < 0.5 and is_equal_approx(Books.stock(region, "iron"), iron + 5.0),
		"when due they come home with the money on them: it came out of the port's purse, the iron lies in its store (%d coins)" % share)
	Deeds.voyages_tick(player)
	check(player.voyages.is_empty() and player.coins == mine + share and is_equal_approx(rook.coins, his), "and it goes from their hand into yours")
