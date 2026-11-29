extends "res://tests/test_base.gd"
## NOT headless: types a line to Mira through the real dialogue box and saves a screenshot of her AI answer.
## Godot --path . --script tests/probe_talk.gd -- /path/talk.png "what you type" [seconds before typing]
## Also prints FPS while the AI server runs idle in the background.


func run() -> void:
	var llm: Node = root.get_node("Llm")  # starts by itself in a windowed run
	await wait(240)
	print("FPS with AI server running: %d  (AI: %s)" % [Engine.get_frames_per_second(), llm.status])
	while llm.status == "starting":
		await wait(10)
	var args := OS.get_cmdline_user_args()
	var mira: Node = main.get_node("Mira")
	player.global_position = mira.global_position + Vector3(0, 0, 2)
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(mira)
	var wait_s := float(args[2]) if args.size() > 2 else 5.0
	await create_timer(wait_s).timeout  # reading Mira's line; the box warms the AI up meanwhile
	box._type()
	var t := Time.get_ticks_msec()
	await box.say(args[1] if args.size() > 1 else "Don't worry, I'll beat that Brawler for you!")
	print("Reply in %.1f s: %s" % [(Time.get_ticks_msec() - t) / 1000.0, box.get_node("Box/Label").text])
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(args[0] if args.size() > 0 else "user://talk.png")
	box.close()
	llm.stop()
