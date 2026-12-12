extends "res://tests/test_base.gd"
## NOT headless: the tallest waterfall close up (2026-12-12, developer: "the waterfalls need real particle physics"):
## the falling water as particles, from the front, the side and from the pool.
## Godot --path . --resolution 1600x900 --script tests/probe_fall.gd -- /abs/prefix   (saves prefix_fall_<view>.png)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var tv: Node = gen.terrain
	var t: RefCounted = tv.terrain
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://fall"
	var best: Dictionary = {}
	for f: Dictionary in tv.falls:
		if best.is_empty() or float(f.drop) > float(best.drop):
			best = f
	if best.is_empty():
		print("no waterfall in this world")
		return
	var foot: Vector3 = best.foot
	var lip: Vector3 = best.lip
	var out: Vector3 = best.out
	var side: Vector3 = Vector3.UP.cross(out).normalized()
	print("fall: drop %.1f m, width %.1f m, pour %s" % [float(best.drop), (best.across as Vector3).length(), best.pour])
	tv.stream_around(Vector2(foot.x, foot.z), 999)
	var stand := foot + out * 14.0
	player.global_position = Vector3(stand.x, maxf(t.height(stand.x, stand.z), foot.y) + 1.0, stand.z)
	var cam := Camera3D.new()
	cam.far = 4000.0
	main.add_child(cam)
	cam.current = true
	var mid := (lip + foot) * 0.5
	for view: Array in [["front", mid + out * 30.0 + side * 6.0], ["side", mid + side * 28.0 + out * 6.0], ["far", mid + out * 70.0 + side * 20.0 + Vector3.UP * 30.0], ["pool", foot + out * 6.0 + Vector3.UP * 1.2]]:
		var at: Vector3 = view[1]
		at.y = maxf(at.y, t.height(at.x, at.z) + 1.5)
		var target: Vector3 = mid if view[0] != "pool" else lip
		for lift in 16:  # up until nothing stands between the camera and the fall
			var clear := true
			for s in range(1, 20):
				var q := at.lerp(target, s / 20.0)
				if t.height(q.x, q.z) > q.y - 0.5:
					clear = false
					break
			if clear:
				break
			at.y += 6.0
		cam.global_position = at
		cam.look_at(target)
		await wait(150)
		_close_menus()
		await wait(4)
		var pour: Node = best.pour
		print("%s: pour emitting %s" % [view[0], pour.get("emitting") if pour else "none"])
		root.get_texture().get_image().save_png("%s_fall_%s.png" % [prefix, view[0]])


func _close_menus() -> void:
	for m: Node in root.find_children("*", "CanvasLayer", true, false):
		if m.has_method("is_open") and m.has_method("close") and m.is_open():
			m.close()
	root.get_tree().paused = false
