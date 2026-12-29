extends "res://tests/test_base.gd"
## NOT headless: a notice board, a trader's bench and store, the counter's box. Run it hidden:
## powershell -File tests/hidden.ps1 -Log C:/tmp/m.log -Line "--path . --script tests/probe_market.gd -- C:/tmp/m [island index]"

var out := ""
var cam := Camera3D.new()


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _from(name: String, eye: Vector3, at: Vector3, frames := 40) -> void:
	cam.global_position = eye
	cam.look_at(at)
	cam.make_current()
	await wait(frames)
	_shot(name)


func _shot(name: String) -> void:
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("%s_%s.png" % [out, name])
	print("shot ", name)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var gen: Node = main.get_node("Generated")
	var posts: Node = gen.get_node("TradePosts")
	var errands: Node = root.get_node("Errands")
	var isl: Dictionary = gen.world.islands[int(args[1]) if args.size() > 1 else 0]
	main.add_child(cam)
	cam.fov = 55
	var world: Node = root.get_node("World")
	world.clock.minutes = 1440.0 + 10 * 60.0
	player.god = true
	player.set_physics_process(false)
	var t: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == "trader" and n.island == isl.name)[0]
	var bench: Vector3 = posts.spot(t, "bench")
	player.global_position = posts.front(t, "bench") + Vector3(0, 0.3, 0)
	await wait(300)
	main.get_node("HUD").visible = false
	player.visible = false
	for k in 4:
		posts.lay_out(t.id)
	var side: Vector3 = (posts.front(t, "bench") - bench).normalized()
	var right := Vector3(side.z, 0, -side.x)
	await _from("bench", bench + side * 4.2 + right * 1.0 + Vector3.UP * 1.9, bench + Vector3.UP * 1.2)
	await _from("rack", bench + side * 1.9 + Vector3.UP * 1.75, bench - side + Vector3.UP * 1.45)
	var shed: Vector3 = posts.spot(t, "store")
	var out_: Vector3 = (posts.front(t, "store") - shed).normalized()
	await _from("store", shed + out_ * 4.6 + Vector3(out_.z, 0, -out_.x) * 1.2 + Vector3.UP * 1.8, shed + Vector3.UP * 0.9)
	await _from("both", bench + side * 9.0 + right * 5.0 + Vector3.UP * 3.0, bench + Vector3.UP)
	var life: Node = gen.get_node("NoticeLife")
	for k in 30:
		world.clock.minutes += 60.0
		life.over(isl.name, world.clock.minutes)
	world.clock.minutes = floorf(world.clock.minutes / 1440.0) * 1440.0 + 1440.0 + 10.0 * 60.0
	var b: Node3D = get_nodes_in_group("poster").filter(func(n: Node3D) -> bool: return n.get_meta("island") == isl.name)[0]
	errands._paint_poster(b)
	await _from("board", b.global_position + b.global_basis.z * 2.4 + Vector3.UP * 1.6, b.global_position + Vector3.UP * 1.45)
	main.get_node("HUD").visible = true
	player.visible = true
	player.global_position = b.global_position + b.global_basis.z * 1.6 + Vector3.UP * 0.2
	errands.notices(isl.name)
	await wait(20)
	_shot("notices")
	get_first_node_in_group("dialogue_box").close()
	player.coins = 6000
	t.global_position = posts.front(t, "bench") + Vector3(0, 0.2, 0)
	player.global_position = t.global_position + side * 1.8 + Vector3.UP * 0.2
	player.look_toward(t.global_position)
	player.set_physics_process(true)
	await wait(30)
	errands.open_shop(t, "", "bench")
	await wait(25)
	_shot("shop_bench")
	errands.open_shop(t, "", "store")
	await wait(25)
	_shot("shop_store")
