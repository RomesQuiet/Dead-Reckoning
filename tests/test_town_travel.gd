extends "res://tests/test_base.gd"
## Fast travel to every settlement you set foot in (src/view/map_screen.gd, 2026-12-30), not only to an island's dock town.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")


func run() -> void:
	await wait(40)
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var map: Control = get_first_node_in_group("map_screen")
	map._refresh_places()
	var i := -1
	for k in map.places.size():
		if map.island_of(k).get("towns", []).size() >= 2 and map.places[k].id != "start":
			i = k
			break
	check(i >= 0, "an island with more than one settlement")
	var place: Dictionary = map.places[i]
	var towns: Array = map.island_of(i).towns
	check(map.travel(place.id, 1) != "", "a town you never saw: no")
	world.visited.append(place.id)
	check(map.travel(place.id, 1) != "" and map.town_known(place.id, 0), "on its island before, but not in it: no (only the dock town)")
	var mid := Vector2(towns[1].pos[0], towns[1].pos[1])
	gen.terrain.stream_around(mid, 9)
	player.global_position = Vector3(mid.x + 3.0, gen.terrain.terrain.height(mid.x + 3.0, mid.y) + 0.6, mid.y)
	map._check_left = 0.0
	map._process(0.6)
	check(map.town_known(place.id, 1), "you walked into %s: it is on your chart" % towns[1].name)
	# from another island, with the boat
	player.global_position = Vector3(0, 30, 0)
	var m0: float = world.clock.minutes
	check(map.travel(place.id, 1) == "" and Vector2(player.global_position.x, player.global_position.z).distance_to(mid) < float(towns[1].radius) + 5.0, "straight into it (%.0f m from its middle)" % Vector2(player.global_position.x, player.global_position.z).distance_to(mid))
	check(world.clock.minutes > m0 + 10.0, "it took its time (%.0f minutes)" % (world.clock.minutes - m0))
	var b0: Vector3 = boat.global_position
	check(boat.moored and gen.island_near(b0) == place.name and get_nodes_in_group("dock").any(func(d: Node3D) -> bool: return (d.get_meta("to") as Vector3).distance_to(b0) < 40.0), "the boat lies at one of the island's docks (the nearest to where you go)")
	await wait(90)
	var ground: float = gen.terrain.terrain.height(player.global_position.x, player.global_position.z)
	check(absf(player.global_position.y - ground) < 3.0 and not player.swimming, "you stand on the ground (%.1f m above it)" % (player.global_position.y - ground))
	# on the same island: on foot, the boat stays
	check(map.travel(place.id, 0) == "" and boat.global_position.distance_to(b0) < 1.0, "back to the dock town on foot, the boat stays")
	# the page
	map._unhandled_input(_press("map"))
	await wait(2)
	map.select(i, false)
	var row: int = map.panel._rows.find({"place": i, "town": 1})
	check(row >= 0, "the list shows it under its island")
	map.panel._clicked(row, Vector2.ZERO, MOUSE_BUTTON_LEFT)
	check(map._town == 1 and map.panel.travel_button.text.contains(str(towns[1].name)) and map.panel.info.text.contains("go:1"), "picked: \"%s\"" % map.panel.travel_button.text)
	map.travel_to_selected()
	check(not map.is_open() and Vector2(player.global_position.x, player.global_position.z).distance_to(mid) < float(towns[1].radius) + 5.0, "and there you are")
	var d: Dictionary = JSON.parse_string(JSON.stringify(world.save_state()))
	world.towns_seen.clear()
	world.load_state(d)
	check(map.town_known(place.id, 1), "a save keeps it")


func _press(action: String) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	return e
