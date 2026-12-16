extends "res://tests/test_base.gd"
## NOT headless: the cargo menu at a trader (2026-12-16). Godot --path . --script tests/probe_trade.gd -- /abs/out.png


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://trade.png"
	await wait(60)
	var boat: Node3D = get_first_node_in_group("boat")
	var trader: Node = null
	for n: Node in get_nodes_in_group("npc"):
		if n.role == "trader" and n.get_meta("row", -1) < 0:
			trader = n
	player.global_position = trader.global_position + Vector3(0, 0.5, 2.5)
	boat.global_position = player.global_position + Vector3(6, 0, 0)
	player.coins = 4000
	var errands: Node = root.get_node("Errands")
	var island: String = main.get_node("Generated").island_of(trader)
	player.prices_seen = {"Brinsalu Cay": {"day": 0, "goods": {"timber": 141, "iron": 512, "cloth": 233}}}  # as if seen there before
	errands._cargo_trade(trader, boat, "timber", true)
	print("trader on ", island)
	await wait(30)
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	errands._contract_offer(trader)  # a contract (or "nothing worth the trip")
	await wait(20)
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out.replace(".png", "_contract.png"))
	get_first_node_in_group("dialogue_box").close()
	var pause: Node = root.get_node("Pause")
	pause.open()
	pause._page("prices")
	await wait(20)
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out.replace(".png", "_prices.png"))
	print("saved contract + prices")
