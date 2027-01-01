extends "res://tests/test_base.gd"
## Phase 1.5 S1-S6: death + autosave, coins, characters talk first, rough moves, friends, sparring.

const Social := preload("res://src/sim/social.gd")


func _press(action: StringName) -> void:
	Input.action_press(action)
	await wait(2)
	Input.action_release(action)
	await wait(1)


func run() -> void:
	var saves: Node = root.get_node("SaveGame")
	var quests: Node = root.get_node("Quests")
	await remove_npcs(["Brawler", "Mira", "Rook"])
	var brawler: CharacterBody3D = main.get_node("Brawler")
	var mira: CharacterBody3D = main.get_node("Mira")
	var rook: CharacterBody3D = main.get_node("Rook")
	for n in [brawler, mira, rook]:
		n.set_physics_process(false)
	await wait(10)
	brawler.global_position = Vector3(0, 0, -60)
	player.global_position = Vector3(0, 0, 0)

	# --- S1 autosave: not with an enemy near (more in test_autosave); the newest save wins.
	brawler._set_action("attack_player")
	brawler.global_position = Vector3(5, 0, 0)
	check(not saves.auto.calm(player), "no autosave with an enemy close")
	brawler._set_action("idle")
	brawler.global_position = Vector3(0, 0, -60)
	var before: int = saves.list_saves().size()
	check(saves.save_new() == "Saved" and saves.list_saves().size() == before + 1, "Save makes a new save of its own")
	check(saves.latest_slot() == saves.list_saves()[0].path, "the newest save is the one just made")

	# --- S2 coins: what somebody has stays on them till you search them; quests pay; coins survive save/load.
	player.coins = 0
	brawler.coins = 30.0
	brawler.global_position = Vector3(0, 0, -2)  # you can only take coins from someone beside you
	brawler.take_hit(9999, player.global_position, 0.0, "player")
	check(brawler.dead and player.coins == 0 and is_equal_approx(brawler.coins, 30.0), "nothing jumps into your purse")
	load("res://src/view/downed.gd").search(player, brawler)
	check(player.coins == 30 and brawler.coins == 0.0, "searched by hand: his 30 coins (%d)" % player.coins)
	player.coins = 15
	var Books: GDScript = load("res://src/sim/books.gd")
	var region: Dictionary = root.get_node("Errands")._region(mira)
	mira.coins = 1200.0
	var island_had: float = Books.purse(region)
	mira.memory.remember("promised_help", "player", 10)
	quests.check_now()
	mira.memory.remember("defeated_brawler", "player", 20)
	quests.check_now()
	var pay: int = player.coins - 15
	check(pay >= 1200 and pay == mini(2000, 1200 + int(island_had * Books.SHARE)) and mira.coins == 0.0 and absf(island_had - Books.purse(region) - (pay - 1200)) < 1.0, "finishing Mira's quest pays what she and her island really have of her 2000 (%d)" % pay)
	saves.save_game()
	player.coins = 0
	saves.load_game()
	check(player.coins == 15 + pay, "coins survive save/load")
	revive(brawler, Vector3(0, 0, -60))
	brawler.set_physics_process(false)  # getting up turns his physics back on: keep him frozen for these checks

	# --- S3 they talk first: a passing line, and walking over to start a conversation.
	check(Social.bark({"friend": ["a", "b"], "stranger": ["s"]}, "friend", 0.99) == "b" and Social.bark({"stranger": ["s"]}, "trouble", 0.1) == "s", "lines are picked by how they feel about you")
	for n in [mira]:
		n.set_physics_process(true)
	mira._update_routine()  # her memory clock = the world clock
	mira.talked()  # already talked about everything so far
	player.global_position = mira.global_position + Vector3(3, 0, 0)
	mira._bark_left = 0.0
	await wait(40)
	check(mira._bubble.visible and mira._bubble.text != "", "Mira says something as you pass (\"%s\")" % mira._bubble.text)
	mira._last_talk_minutes = mira.memory.now - 1.0  # the news below is newer than the last talk
	mira.memory.remember("heard_insulted", "player", -12)  # news: she heard something about you
	var box: Node = get_first_node_in_group("dialogue_box")
	player.global_position = mira.global_position + Vector3(7, 0, 0)
	for i in 400:
		await wait(1)
		if box.last_line != "" and mira.action != "seek_talk" and mira._bubble.visible and player.global_position.distance_to(mira.global_position) < 4.0:
			break
	check(not box.is_open() and mira._bubble.visible and box.last_line == mira._bubble.text, "with news, Mira walks over and says it; the box is yours to open")
	await wait(30)
	check(not box.is_open() and mira.action != "seek_talk", "after talking she doesn't chase you again")

	# --- S4 rough characters grab and floor you; kind ones never do.
	check(Social.attack_kind({"aggression": 0.1}, {"grab_chance": 1.0}, 0.0) == "punch", "a gentle character never grabs")
	check(Social.attack_kind({"aggression": 1.0}, {"grab_chance": 0.3, "knockdown_chance": 0.2}, 0.1) == "grab" and Social.attack_kind({"aggression": 1.0}, {"grab_chance": 0.3, "knockdown_chance": 0.2}, 0.4) == "knockdown", "a rough one grabs or floors you by chance")
	mira.set_physics_process(false)
	player.global_position = Vector3(0, 0, 0)
	brawler.global_position = Vector3(0, 0, -1.2)
	await wait(5)
	player.grab(brawler)
	await wait(5)
	check(player.grabbed_by == brawler, "the Brawler grabs you")
	for i in 6:
		await _press("attack")
	check(player.grabbed_by == null and brawler._stagger_left > 0.0, "mashing attack breaks free and he stumbles")
	player.health.heal_full()
	brawler.global_position = Vector3(0, 0, -1.2)
	player.grab(brawler)
	await wait(170)  # longer than the 2.5 s hold
	check(player.grabbed_by == null and player.knocked_down_left > 0.0 and player.health.current < player.health.maximum, "not escaping = thrown down and hurt")
	var hp: int = player.health.current
	player.take_hit(10, brawler.global_position, 0.0, brawler)
	check(player.health.current == hp, "you can't be hit while you're down")
	await wait(90)
	check(player.knocked_down_left <= 0.0 and not player.health.invulnerable, "you get back up")
	brawler.global_position = Vector3(0, 0, -60)

	# --- S5 friends: a strong opinion = friend; friends can come along.
	mira.global_position = Vector3(-4, 0, -16)  # known spots on land (earlier steps leave her anywhere)
	mira.velocity = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.global_position = mira.global_position + Vector3(2, 0, 0)
	mira.memory.remember("saved_me", "player", 50)
	mira.set_physics_process(true)
	await wait(40)
	check(mira.memory.has("became_friends"), "Mira becomes your friend")
	box.open(mira)
	var texts: Array = box._choices.map(func(c: Dictionary) -> String: return c.text)
	check("Come with me." in texts and "Fancy a friendly fight?" in texts, "friends can be asked to come along or spar (%s)" % str(texts))
	box.choose(texts.find("Come with me."))
	check(mira.following and not box.is_open(), "Mira follows you")
	player.global_position = Vector3(8, 0, -16)
	await wait(300)
	check(mira.global_position.distance_to(player.global_position) < 6.0, "she keeps up with you (%.1f away)" % mira.global_position.distance_to(player.global_position))
	mira.following = false
	mira.set_physics_process(false)

	# --- S6 spar: friendly fight, no grudge, nobody knocked out, everyone healed after.
	check(Social.accepts_spar({"bravery": 0.9, "aggression": 0.9}, 0.0) and not Social.accepts_spar({"bravery": 0.2, "aggression": 0.1}, 0.0) and not Social.accepts_spar({"bravery": 1.0}, -5.0), "bold people spar; timid strangers and people who dislike you don't")
	player.global_position = Vector3(110, 0, -2)
	rook.global_position = Vector3(110, 0, -3.3)
	await wait(5)
	rook.start_spar()
	check(rook.sparring and not rook.is_in_group("enemy"), "Rook spars with you, but isn't an 'enemy' (nobody jumps in)")
	var opinion_before: float = rook.memory.opinion_of("player")
	for i in 30:
		if not rook.sparring:
			break
		rook.take_hit(15, player.global_position, 0.0, "player")
	check(not rook.sparring and not rook.knocked_out and rook.health.current == rook.health.maximum, "the spar ends at 30% health: no knockout, healed")
	check(not rook.memory.has("hit_me") and rook.memory.opinion_of("player") > opinion_before, "no grudge, and he respects you more")
	player.health.heal_full()
	rook.start_spar()
	for i in 30:
		if not rook.sparring:
			break
		player.take_hit(20, rook.global_position, 0.0, rook)
	check(not rook.sparring and player.health.current == player.health.maximum and not saves.dying, "losing a spar doesn't kill you")
