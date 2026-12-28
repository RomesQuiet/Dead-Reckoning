extends "res://tests/test_base.gd"
## NOT headless: your crew aboard in pictures (posts, talking, the order menu, the Character page, quick pause, a mutiny).
## Godot --path . --script tests/probe_crew.gd -- /abs/prefix        TALK=1: one typed line with the AI


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _look(at: Vector3) -> void:
	var to := at - player.global_position
	player._yaw = atan2(-to.x, -to.z) - (boat.global_rotation.y if player._boat else 0.0)
	player._apply_camera_rotation()


func _shot(name: String) -> void:
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_cmdline_user_args()[0], name], 0.9)


func run() -> void:
	var errands: Node = root.get_node("Errands")
	var gen: Node = main.get_node("Generated")
	await wait(30)
	main.get_node("HUD/CheatConsole").run("time 10; weather clear")
	player.guide = {"over": true, "sails": true, "guns": true, "tips": {}}
	root.get_node("Settings").values.hints = "off"
	player.ship_class = "sloop"
	boat.apply_class("sloop", {})
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.navigation <= 0.0 and n.faction == "" and not n.dialogue.is_empty() and not str(n.name).begins_with("Start") and n.island == gen.world.islands[0].name).slice(0, 6)
	player.global_position = boat.global_position + Vector3(0, 1, 0)
	for n: Node3D in folk:
		errands.sign_on(n)
		n.memory.remember("saved_me", "player", 30.0)
		n.global_position = boat.global_position + Vector3(1, 1, 0)
	player.coins = 20000
	player.stores = 20.0
	root.get_node("SaveGame").popups.clear()
	player._toggle_boat(boat)
	var posts: Array = ["sails", "guns", "lookout", "fish", "repairs", ""]
	for k in folk.size():
		errands.mates.order(folk[k], posts[k])
	boat.moored = false
	var x := 0.0
	while errands.mates.coast(Vector3(x, 0, -5000)) < 900.0:
		x += 500.0
	boat.global_position = Vector3(x, boat.global_position.y, -5000)
	await wait(240)
	_shot("helm")
	player.leave_helm()
	for k in 4:
		player.position = boat.deck.clamp_to_deck(errands.mates._posts[folk[k]][0] + Vector3(0.3, 0, 1.9))
		_look(folk[k].global_position)
		await wait(30)
		_shot(posts[k])
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(folk[3])
	await create_timer(1.0, true).timeout
	_shot("talk")
	if OS.get_environment("TALK") != "":
		var llm: Node = root.get_node("Llm")
		llm.start()
		var t := Time.get_ticks_msec()
		while not llm.is_ready() and Time.get_ticks_msec() - t < 60000:
			await process_frame
		for line: String in ["Do you miss home out here?", "What are you doing on this ship?", "Go man the guns!"]:
			box.say(line)
			while box.busy:
				await process_frame
			print("YOU: ", line, "\nTHEY: ", box.last_line)
	errands.mates._post_menu(folk[3])
	await create_timer(0.6, true).timeout
	_shot("orders")
	box.close()
	var pause: Node = root.get_node("Pause")
	pause.open()
	pause._page("character")
	await create_timer(0.6, true).timeout
	_shot("page")
	pause.close()
	errands.hurry.still(true)
	await create_timer(0.3, true).timeout
	_shot("paused")
	errands.hurry.still(false)
	player.take_helm()
	for n: Node3D in folk.slice(0, 3):
		n.memory.remember("cheated_me", "player", -200.0)
	errands.mates._calm_until = 0.0
	errands.mates.rise()
	await wait(20)
	_look(folk[0].global_position)
	await wait(50)
	_look(folk[0].global_position)
	await wait(2)
	_shot("mutiny")
