extends SceneTree
## Pure test of src/sim/map_view.gd (ADR-006 M-A): the map's camera. Zoom keeps the point under the pointer, the
## farthest zoom fits the whole sea, the nearest stops, the camera never leaves the sea, bands and fades are right.
const MapView := preload("res://src/sim/map_view.gd")
const Relief := preload("res://src/sim/relief.gd")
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
	# M-E: hill shading
	var n := 9
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for y in n:
		for x in n:
			heights[y * n + x] = maxf(60.0 - Vector2(x - 4, y - 4).length() * 14.0, -3.0)  # one round hill, sea at the corners
	var img := Relief.build(heights, n, 10.0, 60.0)
	var top := img.get_pixel(4, 4)
	var nw := img.get_pixel(3, 4)  # the hill's west face looks at the light
	var se := img.get_pixel(5, 4)
	_check(img.get_pixel(0, 0).a == 0.0 and top.a > 0.0, "sea stays clear, land is drawn")
	_check(nw.get_luminance() > se.get_luminance(), "the face towards the light (NW) is brighter than the one away (%.2f vs %.2f)" % [nw.get_luminance(), se.get_luminance()])
	_check(Relief.color(55.0, 60.0, 0.5).get_luminance() > Relief.color(2.0, 60.0, 0.5).get_luminance(), "high ground is paler than the shore")
	print("RESULT: ", "FAIL" if _fails > 0 else "PASS")
	quit(1 if _fails > 0 else 0)
