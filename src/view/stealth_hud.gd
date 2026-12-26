extends Control
## The eye on the screen and the marks over people's heads (ADR-012): how well you are made out by whoever sees you best, and who
## near you is suspicious. Only while it matters: crouching, or at something you shouldn't. Shows only people in view.

const GOLD := Color("#d8b25a")
const RED := Color("#c8402e")

var _open := 0.0
var _fade := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("player")
	var s: RefCounted = p.stealth if p and p.get("stealth") != null else null
	var on: bool = s != null and not get_tree().paused and (s.crouched or s.wrong != "" or not s.minds.is_empty() or not s.tricks.marks.is_empty())
	if not on and _fade <= 0.0:
		return
	_fade = move_toward(_fade, 1.0 if on else 0.0, delta * 4.0)
	_open = move_toward(_open, s.seen_best if s else 0.0, delta * 3.0)
	queue_redraw()


func _draw() -> void:
	if _fade <= 0.0:
		return
	var p := get_tree().get_first_node_in_group("player")
	if p == null or p.get("stealth") == null:
		return
	var s: RefCounted = p.stealth
	var room := get_viewport_rect().size
	var c := Vector2(room.x / 2.0, room.y / 2.0 + 64.0)
	var tone := GOLD.lerp(RED, smoothstep(0.25, 0.7, _open))
	tone.a = _fade * 0.95
	var back := Color(0, 0, 0, 0.45 * _fade)
	# an eye: two lids that part as you are made out, an iris that shows once they are open
	var half := 21.0
	var lift := 1.5 + 10.0 * _open
	for shade: Array in [[back, 5.0], [tone, 2.2]]:
		for side: float in [-1.0, 1.0]:
			var lid := PackedVector2Array()
			for k in 13:
				var u := k / 12.0
				lid.append(c + Vector2(lerpf(-half, half, u), side * lift * sin(PI * u)))
			draw_polyline(lid, shade[0], shade[1], true)
	if _open > 0.08:
		draw_circle(c, minf(lift * 0.62, 6.0), tone)
		draw_circle(c, minf(lift * 0.26, 2.6), Color(0, 0, 0, 0.7 * _fade))
	if s.light < 0.35 or s._cover > 0.0 and s.crouched:  # (dark here, or high grass: a little crescent, a blade)
		draw_arc(c + Vector2(half + 13.0, 0), 5.0, -1.2, 1.9, 10, tone, 2.0, true)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var font: Font = preload("res://src/view/ui_theme.gd").title_font()
	for n: Variant in s.tricks.marks:  # whom you have made out, where you last saw them
		if not is_instance_valid(n):
			continue
		var m: Dictionary = s.tricks.marks[n]
		var old := clampf((Time.get_ticks_msec() - int(m.ms) - 400) / 1500.0, 0.0, 1.0)
		var over: Vector3 = m.at + Vector3.UP * 2.35
		if cam.is_position_behind(over):
			continue
		var q := cam.unproject_position(over)
		var strong: bool = float(n.power) > float(p.power()) * 2.2
		var hue := Color(RED if strong else (Color("#cfd8e6") if n.role == "soldier" else GOLD), lerpf(0.95, 0.38, old) * _fade)
		var gem := PackedVector2Array([q + Vector2(0, -8), q + Vector2(7, 0), q + Vector2(0, 8), q + Vector2(-7, 0)])
		draw_colored_polygon(gem, Color(0, 0, 0, 0.35 * _fade))
		draw_polyline(gem + PackedVector2Array([gem[0]]), hue, 2.0, true)
		if old < 0.5:  # which way they look, in plan: your bow is up
			var way: Vector3 = -n.global_basis.z
			var a: float = atan2(way.x, -way.z) + p._yaw
			draw_line(q + Vector2.from_angle(a - PI / 2.0) * 9.0, q + Vector2.from_angle(a - PI / 2.0) * 17.0, hue, 2.5, true)
	if s.tricks.hunted > 0.0 and s.tricks.last_seen.is_finite() and s.tricks.last_seen.distance_to(p.global_position) > 3.0:  # where they think you are
		var over: Vector3 = s.tricks.last_seen + Vector3.UP * 1.0
		if not cam.is_position_behind(over):
			var q := cam.unproject_position(over)
			draw_arc(q, 15.0, 0.0, TAU, 28, Color(RED, 0.8 * _fade), 2.0, true)
			draw_arc(q, 15.0, -PI / 2.0, -PI / 2.0 + TAU * s.tricks.hunted / 40.0, 28, Color(GOLD, 0.9 * _fade), 3.5, true)
			draw_string(font, q + Vector2(-60, 36), tr("Last seen here"), HORIZONTAL_ALIGNMENT_CENTER, 120, 17, Color(GOLD, 0.85 * _fade))
	for n: Variant in s.minds:
		if not is_instance_valid(n):
			continue
		var a: float = s.minds[n].a
		var at: Vector3 = n.global_position + Vector3.UP * 2.25
		if a < 0.2 or cam.is_position_behind(at):
			continue
		var q := cam.unproject_position(at)
		var mark := "!" if a >= 0.95 else "?"
		var hue := GOLD.lerp(RED, smoothstep(0.35, 0.95, a))
		draw_string_outline(font, q + Vector2(-7, 0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color(0, 0, 0, 0.7 * _fade))
		draw_string(font, q + Vector2(-7, 0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(hue, _fade))
		draw_arc(q + Vector2(0, -10), 19.0, -PI / 2.0, -PI / 2.0 + TAU * a, 24, Color(hue, 0.9 * _fade), 2.5, true)
