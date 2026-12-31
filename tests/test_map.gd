extends "res://tests/test_base.gd"
## M2.1c map + fast travel: places, discovering them, travelling (time passes, boat + friends come along),
## and the people you've met with where/when you last saw them. Everything survives save/load.

const Atlas := preload("res://src/sim/atlas.gd")


func run() -> void:
	var world: Node = root.get_node("World")
	var saves: Node = root.get_node("SaveGame")
	await remove_npcs(["Mira", "Brawler"])
	var mira: CharacterBody3D = main.get_node("Mira")
	var brawler: CharacterBody3D = main.get_node("Brawler")
	brawler.set_physics_process(false)
	brawler.global_position = Vector3(0, 0, -60)
	var gen: Node = main.get_node("Generated")
	var map: Node = get_first_node_in_group("map_screen")
	await wait(10)

	# Rules.
	check(Atlas.travel_minutes(Vector2.ZERO, Vector2(1400, 0)) == 100.0, "1.4 km at 14 m/s = 100 game minutes")
	check(Atlas.travel_blocked(false, false, false) != "" and Atlas.travel_blocked(true, true, false) != "" and Atlas.travel_blocked(true, false, false) == "", "you can only travel to places you've been, and not mid-fight")
	check(Atlas.seen_text(1440.0 + 14 * 60 + 20, 1440.0 + 16 * 60 + 30) == "Day 2 14:20, 2 h ago", "last-seen text reads like 'Day 2 14:20, 2 h ago'")

	# The map lists every island: the 3 starter islands + every generated one.
	map._refresh_places()
	check(map.places.size() == 3 + gen.world.islands.size(), "the map has every island (%d)" % map.places.size())
	check(world.visited == ["start"], "a new game knows only Start Island")

	# Opening and closing.
	var press := InputEventAction.new()
	press.action = "map"
	press.pressed = true
	map._unhandled_input(press)  # the M key, delivered at once
	await wait(2)
	check(map.is_open() and paused, "M opens the map and pauses the world")
	var target: Dictionary = map.places[3]  # a generated island
	check(map.travel(target.id) != "" and map.is_open(), "can't travel to an island you haven't been to")
	map.close()
	check(not paused, "closing the map resumes the world")

	# Discover it by going there.
	var center: Vector2 = target.center
	var town: Vector2 = target.arrive
	player.global_position = Vector3(town.x, gen.terrain.terrain.height(town.x, town.y) + 1.0, town.y)
	gen.terrain.stream_around(town, 999)
	await wait(70)
	check(target.id in world.visited and saves.message.contains(target.name), "walking onto an island discovers it (\"%s\")" % saves.message)

	# Meet Mira at home, then travel to the island: time passes, the boat comes along, and Mira follows if asked.
	player.global_position = mira.global_position + Vector3(2, 0, 0)
	await wait(40)
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(mira)
	box.close()
	await wait(40)
	check(mira.met() and mira.last_seen_minutes > 0.0, "Mira is someone you've met, seen just now")
	var seen_at: Vector3 = mira.last_seen_pos
	mira.memory.remember("saved_me", "player", 60)
	mira.following = true
	var clock_before: float = world.clock.minutes
	var boat: Node3D = main.get_node("Boat")
	map.open()
	var why: String = map.travel(target.id)
	await wait(30)
	check(why == "" and not map.is_open(), "fast travel to a place you've been works (%s)" % why)
	var off_town := Vector2(player.global_position.x, player.global_position.z).distance_to(town)
	check(off_town < 150.0 and player.is_on_floor(), "you arrive on its dock, next to the town, standing (%.0f m from town, y=%.1f)" % [off_town, player.global_position.y])
	var trip: float = world.clock.minutes - clock_before
	check(trip > 30.0, "time passes as if you sailed (%.0f game minutes)" % trip)
	var boat_off := Vector2(boat.global_position.x, boat.global_position.z).distance_to(town)
	check(boat_off < 250.0 and boat.moored, "your boat is tied up at that island's dock (%.0f m from town, moored %s)" % [boat_off, boat.moored])
	check(mira.global_position.distance_to(player.global_position) < 10.0, "Mira, following you, came along")

	# Last seen + discoveries survive save/load.
	mira.following = false
	mira.global_position = seen_at + Vector3(0, 0.5, 0)
	await wait(5)
	saves.save_game()
	world.visited.assign(["start"])
	mira.last_seen_minutes = -1.0
	saves.load_game()
	check(target.id in world.visited and mira.last_seen_minutes > 0.0, "discovered places and last-seen times survive save/load")
	# Can't travel mid-fight.
	brawler.global_position = player.global_position + Vector3(5, 0, 0)
	brawler._set_action("attack_player")
	check(map.travel("start") != "", "no fast travel with an enemy close")
	brawler._set_action("idle")
	brawler.global_position = Vector3(0, 0, -60)
	check(map.travel("start") == "" and player.global_position.length() < 60.0, "travel back to Start Island")
	# The map shows what you SAW there (the information rule), not live numbers from afar.
	var seen: Dictionary = world.seen.get(target.id, {})
	check(not seen.is_empty() and seen.population == gen.ledger[target.id].population, "being there, you see how it is: the map remembers it (pop %s)" % seen.get("population"))
	var real_pop: int = gen.ledger[target.id].population
	player.global_position = Vector3(0, 3, 0)  # (back home)
	await wait(5)
	gen.ledger[target.id].population = real_pop + 999  # it changes while you're away...
	await wait(70)
	check(world.seen[target.id].population == real_pop, "...the map still shows what you saw, not what it is now (nobody told you)")
	gen.ledger[target.id].population = real_pop


	# The chart's camera (ADR-006 M-A): opens on you, the wheel zooms at the pointer, a drag moves it, the list flies, Space centres.
	map.open()
	await wait(3)
	var here := Vector2(player.global_position.x, player.global_position.z)
	check(map.view.goal_center.distance_to(here) < 0.01 and map.view.goal_mpp == map.OPEN_MPP, "the map opens centred on you (%.0f m per pixel)" % map.view.goal_mpp)
	var chart: Control = map.get_node("Chart")
	var over := chart.get_global_transform() * (chart.size * 0.75)  # a point in the chart's lower right
	var under: Vector2 = map.view.to_world(chart.size * 0.75)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = over
	map._unhandled_input(wheel)
	map.view.step(5.0)
	check(map.view.mpp < map.OPEN_MPP and map.view.to_world(chart.size * 0.75).distance_to(under) < 0.05, "the wheel zooms in at the pointer (%.1f m per pixel, the spot under it stays put)" % map.view.mpp)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = over
	map._unhandled_input(down)
	var move := InputEventMouseMotion.new()
	move.position = over + Vector2(50, 0)
	move.relative = Vector2(50, 0)
	var c0: Vector2 = map.view.center
	map._unhandled_input(move)
	check(is_equal_approx(c0.x - map.view.center.x, 50.0 * map.view.mpp), "dragging 50 px moves the map with the pointer")
	down.pressed = false
	map._unhandled_input(down)
	map._unhandled_input(move)
	check(is_equal_approx(c0.x - map.view.center.x, 50.0 * map.view.mpp), "letting go ends the drag")
	var far_place: Dictionary = map.places[map.places.size() - 1]
	map._selected = map._order[map._order.size() - 2]
	far_place = map.places[map._order[map._order.size() - 1]]
	var key_down := InputEventAction.new()
	key_down.action = "ui_down"
	key_down.pressed = true
	map._unhandled_input(key_down)
	check(map.view.goal_center.distance_to(far_place.center) < 0.01, "picking a place in the list flies the chart to it (%s)" % far_place.name)
	var space := InputEventAction.new()
	space.action = "map_center"
	space.pressed = true
	map._unhandled_input(space)
	check(map.view.goal_center.distance_to(Vector2(player.global_position.x, player.global_position.z)) < 0.01, "Space brings the chart back to you")
	map.show_zoom(1.0e9)
	map.queue_redraw()
	await wait(3)
	check(map.view.band() == 0 and map.view.goal_center == Vector2.ZERO, "zoomed right out it shows the whole sea")
	# M-C flags + M-D route and layers (ADR-006)
	map.show_zoom(25.0)
	await wait(2)
	var spot := player.global_position
	player.marks = []
	player.waypoint = -1
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = chart.get_global_transform() * (chart.size * 0.5 + Vector2(120, -60))
	map._unhandled_input(click)
	check(player.marks.size() == 1 and player.waypoint == 0 and Vector2(player.marks[0][0], player.marks[0][1]).distance_to(map.view.to_world(chart.size * 0.5 + Vector2(120, -60))) < 0.01, "a right click plants a flag at the pointer and makes it your waypoint")
	check(player.waypoint_pos() != null and (player.waypoint_pos() as Vector3).x == player.marks[0][0], "the HUD gets the waypoint's place")
	map._unhandled_input(click)
	check(player.marks.is_empty() and player.waypoint == -1 and player.waypoint_pos() == null, "clicking on a flag takes it away")
	for k in 3:
		click.position = chart.get_global_transform() * (chart.size * 0.5 + Vector2(40 * k, 100))
		map._unhandled_input(click)
	var tab := InputEventAction.new()
	tab.action = "map_next_mark"
	tab.pressed = true
	map._unhandled_input(tab)
	check(player.marks.size() == 3 and player.waypoint == 0 and map.view.goal_center.distance_to(Vector2(player.marks[0][0], player.marks[0][1])) < 0.01, "Tab makes the next flag the waypoint and flies there")
	for k in 45:
		player.add_mark(Vector2(k * 10.0, 0.0))
	check(player.marks.size() == player.MAX_MARKS and player.waypoint == player.MAX_MARKS - 1, "at most %d flags: the oldest goes" % player.MAX_MARKS)
	player.marks = []
	player.waypoint = -1
	# a flag out at sea: a route is drawn to it, with its length and time in today's wind
	world.wind_locked = true
	world.wind = Vector2(1, 0.3)
	var out := Vector2(spot.x, spot.z) + Vector2(0, 2500)
	player.add_mark(out)
	map._route_dirty = true
	map._refresh_route()
	check(map._route.size() >= 2 and map._route[map._route.size() - 1].distance_to(out) < 1.0 and map._route[0].distance_to(Vector2(spot.x, spot.z)) < 1.0 and map._route_text.contains("km"), "a flag far out at sea gets a route to it: %s (%d points)" % [map._route_text, map._route.size()])
	var upwind := Vector2(spot.x, spot.z) + Vector2(-3000, 0)  # (the wind blows to +x: this is straight into it)
	player.add_mark(upwind)
	map._refresh_route()
	var direct: float = Vector2(spot.x, spot.z).distance_to(upwind)
	var length := 0.0
	for k in range(1, map._route.size()):
		length += map._route[k - 1].distance_to(map._route[k])
	check(length >= direct - 1.0, "into the wind the route tacks: %.0f m for %.0f m as the crow flies" % [length, direct])
	player.marks = []
	player.waypoint = -1
	# saved with you
	player.add_mark(Vector2(123.0, -456.0))
	player.add_mark(Vector2(-7.0, 8.0))
	player.waypoint = 0
	saves.save_game()
	player.marks = []
	player.waypoint = -1
	saves.load_game()
	check(player.marks.size() == 2 and player.waypoint == 0 and player.marks[1][1] == 8.0, "flags and the waypoint survive save/load")
	player.marks = []
	player.waypoint = -1
	# layers: switched in a menu, remembered in the settings
	var settings: Node = root.get_node("Settings")
	settings.values.map_off = "wind,grid"
	check(map.layer("route") and not map.layer("grid"), "wind and grid are off by default, the rest on")
	map.open()
	var key_l := InputEventAction.new()
	key_l.action = "map_layers"
	key_l.pressed = true
	map._unhandled_input(key_l)
	check(map.layers_open and map.is_open(), "L opens the layers menu")
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	var first: String = map.LAYER_LIST[map._layer_sel][0]
	var was: bool = map.layer(first)
	map._unhandled_input(accept)
	check(map.layer(first) != was and (first in String(settings.values.map_off).split(",")) == was, "Enter switches the picked layer and the setting remembers it")
	map._unhandled_input(accept)
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	map._unhandled_input(esc)
	check(not map.layers_open and map.is_open(), "Esc closes the layers menu, not the map")
	# the ground: an island you have been to is charted while the map is open, coarse first and finer as you come close
	var isl_place: Dictionary = map.places[3]
	world.visited.append(isl_place.id)
	var isl_i: int = map.known_islands().filter(func(k: int) -> bool: return gen.world.islands[k].name == isl_place.name)[0]
	map.view.snap(isl_place.arrive, 2.0)
	for k in 6000:
		await process_frame
		if k > 3 and map.chart.has_island(isl_i) and map.chart.pending() == 0:  # (the first frames only ask for them: the island itself may be charted already)
			break
		OS.delay_msec(2)
	var fine: int = map.chart._tex.keys().filter(func(key: Vector4i) -> bool: return key.x == isl_i and key.y >= 1).size()
	check(map.chart.has_island(isl_i) and map.chart.pending() == 0 and fine > 0, "a visited island is charted, finely where you look (%d detail tiles)" % fine)
	check(paused and root.disable_3d, "the world behind the chart is not drawn")
	map.close()
	check(map.chart.pending() == 0 and not root.disable_3d and map.chart._tex.keys().all(func(key: Vector4i) -> bool: return key.y == 0), "closed, the chart stops working and keeps only the whole-island pictures (%d)" % map.chart._tex.size())
	await wait(3)
	check(map.chart.pending() == 0 and map.chart._jobs.is_empty(), "...and nothing starts while you play")
	map.open()
	# unvisited islands are never charted
	check(map.chart._tex.keys().all(func(key: Vector4i) -> bool: return gen.world.islands[key.x].name == isl_place.name or key.x in map.known_islands()), "only islands you have been to are charted")
	# Clicking: an island on the chart picks it, a row picks and flies, "set course" plants a flag there.
	map.show_zoom(1.0e9)
	await wait(3)
	var target_i: int = map._order[map._order.size() - 1]
	var press_at := InputEventMouseButton.new()
	press_at.button_index = MOUSE_BUTTON_LEFT
	press_at.pressed = true
	press_at.position = chart.get_global_transform() * map.view.to_screen(map.places[target_i].center)
	map._unhandled_input(press_at)
	press_at.pressed = false
	map._unhandled_input(press_at)
	check(map._selected == map.island_at(map.view.to_screen(map.places[target_i].center)), "clicking an island on the chart picks it")
	var panel: Control = map.panel
	check(panel.visible and panel.list.item_count == map.places.size(), "the page lists every island (%d)" % panel.list.item_count)
	panel.list.item_clicked.emit(1, Vector2.ZERO, MOUSE_BUTTON_LEFT)
	check(map._selected == map._order[1] and map.view.goal_center.distance_to(map.places[map._selected].center) < 0.01, "clicking a name picks it and flies there")
	panel.search_box.text = isl_place.name.to_lower()
	panel.rebuild()
	check(panel.list.item_count >= 1 and panel.matching().has(3), "typing a name finds it (%d)" % panel.list.item_count)
	panel.search_box.text = "zzzz"
	panel.rebuild()
	check(panel.list.item_count == 0, "...and nothing for a name there isn't")
	panel.search_box.clear()
	panel.rebuild()
	var unseen: int = map._order.filter(func(i: int) -> bool: return not map.known(i))[0]
	map.select(unseen, false)
	check(panel.travel_button.disabled and not map.places[unseen].name in panel.info.text, "an island you haven't seen keeps its name, and you can't travel there")
	map.select(3, false)
	check(not panel.travel_button.disabled and isl_place.name in panel.info.text, "a known one is described")
	player.marks = []
	map.set_course()
	check(player.marks.size() == 1, "set course puts a flag on the picked place")
	panel.show_tab("flags")
	panel.rename_flag("Buried rum")
	check(panel.list.item_count == 1 and panel.list.get_item_text(0).contains("Buried rum"), "a flag can be named")
	saves.save_game()
	player.marks = []
	saves.load_game()
	check(player.marks.size() == 1 and player.marks[0].size() == 3 and player.marks[0][2] == "Buried rum", "and keeps its name through a save")
	panel.remove_flag()
	check(player.marks.is_empty(), "the page's Remove takes it away")
	panel.show_tab("places")
	# the ruler
	map.set_measuring(true)
	map.show_zoom(50.0)
	for off: Vector2 in [Vector2(-100, 0), Vector2(100, 0)]:
		press_at.position = chart.get_global_transform() * (chart.size * 0.5 + off)
		press_at.pressed = true
		map._unhandled_input(press_at)
		press_at.pressed = false
		map._unhandled_input(press_at)
	check(map.measure.size() == 2 and absf(map.measure[0].distance_to(map.measure[1]) - 10000.0) < 1.0, "the ruler measures 200 px at 50 m a pixel as 10 km")
	map.set_measuring(false)
	player.waypoint = -1
	map.close()

	# Flags stand in the world as columns of light, and the cheat console takes you there.
	player.marks = []
	player.waypoint = -1
	player.add_mark(Vector2(30, 40))
	player.add_mark(Vector2(-60, 10))
	await process_frame
	await process_frame
	var beams: Array = player.get_children().filter(func(n: Node) -> bool: return n.get_script() == player.MarkBeams)[0].get_children()
	var lit: Array = beams.filter(func(b: Node3D) -> bool: return b.visible)
	check(lit.size() == 2 and Vector2(lit[0].global_position.x, lit[0].global_position.z) == Vector2(30, 40), "each flag has a beam where it was planted (%d lit of %d, paused %s)" % [lit.size(), beams.size(), paused])
	var console: Node = main.get_node("HUD/CheatConsole")
	console.run("tp flag 1")
	check(Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(30, 40)) < 1.0, "tp flag 1 goes to the first flag")
	console.run("tp flag")
	check(Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(-60, 10)) < 1.0, "tp flag goes to the waypoint")
	player.remove_mark(0)
	await process_frame
	await process_frame
	check(beams.filter(func(b: Node3D) -> bool: return b.visible).size() == 1, "a flag taken away takes its beam with it")
