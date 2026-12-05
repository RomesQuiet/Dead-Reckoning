extends "res://tests/test_base.gd"
## AI talk: the pure rules (no model needed), then the real local model through the real dialogue box.
## The LLM moves nothing, so there is no physics here; its only effect is a memory event, and what the
## character then DOES with that memory is already covered by test_npcs.gd (e.g. Mira helps in the fight).

const NpcTalk := preload("res://src/sim/npc_talk.gd")
const Memory := preload("res://src/sim/memory.gd")
const LlmSetup := preload("res://src/sim/llm_setup.gd")


func run() -> void:
	var mira: Node = main.get_node("Mira")
	var rook: Node = main.get_node("Rook")
	var llm: Node = root.get_node("Llm")  # autoload (its global name isn't known to --script test files)
	var config: Dictionary = llm.config

	# 1. Pure rules: the model may only pick allowed labels, and the game owns the numbers.
	check(NpcTalk.labels(mira.talk) == ["none", "promise", "refuse", "insult"], "Mira's allowed AI labels come from her data")
	check(NpcTalk.parse_label(mira.talk, "\"attack\"") == "none", "a label outside the list is ignored")
	check(NpcTalk.parse_label(mira.talk, "garbage{") == "none", "broken model output is ignored")
	var m := Memory.new()
	check(NpcTalk.apply(mira.talk, "promise", m).get("promised_help") == 10 and m.opinion_of("player") == 10,
		"a picked label writes the data's fixed weight into memory")
	check(NpcTalk.apply(mira.talk, "promise", m).is_empty() and m.opinion_of("player") == 10, "the same event is remembered only once")
	check(NpcTalk.memory_lines(m, config.memory_text).contains("promised to deal with the Brawler"), "memories become plain sentences for the model")
	check(NpcTalk.clean("Mira: Hi there! 😊🐟", "Mira") == "Hi there!", "replies lose name prefix and emojis")
	check(NpcTalk.clean("Thanks! I will help you with the", "Mira") == "Thanks!", "a cut-off half sentence is dropped")
	var body := NpcTalk.reply_request(mira.talk, "Mira", m, config, [["a", "b"], ["c", "d"], ["e", "f"], ["g", "h"]], "hello", "none")
	check(body.messages.size() == 1 + 2 * int(config.history_turns) + 1, "only the last %d turns are sent" % config.history_turns)
	check(body.messages[0].content.contains(config.rules) and body.messages[-1].content.contains("promised to deal"), "orders go in the fixed part, memories in the last message")
	check(body.messages[-1].content.contains("Answer in English.") and not mira.talk.persona.contains("pirate"),
		"replies come in the game's language (not the player's last line), and nobody is told they live in a 'pirate world'")
	var offered: Dictionary = NpcTalk.with_choices(mira.talk, [{"text": "Leave"}, {"text": "Got any work?", "action": "job"}]).events
	check(not offered.has("choice_0") and offered.has("choice_1"), "a choice that only ends the talk is never picked by the AI (odd lines closed the box)")
	var sorry := {"events": {"apologize": {"means": "", "example": "", "remember": {"apologized": 8}, "only_if_hurt": true}}}
	var calm := Memory.new()
	var hurt := Memory.new()
	hurt.remember("insulted", "player", -12)
	check(NpcTalk.apply(sorry, "apologize", calm).is_empty() and NpcTalk.apply(sorry, "apologize", hurt).get("apologized") == 8
		and hurt.opinion_of("player") == -4 and NpcTalk.apply(sorry, "apologize", hurt).is_empty(),
		"saying sorry softens a grudge once (-12 -> -4); to someone you never wronged it changes nothing")
	var made_up := Memory.new()
	made_up.remember("complimented", "player", 12)
	made_up.remember("insulted", "player", -12)
	check(NpcTalk.apply(sorry, "apologize", made_up).get("apologized") == 8, "...even when kind words already balanced the insult out (opinion 0)")
	check(NpcTalk.clean("[The tide rolls in.] Morning!", "Otto") == "The tide rolls in. Morning!", "replies lose the [memory note] brackets the small model copies")
	var said := [["Hi", "Morning to you."]]
	check(NpcTalk.bad_reply("I am an AI assistant here to help.", "Are you an AI?", said) and NpcTalk.bad_reply("morning to you.", "Hey", said)
		and NpcTalk.bad_reply("Olá! Como te chamas?", "Olá! Como te chamas?", said) and not NpcTalk.bad_reply("No, I mend nets for a living.", "Are you an AI?", said),
		"a chatbot-ish reply, a word-for-word repeat or the player's own line said back is asked again")

	# 1b. Which AI each kind of PC gets (fake hardware numbers; Steam median = 8 cores/16 threads, 16 GB).
	check(LlmSetup.pick_tier(config, 15.9, 16) == "best", "median Steam PC (16 GB, 16 threads) gets the 4B model")
	check(LlmSetup.pick_tier(config, 15.9, 12) == "best", "6-core/12-thread, 16 GB PC gets the 4B model")
	check(LlmSetup.pick_tier(config, 15.9, 8) == "high" and LlmSetup.pick_tier(config, 12.0, 16) == "high", "4-core/8-thread or 12 GB PCs get the 2B model")
	check(LlmSetup.pick_tier(config, 7.9, 8) == "high", "low-end gaming PC (8 GB RAM) gets the 2B model (the 0.8B is gone)")
	check(LlmSetup.pick_tier(config, 16.0, 4) == "high", "the 2017 MacBook (4 threads) gets the 2B model")
	var forced := config.duplicate()
	forced.quality = "off"
	check(LlmSetup.pick_tier(forced, 64.0, 32) == "off", "quality 'off' turns AI talk off on any PC")
	check(LlmSetup.threads(4) == 2 and LlmSetup.threads(16) == 8 and LlmSetup.threads(32) == 8, "AI uses half the threads (2..8), the rest stay for the game")
	for tier_name: String in config.tiers:
		if not config.tiers[tier_name].has("url"):  # (the 4B is downloaded on first run, 2.7 GB is over LFS's limit)
			check(FileAccess.file_exists(config.tiers[tier_name].model), "%s model file is in the repo" % tier_name)
	# The download is kept only if its size and SHA-256 match (a damaged or swapped file is deleted, never run).
	var fake := {"model": "user://test_model.gguf", "bytes": 5, "sha256": "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"}  # sha256("hello")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fake.model))
	FileAccess.open(fake.model + ".part", FileAccess.WRITE).store_string("hellx")
	var bad: String = llm.verify(fake)
	FileAccess.open(fake.model + ".part", FileAccess.WRITE).store_string("hello")
	var good: String = llm.verify(fake)
	check(bad.begins_with("failed") and good == "done" and FileAccess.file_exists(fake.model) and not FileAccess.file_exists(fake.model + ".part"),
		"a downloaded model with the wrong checksum is thrown away; the right one is kept (%s / %s)" % [bad, good])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fake.model))
	for os_name: String in config.servers:
		check(FileAccess.file_exists(config.servers[os_name]), "%s AI server is in the repo" % os_name)

	# 2. The real model on this computer.
	await remove_npcs(["Mira", "Rook", "Tess"])
	var t := Time.get_ticks_msec()
	llm.start()
	while llm.status == "starting":
		await wait(10)
	check(llm.is_ready() and llm.tier == "high", "local AI server starts (%s, tier %s, %.1f s)" % [llm.status, llm.tier, (Time.get_ticks_msec() - t) / 1000.0])
	if not llm.is_ready():
		return

	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(mira)
	check(box.can_type(), "dialogue box offers typing to Mira")
	await create_timer(4.0).timeout  # the player reads Mira's line while the box warms the AI up
	t = Time.get_ticks_msec()
	await box.say("Don't worry, I'll beat that Brawler for you!")
	var secs := (Time.get_ticks_msec() - t) / 1000.0
	print("      Mira said: ", box.get_node("Box/Label").text.replace("\n", " | "))
	check(mira.memory.has("promised_help"), "typed promise -> AI picks 'promise' -> Mira remembers promised_help")
	check(box.get_node("Box/Label").text.contains("Mira:  ") and not box.get_node("Box/Label").text.contains("Mira:  ..."), "Mira answers with real text")
	check(secs < 60.0, "first typed line takes %.1f s (dev Mac, 2B; limit 60 only catches 'broken'. Target PC: ~1-2 s)" % secs)
	t = Time.get_ticks_msec()
	await box.say("What's your favourite food?")
	secs = (Time.get_ticks_msec() - t) / 1000.0
	check(secs < 60.0, "next line takes %.1f s (dev Mac, 2B, throttles when hot)" % secs)
	print("      Mira said: ", box.get_node("Box/Label").text.replace("\n", " | "))
	check(mira.memory.entries.size() == 1, "small talk changes no memory")
	box.close()

	box.open(rook)
	await box.say("Your crew is a bunch of clowns.")
	print("      Rook said: ", box.get_node("Box/Label").text.replace("\n", " | "))
	check(rook.memory.has("insulted"), "typed insult -> Rook remembers insulted (so his own AI will choose to attack)")
	box.close()

	# AI reflection with the real model: Mira (promised help, likes you) picks tomorrow's goal.
	var reflection: Node = root.get_node("Reflection")
	mira.memory.remember("defeated_brawler", "player", 20)
	var goal: String = await reflection.reflect(mira)
	print("      Mira's goal for tomorrow: ", goal)
	check(goal in ["none", "befriend_player", "keep_distance"] and mira.goal == goal, "reflection gives an allowed goal (%s)" % goal)
	check(goal == "befriend_player", "grateful Mira chooses to befriend you (model judgement, not guaranteed)")
	var tess: Node = main.get_node("Tess")
	tess.memory.remember("hit_me", "player", -20)
	tess.memory.remember("heard_insulted", "player", -15)
	goal = await reflection.reflect(tess)
	print("      Tess's goal for tomorrow: ", goal)
	check(goal == "keep_distance", "hurt Tess chooses to keep her distance (model judgement)")

	llm.stop()
	await create_timer(1.0).timeout
	check(await llm._request("/health", HTTPClient.METHOD_GET, "") == "", "AI server is shut down with the game")
