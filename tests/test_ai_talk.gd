extends "res://tests/test_base.gd"
## The REAL model (slow on the dev Mac): a long friendly talk with a generated person must not parrot the
## player, invent names the player never said, or accuse them of things; and typing "will you be my
## navigator?" hires the navigator (same price rules as the choice). Prints the whole conversation.

const NpcTalk := preload("res://src/sim/npc_talk.gd")
const Living := preload("res://src/sim/living.gd")


func _words(s: String) -> Array:
	var out: Array = []
	for w in s.to_lower().replace(",", " ").replace(".", " ").replace("?", " ").replace("!", " ").split(" ", false):
		if w.length() > 3:
			out.append(w)
	return out


## Share of the reply's longer words that were in the player's line (parroting = most of them).
func _echo(player_line: String, reply: String) -> float:
	var said := _words(player_line)
	var rw := _words(reply)
	if rw.is_empty():
		return 0.0
	return float(rw.filter(func(w: String) -> bool: return w in said).size()) / rw.size()


func run() -> void:
	var llm: Node = root.get_node("Llm")
	root.get_node("Settings").values.ai_quality = "high"  # the model the developer plays with (2B)
	llm.start()
	for i in 1200:
		if llm.status == "ready" or llm.status.begins_with("failed"):
			break
		await create_timer(0.1).timeout
	check(llm.status == "ready", "the AI is up (%s)" % llm.status)
	if llm.status != "ready":
		return
	var gen: Node = main.get_node("Generated")
	await wait(10)
	# Someone with a busy diary, including other people's names (the old bug: names leaked into accusations).
	var who: Node = gen._people.filter(func(n: Node) -> bool: return n.navigation == 0.0 and not n.talk.is_empty())[0]
	Living.write(who, root.get_node("World").clock.minutes, "argued with Kai Hook", "x")
	Living.write(who, root.get_node("World").clock.minutes, "bought a meal from Vera Saltwell", "y")
	var box: Node = get_first_node_in_group("dialogue_box")
	player.global_position = who.global_position + Vector3(2, 0.5, 0)
	who.set_physics_process(false)
	box.open(who)
	var lines := ["Hello there, nice day isn't it?", "I just arrived on this island.", "What do you do for a living?",
		"Do you like it here?", "I'm looking for adventure at sea.", "Thanks for talking with me."]
	var echoes: Array = []
	var leaked := false
	var accused := false
	var replies: Array = []
	for line: String in lines:
		await box.say(line)
		var reply: String = box._history[-1][1]
		replies.append(reply)
		echoes.append(_echo(line, reply))
		print("  YOU: %s\n  %s: %s   (echo %.2f)" % [line, who.real_name, reply, echoes[-1]])
		for name in ["Kai", "Vera"]:
			if reply.contains(name) and (reply.to_lower().contains("you call") or reply.to_lower().contains("you said") or reply.to_lower().contains("called me")):
				leaked = true
		var low := reply.to_lower()
		if low.contains("you insulted") or low.contains("how dare you") or low.contains("you called me"):
			accused = true
	var parrots := echoes.filter(func(e: float) -> bool: return e > 0.6).size()
	check(parrots <= 1, "they don't parrot you (%d of %d replies mostly your own words)" % [parrots, lines.size()])
	var unique := {}
	for r: String in replies:
		unique[r] = true
	check(unique.size() >= lines.size() - 1, "they don't keep saying the same thing (%d different replies of %d)" % [unique.size(), lines.size()])
	check(not leaked, "they never say you called them someone else's name")
	check(not accused, "a friendly talk doesn't get you accused of insults")
	check(who.memory.opinion_of("player") >= 0.0, "a friendly talk doesn't make them dislike you (opinion %+d)" % int(who.memory.opinion_of("player")))
	box.close()
	# Any choice can be said in your own words instead (the "Talk choices" setting can hide the list).
	var worker: Node = gen._people.filter(func(n: Node) -> bool: return not n.talk.is_empty() and root.get_node("Errands").jobs.roles.has(n.role))[0]
	worker.set_physics_process(false)
	player.global_position = worker.global_position + Vector3(2, 0.5, 0)
	player.job = {}
	box.open(worker)
	await box.say("Hey, is there any job I could do for you?")
	check(not player.job.is_empty() or box._menu_text != "" or not box.is_open(), "say \"any job for me?\" in your own words: it works like the choice (job: %s)" % player.job.get("kind", "none"))
	box.close()

	# Typing a hire request.
	var nav: Node = gen._people.filter(func(n: Node) -> bool: return n.navigation > 0.0)[0]
	nav.set_physics_process(false)
	player.global_position = nav.global_position + Vector3(2, 0.5, 0)
	player.coins = 20000
	box.open(nav)
	await box.say("Will you be my navigator? I can pay.")
	await box.say("Fine, it's a deal.")
	print("  YOU: Will you be my navigator? I can pay.\n  %s: %s" % [nav.real_name, box._history[-1][1]])
	check(nav.following and player.crew.has(nav.id) and player.coins < 20000, "asking in your own words hires them (a stranger: about 6000 coins, by their greed; %d left)" % player.coins)
	llm.stop()
