extends "res://tests/test_base.gd"
## Real water (developer, 2026-12-12: "real fluid physics, with the interaction of the player, NPCs and waves, with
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
	var WaterSim: GDScript = load("res://src/view/water_sim.gd")
	var Floater: GDScript = load("res://src/view/floater.gd")
	var Wreck: GDScript = load("res://src/view/wreck.gd")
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
	check(int(sim.bridge.Waiting()) == 0, "every cell of the square has been asked what lies under it")
	check(player.swimming, "you swim in the open sea")

	# 1. Bodies make waves: a still swimmer leaves the water nearly still; swimming along stirs it.
	await wait(240)
	var calm: float = sim.bridge.Energy()
	Input.action_press("move_forward")
	await wait(120)
	Input.action_release("move_forward")
	var stirred: float = sim.bridge.Energy()
	check(stirred > calm * 3.0 + 0.001, "swimming makes waves round you (energy %.4f -> %.4f)" % [calm, stirred])
	var ring := 0.0
	for a in 16:
		ring = maxf(ring, absf(WaterSim.height_at(player.global_position + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * 2.5)))
	check(ring > 0.001, "the water round you moves (%.3f m, 2.5 m away)" % ring)

	# 2. The water pushes: a bump of water (a wake) next to you pushes you away from it.
	player.velocity = Vector3.ZERO
	await wait(60)
	var here: Vector3 = player.global_position
	WaterSim.poke(here + Vector3(1.6, 0, 0), 1.5, 0.45, 0.0)
	await wait(1)
	var push: Vector2 = player.water_flow(here)
	check(push.x < -0.2, "a wave beside you pushes you away from it (%.2f m/s)" % push.x)
	await wait(240)
	var hit_at := here + Vector3(-8, 0, 0)
	var still: float = absf(WaterSim.height_at(hit_at))
	load("res://src/view/splash.gd").burst(self, hit_at, 1.0)
	await wait(1)
	var crater: float = WaterSim.height_at(hit_at)
	await wait(40)
	var ring_out := 0.0
	for a in 16:
		ring_out = maxf(ring_out, absf(WaterSim.height_at(hit_at + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * 1.6)))
	check(crater < -0.1 and still < 0.05 and ring_out > 0.01, "a splash (a cannonball, a fall) knocks a crater (%.2f m) that rings outward (%.3f m, 1.6 m off)" % [crater, ring_out])

	# 3. The water holds you back: a stroke takes a moment to get going, then you glide.
	await wait(120)
	player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await wait(12)
	var early := Vector2(player.velocity.x, player.velocity.z).length()
	await wait(90)
	var full := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("move_forward")
	await wait(12)
	var gliding := Vector2(player.velocity.x, player.velocity.z).length()
	check(early < player.swim_speed * 0.5 and absf(full - player.swim_speed) < 0.15 and gliding > 1.0,
		"the water resists: %.1f m/s after 0.2 s, %.1f at full stroke, still gliding at %.1f a moment after you stop" % [early, full, gliding])

	# 4. Swimmers ride the swell (every sea, not only a gale) and the waves throw them to and fro.
	Waves.locked_state = 3.0
	await wait(150)  # (the sea got up at once: let the swimmer catch it)
	var low := INF
	var high := -INF
	var surf_err := 0.0
	var sway := 0.0
	for k in 60:
		await wait(6)
		var y: float = player.global_position.y
		low = minf(low, y)
		high = maxf(high, y)
		surf_err = maxf(surf_err, absf(y - (player.water_surface(player.global_position) - player.SWIM_DEPTH)))
		sway = maxf(sway, player.water_flow(player.global_position).length())
	check(high - low > 1.0 and surf_err < 0.6, "in a rough sea you rise and fall with the swell (%.1f m, never more than %.2f m off the surface)" % [high - low, surf_err])
	check(sway > 1.0, "...and the waves carry you to and fro (up to %.1f m/s)" % sway)
	Waves.locked_state = 0.5
	var calm_sway := 0.0
	await wait(30)
	for k in 30:
		await wait(4)
		calm_sway = maxf(calm_sway, (player.water_flow(player.global_position) - world.current_at(Vector2(player.global_position.x, player.global_position.z))).length())
	check(calm_sway < sway * 0.4, "a light sea hardly moves you (%.2f m/s)" % calm_sway)

	# 5. Floating things: a barrel and a plank float as deep as their wood is light, and drift with the current.
	world.forced_current = Vector2(1.0, 0.0)
	Waves.locked_state = 0.6
	var barrel: RigidBody3D = Floater.spawn(self, "barrel", sea_spot + Vector3(-12, 1.5, 6))
	var plank: RigidBody3D = Floater.spawn(self, "plank", sea_spot + Vector3(-12, 1.5, -6))
	await wait(240)
	var start_x: float = barrel.global_position.x
	var b_surface: float = player.water_surface(barrel.global_position)
	check(absf(barrel.global_position.y - b_surface) < 0.5 and barrel.submerged() > 0.15 and barrel.submerged() < 0.95,
		"a barrel floats (%.2f m from the surface, %.0f%% under)" % [barrel.global_position.y - b_surface, barrel.submerged() * 100.0])
	check(plank.global_position.y > player.water_surface(plank.global_position) - 0.5, "a plank floats too")
	await wait(360)
	check(barrel.global_position.x - start_x > 2.5, "the current carries it (%.1f m in 6 s at 1 m/s)" % (barrel.global_position.x - start_x))
	check(barrel.global_position.y > player.water_surface(barrel.global_position) - 0.6, "...and it never sinks")
	world.forced_current = null

	# 6. A ship goes down: she settles, lists and sinks, things come loose and float up, then she's gone.
	var ship := Node3D.new()
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(5, 3, 20)
	body.mesh = box
	ship.add_child(body)
	main.add_child(ship)
	ship.global_position = sea_spot + Vector3(30, 0, 0)
	var floating_before: int = get_nodes_in_group("floater").size()
	var wreck: Node3D = Wreck.sink(ship, 20.0)
	ship.queue_free()
	check(wreck != null and wreck.get_child_count() >= 1, "a sunk ship leaves a wreck with her looks")
	var top: float = wreck.global_position.y
	await wait(int(wreck.duration * 0.5 * 60.0))
	var mid_y: float = wreck.global_position.y if is_instance_valid(wreck) else -INF
	var tilt: float = wreck.global_basis.y.angle_to(Vector3.UP) if is_instance_valid(wreck) else 0.0
	check(mid_y < top - 0.5 and tilt > 0.05, "halfway she has settled %.1f m and lists %.0f degrees" % [top - mid_y, rad_to_deg(tilt)])
	await wait(int(wreck.duration * 0.6 * 60.0) + 60)
	check(not is_instance_valid(wreck), "then she is gone under")
	check(get_nodes_in_group("floater").size() - floating_before >= 3, "barrels, crates and planks came up from her (%d)" % (get_nodes_in_group("floater").size() - floating_before))

	# 7. Waterfalls throw whoever is under them.
	var tv: Node = gen.terrain
	if tv.falls.is_empty():
		check(true, "(no waterfall in this world)")
	else:
		var f: Dictionary = tv.falls[0]
		var under: Vector3 = tv.fall_push(f.foot + f.out * 0.5)
		check(under.y < -0.5 and Vector3(under.x, 0, under.z).dot(f.out) > 0.5, "under a waterfall you are pressed down and thrown out (%.1f down, %.1f out)" % [-under.y, Vector3(under.x, 0, under.z).dot(f.out)])
		check(tv.fall_push(f.foot + f.out * 30.0) == Vector3.ZERO, "...and nothing pushes you away from it")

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
