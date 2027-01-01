extends "res://tests/test_base.gd"
## NOT headless: what a few things of one frame cost, switched off and on again in turns twelve times (single readings swing by 1.5 ms, this
## by about 0.1). PRESET=low SMALL_WORLD=2, through tests/hidden.ps1. Prints "TURN name: ms with - ms without".

func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _ms(frames: int) -> float:
	for k in 6:
		await process_frame
	var all := []
	for k in frames:
		var t := Time.get_ticks_usec()
		await process_frame
		all.append(Time.get_ticks_usec() - t)
	all.sort()
	var sum := 0.0
	for k in range(frames / 10, frames * 9 / 10):
		sum += all[k]
	return sum / (frames * 9 / 10 - frames / 10) / 1000.0


func run() -> void:
	var settings := root.get_node("Settings")
	settings.path = "user://test_settings.json"
	settings.set_value("preset", OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "low")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1280, 720)
	await wait(900)
	if OS.get_environment("DRESSING") != "":
		await _dressing()
		return
	var hud: Node = get_first_node_in_group("hud")
	var frame: Control = hud.frame
	var live: Control = frame.get_children().filter(func(n: Node) -> bool: return n.get("live") == true)[0]
	var gen: Node = main.get_node("Generated")
	var things := {"hud all": main.get_node("HUD"), "hud marks": live}
	if OS.get_environment("SHOT") != "":
		root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	for name_: String in things:
		var n: Node = things[name_]
		if n == null or not "visible" in n:
			continue
		var on := 0.0
		var off := 0.0
		for k in 12:
			on += await _ms(30)
			n.visible = false
			off += await _ms(30)
			n.visible = true
		print("TURN %-12s %.2f - %.2f = %.2f ms" % [name_, on / 12.0, off / 12.0, (on - off) / 12.0])


## What dressing_view.gd costs, in the start town and the biggest one (DRESSING=1).
func _dressing() -> void:
	root.size = Vector2i(1920, 1080)
	var gen: Node = main.get_node("Generated")
	var dress: Node3D = gen.get_node("Dressing")
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var best := {}
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.towns:
			if best.is_empty() or int(t.houses) > int(best.houses):
				best = t
	for where: String in ["start", "city"]:
		if where == "city":
			var at := Vector3(best.pos[0] + 6.0, float(best.get("height", 2.0)) + 1.0, best.pos[1] + 6.0)
			at.y = gen.terrain.terrain.height(at.x, at.z) + 1.0
			player.global_position = at
			await create_timer(45.0).timeout
		player.set_physics_process(false)
		var groups := {"all": func(on: bool) -> void: dress.visible = on}
		groups["stones"] = func(on: bool) -> void: _show(dress, "Stones", on)
		groups["bushes"] = func(on: bool) -> void: _show(dress, "Bush", on)
		groups["things"] = func(on: bool) -> void: _show(dress, "", on)
		for g: String in groups:
			var sum := [0.0, 0.0, 0.0, 0.0]
			var cpu := [0.0, 0.0]
			for k in 8:
				for on: bool in [true, false]:
					groups[g].call(on)
					await wait(4)
					var all: Array = []
					for f in 24:
						await process_frame
						all.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()) + 0.0)
						cpu[0 if on else 1] += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()) / 24.0
					all.sort()
					sum[0 if on else 1] += all[12]
					sum[2 if on else 3] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			groups[g].call(true)
			print("TURN %s %-7s gpu %.2f ms (%.2f with it), cpu %.2f, %d draws" % [where, g, (sum[0] - sum[1]) / 8.0, sum[0] / 8.0, (cpu[0] - cpu[1]) / 8.0, int((sum[2] - sum[3]) / 8.0)])
		player.set_physics_process(true)


func _show(dress: Node, what: String, on: bool) -> void:
	for n: Node in dress.get_children():
		if what == "Stones":
			if str(n.name).begins_with("Stones"):
				n.visible = on
		elif str(n.name).begins_with("Dressing"):
			for m: Node in n.get_children():
				if m is MultiMeshInstance3D and str(m.name).begins_with("Bush") == (what == "Bush"):
					m.visible = on
