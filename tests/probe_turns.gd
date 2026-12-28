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
