extends Control
## The HUD the developer sketched (2026-12-04), drawn in code: minimalist baroque pirate = leather strips, brass edges, scroll ends.
##   top left   level circle + health bar (glows when low) + thin XP bar, settings hint, mission tracker under it
##   top centre where you are + day / year / hour
##   top right  flag circle (faction / marine post), coins, bounty, danger of what you can see
##   centre     aim dot; floating markers for mission points and things you can use
##   bottom     stamina (attacks cost it), weapon hotbar (number keys), 8-slot attack list (key + name) at the right
## Reads the player every frame; owns no game state (hud.gd makes it and feeds it `hud`).
## Combat widgets hide while the game is paused (conversations): the talk box takes the bottom.

const UiTheme := preload("res://src/view/ui_theme.gd")
const Atlas := preload("res://src/sim/atlas.gd")
const Progression := preload("res://src/sim/progression.gd")

const LEATHER := UiTheme.LEATHER
const BRASS := UiTheme.BRASS
const GOLD := UiTheme.BRASS_LIGHT
const TEXT := UiTheme.TEXT
const DIM := UiTheme.DIM
const Combat := preload("res://src/sim/combat.gd")
const Hints := preload("res://src/sim/hints.gd")
const Asks := preload("res://src/sim/asks.gd")
const SLOTS := 8
const DANGER_SEE := 40.0  ## metres: hostile people you can see count towards the island's danger bar

var hud: Control  ## hud.gd: the street you stand on + your ranks
var hp_value := 0  ## what the bar shows (tests read it)
var breath_visible := false
var _trail := 1.0  ## pale "you just lost this" part of the health bar, eases down
var _danger := 0.0
var _t := 0.0
## The panels are painted 20 times a second, the marks in the world and the aim (a second one of these, `live`, behind
## the panels) every frame: painting all of it every frame cost 4 ms of processor and 2 of graphics card (2026-12-26).
const REPAINT := 0.05
var live := false
var _paint_left := 0.0
var _was_paused := false


func _ready() -> void:
	if not live:
		var marks: Control = get_script().new()
		marks.live = true
		marks.hud = hud
		marks.show_behind_parent = true
		add_child(marks)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS  # (2026-12-16) coins, health and the mission box stay current while a menu or talk is open


func _process(delta: float) -> void:
	if live:
		queue_redraw()
		return
	_t += delta
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	hp_value = player.health.current
	breath_visible = player.breath < 0.999 and not get_tree().paused
	var frac := float(player.health.current) / maxf(float(player.health.maximum), 1.0)
	_trail = frac if frac >= _trail else maxf(frac, _trail - delta * 0.35)
	var hostile := 0
	for e: Node3D in get_tree().get_nodes_in_group("enemy"):  # only what you can see: the information rule
		if not e.knocked_out and e.global_position.distance_to(player.global_position) < DANGER_SEE:
			hostile += 1
	_danger = move_toward(_danger, clampf(hostile / 4.0, 0.0, 1.0), delta * 0.5)
	_paint_left -= delta
	if _paint_left <= 0.0 or _was_paused != get_tree().paused:
		_paint_left = REPAINT
		_was_paused = get_tree().paused
		queue_redraw()


## The key (or pad button) of an action, for prompts and the attack list: "E", "T"... or the pad's face button.
func key(action: String) -> String:
	if not Input.get_connected_joypads().is_empty():
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton:
				return ["A", "B", "X", "Y"][clampi(e.button_index, 0, 3)] if e.button_index < 4 else ("LB" if e.button_index == JOY_BUTTON_LEFT_SHOULDER else ("RB" if e.button_index == JOY_BUTTON_RIGHT_SHOULDER else "•"))
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadMotion:
				return "LT" if e.axis == JOY_AXIS_TRIGGER_LEFT else "RT"
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string(e.physical_keycode if e.physical_keycode != 0 else e.keycode).replace("Escape", "Esc").replace("Quoteleft", "`")
	return "?"


# ---------------------------------------------------------------- drawing helpers

func _title() -> Font:
	return get_theme_font("font", "Title")


func _body() -> Font:
	return get_theme_default_font()


## Text with a dark outline (readable over the 3D world). align + width: CENTER/RIGHT need a box width.
func _text(font: Font, pos: Vector2, s: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	size = maxi(size, 16)  # (2026-12-16) nothing smaller: 13-15 px labels were unreadable over a bright sky
	draw_string_outline(font, pos, s, align, width, size, 6, Color(0, 0, 0, 0.92))
	draw_string(font, pos, s, align, width, size, color)


func _ctext(font: Font, center: Vector2, s: String, size: int, color: Color) -> void:
	_text(font, Vector2(center.x - 150.0, center.y), s, size, color, HORIZONTAL_ALIGNMENT_CENTER, 300.0)


var _leathers := {}


## Stitched leather (ui_theme.gd), one box per alpha (2026-12-13: the HUD strips were flat colour).
func _leather(alpha: float) -> StyleBox:
	var key := snappedf(alpha, 0.05)
	if not _leathers.has(key):
		_leathers[key] = UiTheme.leather(key)
	return _leathers[key]


func _strip(r: Rect2, alpha: float = 0.82, edge: float = 2.0) -> void:
	alpha = maxf(alpha, 0.88)  # (2026-12-16) solid enough to read on snow, sand and sky
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.35))  # a soft drop shadow: it sits ON the picture
	if r.size.y >= 30.0:
		draw_style_box(_leather(alpha), r)
		return
	draw_rect(r, Color(LEATHER, alpha))
	draw_rect(r, BRASS, false, edge)


func _bar(r: Rect2, frac: float, fill: Color, curls: int = 3, stripes: bool = false) -> void:
	draw_rect(r, Color(LEATHER, 0.88))
	draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4.0, (r.size.y - 4.0) * 0.45)), Color(0, 0, 0, 0.35))  # the trough is sunk
	var f := Rect2(r.position + Vector2(2, 2), Vector2((r.size.x - 4.0) * clampf(frac, 0.0, 1.0), r.size.y - 4.0))
	if f.size.x >= 1.0:  # rounded like a filled tube: light above, dark below (two quads, no textures)
		var mid := f.position.y + f.size.y * 0.4
		_shade(f.position.x, f.end.x, f.position.y, mid, fill.lightened(0.3), fill)
		_shade(f.position.x, f.end.x, mid, f.end.y, fill, fill.darkened(0.45))
		if f.size.y > 6.0:
			draw_line(f.position + Vector2(0, 2), Vector2(f.end.x, f.position.y + 2), Color(1, 1, 1, 0.28), 1.0)
		draw_line(Vector2(f.end.x, f.position.y), f.end, Color(1, 0.95, 0.8, 0.55), 1.5)
	if stripes:  # the stamina rope: slanted ticks across the fill
		var x := f.position.x
		while x + r.size.y - 4.0 < f.end.x:
			draw_line(Vector2(x, f.end.y), Vector2(x + f.size.y, f.position.y), Color(0, 0, 0, 0.22), 1.0)
			x += 9.0
	draw_rect(r.grow(1.0), Color(0, 0, 0, 0.55), false, 1.0)  # a dark rim outside the brass, a thin light inside
	draw_rect(r, BRASS, false, 2.0)
	draw_line(r.position + Vector2(0, -0.5), Vector2(r.end.x, r.position.y - 0.5), Color(BRASS.lightened(0.45), 0.8), 1.0)
	var cr := r.size.y * 0.6
	if curls & 1:
		UiTheme.curl(self, Vector2(r.position.x, r.get_center().y), -1.0, cr)
	if curls & 2:
		UiTheme.curl(self, Vector2(r.end.x, r.get_center().y), 1.0, cr)


## A rectangle shaded from `top` to `bottom`.
func _shade(x0: float, x1: float, y0: float, y1: float, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), PackedColorArray([top, top, bottom, bottom]))


func _disc(c: Vector2, r: float, ring: Color = BRASS, alpha: float = 0.9) -> void:
	draw_circle(c, r, Color(LEATHER, alpha))
	draw_arc(c, r, 0.0, TAU, 48, ring, 3.0, true)
	draw_arc(c, r - 5.0, 0.0, TAU, 48, Color(ring, 0.45), 1.0, true)


func _n(i: int) -> String:  # 12345 -> "12,345"
	var s := str(absi(i))
	var out := ""
	for k in s.length():
		if k > 0 and (s.length() - k) % 3 == 0:
			out += ","
		out += s[k]
	return ("-" if i < 0 else "") + out


# ---------------------------------------------------------------- the HUD

func _draw() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or hud == null:
		return
	var paused := get_tree().paused
	if live:
		_markers(player)
		if not paused:
			draw_circle(size / 2.0, 3.6, Color(0, 0, 0, 0.6))  # the aim
			draw_circle(size / 2.0, 2.2, GOLD)
		return
	_top_left(player)
	_banner(player)
	_top_right(player)
	_mission(player)
	if paused:
		return
	_bottom(player)


func _top_left(player: Node) -> void:
	var cc := Vector2(58, 58)
	_disc(cc, 42.0)
	_ctext(_body(), cc + Vector2(0, 13), str(Progression.level_for(player.xp)), 38, GOLD)
	var maxhp := maxf(float(player.health.maximum), 1.0)
	var frac := float(player.health.current) / maxhp
	var hp := Rect2(106, 24, 300, 26)
	var low: bool = frac < 0.3 and player.health.current > 0
	if low:  # shines when low
		var pulse := 0.5 + 0.5 * sin(_t * 6.0)
		draw_rect(hp.grow(4.0), Color(1.0, 0.25, 0.2, 0.18 + 0.4 * pulse), false, 5.0)
	draw_rect(Rect2(hp.position + Vector2(2, 2), Vector2((hp.size.x - 4.0) * _trail, hp.size.y - 4.0)), Color(1.0, 0.85, 0.7, 0.55))
	_bar(hp, frac, Color(1.0, 0.42, 0.32) if low else Color(0.78, 0.17, 0.15), 2)
	_ctext(_body(), Vector2(hp.get_center().x, hp.position.y + 19), "%d / %d" % [player.health.current, player.health.maximum], 16, Color.WHITE)
	var prog := Progression.progress(player.xp)
	_bar(Rect2(116, 56, 280, 8), float(prog.x) / maxf(float(prog.y), 1.0), Color("#d9b24a"), 0)
	if player.guard < 99.0 or player.stunned_left > 0.0 or player.blocking:
		_bar(Rect2(116, 70, 200, 6), player.guard / 100.0, Color(0.9, 0.5, 0.5) if player.stunned_left > 0.0 else Color(0.3, 0.55, 0.95), 0)
	# Settings and the two menu keys, small.
	_gear(Vector2(24, 118), 10.0)
	var row := "%s  %s %s  %s %s" % [key("pause"), tr("Menu"), "·", key("map"), tr("Map")] + "  ·  %s %s" % [key("inventory"), tr("Bag")]
	_text(_body(), Vector2(42, 124), row, 15, DIM)
	if player.points > 0:
		_text(_body(), Vector2(14, 148), "+%d  %s" % [player.points, tr("points to spend (Menu > Character)")], 15, GOLD)


func _gear(c: Vector2, r: float) -> void:
	for i in 8:
		var a := i * TAU / 8.0
		draw_line(c + Vector2(cos(a), sin(a)) * r, c + Vector2(cos(a), sin(a)) * (r + 4.0), BRASS, 3.0)
	draw_arc(c, r, 0.0, TAU, 24, BRASS, 3.0, true)
	draw_circle(c, 3.0, BRASS)


func _banner(player: Node) -> void:
	var w := 380.0
	var r := Rect2((size.x - w) / 2.0, 8.0, w, 62.0)
	_strip(r, 0.78)
	UiTheme.curl(self, Vector2(r.position.x, r.get_center().y), -1.0, 11.0)
	UiTheme.curl(self, Vector2(r.end.x, r.get_center().y), 1.0, 11.0)
	_ctext(_title(), Vector2(r.get_center().x, r.position.y + 29), _place(player), 28, GOLD)
	UiTheme.diamond(self, Vector2(r.get_center().x, r.position.y + 37), 3.5, BRASS, BRASS)
	var day: int = World.clock.day()
	var h: float = World.clock.hour()
	_ctext(_body(), Vector2(r.get_center().x, r.position.y + 55), "%s %d  ·  %s %d  ·  %02d:%02d" % [tr("Day"), (day - 1) % 365 + 1, tr("Year"), (day - 1) / 365 + 1, int(h), int(fmod(h, 1.0) * 60.0)], 17, TEXT)


## Where you are: the street you stand on, else an island you've been to, else the sea.
func _place(player: Node) -> String:
	if hud._where != "":
		return hud._where
	var map := get_tree().get_first_node_in_group("map_screen")
	if map != null:
		var id: String = Atlas.place_at(map.places, Vector2(player.global_position.x, player.global_position.z))
		if id != "" and id in World.visited:
			return Atlas.by_id(map.places, id).name
		if id == "":
			return tr("Open sea")
	return tr("Unknown shore")


func _top_right(player: Node) -> void:
	var cc := Vector2(size.x - 58.0, 58.0)
	_disc(cc, 42.0)
	_flag(player, cc)
	var x := cc.x - 54.0  # right edge of the text column
	var w := 240.0
	_text(_body(), Vector2(x - w, 28), "%s %s" % [_n(player.coins), tr("coins")], 20, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
	var bounty := 0
	for v: Variant in player.bounty.values():
		bounty += int(v)
	if bounty > 0:
		_text(_body(), Vector2(x - w, 50), "%s %s" % [tr("Bounty"), _n(bounty)], 20, Color(1.0, 0.5, 0.4), HORIZONTAL_ALIGNMENT_RIGHT, w)
	var ranks: String = hud._memberships(player).strip_edges()
	if ranks != "":
		_text(_body(), Vector2(x - w, 70), ranks, 16, DIM, HORIZONTAL_ALIGNMENT_RIGHT, w)
	var db := Rect2(x - 200.0, 82.0, 200.0, 9.0)  # danger: how aggressive what you can see is
	_bar(db, _danger, Color(0.35, 0.7, 0.35).lerp(Color(0.85, 0.15, 0.1), _danger), 3)
	_text(_body(), Vector2(x - w, 114), tr("Danger"), 14, DIM, HORIZONTAL_ALIGNMENT_RIGHT, w)


## The flag you sail under (yours, your crew's, your faction's), else a plain white pennant.
func _flag(player: Node, cc: Vector2) -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var key: String = player.flag_key()
	draw_line(cc + Vector2(-17, 20), cc + Vector2(-17, -22), BRASS, 3.0)
	if gen != null and key != "":
		var r := Rect2(cc + Vector2(-15, -20), Vector2(36, 24))
		draw_texture_rect(gen.flag_texture(key), r, false)
		draw_rect(r, Color(GOLD, 0.8), false, 1.5)
		return
	var pts := PackedVector2Array([cc + Vector2(-15, -22), cc + Vector2(17, -13), cc + Vector2(-15, -3)])
	draw_colored_polygon(pts, Color("#e8dfc6"))
	pts.append(pts[0])
	draw_polyline(pts, Color(GOLD, 0.8), 1.5)


## The mission tracker, under the menu hint: what you were told to do (quests + favours + your job).
func _mission(player: Node3D) -> void:
	var raw := (Quests.log_text() + Errands.log_text()).strip_edges()
	var title := tr("Mission")
	if raw == "":  # nothing to do yet: one next step (src/sim/hints.gd)
		var box := get_tree().get_first_node_in_group("dialogue_box")
		var board := Errands.interactables_near(player.global_position, 60.0).any(func(n: Node) -> bool: return n.get_meta("kind", "") == "notice")
		raw = Hints.next({"talks": box.talks if box else 1, "board_near": board, "sailed": player.sailed, "coins": player.coins},
			{"talk": key("type_message"), "interact": key("interact"), "map": key("map")})
		title = "What now?"
	var font := _body()
	var width := 300.0
	var body := raw.replace("•", "◆")
	var h: float = font.get_multiline_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, width, 17).y
	var r := Rect2(14, 170, width + 24.0, h + 46.0)
	_strip(r, 0.7, 1.5)
	_text(_title(), Vector2(r.position.x + 12, r.position.y + 25), title, 22, GOLD)
	draw_line(r.position + Vector2(12, 33), r.position + Vector2(r.size.x - 12, 33), Color(BRASS, 0.8), 1.0)
	draw_multiline_string_outline(font, r.position + Vector2(12, 55), body, HORIZONTAL_ALIGNMENT_LEFT, width, 17, -1, 4, Color(0, 0, 0, 0.8))
	draw_multiline_string(font, r.position + Vector2(12, 55), body, HORIZONTAL_ALIGNMENT_LEFT, width, 17, -1, TEXT)


## Floating marks in the world: where a mission points, and things you can use close by (bed, chest, sign...).
func _markers(player: Node3D) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for m: Dictionary in Quests.markers():
		_marker(cam, player, m.pos + Vector3(0, 3.2, 0), str(m.name), true)
	var gen := get_tree().get_first_node_in_group("world_gen")
	for i in player.marks.size():  # your flags on the map: the waypoint is followed off screen too
		var at := Vector3(player.marks[i][0], 0.0, player.marks[i][1])
		if gen and gen.terrain:
			at.y = maxf(gen.terrain.terrain.height_fast(at.x, at.z), 0.0)
		var main_one: bool = i == player.waypoint
		_marker(cam, player, at + Vector3(0, 3.2, 0), tr("Waypoint") if main_one else tr("Flag %d") % (i + 1), main_one)
	_givers(cam, player)
	for n: Node3D in Errands.interactables_near(player.global_position, 10.0):
		var d := Vector2(n.global_position.x - player.global_position.x, n.global_position.z - player.global_position.z).length()
		if d < 10.0 and absf(n.global_position.y - player.global_position.y) < 2.5:
			_marker(cam, player, n.global_position + Vector3(0, 1.0, 0), tr(str(n.get_meta("kind", "")).capitalize()), false)


var _has_work := {}  ## person id -> [day, true if Asks.problem found them one] (asked once a day, one person a frame)
const GIVER_RANGE := 25.0


## (2026-12-16, developer: "enhance the quest system") A gold "!" over whoever has work for you, as in most open-world
## games: someone with a real problem (src/sim/asks.gd), a trader (cargo, contracts), a notice board (jobs, bounties).
## Information rule: a person's "!" only over people you have met (they tell you their troubles); traders and boards
## show what they are to anyone.
func _givers(cam: Camera3D, player: Node3D) -> void:
	var day: int = World.clock.day()
	var asked := false
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.knocked_out or not n.is_visible_in_tree() or n.global_position.distance_squared_to(player.global_position) > GIVER_RANGE * GIVER_RANGE:
			continue
		var work: bool = n.role == "trader"
		if not work and n.has_method("met") and n.met() and not player.asks.has(n.id) and n.can_talk():  # (information rule: only people you have met)
			var c: Array = _has_work.get(n.id, [-1, false])
			if int(c[0]) != day and not asked:  # (one new person a frame: each answer reads the island's folk)
				asked = true
				var region: Dictionary = get_tree().get_first_node_in_group("world_gen").region_of(n) if get_tree().get_first_node_in_group("world_gen") else {}
				c = [day, not Asks.problem(n, Errands._folk(n), region, day).is_empty() or not load("res://src/view/quest_world.gd").chain_for(Errands, n).is_empty()]
				_has_work[n.id] = c
			work = bool(c[1])
		if work and not cam.is_position_behind(n.global_position):
			_bang(cam.unproject_position(n.global_position + Vector3(0, 2.45, 0)))
	for b: Node3D in Errands.interactables_near(player.global_position, GIVER_RANGE):
		if b.get_meta("kind", "") == "notice" and not cam.is_position_behind(b.global_position):
			_bang(cam.unproject_position(b.global_position + Vector3(0, 2.6, 0)))


func _bang(p: Vector2) -> void:
	draw_circle(p, 11.0, Color(0, 0, 0, 0.55))
	draw_circle(p, 9.0, Color(LEATHER, 0.95))
	draw_arc(p, 9.5, 0.0, TAU, 20, GOLD, 2.0)
	_text(_title(), p + Vector2(-4.5, 7.0), "!", 20, GOLD)


func _marker(cam: Camera3D, player: Node3D, pos: Vector3, label: String, mission: bool) -> void:
	var behind := cam.is_position_behind(pos)
	var p := cam.unproject_position(pos)
	var inside := Rect2(Vector2(24, 24), size - Vector2(48, 48)).has_point(p) and not behind
	if not inside:
		if mission:
			_edge_arrow(player, pos, p, behind, label)
		return
	UiTheme.diamond(self, p, 9.0 if mission else 5.0, GOLD if mission else Color(GOLD, 0.75))
	_ctext(_body() if not mission else _title(), p + Vector2(0, -16 if mission else -10), label, 20 if mission else 15, GOLD if mission else TEXT)
	if mission:
		_ctext(_body(), p + Vector2(0, 28), _far(player.global_position.distance_to(pos)), 15, TEXT)


## 850 m / 12.4 km.
func _far(m: float) -> String:
	return "%d m" % int(m) if m < 1000.0 else "%.1f km" % (m / 1000.0)


## A mission point off screen (or behind you): an arrow on the screen edge pointing the way, with the distance.
func _edge_arrow(player: Node3D, pos: Vector3, p: Vector2, behind: bool, label: String) -> void:
	var c := size / 2.0
	var dir := p - c
	if behind:
		dir = -dir
	if dir.length() < 1.0:
		dir = Vector2(0, 1)  # straight behind: point down
	dir = dir.normalized()
	var room_y := (c.y - 110.0) if dir.y < 0.0 else (size.y - 170.0 - c.y)  # keeps clear of the banner and the bottom widgets
	var k := minf((c.x - 70.0) / maxf(absf(dir.x), 0.001), room_y / maxf(absf(dir.y), 0.001))
	var e := c + dir * k
	var perp := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([e + dir * 16.0, e - dir * 8.0 + perp * 12.0, e - dir * 8.0 - perp * 12.0])
	draw_colored_polygon(tri, GOLD)
	tri.append(tri[0])
	draw_polyline(tri, UiTheme.INK, 1.5)
	var inward := e - dir * 34.0
	_ctext(_title(), inward + Vector2(0, -4), label, 18, GOLD)
	_ctext(_body(), inward + Vector2(0, 14), _far(player.global_position.distance_to(pos)), 15, TEXT)


# ---------------------------------------------------------------- bottom

func _bottom(player: Node) -> void:
	var cx := size.x / 2.0
	var by := size.y
	# Stamina (attacks cost it): a rope of slanted ticks.
	var tired: bool = player.tired_left > 0.0
	var frac: float = player.stamina / player.STAMINA_MAX
	var sr := Rect2(cx - 190.0, by - 96.0, 380.0, 12.0)
	_bar(sr, frac, Color(0.95, 0.35, 0.25) if tired and int(_t * 12.0) % 2 == 0 else Color("#d9a441"), 3, true)
	_text(_body(), Vector2(sr.position.x, sr.position.y - 5.0), tr("Stamina") + (" (" + tr("worn out!") + ")" if player.stamina <= 0.0 else ""), 14, DIM)
	# Breath: only under water.
	if breath_visible:
		var br := Rect2(cx - 110.0, by - 124.0, 220.0, 9.0)
		_bar(br, player.breath, Color(0.45, 0.85, 0.95), 3)
		_text(_body(), Vector2(br.position.x, br.position.y - 4.0), tr("Breath") + (" (" + tr("drowning!") + ")" if player.breath <= 0.0 else ""), 14, DIM)
	if not player._boat:
		_hotbar(player)
		if not player.swimming:
			_fight_pips(player, sr)
	_attack_list(player)


## ADR-008, over the stamina rope on the right: your parries as diamonds.
func _fight_pips(player: Node, sr: Rect2) -> void:
	var y := sr.position.y - 14.0
	for i in player.fight.parry_max():
		UiTheme.diamond(self, Vector2(sr.end.x - 8.0 - i * 18.0, y + 3.0), 7.0, Color("#7fc4ff") if i < player.fight.parries() else Color(LEATHER, 0.9), BRASS)


## The weapon slots, like Fortnite: number key, picture, name; the one in your hand is raised and gold.
func _hotbar(player: Node) -> void:
	var bar: Array = player.hotbar()
	var items: Dictionary = Errands.items.items
	player.held()  # (drops a sold weapon from your hand before we draw)
	var w := 62.0
	var x: float = size.x / 2.0 - (w + 6.0) * player.SLOTS / 2.0 + 3.0
	for i in player.SLOTS:
		var used: bool = i < bar.size()
		var id: String = bar[i] if used else ""
		var on: bool = used and id == player.weapon
		var r := Rect2(x + i * (w + 6.0), size.y - (80.0 if on else 72.0), w, 68.0 if on else 60.0)
		draw_rect(r, Color(LEATHER, 0.92 if on else (0.7 if used else 0.35)))
		if on:
			draw_rect(r.grow(-2.0), Color(BRASS, 0.3))
		draw_rect(r, GOLD if on else Color(BRASS, 0.8 if used else 0.35), false, 3.0 if on else 1.5)
		_text(_body(), r.position + Vector2(5, 15), str(i + 1), 14, GOLD if used else Color(DIM, 0.5))
		if not used:
			continue
		var it: Dictionary = items.get(id, {})
		_weapon_icon(r.get_center() + Vector2(0, -6), str(it.get("look", "fist")), GOLD if on else TEXT)
		_ctext(_body(), Vector2(r.get_center().x, r.end.y - 6.0), tr(str(it.get("name", "Fists"))).get_slice(" ", tr(str(it.get("name", "Fists"))).get_slice_count(" ") - 1).capitalize(), 13, TEXT)
		if it.get("kind") == "gun":
			_text(_body(), Vector2(r.position.x, r.position.y + 15), str(int(player.bag.get("shot", 0))), 15, GOLD if player.bag.get("shot", 0) > 0 else Color(1.0, 0.45, 0.35), HORIZONTAL_ALIGNMENT_RIGHT, w - 5.0)
			if player.reload_left > 0.0:
				draw_rect(Rect2(r.position.x + 3.0, r.end.y - 4.0, (w - 6.0) * (1.0 - player.reload_left / float(it.reload)), 3.0), GOLD)


## Little pictures of each weapon, in lines.
func _weapon_icon(c: Vector2, look: String, color: Color) -> void:
	match look:
		"knife":
			draw_line(c + Vector2(-9, 9), c + Vector2(-3, 3), color, 5.0)
			draw_line(c + Vector2(-3, 3), c + Vector2(10, -10), color, 3.0)
		"club":
			draw_line(c + Vector2(-12, 12), c + Vector2(2, -2), color, 3.0)
			draw_line(c + Vector2(2, -2), c + Vector2(11, -11), color, 8.0)
		"cutlass", "sabre":
			var far := 15.0 if look == "sabre" else 12.0
			draw_line(c + Vector2(-13, 13), c + Vector2(-7, 7), color, 4.0)
			draw_line(c + Vector2(-12, 2), c + Vector2(-2, 12), color, 3.0)
			draw_polyline(PackedVector2Array([c + Vector2(-6, 6), c + Vector2(4, -6), c + Vector2(far, -far)]), color, 4.0 if look == "cutlass" else 2.5)
		"pistol":
			draw_line(c + Vector2(-8, -3), c + Vector2(15, -3), color, 5.0)
			draw_line(c + Vector2(-6, -2), c + Vector2(-12, 10), color, 7.0)
			draw_arc(c + Vector2(-1, 1), 4.0, 0.0, PI, 8, color, 1.5)
		_:  # a fist
			draw_rect(Rect2(c + Vector2(-9, -6), Vector2(18, 13)), color)
			for k in 3:
				draw_line(c + Vector2(-4.5 + k * 4.5, -6), c + Vector2(-4.5 + k * 4.5, 0), Color(LEATHER, 0.9), 1.5)


## Eight rows: the key and the name of the attack on it (the empty ones are for powers you make or learn).
func _attack_list(player: Node) -> void:
	var rows: Array = []  # [action, name, ready 0..1, dimmed]
	if player.land_gun.post:
		rows = [["attack", "Fire the cannon", 1.0 - player.land_gun.reload_left() / 4.0], ["interact", "Leave the cannon", 1.0]]
	elif player.climb.up_mast:
		rows = [["dive", "Slide down", 1.0]]
		if not player._boat:
			rows.append(["jump", "Leap off", 1.0])
	elif player.climb.active:
		rows = [["jump", "Leap (with back: kick off)", 1.0], ["dive", "Let go", 1.0]]
	elif player._boat:
		var reload: float = 1.0 - Naval._reload_left / Naval.RELOAD
		if player.at_helm:
			rows = [["attack", "Order: fire!", reload if not player.crew.is_empty() else 0.3], ["slot_1", tr("Shot: %s (1, 2, 3)") % tr(Naval.shot), 1.0], ["jump", "Leave the helm", 1.0], ["trim_out", tr("Sail out"), 1.0], ["trim_in", tr("Sail in"), 1.0], ["interact", tr("Leave the boat"), 1.0]]
		else:
			var gun: Dictionary = player._boat.deck.gun_near(player.position)
			rows = [["attack", "Fire the cannon", 0.3 if gun.is_empty() else 1.0 - float(gun.left) / Naval.RELOAD], ["interact", player.deck_prompt(), 1.0]]
			if Naval.in_leap(player):
				rows.append(["jump", "Leap aboard", 1.0])
	else:
		var sw: float = 1.0 - player.shockwave_cooldown_left / maxf(float(player._shockwave.cooldown), 0.01)
		var gun: Dictionary = player.held()
		var strike: Array = ["attack", tr("Strike"), 1.0 if player.stamina >= player.STAMINA_ATTACK else 0.3]
		if gun.get("kind") == "gun":
			strike = ["attack", tr("Fire"), 1.0 - player.reload_left / float(gun.reload)]
		var heavy: Array = ["heavy", tr("Butt strike") if gun.get("kind") == "gun" else tr("Heavy blow"), 1.0 if player.stamina >= float(Combat.cfg().heavy.stamina) else 0.3]
		rows = [strike, heavy, ["block", tr("Guard"), 1.0 - (0.7 if player.stunned_left > 0.0 else 0.0)], ["dodge", tr("Dodge"), 1.0], ["special", tr("Shockwave"), sw]]
		var abilities: Array = Combat.abilities(player.fight.style())
		for i in 2:
			var p: Dictionary = abilities[i]
			var owned: bool = player.fight.ranks_of(p.id) > 0
			rows.append(["ability_%d" % (i + 1), tr(p.name), minf(player.stamina / float(p.cost), 1.0) if owned else 0.0, not owned])
		if player.swimming:
			rows.append(["dive", tr("Dive"), 1.0])
	var x := size.x - 16.0 - 262.0
	var y0 := size.y - 16.0 - SLOTS * 28.0
	for i in SLOTS:
		var y := y0 + i * 28.0
		var used: bool = i < rows.size()
		var a := 1.0 if used else 0.38
		var kr := Rect2(x, y, 46.0, 24.0)
		draw_rect(kr, Color(LEATHER, 0.88 * a))  # (small rows stay plain: stitches crowded the text)
		draw_rect(kr, Color(BRASS, a), false, 2.0)
		var nr := Rect2(x + 52.0, y, 210.0, 24.0)
		draw_rect(nr, Color(LEATHER, 0.8 * a))
		if used:
			var row: Array = rows[i]
			var pressed := Input.is_action_pressed(row[0])
			draw_rect(Rect2(nr.position + Vector2(1, 1), Vector2((nr.size.x - 2.0) * clampf(row[2], 0.0, 1.0), nr.size.y - 2.0)), Color(BRASS, 0.55 if pressed else 0.28))
			_ctext(_body(), kr.get_center() + Vector2(0, 7), key(row[0]), 19, GOLD)
			_text(_body(), nr.position + Vector2(10, 18), str(row[1]), 18, Color(DIM, 0.55) if row.size() > 3 and row[3] else TEXT)
		draw_rect(nr, Color(BRASS, a), false, 1.5)
