extends "res://tests/test_base.gd"
## Flags (2026-12-06): seed-made designs, ships and docks fly the right one, the HUD names only flags you know
## (information rule), you learn an island's flag by standing on it, and what you know is saved.

const Flags := preload("res://src/sim/flags.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var player: Node3D = main.get_node("Player")
	await wait(30)
	# 1. Pure designs: same seed + key = same flag, different keys differ, another seed changes it
	var a := Flags.design(7, "crew:1", "crew")
	check(a == Flags.design(7, "crew:1", "crew"), "the same world makes the same flag")
	var keys := {}
	for i in 40:
		keys[str(Flags.design(7, "island:%d" % i, "island"))] = true
	check(keys.size() >= 38, "40 islands get (nearly) 40 different flags (%d)" % keys.size())
	check(Flags.design(8, "crew:1", "crew") != a or Flags.design(9, "crew:1", "crew") != a, "another seed, other flags")
	var img := Flags.image(Flags.design(7, "faction:navy", "navy", "#1d3f8a"))
	check(img.get_width() == 384 and img.get_pixel(1, 1).a == 1.0 and img.has_mipmaps(), "the flag is painted (384 px wide, no holes)")
	check(Flags.describe(Flags.design(7, "crew:1", "crew")) != "", "an unknown flag can be described: " + Flags.describe(a))
	# 2. Keys follow who owns what
	var isl: Dictionary = gen.world.islands[0]
	var k: String = gen.flag_key_of_island(isl.name)
	var ruler := ""
	for r: Dictionary in gen.ledger.values():
		if r.name == isl.name:
			ruler = String(r.get("control", ""))
	check(k == ("faction:" + ruler if gen.politics.factions.has(ruler) else "island:" + isl.name), "the start island flies its ruler's flag (%s)" % k)
	# 3. Docks fly it; you learned it by standing there
	gen._fly_flags(player)
	var poles: Array = get_nodes_in_group("flagpole").filter(func(p: Node3D) -> bool: return p.global_position.distance_to(player.global_position) < 700.0 and p.has_meta("flying"))
	check(not poles.is_empty() and poles[0].get_node_or_null("Flag") != null, "a flagpole near you flies a flag (%d)" % poles.size())
	check(player.flags_known.has(gen.flag_key_of_island(gen.island_on(player.global_position))) and gen.island_on(player.global_position) != "", "standing on an island you know its flag")
	# 4. A ship's flag in view: unknown = described, known = named
	var ship := Node3D.new()
	ship.set_script(load("res://tests/fixtures/flag_ship.gd"))
	main.add_child(ship)
	var cam: Camera3D = root.get_camera_3d()
	ship.global_position = cam.global_position - cam.global_basis.z * 60.0
	gen._fly_flags(player)
	check(ship.get_meta("flying", "") == "crew:999999" and ship.get_node_or_null("Flag") != null, "a free pirate crew's ship flies its own flag")
	check(gen.flag_in_view(player.global_position, cam) == ship, "the ship ahead is the flag in view")
	var line: String = _hud_line(gen, player)
	check(line.begins_with("Unknown flag:"), "a flag you never met is only described: " + line)
	player.learn_flag("crew:999999")
	line = _hud_line(gen, player)
	check(line.begins_with("Flag:"), "once known, it is named: " + line)
	# 5. Saved
	var saved: Dictionary = player.save_state()
	player.flags_known = {}
	player.load_state(saved)
	check(player.flags_known.has("crew:999999") and player.flags_known.has("faction:navy"), "known flags survive a reload")
	ship.queue_free()


func _hud_line(gen: Node, player: Node) -> String:
	for h in get_nodes_in_group("hud"):
		if h.has_method("_flag_line"):
			return h._flag_line(gen, player)
	return ""
