extends "res://tests/test_base.gd"
## NOT headless, kept cool (AI off, 30 fps): the boat from behind and from the side while sailing, the traffic and the people walking.
## Godot --path . --script tests/probe_sea.gd -- /abs/prefix
var prefix := ""
var n := 0
func _init() -> void:
	scene_path = "res://src/view/main.tscn"
func _snap(what: String) -> void:
	await wait(3)
	n += 1
	root.get_texture().get_image().save_png("%s_%02d_%s.png" % [prefix, n, what])
	print("SHOT ", what)
func run() -> void:
	root.get_node("Settings").set_value("ai_quality", "off")
	OS.execute("pkill", ["-x", "llama-server"])
	Engine.max_fps = 30
	prefix = OS.get_cmdline_user_args()[0]
	var gen := main.get_node("Generated")
	await wait(150)
	var boat: Node3D = get_nodes_in_group("boat")[0]
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	await wait(20)
	player._toggle_boat()
	var start: Dictionary = gen.world.islands[0]
	var sea := Vector2(start.pos[0], start.pos[1]) + Vector2(1, 0) * (float(start.radius) + 350.0)
	boat.global_position = Vector3(sea.x, boat.global_position.y, sea.y)
	await wait(60)
	await _snap("helm_still")
	# traffic: put the boat beside the nearest ship and fishing boat
	await wait(30)
	var now: float = root.get_node("World").clock.minutes
	for kind in ["lane", "fish"]:
		for t: Dictionary in gen.ambient._all:
			if t.kind == kind:
				var w: Dictionary = preload("res://src/sim/traffic.gd").where(t, now, gen.world.islands)
				boat.global_position = Vector3(w.pos.x + 70.0, boat.global_position.y, w.pos.y + 40.0)
				await wait(40)
				player._yaw = atan2(70.0, 40.0) - boat.global_rotation.y
				player._pitch = -0.08
				player._apply_camera_rotation()
				await wait(20)
				await _snap("traffic_" + kind)
				break
	print("TRAFFIC drawn: ", gen.ambient.visible_count(), " of ", gen.ambient._all.size())
