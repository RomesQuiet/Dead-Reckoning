extends "res://tests/test_base.gd"
## Headless with the REAL model (hidden.ps1 -Ai): odd orders the plain rules may not know.

const Orders := preload("res://src/sim/orders.gd")


func run() -> void:
	var llm: Node = root.get_node("Llm")
	llm.start()
	var t := Time.get_ticks_msec()
	while not llm.is_ready() and Time.get_ticks_msec() - t < 50000:
		await process_frame
	for line: String in ["Show them who we are!", "I need some breathing room here", "Make sure nobody sneaks up on me", "Let's get out of this mess", "Send somebody to find out what's over that hill", "Mabel, teach that fool some manners", "Don't let them escape", "Nobody does a thing until I nod", "What a lovely evening", "Once I throw the first punch, go wild"]:
		var plain := Orders.read(line, ["mabel", "bento"])
		var s := Time.get_ticks_msec()
		var got := plain if not plain.is_empty() else Orders.parse(await llm.chat(Orders.request(line, ["mabel", "bento"]), 0), ["mabel", "bento"])
		print("ORDER %s -> %s %s (%d ms)" % [line, "plain" if not plain.is_empty() else "AI", got.map(func(g: Dictionary) -> String: return ("all" if g.who.all else ",".join(g.who.names)) + ": " + " > ".join(g.steps.map(func(x: Dictionary) -> String: return x.do + ("@" + x.when if x.when != "" else "")))), Time.get_ticks_msec() - s])
