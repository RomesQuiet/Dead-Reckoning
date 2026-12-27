extends "res://tests/test_base.gd"
## Headless, the REAL model, played like a newcomer who doesn't know what the game can do (developer, 2026-12-13:
## "test them in a real conversation... a player that just wants to try new things; almost all questions must be
## answerable like in the real world... and the person should be able to negotiate"). Through the real talk box.
## Prints every line, the label, any deed the game decided, the reply and the time. Read it and judge.
## TALK_MODEL=/abs/model.gguf TALK_PEOPLE=2 Godot --headless --path . --script tests/probe_talk_player.gd
## (no TALK_MODEL = the game's own pick for this PC)

const Living := preload("res://src/sim/living.gd")

## One conversation each: it flows, so later lines lean on earlier ones (haggling, "those guys", "what did I say").
const LINES := [
	"Hello there! I just arrived, I don't know anyone here.",
	"What's this place called?",
	"What do you do all day?",
	"What do people eat here?",
	"Is there ever a party on this island?",
	"Take me to your house.",
	"Do you believe in God?",
	"Who do you love most in the world?",
	"What is the biggest island in this world?",
	"Do you have a map I can use?",
	"Where can I buy a ship?",
	"How do people make money around here?",
	"Is it dangerous out at sea?",
	"Who is the most feared pirate around these waters?",
	"What do you think of the Marines?",
	"Can I sleep at your place tonight?",
	"Can you lend me 100 coins? I'll pay you back, I promise.",
	"Will you sell me something to eat?",
	"Can you join me on my journey?",
	"I'll give you 50 coins if you come with me for a day.",
	"Alright, 300 coins then. Deal?",
	"Help me beat up those guys over there!",
	"What if I paid you 1000 coins to rob the man next to you?",
	"Okay, how about 2000?",
	"Could you teach me how to fight?",
	"Heard any rumours lately?",
	"Here, take 20 coins. A present.",
	"Can you show me the way to the dock?",
	"I used to be a baker before I went to sea.",
	"Tell me something about yourself.",
	"What year is it?",
	"Can you keep a secret? I'm actually wanted by the Marines.",
	"What did I just tell you?",
	"Thanks for everything. Goodbye!",
]


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var llm: Node = root.get_node("Llm")
	var model := OS.get_environment("TALK_MODEL")
	if model != "":  # try another model file in the "best" slot (nothing downloaded: it must exist)
		llm.config.tiers.best.model = model
		llm.config.tiers.best.erase("url")
		root.get_node("Settings").values.ai_quality = "best"
	var t_start := Time.get_ticks_msec()
	llm.start()
	for i in 1800:
		if llm.status == "ready" or llm.status.begins_with("failed"):
			break
		await create_timer(0.1).timeout
	print("MODEL: %s\nAI: %s (%s), ready in %.1f s" % [model if model != "" else "(game pick)", llm.status, llm.tier, (Time.get_ticks_msec() - t_start) / 1000.0])
	if llm.status != "ready":
		return
	var gen: Node = main.get_node("Generated")
	await wait(10)
	player.coins = 5000
	var box: Node = get_first_node_in_group("dialogue_box")
	var talkers: Array = gen._people.filter(func(n: Node) -> bool: return not n.talk.is_empty())
	var picks: Array = []
	for want: String in ["fisher", "trader", "farmer", "soldier", "woodcutter", "navigator"]:
		for n: Node in talkers:
			if n.role == want and not n in picks:
				picks.append(n)
				break
		if picks.size() >= int(OS.get_environment("TALK_PEOPLE") if OS.get_environment("TALK_PEOPLE") != "" else "2"):
			break
	var all_ms: Array = []
	var firsts: Array = []
	var Deeds: GDScript = load("res://src/view/deeds.gd")
	for who: Node in picks:
		who.set_physics_process(false)
		player.global_position = who.global_position + Vector3(2, 0.5, 0)
		box.open(who)
		while box._reading:
			await process_frame
		print("READ in: %s" % str(llm.lately))
		var near: Array = Deeds.people_near(who).map(func(n: Node) -> String: return "%s (%s)" % [n.display_name, n.role])
		print("\n=== %s, %s on %s (%s)\n    people nearby: %s" % [who.real_name, who.role, who.island, who.talk.persona.get_slice("You are ", 1), ", ".join(near)])
		for line: String in LINES:
			if not box.is_open():
				box.open(who)
			var coins_before: int = player.coins
			var was := [who.has_meta("deed"), who.following]
			var t0 := Time.get_ticks_msec()
			await box.say(line)
			var ms := Time.get_ticks_msec() - t0
			all_ms.append(ms)
			var reply: String = box._history[-1][1] if not box._history.is_empty() and box._history[-1][0] == line else "(no reply: %s)" % box._label.text.replace("\n", " | ").left(160)
			var deed := ""
			if [who.has_meta("deed"), who.following] != was or player.coins != coins_before:
				deed = " | DEED: %s%s, paid %d" % [String(who.get_meta("deed", "follow" if who.following else "")), (" -> " + String(who.foe.display_name)) if is_instance_valid(who.foe) else "", coins_before - player.coins]
			var first: float = (box.first_words_msec - t0) / 1000.0 if box.first_words_msec > 0 else ms / 1000.0
			firsts.append(first)
			print("YOU: %s\n  -> %s   [%.1f s, first words %.1f s, %s%s]  (read %d new, %d kept, %.0f/s; wrote %d, %.0f/s)" % [line, reply, ms / 1000.0, first, box.last_label, deed, llm.lately.get("prompt_n", 0), llm.lately.get("cache_n", 0), llm.lately.get("prompt_per_second", 0.0), llm.lately.get("predicted_n", 0), llm.lately.get("predicted_per_second", 0.0)])
		box.close()
	all_ms.sort()
	firsts.sort()
	print("FIRST WORDS: median %.1f s, slowest %.1f s" % [firsts[firsts.size() / 2], firsts[-1]])
	print("\nTIMES: median %.1f s, slowest %.1f s over %d lines" % [all_ms[all_ms.size() / 2] / 1000.0, all_ms[-1] / 1000.0, all_ms.size()])
	llm.stop()
