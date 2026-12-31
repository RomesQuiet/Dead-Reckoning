extends "res://tests/test_base.gd"
## Character memory, choices and dialogue: the tiny example stories, plus their physics.

const Brain := preload("res://src/sim/brain.gd")
const Memory := preload("res://src/sim/memory.gd")
const Dialogue := preload("res://src/sim/dialogue.gd")
const Data := preload("res://src/sim/data.gd")


func run() -> void:
	# --- Pure sim: same situation, different personalities -> different choices.
	var townsfolk: Array = Data.load_json("res://data/ai/townsfolk.json").actions
	var angry := {"dislike": 0.6, "player_in_aggro": 1.0, "player_near": 1.0}
	var rook_traits: Dictionary = Data.load_json("res://data/npcs/rook.json").traits
	var tess_traits: Dictionary = Data.load_json("res://data/npcs/tess.json").traits
	check(Brain.choose(townsfolk, rook_traits.merged(angry)) == "attack_player", "angry brave Rook chooses to attack")
	check(Brain.choose(townsfolk, tess_traits.merged(angry)) == "avoid", "angry timid Tess chooses to avoid you")
	var mira_traits: Dictionary = Data.load_json("res://data/npcs/mira.json").traits
	check(Brain.choose(townsfolk, mira_traits.merged({"fight_near": 1.0})) == "watch", "neutral Mira only watches a fight")
	check(Brain.choose(townsfolk, mira_traits.merged({"fight_near": 1.0, "like": 0.2})) == "help_player", "Mira who likes you helps in a fight")

	var m := Memory.new()
	m.remember("promised_help", "player", 10)
	m.remember("hit_me", "player", -15)
	check(m.opinion_of("player") == -5.0 and m.has("promised_help"), "memory sums opinion and recalls events")

	# --- Scene stories.
	await remove_npcs(["Brawler", "Mira", "Rook", "Tess"])
	var brawler: CharacterBody3D = main.get_node("Brawler")
	var mira: CharacterBody3D = main.get_node("Mira")
	var rook: CharacterBody3D = main.get_node("Rook")
	var tess: CharacterBody3D = main.get_node("Tess")
	await wait(30)
	check(rook.is_on_floor() and tess.is_on_floor(), "Harbor Isle characters stand on the ground")

	# Story 1: promise Mira help, then fight the Brawler near her.
	check(Dialogue.start_node(mira.dialogue, mira.memory) == "ask", "Mira first asks for help")
	var ask_choices := Dialogue.choices(mira.dialogue, "ask", mira.memory)
	check(Dialogue.choose(ask_choices[0], mira.memory) == "promised", "promising help leads to her thanks")
	player.global_position = Vector3(-4, 0, -16)
	var mira_helped := false
	for i in 300:
		await wait(1)
		mira_helped = mira_helped or mira.action == "help_player"
	check(mira_helped, "Mira CHOOSES to help (throws stones) because you promised")
	check(brawler.health.current < brawler.health.maximum, "her stones hurt the Brawler (%d hp)" % brawler.health.current)
	brawler.take_hit(9999, player.global_position, 0.0)
	await wait(2)
	check(mira.memory.has("defeated_brawler"), "Mira saw you beat the Brawler and remembers it")
	check(Dialogue.start_node(mira.dialogue, mira.memory) == "thanks", "Mira now greets you with thanks")
	await wait(90)
	check(mira.action in ["approach", "seek_talk"], "Mira now likes you and walks up to you (action: %s)" % mira.action)

	# Talking through the real dialogue box pauses the world and resumes it.
	player.global_position = mira.global_position + Vector3(1.5, 0, 0)
	await wait(5)
	check(player.talk_target() == mira, "pressing E near Mira would talk to her")
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(mira)
	check(box.is_open() and paused, "dialogue box opens and pauses the world")
	box.choose(0)  # "thanks" has no choices -> Leave
	check(not box.is_open() and not paused, "leaving the conversation resumes the world")

	# Story 2: insult Rook on Harbor Isle. Nobody tells him to attack; he decides from memory + traits.
	check(Dialogue.start_node(rook.dialogue, rook.memory) == "offer", "Rook first offers a place in his crew")
	Dialogue.choose(Dialogue.choices(rook.dialogue, "offer", rook.memory)[2], rook.memory)
	player.global_position = Vector3(112, 0, -3)  # near Tess
	var tess_fled := false
	var tess_home := tess.global_position
	for i in 360:
		await wait(1)
		tess_fled = tess_fled or tess.action == "flee"
	check(rook.action == "attack_player" and rook.is_in_group("enemy"), "insulted Rook chooses to attack you")
	check(player.health.current < player.health.maximum, "Rook's punches land (%d hp)" % player.health.current)
	check(tess_fled, "timid Tess flees when Rook's fight comes close")
	var fled_distance := tess.global_position.distance_to(tess_home)
	check(fled_distance > 1.0 and fled_distance < 16.0, "Tess ran, but stays leashed near home (%.1f from home, leash 15)" % fled_distance)

	# Story 3: beat Rook till he gives in. He respects strength (+40) and Tess saw it.
	rook.health.current = int(rook.health.maximum * 0.4)
	rook.take_hit(int(rook.health.maximum * 0.15), player.global_position, 0.0)
	check(rook.given_up and not rook.dead, "beaten, Rook gives in (%d health left)" % rook.health.current)
	await wait(2)
	check(Dialogue.start_node(rook.dialogue, rook.memory) == "respect", "beaten Rook now respects you")
	check(Dialogue.start_node(tess.dialogue, tess.memory) == "rook_beaten", "Tess witnessed it and talks about it")
	player.health.heal_full()
	player.global_position = rook.global_position + Vector3(30, 0, 0)
	for i in 120:  # you walk away: he gets up
		await wait(1)
		var chat := get_first_node_in_group("dialogue_box")
		if chat.is_open():
			chat.close()
	check(not rook.out_of_it() and rook.action != "attack_player", "Rook gets up and no longer attacks (action: %s)" % rook.action)
