extends Control
## The eye on the screen and the marks over people's heads (ADR-012): how well you are made out by whoever sees you best, and who
## near you is suspicious. Only while it matters: crouching, or at something you shouldn't. One sign a person (a shield that fills:
## gold = wondering, amber = coming to look, red = after you), nobody further than FAR, and a word under the eye that says how it stands.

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
	var on: bool = s != null and not get_tree().paused and (s.crouched or s.wrong != "" or not s.minds.is_empty() or s.tricks.hunted > 0.0)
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
	var c := Vector2(room.x / 2.0, room.y * 0.20)  # (over the middle: in it, it lay on your own back)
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
	var font: Font = preload("res://src/view/ui_theme.gd").title_font()
	var word: Array = state(s)
	draw_string_outline(font, c + Vector2(-150, 40), word[0], HORIZONTAL_ALIGNMENT_CENTER, 300, 20, 7, Color(0, 0, 0, 0.6 * _fade))
	draw_string(font, c + Vector2(-150, 40), word[0], HORIZONTAL_ALIGNMENT_CENTER, 300, 20, Color(word[1], _fade))
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for n: Variant in s.tricks.marks:  # whom you have marked, where you last saw them: a small pennant, only near enough to matter
		if not is_instance_valid(n) or s.minds.has(n) and float(s.minds[n].a) > 0.2 or n.has_meta("on_you"):
			continue
		var m: Dictionary = s.tricks.marks[n]
		var d: float = p.global_position.distance_to(m.at)
		var over: Vector3 = m.at + Vector3.UP * 2.3
		if d > FAR or cam.is_position_behind(over):
			continue
		var old := clampf((Time.get_ticks_msec() - int(m.ms) - 400) / 1500.0, 0.0, 1.0)
		var q := cam.unproject_position(over)
		var size := lerpf(9.0, 5.0, d / FAR)
		var hue := Color(RED if float(n.power) > float(p.power()) * 2.2 else PALE, lerpf(0.95, 0.35, old) * _fade * smoothstep(FAR, FAR * 0.8, d))
		var flag := PackedVector2Array([q + Vector2(-size, -size), q + Vector2(size, -size), q + Vector2(0, size * 0.7)])
		if old < 0.5:
			draw_colored_polygon(flag, hue)
		draw_polyline(flag + PackedVector2Array([flag[0]]), hue, 2.0, true)
	if s.tricks.hunted > 0.0 and s.tricks.last_seen.is_finite() and s.tricks.last_seen.distance_to(p.global_position) > 3.0 and s.tricks.last_seen.distance_to(p.global_position) < FAR:  # where they think you are
		var over: Vector3 = s.tricks.last_seen + Vector3.UP * 1.0
		if not cam.is_position_behind(over):
			var q := cam.unproject_position(over)
			draw_arc(q, 13.0, 0.0, TAU, 28, Color(RED, 0.8 * _fade), 2.0, true)
			draw_string(font, q + Vector2(-70, 34), tr("Last seen here"), HORIZONTAL_ALIGNMENT_CENTER, 140, 17, Color(PALE, 0.85 * _fade))
	var mid := room / 2.0
	for who: Array in alarmed(s, p):
		var n: Node3D = who[0]
		var a: float = who[1]
		var hue: Color = who[2]
		var over: Vector3 = n.global_position + Vector3.UP * 2.3
		var q := cam.unproject_position(over)
		if cam.is_position_behind(over) or not Rect2(Vector2(40, 40), room - Vector2(80, 80)).has_point(q):  # out of sight: an arc on that side of you
			var to := cam.global_basis.inverse() * (n.global_position - cam.global_position)
			var way := atan2(to.x, -to.z) - PI / 2.0
			draw_arc(mid, 118.0, way - 0.26, way + 0.26, 12, Color(0, 0, 0, 0.4 * _fade), 9.0, true)
			draw_arc(mid, 118.0, way - 0.24 * maxf(a, 0.25), way + 0.24 * maxf(a, 0.25), 12, Color(hue, _fade), 5.0, true)
			continue
		_shield(q, a, hue)


const PALE := Color("#efe6d2")
const FAR := 45.0  ## no sign of anybody further off


## In a word, how things stand.
static func state(s: RefCounted) -> Array:
	var T := TranslationServer
	if s.tricks.hunted > 0.0:
		return [str(T.translate("Hunted")) if s.seen_best > 0.05 else str(T.translate("Hunted: stay out of sight (%d)")) % int(ceil(s.tricks.hunted)), RED]
	var worst := 0.0
	var searching := false
	for n: Variant in s.minds:
		if is_instance_valid(n):
			worst = maxf(worst, float(s.minds[n].a))
			searching = searching or s.minds[n].mode == "search"
	if searching:
		return [str(T.translate("Somebody is looking for you")), AMBER]
	if worst >= 0.3:
		return [str(T.translate("Somebody noticed something")), GOLD]
	if s.seen_best > 0.2:
		return [str(T.translate("In plain view")), PALE]
	if s.tricks.inside:
		return [str(T.translate("Hidden")), PALE]
	if s.crouched and s._cover > 0.5:
		return [str(T.translate("Hidden in the grass")), PALE]
	return [str(T.translate("Hidden in the dark") if s.light < 0.35 else T.translate("Unseen")), PALE]


const AMBER := Color("#e8902c")


## Those who have noticed something, one sign each: [person, how full, colour]. gold = wondering, amber = coming to look, red = after you.
static func alarmed(s: RefCounted, p: Node3D) -> Array:
	var out: Array = []
	for n: Node3D in p.get_tree().get_nodes_in_group("npc"):
		if n.knocked_out or not n.is_physics_processing() or n.global_position.distance_squared_to(p.global_position) > FAR * FAR:
			continue
		if n.has_meta("on_you"):
			out.append([n, 1.0, RED])
		elif s.minds.has(n) and float(s.minds[n].a) >= 0.15:
			out.append([n, float(s.minds[n].a), AMBER if s.minds[n].mode == "search" else GOLD])
	return out


## The sign itself: a shield that fills from below as they grow surer. Full and red = they have you.
func _shield(q: Vector2, full: float, hue: Color) -> void:
	var pts := PackedVector2Array([Vector2(-11, -15), Vector2(0, -19), Vector2(11, -15), Vector2(10, 0), Vector2(0, 13), Vector2(-10, 0)])
	var back := PackedVector2Array()
	for v: Vector2 in pts:
		back.append(q + v * 1.22)
	draw_colored_polygon(back, Color(0, 0, 0, 0.55 * _fade))
	var top := lerpf(13.0, -19.0, clampf(full, 0.0, 1.0))
	var level := PackedVector2Array([Vector2(-30, top), Vector2(30, top), Vector2(30, 30), Vector2(-30, 30)])
	for part: PackedVector2Array in Geometry2D.intersect_polygons(pts, level):
		var at := PackedVector2Array()
		for v: Vector2 in part:
			at.append(q + v)
		if at.size() > 2:
			draw_colored_polygon(at, Color(hue, _fade))
	var rim := PackedVector2Array()
	for v: Vector2 in pts:
		rim.append(q + v)
	rim.append(rim[0])
	draw_polyline(rim, Color(hue, _fade), 2.0, true)
