extends "res://tests/test_base.gd"
## The soundtrack follows the moment, every file loads, the world's sounds start and stop.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var music: Node = root.get_node("Music")
	await wait(60)
	var missing: Array = []
	for m: String in music.TRACKS:
		for f: String in music.TRACKS[m]:
			if not ResourceLoader.exists(music.DIR + "music/" + f):
				missing.append(f)
	for f: String in ["wave_1.wav", "wave_4.wav", "gull_1.wav", "gull_4.wav", "crickets.mp3", "rain.ogg", "cannon.ogg"]:
		if not ResourceLoader.exists(music.DIR + "ambience/" + f):
			missing.append(f)
	check(missing.is_empty(), "every track and sound loads (%s)" % ", ".join(missing))
	world.clock.minutes = 1440.0 + 12 * 60.0
	var day: String = music.mood_now()
	check(day in ["town", "wild"], "on land by day: %s" % day)
	world.clock.minutes = 1440.0 + 23 * 60.0
	check(music.mood_now() == "night", "at night: night music")
	gen.sky.force_weather = "rain"
	gen.sky.apply(true)
	music._world_sounds()
	check(music.crickets.playing and music.rain.playing, "crickets and rain are heard")
	gen.sky.force_weather = "clear"
	gen.sky.apply(true)
	world.clock.minutes = 1440.0 + 12 * 60.0
	music._world_sounds()
	check(not music.crickets.playing and not music.rain.playing, "and stop with the morning and the rain")
	player.global_position = boat.global_position + Vector3.UP
	player._toggle_boat()
	await wait(3)
	check(player._boat != null and music.mood_now() == "sea", "aboard: sea music")
	music.play("sea")
	var first: AudioStreamPlayer = music.players[music._on]
	music.play("night")
	check(first.playing and music.players[music._on].playing and music.players[music._on] != first, "one song fades into the next")
