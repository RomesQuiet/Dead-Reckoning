extends "res://tests/test_base.gd"
## Hints (2026-12-27): each once, when it is of use, never two at a time, and none when switched off. And there is always
## something to carry for a trader; and the lesson begins by itself when you go aboard.

const Tips := preload("res://src/view/tips.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var words: Dictionary = preload("res://src/sim/data.gd").load_json("res://data/tips.json").tips
	var guide: Node = root.get_node("Errands").guide
	var save: Node = root.get_node("SaveGame")
	await wait(20)
	var f: Dictionary = Tips.new().facts(player, guide)
	check(f.keys().all(func(k: String) -> bool: return words.has(k)) and words.keys().all(func(k: String) -> bool: return f.has(k)), "every hint has its words and its moment (%d)" % words.size())
	for id: String in words:
		check(Tips.due({id: true}, {}) == id and not guide._keys(str(words[id])).contains("{"), "%s: %s" % [id, guide._keys(str(words[id]))])
	check(Tips.due({"hurt": true, "map": true}, {"hurt": true}) == "map", "one you have had is not given again")
	var t := Tips.new()
	t._wait = 0.0
	player.guide.erase("tips")
	player.health.current = 5
	save.popups.clear()
	check(t.tick(player, guide, 0.5) == "hurt" and save.popups.size() == 1, "hurt: the hint about healing")
	check(t.tick(player, guide, 0.5) == "", "no second one on its heels")
	root.get_node("Settings").values.hints = "off"
	t._wait = 0.0
	player.guide.erase("tips")
	check(t.tick(player, guide, 0.5) == "", "switched off: none")
	root.get_node("Settings").values.hints = "on"
	player.health.heal_full()
	# something to carry, wherever you ask
	var errands: Node = root.get_node("Errands")
	var gen: Node = main.get_node("Generated")
	var box: Node = get_first_node_in_group("dialogue_box")
	var asked := 0
	var offered := 0
	for n: Node3D in get_nodes_in_group("npc"):
		if n.role == "trader" and asked < 6:
			asked += 1
			errands._contract_offer(n)
			if box._choices.any(func(c: Dictionary) -> bool: return c.text == "I'll do it."):
				offered += 1
				if asked == 1:
					box.choose(0)
					var a: Dictionary = player.asks["cargo_" + n.id]
					check(a.kind == "delivery" and int(a.pay) > 0, "taken: %d %s to %s for %d on top" % [a.units, a.good, a.to, a.pay])
			box.close()
	check(asked > 0 and offered == asked, "every trader has something to send (%d of %d)" % [offered, asked])
	# aboard: the lesson
	player.asks.clear()
	player.guide.clear()
	var m: Node3D = gen.get_node("StartMentor")
	m.talked()
	player.guide.town = 99
	check(guide.now().title == "Learn to sail" and guide.markers()[0].name == "Your boat", "after the town the tour goes to your boat")
	var boat: Node3D = main.get_node("Boat")
	player.global_position = boat.global_position + Vector3.UP
	player._toggle_boat(boat)
	m.global_position = boat.global_position + Vector3(400, 0, 0)
	guide._watch(player)
	await wait(5)
	check(player.guide.get("lesson", "") == "off" and guide._alone and not m.has_meta("on_ship"), "aboard, the lesson begins, though the teacher is far off (%s)" % player.guide.get("lesson", ""))
	guide.stop(false)
	guide._watch(player)
	check(player.guide.get("lesson", "") != "", "broken off, it goes on when you are aboard again")
	guide.stop(false)
	guide._watch(player)
	check(player.guide.get("lesson", "") == "", "...but it does not nag for ever")
