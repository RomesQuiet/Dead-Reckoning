extends "res://tests/test_base.gd"
## NOT headless: screenshots of a reef, a squall and the cheat console.
## Godot --path . --script tests/probe_nav.gd -- reef.png squall.png console.png
const Navigation := preload("res://src/sim/navigation.gd")
func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var hz: Node3D = gen.hazards
	hz.cheat_skill = 0.0
	var reef := {}
	var squall := {}
	for cx in range(-40, 40):
		for cz in range(-40, 40):
			var h := Navigation.hazard(world.world_seed, cx, cz, 0.0, gen.world.islands)
			if not h.is_empty() and h.pos.length() > 600.0 and h.pos.length() < 3000.0:
				if reef.is_empty() and h.kind == "reef": reef = h
				if squall.is_empty() and h.kind == "squall": squall = h
	var args := OS.get_cmdline_user_args()
	var at: Vector2 = reef.pos + Vector2(-22, 6)
	player.global_position = Vector3(at.x, 0.5, at.y)
	player._yaw = -PI / 2.0
	player._apply_camera_rotation()
	await wait(90)
	root.get_texture().get_image().save_png(args[0])
	world.clock.minutes = 0.0
	while not Navigation.active(squall, world.clock.minutes): world.clock.minutes += 10.0
	var sp: Vector2 = squall.pos + Vector2(-squall.radius * 1.6, 0)
	player.global_position = Vector3(sp.x, 0.5, sp.y)
	player._yaw = PI / 2.0 + PI
	await wait(90)
	root.get_texture().get_image().save_png(args[1])
	var c: Node = main.get_node("HUD/CheatConsole")
	c.open()
	c._submit("tp next; coins 500")
	c._submit("places")
	await wait(10)
	root.get_texture().get_image().save_png(args[2])
