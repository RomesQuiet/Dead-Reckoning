extends "res://tests/test_base.gd"
## 2026-12-07 (developer: "I kill them all and there isn't one courageous man who tries to fight me", and "whatever
## bounty I have, the marines should try to fight me"): the brave go for a killer, the timid don't; a Marine goes for
## anyone he knows to be wanted, whatever his nerve.


func run() -> void:
	await remove_npcs(["Mira"])
	var mira: CharacterBody3D = main.get_node("Mira")
	mira.set_physics_process(false)
	player.global_position = mira.global_position + Vector3(15, 0, 0)  # further than she'd usually mind
	var traits: Dictionary = mira._stats.traits
	traits.aggression = 0.2
	traits.bravery = 0.8
	var choose := func() -> String: return mira.Brain.choose(mira._actions, mira.sense(), {})
	mira._actions = load("res://src/sim/data.gd").load_json("res://data/ai/townsfolk.json").actions
	check(choose.call() != "attack_player", "someone who knows nothing bad about you leaves you alone")
	mira.memory.remember("saw_me_kill", "player", -60.0)
	check(choose.call() == "attack_player", "the brave one comes for you after seeing you kill, from 15 m (%s)" % choose.call())
	traits.bravery = 0.2
	check(choose.call() != "attack_player", "the timid one doesn't (%s)" % choose.call())
	player.global_position = mira.global_position + Vector3(40, 0, 0)
	traits.bravery = 0.8
	check(choose.call() != "attack_player", "not from 40 m")

	mira.memory.entries.clear()
	player.global_position = mira.global_position + Vector3(15, 0, 0)
	traits.bravery = 0.1
	mira._stats["role"] = "soldier"
	mira.faction = "navy"
	check(choose.call() != "attack_player", "a Marine with nothing against you leaves you alone")
	main.get_node("HUD/CheatConsole").run("bounty navy 50")
	check(choose.call() == "attack_player", "a bounty of 50 is enough for a Marine, timid or not (%s)" % choose.call())
	player.member_of.append("navy")
	check(choose.call() != "attack_player", "but not on one of their own")
