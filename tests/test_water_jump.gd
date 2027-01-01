extends "res://tests/test_base.gd"
## After a teleport the simulated water square is refilled at once (2026-12-14, developer: "when you teleport, water
## stops working right"): every cell knows within a few seconds whether it is land or water, and land is dry.

func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var sim: Node = gen.get_node_or_null("WaterSim")
	check(sim != null and sim.bridge != null, "the water simulation runs")
	if sim == null or sim.bridge == null:
		return
	await wait(30)
	var t: RefCounted = gen.terrain.terrain
	var isl: Dictionary = gen.world.islands[3]
	var c := Vector2(isl.pos[0], isl.pos[1])
	# a spot on the shore: walk out from the middle until the ground goes under the sea
	var dir := Vector2(1, 0.3).normalized()
	var shore := c
	for k in 4000:
		var p := c + dir * float(k) * 2.0
		if t.height(p.x, p.y) < -0.4:
			shore = p
			break
	player.global_position = Vector3(shore.x, 1.0, shore.y)
	var frames := 0
	var t0 := Time.get_ticks_msec()
	while frames < 1800:
		await wait(1)
		frames += 1
		if int(sim.bridge.Waiting()) == 0 and int(sim._fill_task) == -1:
			break
	var ms := Time.get_ticks_msec() - t0  # (seconds, not frames: since 2026-12-25 a jump no longer freezes the game, so more frames pass meanwhile)
	check(ms < 12000, "the whole square is filled %.1f s after the jump (%d cells)" % [ms / 1000.0, int(sim.bridge.Size()) ** 2])
	var land := shore - dir * 25.0
	var sea := shore + dir * 25.0
	var img: Image = null  # (the newest picture there is, as the game itself takes it: the first one lying ready can still be of the place before the jump)
	for k in 90:
		var pic: Image = sim.bridge.DepthPicture()
		if pic:
			img = pic
		await wait(1)
	if img:
		var n: int = sim.bridge.Size()
		var cell: float = sim.bridge.Cell()
		var px := func(p: Vector2) -> float:
			return img.get_pixel(posmod(floori(p.x / cell), n), posmod(floori(p.y / cell), n)).r
		check(float(px.call(land)) < 0.001, "land 25 m up the shore is dry in the water square (depth %.2f)" % float(px.call(land)))
		check(float(px.call(sea)) > 0.05, "the sea 25 m out is water (depth %.2f)" % float(px.call(sea)))
	else:
		check(false, "the water square can be read back")
