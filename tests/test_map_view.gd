extends SceneTree
## Pure test of src/sim/map_view.gd (ADR-006 M-A): the map's camera. Zoom keeps the point under the pointer, the
## farthest zoom fits the whole sea, the nearest stops, the camera never leaves the sea, bands and fades are right.
const MapView := preload("res://src/sim/map_view.gd")
const Tiles := preload("res://src/sim/chart_tiles.gd")
const Terrain := preload("res://src/sim/terrain.gd")
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var v := MapView.new()
	v.size = Vector2(800, 800)
	v.snap(Vector2.ZERO, 1.0e9)
	_check(v.mpp == v.max_mpp() and v.max_mpp() * 800.0 >= 2.0 * MapView.SEA_R, "the farthest zoom fits the whole sea (%.0f m/px)" % v.mpp)
	_check(v.band() == 0, "the whole sea is the sea band")
	# zoom at a point keeps that world point under the pointer
	v.snap(Vector2(1000, -2000), 20.0)
	var pointer := Vector2(650, 180)
	var before := v.to_world(pointer)
	v.zoom_at(pointer, 0.5)
	v.step(10.0)  # (glide done)
	_check(v.settled() and absf(v.mpp - 10.0) < 0.001 and v.to_world(pointer).distance_to(before) < 0.01, "zooming at the pointer keeps the world point under it (moved %.4f m)" % v.to_world(pointer).distance_to(before))
	v.zoom_at(pointer, 1.0e-9)
	_check(v.goal_mpp == MapView.MIN_MPP, "the nearest zoom stops at %.2f m/px" % MapView.MIN_MPP)
	v.zoom_at(pointer, 1.0e9)
	_check(v.goal_mpp == v.max_mpp(), "zooming out stops at the whole sea")
	# screen <-> world
	v.snap(Vector2(300, 400), 5.0)
	_check(v.to_screen(v.to_world(Vector2(123, 456))).distance_to(Vector2(123, 456)) < 0.001 and v.to_screen(Vector2(300, 400)) == Vector2(400, 400), "screen and world convert both ways; the centre is the middle of the chart")
	_check(v.world_rect().get_center().distance_to(Vector2(300, 400)) < 0.001 and absf(v.world_rect().size.x - 4000.0) < 0.01, "the visible world: 800 px at 5 m/px = 4000 m")
	# dragging moves the map with the pointer
	v.drag(Vector2(100, 0))
	_check(v.center.distance_to(Vector2(-200, 400)) < 0.001, "dragging 100 px right moves the view 500 m west (the map follows the pointer)")
	# panning goes faster the further out, the same on screen; never past the sea
	var near := MapView.new()
	near.size = v.size
	near.snap(Vector2.ZERO, 1.0)
	near.pan(Vector2.RIGHT, 1.0)
	var far := MapView.new()
	far.size = v.size
	far.snap(Vector2.ZERO, 50.0)
	far.pan(Vector2.RIGHT, 1.0)
	_check(is_equal_approx(near.goal_center.x, MapView.PAN_SPEED * 1.0) and is_equal_approx(far.goal_center.x, MapView.PAN_SPEED * 50.0), "a key held pans the same pixels per second at any zoom (%.0f m at 1 m/px, %.0f m at 50)" % [near.goal_center.x, far.goal_center.x])
	far.pan(Vector2.RIGHT, 1000.0)
	_check(far.goal_center.length() <= MapView.SEA_R + 0.01, "the camera never leaves the sea")
	# the glide arrives and doesn't overshoot
	var g := MapView.new()
	g.size = v.size
	g.snap(Vector2.ZERO, 100.0)
	g.focus(Vector2(5000, 0), 10.0)
	var overshoot := false
	for k in 600:
		g.step(1.0 / 60.0)
		if g.center.x > 5000.0 + 0.001 or g.mpp < 10.0 - 0.001:
			overshoot = true
	_check(g.settled() and not overshoot, "the camera glides to its goal and stops exactly there")
	# bands: sea > 60 >= archipelago > 15 >= island > 3 >= street
	var bands := []
	for m in [100.0, 40.0, 8.0, 1.0]:
		g.snap(Vector2.ZERO, m)
		bands.append(g.band())
	_check(bands == [0, 1, 2, 3], "bands by metres per pixel: 100 sea, 40 archipelago, 8 island, 1 street (%s)" % str(bands))
	# fades: a detail below an edge is hidden well above it, full well below it, in between part
	g.snap(Vector2.ZERO, 100.0)
	var w1 := g.weight(60.0)
	g.snap(Vector2.ZERO, 60.0)
	var w2 := g.weight(60.0)
	g.snap(Vector2.ZERO, 30.0)
	var w3 := g.weight(60.0)
	_check(w1 == 0.0 and w3 == 1.0 and w2 > 0.0 and w2 < 1.0, "details fade in across a band edge (%.1f / %.2f / %.1f)" % [w1, w2, w3])
	# M-B: round numbers, lengths, labels that never sit on top of each other
	_check(MapView.nice_step(130.0) == 200.0 and MapView.nice_step(70.0) == 100.0 and MapView.nice_step(4300.0) == 5000.0 and MapView.nice_step(1.0) == 1.0, "nice steps are 1, 2 or 5 times a power of ten")
	_check(MapView.length_text(850.0) == "850 m" and MapView.length_text(12400.0) == "12 km" and MapView.length_text(2500.0) == "2.5 km" and MapView.length_text(5000.0) == "5 km", "lengths read as 850 m / 2.5 km / 12 km (%s)" % MapView.length_text(12400.0))
	var asks := [
		{"rect": Rect2(10, 10, 60, 14), "prio": 20.0},
		{"rect": Rect2(40, 12, 60, 14), "prio": 80.0},  # on top of the first, more important
		{"rect": Rect2(200, 10, 60, 14), "prio": 5.0},
		{"rect": Rect2(-30, 50, 60, 14), "prio": 99.0},  # half off the chart
		{"rect": Rect2(10, 100, 60, 14), "prio": 5.0},
		{"rect": Rect2(10, 100, 60, 14), "prio": 5.0}]  # the same spot, same rank: the first asked wins
	var got := MapView.place_labels(asks, Rect2(0, 0, 400, 400))
	_check(got == [1, 2, 4], "labels: the most important wins an overlap, off-chart ones and double bookings are dropped (%s)" % str(got))
	# The chart's ground tiles (rebuilt map, 2026-12-27)
	var rad := 3000.0
	var root := Tiles.rect(rad, Vector3i.ZERO)
	_check(root.has_point(Vector2(rad * 1.2, 0)) and Tiles.touches(rad, Vector3i.ZERO), "one tile holds the whole island and its shallows (%.0f m)" % root.size.x)
	var kids: Array = []
	for y in 2:
		for x in 2:
			kids.append(Tiles.rect(rad, Vector3i(1, x, y)))
	_check(kids[0].position == root.position and kids[3].end.distance_to(root.end) < 0.01 and kids[0].end.distance_to(root.get_center()) < 0.01, "a tile splits into four that cover it exactly")
	_check(Tiles.texel(rad, Tiles.depth_for(rad, 8.0)) <= 8.0 and Tiles.texel(rad, Tiles.depth_for(rad, 8.0) - 1) > 8.0, "the depth asked for is the coarsest that is fine enough")
	_check(Tiles.texel(rad, Tiles.deepest(rad)) <= Tiles.FINEST and Tiles.depth_for(rad, 0.0001) == Tiles.deepest(rad), "the closest zoom stops at a sample a metre or finer (%.2f m)" % Tiles.texel(rad, Tiles.deepest(rad)))
	var deep := Vector3i(4, 9, 6)
	_check(Tiles.ancestor(deep, 2) == Vector3i(2, 2, 1) and Tiles.region(deep, 0) == Rect2(1.5, 1.5, Tiles.RES, Tiles.RES), "a tile knows the one above it")
	# the same patch of ground, whether shown from the tile itself or from its ancestor's picture
	var up := Tiles.rect(rad, Tiles.ancestor(deep, 2))
	var part := Tiles.region(deep, 2)
	var in_up := up.position + (part.position - Vector2(1.5, 1.5)) * (up.size.x / Tiles.RES)
	_check(in_up.distance_to(Tiles.rect(rad, deep).position) < 0.01, "the piece of an ancestor shown in its place is the same ground")
	var seen := Tiles.visible(rad, 3, Rect2(-100, -100, 200, 200))
	_check(seen.size() == 4 and seen.all(func(k: Vector3i) -> bool: return Tiles.rect(rad, k).grow(0.1).has_point(Vector2.ZERO)), "only the tiles in view are asked for (%d)" % seen.size())
	var isl := {"pos": [500.0, -300.0], "radius": 600.0, "peak": 80.0, "seed": 7, "towns": []}
	var terrain := Terrain.new([isl])
	var key := Vector3i(2, 1, 2)
	var samples := Tiles.sample(terrain, 0, key, {"flora": {"round": 1}, "density": 16})
	var tile := Tiles.rect(600.0, key)
	var step := tile.size.x / Tiles.RES
	var at := Vector2(500.0, -300.0) + tile.position + Vector2(40, 50) * step
	_check(samples.size() == Tiles.SIDE * Tiles.SIDE * 2 and absf(samples[(51 * Tiles.SIDE + 41) * 2] - terrain.height(at.x, at.y)) < 0.01, "a sample is the real ground's height at that spot")
	var trees := 0
	for k in Tiles.SIDE * Tiles.SIDE:
		if samples[k * 2 + 1] > 0.5:
			trees += 1
			_check_tree(samples[k * 2])
	_check(trees > 0 and _wet_trees == 0, "close in, the trees are on the chart, and none in the sea (%d samples under crowns)" % trees)
	var right := Tiles.sample(terrain, 0, Vector3i(2, 2, 2), {})
	_check(absf(right[(20 * Tiles.SIDE + 1) * 2] - samples[(20 * Tiles.SIDE + 1 + Tiles.RES) * 2]) < 0.001, "neighbouring tiles share their edge")
	_check(Tiles.sample(terrain, 0, key, {}, {"now": true}).is_empty(), "a tile told to stop gives nothing")
	_check(Tiles.image(samples).get_size() == Vector2i(Tiles.SIDE, Tiles.SIDE), "the picture the shader reads is the size of the samples")
	print("RESULT: ", "FAIL" if _fails > 0 else "PASS")
	quit(1 if _fails > 0 else 0)


var _wet_trees := 0


func _check_tree(h: float) -> void:
	if h < -1.0:
		_wet_trees += 1
