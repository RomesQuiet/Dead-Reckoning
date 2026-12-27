extends "res://tests/test_base.gd"
## NOT headless: pictures of the chart after visiting islands: opening zoom, the whole sea (wind + grid + flags +
## a route), an island's ground, its streets, the layers and legend cards.
## Godot --path . --script tests/probe_map.gd -- /abs/prefix  (saves prefix_<name>.png)

var _prefix := "user://map"


func run() -> void:
	var map: Node = get_first_node_in_group("map_screen")
	var world: Node = root.get_node("World")
	var gen: Node = main.get_node("Generated")
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_prefix = args[0]
	await wait(30)
	map._refresh_places()
	var biggest := 3  # the island with the biggest town shows the most
	for k in range(3, map.places.size()):
		if float(map.places[k].radius) > float(map.places[biggest].radius):
			biggest = k
	for k in [3, 4, 5, 6, biggest]:
		world.visited.append(map.places[k].id)
	world.visited.append("harbor")
	await wait(30)
	map.open()
	player.add_mark(map.places[5].arrive)
	player.add_mark(map.places[4].center + Vector2(900, 900))
	player.waypoint = 0
	map.flags_changed()
	await _shot(map, "open")
	root.get_node("Settings").values.map_off = ""  # wind and grid on
	map.show_zoom(160.0)
	await _shot(map, "sea")
	root.get_node("Settings").values.map_off = "wind,grid"
	map.select(biggest, false)
	map.view.snap(map.places[biggest].center, maxf(float(map.places[biggest].radius) * 2.6 / minf(map.view.size.x, map.view.size.y), 1.0))
	await _shot(map, "island")
	map.view.snap(map.places[biggest].arrive, 3.0)
	await _shot(map, "town")
	map.view.snap(map.places[biggest].arrive, 0.6)
	await _shot(map, "streets")
	map.show_layers(true)
	await _shot(map, "layers")
	map.show_layers(false)


## Waits until the chart is drawn, says how long that took, and saves the picture.
func _shot(map: Node, name: String) -> void:
	var from := Time.get_ticks_msec()
	await wait(2)
	while map.chart.pending() > 0 and Time.get_ticks_msec() - from < 60000:
		await wait(1)
	var took := Time.get_ticks_msec() - from
	await wait(8)
	for k in 3:
		RenderingServer.force_draw()
	print("PROBE %s: chart ready after %d ms, %d pictures held" % [name, took, map.chart._tex.size()])
	root.get_texture().get_image().save_png("%s_%s.png" % [_prefix, name])
