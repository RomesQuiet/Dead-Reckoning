extends "res://tests/test_base.gd"
## NOT headless: a quest chain in the mission box and chain shot loaded at the helm (2026-12-16).
## Godot --path . --script tests/probe_chain.gd -- /abs/out.png


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://chain.png"
	await wait(60)
	var errands: Node = root.get_node("Errands")
	var QW: GDScript = load("res://src/view/quest_world.gd")
	var gen: Node = main.get_node("Generated")
	var giver: Node = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return not QW.chain_for(errands, n).is_empty()).front()
	var chain: Dictionary = QW.chain_for(errands, giver)
	print("chain: ", chain.id, " ", chain.vars)
	QW.start_chain(errands, chain)
	player._toggle_boat()  # aboard, at the helm
	root.get_node("Naval").shot = "chain"
	await wait(90)
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out)
	print("saved ", out, " island ", gen.world.islands[0].name)
