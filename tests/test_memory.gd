extends "res://tests/test_base.gd"
## M1.3 memory v1: fading, real culprits, rumors, and goals (AI reflection) shifting choices.

const Memory := preload("res://src/sim/memory.gd")
const Brain := preload("res://src/sim/brain.gd")
const NpcTalk := preload("res://src/sim/npc_talk.gd")
const Data := preload("res://src/sim/data.gd")


func run() -> void:
	var world: Node = root.get_node("World")
	var reflection: Node = root.get_node("Reflection")

	# 1. Fading: half the weight after one half-life, the fact itself is never forgotten.
	var m := Memory.new()
	m.now = 0.0
	m.half_life_days = 3.0
	m.remember("hit_me", "player", -20)
	m.now = 3.0 * 1440.0
	check(absf(m.opinion_of("player") + 10.0) < 0.01, "after 3 days a -20 memory counts -10 (%.2f)" % m.opinion_of("player"))
	m.now = 30.0 * 1440.0
	check(absf(m.opinion_of("player")) < 0.05 and m.has("hit_me"), "after a month it barely matters, but they still know it happened")

	# 2. Goals shift choices but can't break rules.
	var actions: Array = Data.load_json("res://data/ai/townsfolk.json").actions
	var calm := {"bravery": 0.3, "aggression": 0.1, "kindness": 0.8, "curiosity": 0.7, "like": 0.0, "dislike": 0.0, "player_near": 1.0}
	check(Brain.choose(actions, calm) == "idle", "a neutral villager near you just idles")
	check(Brain.choose(actions, calm, {"approach": 2.0}) == "idle", "a goal can't unlock an action whose requirements fail (approach needs like 0.3)")
	var liked := calm.duplicate()
	liked.like = 0.6  # approach 0.6*0.6 = 0.36 vs idle 0.30
	liked.dislike = 0.0
	check(Brain.choose(actions, liked) == "approach" and Brain.choose(actions, liked, {"approach": -1.0}) == "idle", "goal bonuses change a close call")
	var mira_talk: Dictionary = Data.load_json("res://data/npcs/mira.json").talk
	check(NpcTalk.parse_goal(mira_talk, "\"keep_distance\"") == "keep_distance" and NpcTalk.parse_goal(mira_talk, "\"burn_town\"") == "none", "only allowed goals are accepted")
	var req := NpcTalk.reflect_request(mira_talk, "Mira", m, root.get_node("Llm").config, {"hunger": 0.5, "rest": 0.9})
	check(req.response_format.json_schema.schema.enum == ["none", "befriend_player", "keep_distance"], "the AI can only answer with Mira's goals")

	# 3. Real culprit: Mira's stone lands the final hit -> witnesses credit Mira, not the player.
	await remove_npcs(["Mira", "Brawler", "Rook", "Tess"])
	var mira: Node = main.get_node("Mira")
	var brawler: Node = main.get_node("Brawler")
	var tess: Node = main.get_node("Tess")
	for npc in get_nodes_in_group("npc"):
		npc.set_physics_process(false)
	tess.global_position = brawler.global_position + Vector3(5, 0, 0)  # a witness
	brawler.take_hit(brawler.health.current, mira.global_position, 0.0, "mira")
	check(tess.memory.has_about("defeated_brawler", "mira") and not tess.memory.has_about("defeated_brawler", "player"),
		"Tess saw Mira knock the Brawler out and credits Mira")
	check(not mira.memory.has("defeated_brawler"), "Mira doesn't 'witness' her own deed")

	# 4. Rumors: Rook (insulted) and Tess chat in the evening -> Tess hears about it at half weight.
	var rook: Node = main.get_node("Rook")
	rook.memory.remember("insulted", "player", -30)
	tess.memory.entries.clear()
	tess.global_position = rook.global_position + Vector3(2, 0, 0)
	rook._share_rumors()
	check(tess.memory.has_about("heard_insulted", "player") and absf(tess.memory.opinion_of("player") + 15.0) < 0.5,
		"Tess hears the rumor: 'heard_insulted' at half weight (%.1f)" % tess.memory.opinion_of("player"))
	rook._share_rumors()
	tess._share_rumors()
	check(tess.memory.entries.size() == 1 and not rook.memory.has("heard_heard_insulted"), "a rumor is heard once and doesn't echo back")
	check(NpcTalk.memory_lines(tess.memory, root.get_node("Llm").config.memory_text).contains("You heard a rumor: The player insulted you."),
		"the AI is told it's a rumor")

	# 5. Reflection scheduling: bedtime queues characters on the player's island ("light").
	world.clock.minutes = 23.0 * 60.0
	for npc in [mira, rook, tess]:
		npc.set_physics_process(true)
		npc.last_reflection_day = 0
	player.global_position = Vector3(110, 0, 10)  # on Harbor Isle
	await wait(60)
	reflection._queue_due()
	check(rook in reflection.queue and tess in reflection.queue and not mira in reflection.queue,
		"at bedtime Rook and Tess (near you) are queued to reflect, Mira (other island) isn't")
	check(not reflection.may_compute(), "headless test, AI off -> nothing computes (low tier also waits for a pause)")
	root.get_node("Settings").values.simulation_depth = "off"
	reflection.queue.clear()
	reflection._queue_due()
	check(reflection.queue.is_empty(), "simulation depth 'off' queues nobody")
	root.get_node("Settings").values.simulation_depth = "light"
	world.clock.minutes = 9.0 * 60.0
