extends "res://tests/test_base.gd"
## Records what you would hear in a few places (headless is fine: the sound is mixed all the same) and prints how loud each is.
## Godot --headless --path . --script tests/probe_sound.gd -- /abs/prefix     (<prefix>_<place>.wav, 12 s each)

var _rec := AudioEffectRecord.new()


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var prefix: String = OS.get_cmdline_user_args()[0]
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	root.get_node("Settings").values.music_volume = 0.0
	AudioServer.set_bus_volume_db(0, 0.0)
	AudioServer.add_bus_effect(0, _rec)
	world.wind_locked = true
	world.wind = Vector2(0.35, 0.1)
	await wait(200)
	var town: Dictionary = gen.world.islands[0].towns[0]
	var square := Vector2(town.pos[0], town.pos[1])
	_go(gen, square)
	await wait(240)
	Input.action_press("move_forward")
	await _take(prefix, "street")
	Input.action_release("move_forward")
	var dock: Node3D = get_nodes_in_group("dock")[0]
	player.global_position = (dock.get_meta("from") as Vector3).lerp(dock.get_meta("to"), 0.3) + Vector3.UP * 0.3
	await wait(120)
	await _take(prefix, "shore")
	var house: Node3D = null
	for h: Node3D in get_nodes_in_group("building"):
		if h.has_meta("half") and (house == null or h.global_position.distance_to(player.global_position) < house.global_position.distance_to(player.global_position)):
			house = h
	player.global_position = house.global_position + Vector3.UP * 0.4
	await wait(60)
	Input.action_press("move_left")
	await _take(prefix, "room")
	Input.action_release("move_left")
	player.global_position = boat.global_position + Vector3.UP
	player._toggle_boat()
	Input.action_press("move_forward")
	world.wind = Vector2(0.8, 0.2)
	boat.global_position += -boat.global_basis.z * 60.0  # (clear of the pier)
	await wait(300)
	await _take(prefix, "sailing")
	var Sfx: GDScript = load("res://src/view/sfx.gd")
	var at: Vector3 = boat.global_position
	for k in 6:
		create_timer(0.4 + k * 1.3).timeout.connect(func() -> void:
			Sfx.gun(at + Vector3(20.0 + 260.0 * (k % 3), 2.0, 10.0))
			create_timer(0.7).timeout.connect(func() -> void: Sfx.play(at + Vector3(4, 1, 2), "crash" if k % 2 else "splash_big")))
	await _take(prefix, "battle")
	Input.action_release("move_forward")


func _go(gen: Node, at: Vector2) -> void:
	gen.terrain.stream_around(at, 999)
	gen.stream_props(at, 100000)
	player.global_position = Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) + 1.0, at.y)


func _take(prefix: String, what: String) -> void:
	_rec.set_recording_active(true)
	await create_timer(12.0).timeout
	_rec.set_recording_active(false)
	var wav: AudioStreamWAV = _rec.get_recording()
	wav.save_to_wav("%s_%s.wav" % [prefix, what])
	var d := wav.data
	var sum := 0.0
	var top := 0.0
	var n := 0
	for i in range(0, d.size() - 1, 22):
		var v := d.decode_s16(i & ~1) / 32768.0
		sum += v * v
		top = maxf(top, absf(v))
		n += 1
	var scape: Node = root.get_node("Music").scape
	print("SOUND %-8s loud %.1f dB, peak %.1f dB (boat %.1f m/s) | %s" % [what, linear_to_db(sqrt(sum / maxf(n, 1)) + 1e-6), linear_to_db(top + 1e-6), boat._speed, ", ".join(scape._to.keys().filter(func(k: String) -> bool: return scape.level(k) > -55.0).map(func(k: String) -> String: return "%s %.0f" % [k, scape.level(k)]))])
