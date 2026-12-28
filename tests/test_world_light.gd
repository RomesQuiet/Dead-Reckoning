extends "res://tests/test_base.gd"
## 2026-12-26: water and light answer to the world. The shelter behind an island, the swell breaking on what stands in it,
## a cloud over the sun, the light the ground throws back, windows as the light of a room.

const Waves := preload("res://src/sim/waves.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	await wait(20)

	# 1. Behind an island the sea lies down, on the weather side it doesn't
	var isl: Dictionary = gen.world.islands[0]
	var c := Vector2(isl.pos[0], isl.pos[1])
	Waves.swell = 0.7
	var lee: Node = gen.get_node("Lee")
	lee.set_process(false)
	lee.work_now(gen.terrain.terrain, c)
	var r: float = float(isl.radius) + 220.0
	var way := Vector2.from_angle(Waves.swell)
	var behind := c + way * r
	var before := c - way * r
	check(Waves.exposure(behind.x, behind.y) < 0.55 and Waves.exposure(before.x, before.y) > 0.9, "swell: %.2f in the lee, %.2f on the weather side" % [Waves.exposure(behind.x, behind.y), Waves.exposure(before.x, before.y)])
	check(is_equal_approx(Waves.exposure(c.x + 90000.0, c.y), 1.0), "far out: all of it")
	Waves.lee_here = 1.0
	Waves.locked_state = 1.0
	var tall := func(p: Vector2) -> float:
		var top := 0.0
		for k in 400:
			top = maxf(top, absf(Waves.surface_at(p.x + k * 0.3, p.y)))
		return top
	check(tall.call(behind) < tall.call(before) * 0.75, "what floats feels it too (waves of %.2f and %.2f m)" % [tall.call(behind), tall.call(before)])
	Waves.locked_state = -1.0
	lee.set_process(true)

	# 2. The swell breaks on a post and goes through where there is none
	var f: RefCounted = load("res://src/bridge/RipplesBridge.cs").new()
	f.Setup(64, 0.5)
	f.Recenter(0.0, 0.0)
	var want: PackedInt32Array = f.Wanted(5000)
	var idx := PackedInt32Array()
	var lv := PackedFloat32Array()
	var dp := PackedFloat32Array()
	var no := PackedFloat32Array()
	for k in want.size() / 3:
		idx.append(want[k * 3 + 2])
		lv.append(-0.4)
		dp.append(2.0)
		no.append(0.0)
	f.SetCells(idx, lv, dp, no, no)
	var sea := func(t: float) -> void:
		var o := PackedVector4Array()
		for k in [0.27, 0.48]:
			o.append(Vector4(k, 0.0, 0.25, -sqrt(9.81 * k) * t))
		o.resize(8)
		Waves._sea.Tell(o, 0)
		f.Swell(1.0)
	for k in 240:
		sea.call(k / 60.0)
		f.Step(1.0 / 60.0)
	check(f.Energy() < 0.0001, "open water: the simulated part stays flat")
	f.SetSolidAt(0.0, 0.0)
	f.SetSolidAt(0.0, 0.5)
	var foam := 0.0
	for k in 480:
		sea.call(k / 60.0)
		f.Step(1.0 / 60.0)
		foam = maxf(foam, f.Foam(1.0, 0.0))
	check(f.Energy() > 0.0005 and foam > 0.02, "round something that stands in it: rings and white water (energy %.4f, foam %.2f)" % [f.Energy(), foam])
	check(f.Energy() < 60.0, "...and it doesn't blow up")

	# 3. A cloud over the sun
	var sky: Node = gen.get_node("Sky")
	sky._cover = 0.6
	var low := 1.0
	var high := 0.0
	for k in 900:
		var v: float = sky.through_clouds(Vector2(k * 0.13, k * 0.07))
		low = minf(low, v)
		high = maxf(high, v)
	check(low < 0.5 and high > 0.95, "between clouds the sun is whole (%.2f), under one it isn't (%.2f)" % [high, low])
	sky._cover = 0.95
	check(sky.through_clouds(Vector2(1.0, 2.0)) == 1.0, "under a closed sheet the weather's own dimness counts, not twice")

	# 4. Sand throws back more than the sea
	var light := Vector3.ONE * 2.0
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var g: RefCounted = gen.terrain.terrain
	var beach := Vector2.INF
	for k in 200:
		var q := c + Vector2.from_angle(1.0) * k * 5.0
		if g.height(q.x, q.y) > 0.2 and g.height(q.x, q.y) < 1.6:
			beach = q
	var spare := Camera3D.new()
	main.add_child(spare)
	spare.current = true
	world.clock.minutes = 12.0 * 60.0
	sky.apply(true)
	spare.global_position = Vector3(beach.x, 2.0, beach.y)
	var sand: Vector3 = sky._bounce(light, Color(0.3, 0.3, 0.3))
	spare.global_position = Vector3(c.x + r * 3.0, 2.0, c.y)
	var deep: Vector3 = sky._bounce(light, Color(0.3, 0.3, 0.3))
	check(sand.x > deep.x * 3.0 and deep.z > deep.x, "sand glows warm %s, the sea blue %s" % [sand, deep])
	cam.current = true

	# 5. In a room the windows are where the light comes from
	var homes: Array = get_nodes_in_group("building").filter(func(b: Node3D) -> bool: return b.has_meta("half"))
	homes.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	player.global_position = homes[0].global_transform * Vector3(0, 0.3, 0.5)
	await wait(60)
	check(player.indoors != null and sky._inside == 1.0 and sky._windows.size() > 0 and sky._windows[0].visible, "light falls in at %d windows" % sky._windows.size())
	var hidden: bool = sky._room_panes.all(func(p: Node3D) -> bool: return not p.visible)
	player.global_position = homes[0].global_transform * Vector3(0, 0.3, 30.0)
	await wait(60)
	check(hidden and sky._inside == 0.0 and not sky._windows[0].visible, "outside they are lamplit windows again")
