extends "res://tests/test_base.gd"
## 2026-12-27, developer: "npcs and people should discover what happened to their things! and report to marines and local
## guards"; "I stole his chest money, then I told him, and he started mixing things up".


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var land: Node = gen.get_node("Land")
	var world: Node = root.get_node("World")
	await wait(60)
	var homes := {}
	for n: Node3D in get_nodes_in_group("npc"):
		if n._stats.has("home") and n.can_talk() and not str(n.name) in ["StartMentor", "StartBrute"]:
			n.set_physics_process(true)
			homes[n] = n
	check(homes.size() > 2, "people with homes about (%d)" % homes.size())
	var owner: Node3D = homes.keys()[0]
	var other: Node3D = homes.keys()[1]
	owner.coins = 800.0
	var thefts: RefCounted = land.thefts
	check(thefts.confess(other).line != "" and thefts.all.is_empty(), "owning up to nothing: \"%s\"" % thefts.confess(other).line)
	var at: Vector3 = owner.global_position + Vector3(30, 0, 0)
	var t: Dictionary = thefts.note("chest", at, 400, [owner], [])
	world.clock.minutes += 5.0
	thefts.tick(player)
	check(t.state == "" and not owner.memory.has("robbed_at_home"), "nobody has been at the chest: they don't know")
	owner.action = "idle"
	owner.global_position = at + Vector3(1, 0, 0)
	owner.velocity = Vector3.ZERO
	thefts.tick(player)
	check(t.state == "found" and owner.memory.has("robbed_at_home") and owner._bubble_left > 0.0, "at the chest they find out, and say so: \"%s\"" % owner._bubble.text)
	check(owner.memory.has_about("robbed_at_home", "someone") and not owner.memory.has_about("robbed_me", "player"), "...not who it was")
	# to the soldiers
	var soldier: Node3D = other
	soldier.role = "soldier"
	soldier.global_position = owner.global_position + Vector3(12, 0, 0)
	owner.doing = "work"
	for n: Node3D in get_nodes_in_group("npc"):
		if n != soldier and n.role == "soldier":
			n.role = "x"
	thefts.tick(player)
	check(owner.has_meta("outing") and str(owner.get_meta("outing").id) == "theft", "they set off to a soldier")
	owner.global_position = soldier.global_position + Vector3(1.5, 0, 0)
	thefts.tick(player)
	check(t.state == "reported" and not owner.has_meta("outing"), "and report it: \"%s\"" % owner._bubble.text)
	check(land.happened.get(t.island, []).any(func(e: Dictionary) -> bool: return e.event == "theft"), "it is talked of on the island")
	# nobody saw you: nothing comes of it; somebody honest did: a price
	world.clock.minutes += 60.0
	thefts.tick(player)
	check(t.state == "reported", "nobody saw you: the Marines have no name")
	var rep0 := 0.0
	var law: String = root.get_node("Errands").law_of(t.island)
	rep0 = float(player.reputation.get(law, 0.0))
	var third: Node3D = homes.keys()[2]
	third.traits.honesty = 1.0
	third.traits.bravery = 1.0
	var t2: Dictionary = thefts.note("chest", at, 400, [owner], [third])
	t2.state = "reported"
	t2.at = world.clock.minutes - 60.0
	thefts.tick(player)
	check(t2.state == "named" and owner.memory.has_about("robbed_me", "player"), "an honest witness names you, and the owner knows")
	check(law == "" or float(player.reputation.get(law, 0.0)) < rep0, "...and the law holds it against you")
	# telling the one you robbed
	thefts.all.clear()
	owner.memory.entries.clear()
	t = thefts.note("chest", at, 300, [owner], [])
	var said: String = thefts.confess(owner).line
	check(owner.memory.has_about("robbed_me", "player") and said != "", "you tell them to their face: \"%s\"" % said)
	player.coins = 1000
	var had: float = owner.coins
	thefts.give_back(owner, t)
	check(owner.coins == had + 300.0 and player.coins == 700 and thefts.all.is_empty() and not owner.memory.has("robbed_me"), "you give it back, and it is settled")
	# saved
	thefts.note("purse", at, 50, [owner], [third])
	var kept: Array = thefts.save_state()
	thefts.load_state(JSON.parse_string(JSON.stringify(kept)))
	check(thefts.all.size() == 1 and thefts.all[0].seen == [third.id], "it is in the save")
	# no moods over their heads
	owner.memory.remember("introduced", "player", 1.0)
	owner.learn("friendly")
	owner.learn("rough")
	owner._update_label()
	check(not owner._label.text.contains("friendly") and not owner._label.text.contains("rough") and owner._label.text.contains(owner.real_name), "over their head: the name, not what they are like (\"%s\")" % owner._label.text)
