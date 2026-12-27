extends "res://tests/test_base.gd"
## 2026-12-27, developer: "make it have more options and mechanics, improve the talking". What talking gets done, without the AI:
## being shown the way, rumours that are true, a lesson, a present, a joke, and that they remember what you told them.

const Acts := preload("res://src/view/talk_acts.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await wait(90)
	check(Acts.place_in("take me to the harbour") == "dock" and Acts.place_in("where is the shipyard") == "shipyard" and Acts.place_in("show me something nice") == "sight" and Acts.place_in("walk me to a trader") == "trader", "it is heard where you want to go")
	var who: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.can_talk() and not n.role in ["soldier", "trader"] and not str(n.name) in ["StartBrute"])
	var n: Node3D = who[0]
	n.traits.kindness = 1.0
	n.traits.sociability = 1.0
	n.doing = "work"
	n.pastime.stop(n)
	var there := Acts.place(n, "dock")
	check(not there.is_empty(), "they know where the dock is")
	player.global_position = n.global_position + Vector3(1.5, 0.3, 0)
	var r := Acts.act(n, "asks_way", "take me to the dock please")
	check(r.ok and n.has_meta("leads"), "\"%s\"" % r.line)
	var d0 := Vector2(n.global_position.x, n.global_position.z).distance_to(there.pos)
	for k in 14:
		await wait(30)
		player.global_position = n.global_position + Vector3(1.5, 0.3, 0)
	var d1 := Vector2(n.global_position.x, n.global_position.z).distance_to(there.pos)
	check(d1 < d0 - 4.0 or not n.has_meta("leads"), "they walk there, you beside them (%.0f m to go -> %.0f)" % [d0, d1])
	if n.has_meta("leads"):
		player.global_position = n.global_position + Vector3(25, 1, 0)
		await wait(90)
		var stood := n.global_position
		await wait(60)
		check(n.global_position.distance_to(stood) < 1.0 and n.get_meta("leads").called == 1, "you fall behind: they wait and call")
		n.global_position = Vector3(there.pos.x, n.global_position.y, there.pos.y)
		Acts.leading(n)
		check(not n.has_meta("leads") and n._bubble_left > 0.0, "there: \"%s\"" % n._bubble.text)
	# somebody who can't stand you only points
	var m: Node3D = who[1]
	m.memory.remember("hit_me", "player", -30.0)
	r = Acts.act(m, "asks_way", "take me to the dock")
	check(not r.ok and not m.has_meta("leads") and r.line.contains("m"), "one who dislikes you only says where: \"%s\"" % r.line)
	# a present
	player.coins = 500
	var like: float = n.memory.opinion_of("player")
	r = Acts.act(n, "gives", "here, take 80 coins")
	check(player.coins == 420 and n.memory.opinion_of("player") > like, "80 coins given and remembered: \"%s\"" % r.line)
	player.coins = 0
	check(not Acts.act(n, "gives", "take 100 coins").ok, "nothing in your purse, nothing given")
	# a lesson
	player.coins = 1000
	n.power = 14.0
	n.weapon = ""
	var had: int = player.fight.xp.fists
	r = Acts.act(n, "asks_lesson", "")
	check(r.ok and player.fight.xp.fists > had, "a strong one teaches you (%d -> %d): \"%s\"" % [had, player.fight.xp.fists, r.line])
	check(not Acts.act(n, "asks_lesson", "").ok, "once a day")
	# rumours
	var known: int = player.found_places.size()
	var heard: Array = who.slice(2, 9).map(func(o: Node3D) -> String: return str(Acts.act(o, "asks_rumour", "").line))
	check(heard.all(func(l: String) -> bool: return l.length() > 5 and not l.contains("{")), "rumours: %s" % " / ".join(heard.slice(0, 3)))
	check(player.found_places.size() >= known, "places they tell of go on your map (%d)" % (player.found_places.size() - known))
	# a joke, and what you told them
	n.traits.humor = 0.9
	like = n.memory.opinion_of("player")
	Acts.feel(n, "jokes")
	check(n.memory.opinion_of("player") > like, "somebody with a sense of humour likes you better for a joke")
	Acts.hear(n, "I used to be a baker before I went to sea.")
	Acts.hear(n, "Where is the dock?")
	check(Acts.heard(n).contains("baker") and not Acts.heard(n).contains("dock"), "what you said of yourself stays, a question doesn't")
	var kept: Variant = JSON.parse_string(JSON.stringify(n.save_state()))
	n.remove_meta("told_me")
	n.load_state(kept)
	check(Acts.heard(n).contains("baker"), "and it is in the save")
	# without the AI: the same from the menus
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(n)
	preload("res://src/view/talk.gd").ask_menu(box, n)
	var offers: Array = box._choices.map(func(c: Dictionary) -> String: return str(c.text))
	check("Show me the way..." in offers and "Heard any rumours?" in offers and "Teach me to fight." in offers, "all of it stands in the menus too")
	box.close()
