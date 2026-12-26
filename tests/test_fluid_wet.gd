extends "res://tests/test_base.gd"
## The second half of test_fluid.gd (split 2026-12-26 so the two run side by side): rain, wet people, seas over the rail,
## the senseless. Real water (developer, 2026-12-12: "real fluid physics, with the interaction of the player, NPCs and waves, with
## current and all that"). The simulated water near you (water_sim.gd + csharp/Sim/Ripples.cs), swimmers riding the
## swell and pushed by it, the water's resistance, floating things, wrecks, waterfalls, rain, seas over the rail, wet
## people. The real generated world (main.tscn).

const Terrain := preload("res://src/sim/terrain.gd")
const Waves := preload("res://src/sim/waves.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var t: RefCounted = gen.terrain.terrain
	var world: Node = root.get_node("World")
	var sim: Node = gen.get_node_or_null("WaterSim")
	check(sim != null and sim.bridge != null, "the simulated water runs round you (Settings water: %s)" % (sim.quality if sim else "-"))
	world.wind_locked = true
	world.wind = Vector2(0.3, 0.0)
	Waves.locked_state = 0.0  # a flat sea first: only the simulation moves the water

	var sea_spot := Vector3(14500, -1.7, 300)
	for k in 40:
		if t.island_at(sea_spot.x, sea_spot.z) == -1 and t.height(sea_spot.x, sea_spot.z) < -20.0:
			break
		sea_spot.x -= 700.0
	player.global_position = sea_spot
	player.velocity = Vector3.ZERO
	await wait(120)
	# 8. Rain pocks the water.
	Waves.locked_state = 0.0
	player.global_position = sea_spot
	player.velocity = Vector3.ZERO
	await wait(600)
	var dry: float = sim.bridge.Energy()
	var sky: Node = gen.get_node("Sky")
	sky.set("rain_now", 1.0)
	sim._step(0.0)  # (one direct step so the sky's own update can't reset it first)
	for k in 60:
		sky.set("rain_now", 1.0)
		await wait(1)
	check(sim.bridge.Energy() > dry * 2.0 + 0.0005, "rain pocks the surface (energy %.4f -> %.4f)" % [dry, sim.bridge.Energy()])
	sky.set("rain_now", 0.0)

	# 9. Wet: out of the water you stay wet a while, then dry off.
	check(float(player.get_meta("wet", 0.0)) > 0.95, "swimming soaks you")
	var dock: Vector2 = Vector2(gen.world.islands[0].pos[0], gen.world.islands[0].pos[1])
	gen.terrain.stream_around(dock, 999)
	player.global_position = Vector3(dock.x, t.height(dock.x, dock.y) + 1.0, dock.y)
	await wait(300)
	var w5: float = player.get_meta("wet", 0.0)
	check(w5 > 0.9 and w5 < 1.0, "out of the water you drip and slowly dry (%.2f after 5 s)" % w5)

	# 10. A big sea comes over a small boat's rail: the deck is soaked, she loses way.
	var boat: Node3D = get_first_node_in_group("boat")
	var life: Node = gen.get_node("WaterLife")
	if boat:
		boat.moored = false
		boat.global_position = Vector3(sea_spot.x + 60.0, boat.global_position.y, sea_spot.z)
		player.global_position = sea_spot
		Waves.locked_state = 6.0
		var before: int = life.washes
		await wait(900)
		check(life.washes > before and life.deck_wet > 0.5, "in a storm green water comes over your boat's rail (%d times in 15 s)" % (life.washes - before))
		Waves.locked_state = 0.5
		var calm_before: int = life.washes
		await wait(600)
		check(life.washes - calm_before <= 1, "in a light sea it doesn't (%d)" % (life.washes - calm_before))

	# 11. Bodies float at the top.
	var npc: Node3D = null
	for n: Node in get_nodes_in_group("npc"):
		if n.name.begins_with("Gen_"):
			npc = n
			break
	if npc:
		gen._set_active(npc, true)
		player.global_position = sea_spot
		Waves.locked_state = 0.0
		npc.global_position = sea_spot + Vector3(3, 0, 0)
		npc.knocked_out = true
		await wait(150)
		var s: float = player.water_surface(npc.global_position)
		check(npc.swimming and npc.global_position.y > s - 0.7, "someone out cold floats at the top (%.2f m under), not at the bottom" % (s - npc.global_position.y))
	Waves.locked_state = -1.0
	world.wind_locked = false
