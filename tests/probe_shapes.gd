extends "res://tests/test_base.gd"
## NOT headless: island shapes + terrain styles from the air (one shot per island, up to 8, different styles first).
## Godot --path . --script tests/probe_shapes.gd -- /abs/prefix   (saves prefix_<n>_<shape>_<style>.png)


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shape"
	var t: RefCounted = gen.terrain.terrain
	var cam := Camera3D.new()
	cam.far = 20000.0
	main.add_child(cam)
	cam.current = true
	for we: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):  # no haze: see the relief
		we.environment.fog_enabled = false
		we.environment.volumetric_fog_enabled = false
	var seen := {}
	var shots := 0
	for i in gen.world.islands.size():
		var f: Dictionary = t._form[i]
		if seen.has(f.style) and seen.has(f.shape):
			continue
		seen[f.style] = true
		seen[f.shape] = true
		var isl: Dictionary = gen.world.islands[i]
		var c := Vector2(isl.pos[0], isl.pos[1])
		var r := float(isl.radius)
		player.global_position = Vector3(c.x, t.height(c.x, c.y) + 2.0, c.y)
		cam.global_position = Vector3(c.x, maxf(r * 0.35, float(isl.peak) * 2.5), c.y + r * 1.25)
		cam.look_at(Vector3(c.x, float(isl.peak) * 0.3, c.y))
		await wait(60)
		for m: Node in root.find_children("*", "CanvasLayer", true, false):
			if m.has_method("is_open") and m.has_method("close") and m.is_open():
				m.close()
		root.get_tree().paused = false
		await wait(20)
		print("%d %s: %s/%s, radius %d, peak %d m" % [i, isl.name, f.shape, f.style, r, float(isl.peak)])
		root.get_texture().get_image().save_png("%s_%d_%s_%s.png" % [prefix, i, f.shape, f.style])
		shots += 1
		if shots >= 8:
			break
