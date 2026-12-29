extends "res://tests/test_base.gd"
## NOT headless: the trader's counter, a deal box, the coin box and two heads one behind the other.
## powershell -File tests/hidden.ps1 -Log C:/tmp/d.log -Line "--path . --script tests/probe_deals.gd -- C:/tmp/deals"


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	await wait(90)
	var errands: Node = root.get_node("Errands")
	var box: Node = get_first_node_in_group("dialogue_box")
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == "trader")
	var trader: Node3D = folk[0]
	var other: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n != trader)[0]
	player.global_position = trader.global_position + Vector3(0, 0.3, 3.0)
	other.global_position = trader.global_position + Vector3(0.2, 0, -2.5)
	player.look_toward(trader.global_position)
	await wait(40)
	trader.say_line("Fresh bread and dried fish, captain, the best on this island.", 30.0)
	other.say_line("Don't listen to them, their scales are crooked.", 30.0)
	await wait(20)
	_shot(out + "_heads.png")
	player.coins = 6000
	errands.open_shop(trader)
	await wait(25)
	_shot(out + "_goods.png")
	errands._buy(trader, "meal")
	await wait(25)
	_shot(out + "_bought.png")
	errands.open_shop(trader, "", "bench")
	await wait(25)
	_shot(out + "_arms.png")
	errands._returns_menu(trader)
	await wait(25)
	_shot(out + "_returns.png")
	box.close()
	var friend: Node = other
	friend.memory.remember("helped_me", "player", 80.0)
	root.get_node("Settings").values.talk_choices = "few"  # the panel as the player has it
	box.open(friend)
	await wait(10)
	_shot(out + "_panel.png")
	box.say("qwerty zzz")
	await wait(20)
	_shot(out + "_answering.png")
	box._come_back()
	await wait(10)
	for i in box._choices.size():
		if box._choices[i].has("item"):
			box._clicked(i)
			break
	await wait(20)
	_shot(out + "_deal.png")
	# A busy moment: chatter, someone speaking to you, a hint, big news, a line and coins, all at once.
	box.close()
	var save: Node = root.get_node("SaveGame")
	save.popups.clear()
	var n := 0
	for who: Node in get_nodes_in_group("npc"):
		if who != trader and who.global_position.distance_to(player.global_position) < 18.0 and n < 5:
			who.say_line("Did you hear what they charge for rope now?", 30.0, false)
			n += 1
	trader.say_line("Captain! A word, when you have a moment.", 30.0)
	save.hint("Hint", "A gold glint: press Q just as the blow lands. A red one: get out of its way.")
	save.announce("Job done", "Claim the reward at the notices of Port Amery.")
	save.say("Game saved.")
	player.coins += 120
	await wait(40)
	_shot(out + "_busy.png")


func _shot(path: String) -> void:
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
