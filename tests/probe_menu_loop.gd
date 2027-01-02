extends SceneTree
## NOT headless: pass 2 of the title screen's video: plays probe_menu_video.gd's frames, the last 2 s faded into the first 2 s
## so the loop has no jump, while Godot's movie writer records (Theora, no outside tools).
## tests/hidden.ps1 -Line "--path . --resolution 1920x1080 --fixed-fps 30 --write-movie assets/ui/title.ogv --script tests/probe_menu_loop.gd -- C:/tmp/frames"

const FADE := 60


func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var total := DirAccess.get_files_at(dir).size()
	var under := _sheet()
	var over := _sheet()
	var n := total - FADE
	for k in n:
		under.texture = _frame(dir, k + FADE)  # (ends on frame total - 1 fading into FADE - 1, and starts at FADE again)
		var into := k - (n - FADE)
		over.visible = into >= 0
		if into >= 0:
			over.texture = _frame(dir, into)
			over.modulate.a = float(into + 1) / FADE
		await process_frame
	quit()


func _sheet() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(r)
	return r


func _frame(dir: String, k: int) -> Texture2D:
	return ImageTexture.create_from_image(Image.load_from_file("%s/%04d.jpg" % [dir, k]))
