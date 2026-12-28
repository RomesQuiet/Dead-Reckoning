extends "res://tests/test_base.gd"
## Headless, with the REAL model (hidden.ps1 -Ai): asking people for anything, and arguing about it. Prints the label, what the game
## decided and the answer. TALK_PART=0|1|2 = a third of the lines each (about a minute).

const PARTS := [
	["Wait here for me, will you?", "Go to the dock and stay there.", "Dance for me!", "Give me your money.", "You're the kindest person here, nobody else would help me.", "Give me all your coins or you'll regret it."],
	["Forget what I did to you, alright?", "Go talk to that man next to you so he doesn't see me.", "Look the other way while I take something.", "Please, I beg you, just this once.", "Because nobody will ever know it was you.", "What a lovely day, isn't it?"],
	["Kill the one next to you.", "He deserves it, he hurt my family.", "The captain ordered it.", "Go home.", "Build me a castle.", "Never speak to that man next to you again."]]


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var llm: Node = root.get_node("Llm")
	await wait(30)
	llm.start()
	var t := Time.get_ticks_msec()
	while not llm.is_ready() and Time.get_ticks_msec() - t < 50000:
		await process_frame
	var box: Node = get_first_node_in_group("dialogue_box")
	var Deeds: GDScript = load("res://src/view/deeds.gd")
	var who: Node3D = null
	for n: Node3D in get_nodes_in_group("npc"):
		if not n.talk.is_empty() and n.is_physics_processing() and not str(n.name).begins_with("Start") and n.role != "trader" and Deeds.people_near(n).size() > 0:
			who = n
	print("WHO ", who.display_name, " ", who.role, " ", who.traits, " near ", Deeds.people_near(who).map(func(n: Node) -> String: return n.display_name))
	who.memory.remember("robbed_me", "player", -9.0)
	player.global_position = who.global_position + Vector3(1.5, 0.3, 0)
	for line: String in PARTS[int(OS.get_environment("TALK_PART"))]:
		if box._npc != who:
			box.open(who)
		box.say(line)
		var s := Time.get_ticks_msec()
		while box.busy and Time.get_ticks_msec() - s < 25000:
			await process_frame
		var b: Dictionary = Deeds.bargain(who)
		print("YOU  %s\n     [%s%s, %.1f s] %s" % [line, box.last_label, (" -> on the table: %s %s %d" % [b.deed, b.target.display_name if b.target else "", b.price]) if not b.is_empty() else "", (Time.get_ticks_msec() - s) / 1000.0, box.last_line])
