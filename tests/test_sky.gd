extends "res://tests/test_base.gd"
## Day and night: the light follows the clock, lamps and stars come on after dark, weather repeats from the seed,
## clouds and rain are there.

const Daylight := preload("res://src/sim/daylight.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	await wait(60)
	var sky: Node = gen.sky
	var data: Dictionary = sky.data
	var noon := Daylight.at(data, 12.0)
	var midnight := Daylight.at(data, 0.0)
	check(noon.energy > midnight.energy * 3.0 and noon.night == 0.0 and midnight.night == 1.0 and noon.top.v > midnight.top.v * 3.0, "noon is bright, midnight dark")
	var jump := 0.0
	for k in 24 * 20:
		jump = maxf(jump, absf(Daylight.at(data, k / 20.0).energy - Daylight.at(data, fmod((k + 1) / 20.0, 24.0)).energy))
	check(jump < 0.03, "the light never jumps, also over midnight (biggest step %.3f in 3 minutes)" % jump)
	var seen := {}
	for block in 400:
		seen[Daylight.weather(data, 5, block * 360.0 + 400.0)] = true
	check(seen.size() == data.weathers.size() and Daylight.weather(data, 5, 4000.0) == Daylight.weather(data, 5, 4000.0), "every kind of weather happens, the same each time (%s)" % ", ".join(seen.keys()))
	var sun: DirectionalLight3D = main.get_node("Sun")
	var set_hour := func(h: float, w: String) -> void:
		world.clock.minutes = 1440.0 + h * 60.0
		sky.force_weather = w
		sky.apply(true)
		sky.light_lamps(player.global_position)
	set_hour.call(12.0, "clear")
	var day_energy := sun.light_energy
	var day_glow: float = sky.glass().emission_energy_multiplier
	var stars_day: float = (sky.stars.multimesh.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.a
	check(sky.lights.all(func(l: Light3D) -> bool: return not l.visible) and stars_day == 0.0 and sun.global_basis.z.y > 0.5, "at noon: sun high, no lamps lit, no stars")
	set_hour.call(23.0, "clear")
	var lit: int = sky.lights.filter(func(l: Light3D) -> bool: return l.visible).size()
	check(sun.light_energy < day_energy * 0.4 and sky.glass().emission_energy_multiplier > day_glow + 1.0 and lit > 0 and sun.global_basis.z.y > 0.0,
		"at night: moonlight, windows glow, %d lamps light your town" % lit)
	set_hour.call(12.0, "rain")
	check(sky.rain.visible and sun.light_energy < day_energy * 0.6, "rain falls and the day goes dim")
	set_hour.call(12.0, "storm")
	check(sky.thunder == 1.0 and sky.rain_now > 0.95, "a thunderstorm")
	var before: int = sky.strikes
	sky._next_strike = 0.01
	for k in 60:  # (on a busy PC four steps can pass without a drawn frame)
		await wait(1)
		if sky.strikes > before:
			break
	check(sky.strikes == before + 1 and (sky._bangs.is_empty() or sky._bangs[0][0] > 0.0), "lightning, and the thunder is still on its way (%.1f s)" % (sky._bangs[0][0] if not sky._bangs.is_empty() else 0.0))
	# One weather grows out of the other: clouds first, then rain; and it never jumps
	var mixed := Daylight.mix(data, "clear", "storm", 0.45)
	check(mixed.clouds > 0.8 and mixed.rain == 0.0, "the clouds draw in before the first drop")
	var worst := 0.0
	var was := Daylight.sky(data, 5, 0.0)
	for m in range(1, 1440 * 6):
		var one := Daylight.sky(data, 5, float(m))
		worst = maxf(worst, maxf(absf(one.rain - was.rain), absf(one.dim - was.dim)))
		was = one
	check(worst < 0.09, "in six days it never changes by more than %.3f a second" % worst)
	set_hour.call(12.0, "mist")
	var misty: float = main.get_node("WorldEnvironment").environment.fog_depth_end
	set_hour.call(12.0, "clear")
	check(not sky.rain.visible and misty * 3.0 < main.get_node("WorldEnvironment").environment.fog_depth_end, "mist thickens the air")
	check(sky.clouds.multimesh.visible_instance_count > 0 and sky.clouds.multimesh.instance_count == 210, "there are clouds")
	var cam := Vector3(12345.0, 5.0, -6789.0)
	var quarters := {}
	var far := 0.0
	for k in sky.clouds.multimesh.instance_count:
		var o: Vector3 = sky.cloud_spot(k, cam).origin  # (headless keeps no instance transforms to read back)
		quarters[[o.x > cam.x, o.z > cam.z]] = true
		far = maxf(far, maxf(absf(o.x - cam.x), absf(o.z - cam.z)))
	check(quarters.size() == 4 and far <= 1801.0, "wherever you go, clouds all round you (none further than %.0f m)" % far)
