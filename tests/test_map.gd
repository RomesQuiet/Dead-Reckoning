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
	map._selected = map.places.size() - 2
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
	map.close()
