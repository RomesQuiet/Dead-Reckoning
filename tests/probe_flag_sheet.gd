extends SceneTree
## Headless: a sheet of flags to look at. Godot --headless --path . --script tests/probe_flag_sheet.gd -- out.png

const Flags := preload("res://src/sim/flags.gd")


func _init() -> void:
	var sheet := Image.create(4 * 392, 5 * 264, false, Image.FORMAT_RGBA8)
	var t := Time.get_ticks_usec()
	for i in 20:
		var d := Flags.design(7, "x:%d" % i, ["crew", "pirates", "navy", "kingdom", "island"][i % 5])
		d.pattern = Flags.PATTERNS[i % Flags.PATTERNS.size()]
		d.emblem = Flags.EMBLEMS[1 + i % 9]
		var img := Flags.image(d)
		img.clear_mipmaps()
		sheet.blit_rect(img, Rect2i(0, 0, 384, 256), Vector2i(i % 4 * 392, i / 4 * 264))
	print("ms a flag: %.1f" % ((Time.get_ticks_usec() - t) / 20000.0))
	sheet.save_png(OS.get_cmdline_user_args()[0])
	quit()
