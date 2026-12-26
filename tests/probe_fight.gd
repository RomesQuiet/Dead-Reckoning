extends "res://tests/test_base.gd"
## NOT headless: a fight, filmed: you (played by a simple script) against people of several styles; one picture every few
## frames, for a contact sheet. Godot --path . --script tests/probe_fight.gd -- /abs/prefix [weapon,weapon...] [seconds] [yours]


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var with: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(["", "cutlass", "knife"])
	var secs := float(args[2]) if args.size() > 2 else 5.0
	await remove_npcs(["Brawler", "BrawlerFarIsland", "Rook", "Tess"])
	(main.get_node("HUD") as CanvasLayer).visible = false
	var them := [main.get_node("Brawler"), main.get_node("BrawlerFarIsland"), main.get_node("Rook"), main.get_node("Tess")].slice(0, with.size())
	player.global_position = Vector3(4, 0, 4)
	if args.size() > 3:
		player.bag = {args[3]: 1}
		player.weapon = args[3]
	for i in them.size():
		var n: CharacterBody3D = them[i]
		n.global_position = Vector3(4, 0, 4) + Vector3(sin(i * 1.1 - 1.0), 0, -cos(i * 1.1 - 1.0)) * 4.0
		n._home = n.global_position
		n.weapon = with[i]
		n.power = 4.0
		n._stats.role = ["pirate", "soldier", "thug", "captain"][i]
		n._actions = load("res://src/sim/data.gd").load_json("res://data/ai/brute.json").actions
		n.hunts = true
		n.health.maximum = 400
		n.health.current = 400
	player.health.maximum = 2000
	player.health.current = 2000
	var cam := Camera3D.new()
	cam.fov = 42.0
	main.add_child(cam)
	await wait(90)
	cam.current = true
	var shots := int(secs * 8.0)
	for k in shots:
		var near: Node3D = them[0]
		for n: Node3D in them:
			if n.global_position.distance_to(player.global_position) < near.global_position.distance_to(player.global_position):
				near = n
		var mid := (player.global_position + near.global_position) * 0.5 + Vector3.UP * 0.95
		cam.look_at_from_position(mid + Vector3(3.4, 1.1, 4.2), mid)
		if k % 9 == 2 and args.size() > 3:
			Input.action_press("attack")
		elif k % 9 == 6:
			Input.action_press("block")
		for i in 7:
			await process_frame
		for a: String in ["attack", "block"]:
			Input.action_release(a)
		RenderingServer.force_draw()
		root.get_texture().get_image().save_jpg("%s_%02d.jpg" % [args[0], k], 0.85)
		print("FILM %d " % k, them.map(func(n: Node3D) -> String: return "%s/%s w%.2f d%.1f %s" % [n.fighter.style if n.fighter else "-", n._attack_kind, n._windup_left, n.global_position.distance_to(player.global_position), n._rig.body.Playing if n._rig else ""]), " you ", player._rig.body.Playing, " hp ", player.health.current)
	check(true, "filmed")
