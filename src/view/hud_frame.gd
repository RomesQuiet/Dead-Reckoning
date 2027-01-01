extends Control
## The HUD the developer sketched (2026-12-04; quieter since 2026-12-31): soft shadows, thin gold lines, no carving.
##   top left   level in a ring that fills with experience, health bar (glows when low); the ONE quest you follow under it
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
const Asks := preload("res://src/sim/asks.gd")
const DANGER_SEE := 40.0  ## metres: hostile people you can see count towards the island's danger bar

var hud: Control  ## hud.gd: the street you stand on + your ranks
var hp_value := 0  ## what the bar shows (tests read it)
var breath_visible := false
var _trail := 1.0  ## pale "you just lost this" part of the health bar, eases down
var _danger := 0.0
var _t := 0.0
## The marks in the world and the aim (a second one of these, `live`, behind the panels) are painted every frame: painting
## all of it every frame cost 4 ms of processor and 2 of graphics card (2026-12-26). Each panel is one more of these
## (`part`), asked 20 times a second, in turns, what it would show (`_look_at`), and painted only when that is something else.
const REPAINT := 0.05
const PARTS := ["top_left", "banner", "top_right", "mission", "stamina", "hotbar", "helm", "attacks"]
var live := false
var part := ""
var main: Control  ## the one that holds the panels (itself, for that one)
var _parts: Array[Control] = []
var _state := -1  ## paused, on the screen: when that changes every panel is asked at once
var _hostile_left := 0.0
var _hostile := 0
var _words := {}  ## action -> the word for its key (asked anew every second, and when a pad comes or goes)
var _words_left := 0.0
# what a panel shows, worked out by _look_at:
var _seen: Array = []
var _next := 0.0  ## seconds until it is asked again
var _anyway := 0  ## askings until it is painted whatever it shows (a new language, a new font)
var _slow := 0  ## askings until the dear questions are put again
var _spot := ""
var _bounty := 0
var _ranks := ""
var _under_flag := ""
var _raw := ""
var _other := ""
var _head := ""
var _share := -1.0
var _bar_items: Array = []
var _bag_was := 0
var _rows: Array = []
var _keys: Array = []


func _ready() -> void:
	if main == null:
		main = self
		var marks := _another()
		marks.live = true
		marks.show_behind_parent = true
		add_child(marks)
		for k in PARTS.size():
			var p := _another()
			p.part = PARTS[k]
			p._next = REPAINT * k / PARTS.size()  # (not all in one frame)
			p._anyway = 2 + k * 2
			add_child(p)
			p.set_process(false)
			_parts.append(p)
		get_viewport().size_changed.connect(_all_anew)
		Input.joy_connection_changed.connect(_pads_changed)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # (the round picture, drawn small)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS  # (2026-12-16) coins, health and the mission box stay current while a menu or talk is open


func _another() -> Control:
	var c: Control = get_script().new()
	c.main = self
	c.hud = hud
	return c


## The window has another size: letters are cut anew for it.
func _all_anew() -> void:
	_state = -1
	for p in _parts:
		p._anyway = 0


func _pads_changed(_id: int, _on: bool) -> void:
	_words.clear()


func _process(delta: float) -> void:
	if live:
		if is_visible_in_tree():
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
	_hostile_left -= delta / maxf(Engine.time_scale, 1.0)
	if _hostile_left <= 0.0:
		_hostile_left = 0.1
		_hostile = 0
		for e: Node3D in get_tree().get_nodes_in_group("enemy"):  # only what you can see: the information rule
			if not e.knocked_out and e.global_position.distance_to(player.global_position) < DANGER_SEE:
				_hostile += 1
	_danger = move_toward(_danger, clampf(_hostile / 4.0, 0.0, 1.0), delta * 0.5)
	_words_left -= delta / maxf(Engine.time_scale, 1.0)
	if _words_left <= 0.0:
		_words_left = 1.0
		_words.clear()
	var state := (1 if get_tree().paused else 0) + (2 if is_visible_in_tree() else 0)
	var all := state != _state
	_state = state
	if state < 2:
		return  # (hidden behind a menu)
	for p in _parts:
		p._next -= delta
		if all or p._next <= 0.0:
			p._ask(player)


## Does this panel show something else than what is painted?
func _ask(player: Node) -> void:
	if _next <= 0.0:
		_next = maxf(_next + REPAINT, 0.0)
	_anyway -= 1
	_slow -= 1
	var now := _look_at(player)
	if _slow <= 0:
		_slow = 5
	if _anyway <= 0 or now != _seen:
		_seen = now
		if _anyway <= 0:
			_anyway = 20
		queue_redraw()


## All that this panel's picture depends on.
func _look_at(player: Node) -> Array:
	var paused := get_tree().paused
	match part:
		"top_left":
			var hp: int = player.health.current
			var low: bool = hp > 0 and float(hp) / maxf(float(player.health.maximum), 1.0) < 0.3
			var guards: bool = player.guard < 99.0 or player.stunned_left > 0.0 or player.blocking
			return [player.xp, player.points, hp, player.health.maximum, main._trail, main._t if low else 0.0, player.guard if guards else -1.0,
				player.stunned_left > 0.0, key("game_menu")]
		"banner":
			if _slow <= 0:
				_spot = _place(player)
			var h: float = World.clock.hour()
			return [_spot, World.clock.day(), int(h), int(fmod(h, 1.0) * 60.0)]
		"top_right":
			if _slow <= 0:
				_ranks = hud._memberships(player).strip_edges()
				_under_flag = player.flag_key()
			_bounty = 0
			for v: Variant in player.bounty.values():
				_bounty += int(v)
			return [player.coins, _bounty, _ranks, _under_flag, main._danger]
		"mission":
			_ask_mission()
			return [_head, _raw, _share, _other]
	if paused:
		return [false]
	match part:
		"stamina":
			var tired: bool = player.tired_left > 0.0
			var pips: bool = not player._boat and not player.swimming
			return [player.stamina, tired and int(main._t * 12.0) % 2 == 0, player.breath if main.breath_visible else -1.0,
				player.fight.parry_max() if pips else -1, player.fight.parries() if pips else -1]
		"hotbar":
			if player._boat:
				return [false]
			player.held()  # (drops a sold weapon from your hand before we draw)
			var bag_is: int = player.bag.hash()
			if bag_is != _bag_was or _bar_items.is_empty():
				_bag_was = bag_is
				_bar_items = player.hotbar()
			return [bag_is, player.weapon, maxf(player.reload_left, 0.0)]
		"helm":
			return [Engine.get_process_frames()] if player._boat and player.at_helm else [false]  # (nothing about it stands still)
		"attacks":
			_rows = _attack_rows(player)
			_keys = _rows.map(func(r: Array) -> Array: return [key(r[0]), Input.is_action_pressed(r[0])])
			return [_rows, _keys]
	return []


## The key (or pad button) of an action, for prompts and the attack list: "E", "T"... or the pad's face button.
func key(action: String) -> String:
	var known: Dictionary = main._words if main != null else _words
	if not known.has(action):
		known[action] = _key_word(action)
	return known[action]


const PAD := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down", JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right"}


func _key_name(e: InputEventKey, say_key: bool) -> String:
	var k := OS.get_keycode_string(e.physical_keycode if e.physical_keycode != 0 else e.keycode).replace("Escape", "Esc").replace("Quoteleft", "`")
	return tr("key %s") % k if say_key else k


func _key_word(action: String) -> String:
	if not Input.get_connected_joypads().is_empty():
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton:
				return PAD.get(e.button_index, "•")
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadMotion:
				return "LT" if e.axis == JOY_AXIS_TRIGGER_LEFT else "RT"
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:  # (not on the pad: say that it is a key)
				return _key_name(e, true)
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return _key_name(e, false)
	for e in InputMap.action_get_events(action):
		if e is InputEventMouseButton:
			return {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB"}.get(e.button_index, "?")
	return "?"


# ---------------------------------------------------------------- drawing helpers

static var _round: Texture2D


## A filled circle as one picture: draw_circle makes a new shape for the graphics card at every call, pictures are drawn together
## (2026-12-27: with that the HUD was a fifth of a frame).
func _dot(c: Vector2, r: float, color: Color) -> void:
	if _round == null:
		var im := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				im.set_pixel(x, y, Color(1, 1, 1, clampf(63.0 - Vector2(x - 63.5, y - 63.5).length(), 0.0, 1.0)))
		im.generate_mipmaps()
		_round = ImageTexture.create_from_image(im)
	var w := r * 64.0 / 62.5
	draw_texture_rect(_round, Rect2(c - Vector2(w, w), Vector2(w, w) * 2.0), false, color)


func _title() -> Font:
	return get_theme_font("font", "Title")


func _body() -> Font:
	return get_theme_default_font()


## Text with a dark outline (readable over the 3D world). align + width: CENTER/RIGHT need a box width.
func _text(font: Font, pos: Vector2, s: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	size = maxi(size, 16)  # (2026-12-16) nothing smaller: 13-15 px labels were unreadable over a bright sky
	_halo(font, pos, s, size, color.a, align, width)
	draw_string(font, pos, s, align, width, size, color)


func _halo(font: Font, pos: Vector2, s: String, size: int, alpha: float, align: int, width: float) -> void:
	draw_string_outline(font, pos, s, align, width, size, 5, Color(0.03, 0.01, 0.0, 0.8 * alpha))


func _ctext(font: Font, center: Vector2, s: String, size: int, color: Color, width: float = 300.0) -> void:
	_text(font, Vector2(center.x - width / 2.0, center.y), s, size, color, HORIZONTAL_ALIGNMENT_CENTER, width)


## A soft shadow for text to stand on, without a box: full on one side (-1 left, 1 right) or in the middle (0), gone at the other.
func _veil(r: Rect2, side: int = 0, alpha: float = 0.62) -> void:
	if _soft == null:
		var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var p := Vector2(absf(x - 31.5), absf(y - 31.5)) / 31.5
				im.set_pixel(x, y, Color(1, 1, 1, smoothstep(1.0, 0.25, p.x) * smoothstep(1.0, 0.45, p.y)))
		_soft = ImageTexture.create_from_image(im)
	var big := r.grow_individual(0, 16, 0, 16)
	if side < 0:  # the middle of the shadow lies on the edge of the screen
		big = Rect2(big.position.x - r.size.x, big.position.y, r.size.x * 2.0, big.size.y)
	elif side > 0:
		big = Rect2(big.position.x, big.position.y, r.size.x * 2.0, big.size.y)
	draw_texture_rect(_soft, big, false, Color(LEATHER, alpha))


static var _soft: Texture2D


func _shade_x(x0: float, x1: float, y0: float, y1: float, left: Color, right: Color) -> void:
	draw_primitive(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), PackedColorArray([left, right, right, left]), PackedVector2Array())


## A thin bar: a pale trough that thins out, the fill brighter toward its end. `main_one` = with a stud at the end of the fill.
func _bar(r: Rect2, frac: float, fill: Color, main_one: bool = false, stripes: bool = false) -> void:
	_shade_x(r.position.x, r.end.x, r.position.y, r.end.y, Color(LEATHER, 0.75), Color(LEATHER, 0.45))
	var f := Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y))
	if f.size.x >= 1.0:
		_shade_x(f.position.x, f.end.x, f.position.y, f.end.y, fill.darkened(0.35), fill)
		if main_one and frac < 0.995:
			draw_rect(Rect2(f.end.x - 1.5, f.position.y - 2.0, 3.0, f.size.y + 4.0), fill.lightened(0.55))
	if stripes:  # stamina: a tick at every tenth
		for k in range(1, 10):
			var x := r.position.x + r.size.x * k / 10.0
			draw_rect(Rect2(x, r.position.y, 1.0, r.size.y), Color(LEATHER, 0.7))
	draw_rect(Rect2(r.position.x, r.end.y, r.size.x, 1.0), Color(GOLD, 0.35))


## A rectangle shaded from `top` to `bottom`.
func _shade(x0: float, x1: float, y0: float, y1: float, top: Color, bottom: Color) -> void:
	draw_primitive(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), PackedColorArray([top, top, bottom, bottom]), PackedVector2Array())


## A dark round field in a thin ring; `share` >= 0 = the ring fills that far.
func _disc(c: Vector2, r: float, share := -1.0) -> void:
	_dot(c, r, Color(LEATHER, 0.62))
	draw_arc(c, r, 0.0, TAU, 48, Color(GOLD, 0.3 if share >= 0.0 else 0.55), 1.5, true)
	if share > 0.0:
		draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * clampf(share, 0.0, 1.0), 48, GOLD, 3.0, true)


func _n(i: int) -> String:  # 12345 -> "12,345"
	var s := str(absi(i))
	var out := ""
	for k in s.length():
		if k > 0 and (s.length() - k) % 3 == 0:
			out += ","
		out += s[k]
	return ("-" if i < 0 else "") + out


# ---------------------------------------------------------------- the HUD

## The middle of the screen: a dot; with a gun out, the ring the ball leaves in (gunplay.gd): red over somebody, filling as you load.
func _aim(player: Node) -> void:
	var c := size / 2.0
	var g: Dictionary = player.gunplay.gun()
	_dot(c, 3.6, Color(0, 0, 0, 0.6))
	_dot(c, 2.2, GOLD)
	if g.is_empty() or player._boat != null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var r := maxf(tan(deg_to_rad(player.gunplay.spread())) / tan(deg_to_rad(cam.fov) / 2.0) * size.y / 2.0, 7.0)
	var on: bool = player.gunplay.on_target()
	var hue := Color("#e2503a") if on else Color(TEXT, 0.9)
	if player.reload_left > 0.0:
		draw_arc(c, r, 0.0, TAU, 40, Color(TEXT, 0.25), 2.0, true)
		draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - clampf(player.reload_left / float(g.reload), 0.0, 1.0)), 40, GOLD, 2.5, true)
		return
	for k in 4:
		var a := k * PI / 2.0 + PI / 4.0
		draw_arc(c, r, a - 0.5, a + 0.5, 10, Color(0, 0, 0, 0.45), 4.5, true)
		draw_arc(c, r, a - 0.5, a + 0.5, 10, hue, 2.0, true)


func _draw() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or hud == null:
		return
	var paused := get_tree().paused
	if live:
		_markers(player)
		_compass(player)
		if not paused:
			_lock_mark(player)
		if not paused:
			_aim(player)
		return
	if _seen.is_empty():
		return
	match part:
		"top_left": _top_left(player)
		"banner": _banner(player)
		"top_right": _top_right(player)
		"mission":
			if not paused:  # (the talk box has the screen: nothing peeks out behind it)
				_mission()
	if paused:
		return
	match part:
		"stamina": _stamina(player)
		"hotbar":
			if not player._boat:
				_hotbar(player)
		"helm":
			if player._boat and player.at_helm:
				_helm(player._boat)
		"attacks": _attack_list()


func _top_left(player: Node) -> void:
	var cc := Vector2(52, 54)
	_veil(Rect2(0, -90, 450, 210), -1, 0.4)
	var prog := Progression.progress(player.xp)
	_disc(cc, 27.0, float(prog.x) / maxf(float(prog.y), 1.0))  # (the ring is your way to the next level)
	_ctext(_title(), cc + Vector2(0, 9), str(Progression.level_for(player.xp)), 26, GOLD)
	var maxhp := maxf(float(player.health.maximum), 1.0)
	var frac := float(player.health.current) / maxhp
	var hp := Rect2(96, 42, 270, 9)
	var low: bool = frac < 0.3 and player.health.current > 0
	if low:  # shines when low
		var pulse := 0.5 + 0.5 * sin(main._t * 6.0)
		draw_rect(hp.grow(3.0), Color(1.0, 0.25, 0.2, 0.18 + 0.4 * pulse), false, 3.0)
	_bar(hp, main._trail, Color(1.0, 0.85, 0.7, 0.55))
	_bar(hp, frac, Color(1.0, 0.42, 0.32) if low else Color(0.78, 0.22, 0.18), true)
	_text(_body(), Vector2(96, 35), "%d / %d" % [player.health.current, player.health.maximum], 17, TEXT)
	if player.guard < 99.0 or player.stunned_left > 0.0 or player.blocking:
		_bar(Rect2(96, 58, 200, 5), player.guard / 100.0, Color(0.9, 0.5, 0.5) if player.stunned_left > 0.0 else Color(0.45, 0.6, 0.85))
	_text(_body(), Vector2(96, 82), "%s  %s" % [key("game_menu"), tr("Map, quests, bag")] + ("     +%d  %s" % [player.points, tr("points to spend")] if player.points > 0 else ""), 16, GOLD if player.points > 0 else DIM)


## Where you are and when, over the compass.
func _banner(_player: Node) -> void:
	var cx := size.x / 2.0
	_ctext(_title(), Vector2(cx, 28), _spot.to_upper(), 20, GOLD, 600.0)
	var day: int = World.clock.day()
	var h: float = World.clock.hour()
	_ctext(_body(), Vector2(cx, 51), "%s %d  ·  %s %d  ·  %02d:%02d" % [tr("Day"), (day - 1) % 365 + 1, tr("Year"), (day - 1) / 365 + 1, int(h), int(fmod(h, 1.0) * 60.0)], 17, TEXT)


const COMPASS := 210.0  ## half its width
const WINDS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]


## A ribbon of the horizon: which way you look, and where your missions and flags lie on it.
func _compass(player: Node3D) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ahead := -cam.global_basis.z
	var look := atan2(ahead.x, -ahead.z)  # 0 = north (the map draws north up, -z)
	var y := 74.0
	var cx := size.x / 2.0
	var px := COMPASS / 1.15  # pixels a radian
	_veil(Rect2(cx - 360.0, 0.0, 720.0, 98.0), 0, 0.6)
	draw_line(Vector2(cx - COMPASS, y + 9.0), Vector2(cx + COMPASS, y + 9.0), Color(BRASS, 0.7), 1.0)
	for k in 24:
		var off := wrapf(k * TAU / 24.0 - look, -PI, PI) * px
		var a := clampf(1.6 * (1.0 - absf(off) / COMPASS), 0.0, 1.0)
		if a <= 0.0:
			continue
		if k % 3 != 0:
			draw_line(Vector2(cx + off, y + 2.0), Vector2(cx + off, y + 9.0), Color(BRASS, a * 0.9), 1.0)
	var font := _title()
	for turn in 4:  # the letters, those of one picture together: big shadows, big letters, small shadows, small letters
		var small := turn / 2
		for k in range(small, 8, 2):
			var off := wrapf(k * TAU / 8.0 - look, -PI, PI) * px
			var a := clampf(1.6 * (1.0 - absf(off) / COMPASS), 0.0, 1.0)
			if a <= 0.0:
				continue
			var at := Vector2(cx + off - 30.0, y + 5.0)
			if turn % 2 == 0:
				_halo(font, at, WINDS[k], 16 if small else 20, a, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
			else:
				draw_string(font, at, WINDS[k], HORIZONTAL_ALIGNMENT_CENTER, 60.0, 16 if small else 20, Color(DIM if small else GOLD, a))
	for m: Dictionary in Quests.markers():
		if float(m.get("radius", 0.0)) > 0.0:
			_bearing_area(player, m.pos, float(m.radius), look, cx, y, px)
		else:
			_bearing(player, m.pos, look, cx, y, px, GOLD)
	for i in player.marks.size():
		_bearing(player, Vector3(player.marks[i][0], 0.0, player.marks[i][1]), look, cx, y, px, GOLD if i == player.waypoint else TEXT)
	draw_primitive(PackedVector2Array([Vector2(cx, y + 11.0), Vector2(cx - 5.0, y + 19.0), Vector2(cx + 5.0, y + 19.0), Vector2(cx + 5.0, y + 19.0)]), PackedColorArray([GOLD]), PackedVector2Array())


## An area to search: as wide on the ribbon as it lies before you (the whole ribbon once you are in it).
func _bearing_area(player: Node3D, at: Vector3, wide: float, look: float, cx: float, y: float, px: float) -> void:
	var to := at - player.global_position
	var far := Vector2(to.x, to.z).length()
	var half := COMPASS if far <= wide else asin(wide / far) * px
	var off := 0.0 if far <= wide else wrapf(atan2(to.x, -to.z) - look, -PI, PI) * px
	var from := clampf(off - half, -COMPASS, COMPASS)
	var till := clampf(off + half, -COMPASS, COMPASS)
	if till - from < 8.0:
		from = clampf(from - 4.0, -COMPASS, COMPASS - 8.0)
		till = from + 8.0
	draw_rect(Rect2(cx + from, y + 7.0, till - from, 4.0), Color(GOLD, 0.85))


func _bearing(player: Node3D, at: Vector3, look: float, cx: float, y: float, px: float, color: Color) -> void:
	var to := at - player.global_position
	var off := clampf(wrapf(atan2(to.x, -to.z) - look, -PI, PI) * px, -COMPASS, COMPASS)
	UiTheme.diamond(self, Vector2(cx + off, y + 9.0), 6.0, color, LEATHER)


## The one you have your eyes on: four gold strokes round them, closing in.
func _lock_mark(player: Node3D) -> void:
	if not is_instance_valid(player.get("lock")) or player.lock == null:
		return
	var cam := get_viewport().get_camera_3d()
	var at: Vector3 = player.lock.global_position + Vector3.UP * 1.1
	if cam == null or cam.is_position_behind(at):
		return
	var p := cam.unproject_position(at)
	var far := clampf(260.0 / maxf(cam.global_position.distance_to(at), 1.0), 26.0, 70.0) + sin(Time.get_ticks_msec() * 0.006) * 2.0
	for k in 4:
		var a := PI / 4.0 + k * PI / 2.0
		draw_arc(p, far, a - 0.24, a + 0.24, 8, Color(0, 0, 0, 0.5), 4.5, true)
		draw_arc(p, far, a - 0.24, a + 0.24, 8, GOLD, 2.5, true)


## Where you are: the street you stand on, else an island you've been to, else the sea.
func _place(player: Node) -> String:
	if hud._where != "":
		return hud._where
	var map := get_tree().get_first_node_in_group("map_screen")
	if map != null:
		var id: String = Atlas.place_at(map.places, Vector2(player.global_position.x, player.global_position.z))
		var gen := get_tree().get_first_node_in_group("world_gen")
		var view: Node = gen.get_node_or_null("Places") if gen else null
		if view and id != "":  # a landmark you have found and stand at
			var spot: Dictionary = view.near(player.global_position)
			if not spot.is_empty() and spot.id in player.places:
				return tr(spot.name)
		if id != "" and id in World.visited:
			return Atlas.by_id(map.places, id).name
		if id == "":
			return tr("Open sea")
	return tr("Unknown shore")


func _top_right(player: Node) -> void:
	var cc := Vector2(size.x - 52.0, 54.0)
	_veil(Rect2(size.x - 340.0, -90, 340, 210), 1, 0.4)
	_disc(cc, 27.0)
	_flag(cc)
	var x := cc.x - 44.0  # right edge of the text column
	var w := 260.0
	_text(_title(), Vector2(x - w, 42), _n(player.coins), 23, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
	var y := 64.0
	if _bounty > 0:
		_text(_body(), Vector2(x - w, y), "%s %s" % [tr("Bounty"), _n(_bounty)], 17, Color(1.0, 0.55, 0.45), HORIZONTAL_ALIGNMENT_RIGHT, w)
		y += 20.0
	if _ranks != "":
		_text(_body(), Vector2(x - w, y), _ranks, 16, DIM, HORIZONTAL_ALIGNMENT_RIGHT, w)
	if main._danger > 0.02:  # how many who mean you harm are in sight: only when somebody does
		draw_arc(cc, 32.0, -PI / 2.0, -PI / 2.0 + TAU * main._danger, 40, Color(0.92, 0.3, 0.22), 3.0, true)


## The flag you sail under (yours, your crew's, your faction's), else a plain white pennant.
func _flag(cc: Vector2) -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	draw_line(cc + Vector2(-15, 18), cc + Vector2(-15, -19), BRASS, 2.5)
	if gen != null and _under_flag != "":
		var r := Rect2(cc + Vector2(-13, -17), Vector2(31, 21))
		draw_texture_rect(gen.flag_texture(_under_flag), r, false)
		draw_rect(r, Color(GOLD, 0.8), false, 1.5)
		return
	var pts := PackedVector2Array([cc + Vector2(-13, -18), cc + Vector2(16, -10), cc + Vector2(-13, -2)])
	draw_colored_polygon(pts, Color("#e8dfc6"))
	pts.append(pts[0])
	draw_polyline(pts, Color(GOLD, 0.8), 1.5)


## The ONE quest you follow (Errands.log, chosen in the menu): its name and the next step. Nothing followed = nothing here.
var _since := 0.0  ## when it last changed: it lights up for a moment


func _ask_mission() -> void:
	if _slow > 0 and _share < 0.0:
		return  # (four times a second; every time while a bar is filling)
	var q: Dictionary = Errands.log.tracked()
	var before := _head + _raw
	_head = str(q.get("title", ""))
	_raw = str(q.get("goal", ""))
	_other = str(q.get("left", ""))
	_share = float(q.get("share", -1.0))
	if _head + _raw != before:
		_since = main._t


func _mission() -> void:
	if _head == "" and _raw == "":
		return
	var font := _body()
	var width := 330.0
	var h: float = font.get_multiline_string_size(_raw, HORIZONTAL_ALIGNMENT_LEFT, width, 18).y
	var two: float = minf(_title().get_multiline_string_size(_head, HORIZONTAL_ALIGNMENT_LEFT, width, 20, 2).y, _title().get_height(20) * 2.0)
	var more: float = maxf(two - _title().get_height(20), 0.0)  # (a long title takes a second line)
	h += more
	var r := Rect2(0, 118, width + 40.0, h + 44.0)
	_veil(Rect2(0, r.position.y, r.end.x + 90.0, r.size.y), -1, 0.42)
	draw_rect(Rect2(24, r.position.y + 8.0, 2.0, h + 34.0), GOLD)
	draw_multiline_string_outline(_title(), Vector2(38, r.position.y + 24), _head, HORIZONTAL_ALIGNMENT_LEFT, width, 20, 2, 4, Color(0, 0, 0, 0.75))
	draw_multiline_string(_title(), Vector2(38, r.position.y + 24), _head, HORIZONTAL_ALIGNMENT_LEFT, width, 20, 2, GOLD)
	draw_multiline_string_outline(font, Vector2(38, r.position.y + 47 + more), _raw, HORIZONTAL_ALIGNMENT_LEFT, width, 18, -1, 4, Color(0, 0, 0, 0.75))
	draw_multiline_string(font, Vector2(38, r.position.y + 47 + more), _raw, HORIZONTAL_ALIGNMENT_LEFT, width, 18, -1, TEXT)
	if _other != "":
		_text(font, Vector2(38, r.position.y + 47 + h + 2.0), tr("%s left") % _other, 16, DIM)
	if _share >= 0.0:  # how long you have kept it up
		_bar(Rect2(38, r.end.y + 6.0, width, 5), _share, GOLD)


## Floating marks in the world: where a mission points, and things you can use close by (bed, chest, sign...).
func _markers(player: Node3D) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for m: Dictionary in Quests.markers():
		var wide := float(m.get("radius", 0.0))
		if wide <= 0.0:
			_marker(cam, player, m.pos + Vector3(0, 3.2, 0), str(m.name), true)
			continue
		var out := Vector2(player.global_position.x - m.pos.x, player.global_position.z - m.pos.z)
		if out.length() > wide:  # somewhere in there: the mark stands at the near edge, and once you are in you look for them yourself
			out = out.normalized() * wide
			_marker(cam, player, m.pos + Vector3(out.x, 3.2, out.y), tr("Look for %s") % str(m.name), true)
	var gen := get_tree().get_first_node_in_group("world_gen")
	for i in player.marks.size():  # your flags on the map: the waypoint is followed off screen too
		var at := Vector3(player.marks[i][0], 0.0, player.marks[i][1])
		if gen and gen.terrain:
			at.y = maxf(gen.terrain.terrain.height_fast(at.x, at.z), 0.0)
		var main_one: bool = i == player.waypoint
		_marker(cam, player, at + Vector3(0, 3.2, 0), tr("Waypoint") if main_one else tr("Flag %d") % (i + 1), main_one)
	_givers(cam, player)
	for one: Variant in _things:
		if not is_instance_valid(one) or not one.is_inside_tree():
			continue
		var n: Node3D = one
		var d := Vector2(n.global_position.x - player.global_position.x, n.global_position.z - player.global_position.z).length()
		if d < 10.0 and absf(n.global_position.y - player.global_position.y) < 2.5:
			_marker(cam, player, n.global_position + Vector3(0, 1.0, 0), tr(str(n.get_meta("kind", "")).capitalize()), false)


var _has_work := {}  ## person id -> [day, true if Asks.problem found them one] (asked once a day, one person a frame)
const GIVER_RANGE := 25.0
var _about: Array = []
var _about_next := 0
var _things: Array = []  ## what you can use about you
var _workers: Array = []  ## those of _about who have work
var _work_next := 0


## (2026-12-16, developer: "enhance the quest system") A gold "!" over whoever has work for you, as in most open-world
## games: someone with a real problem (src/sim/asks.gd), a trader (cargo, contracts), a notice board (jobs, bounties).
## Information rule: a person's "!" only over people you have met (they tell you their troubles); traders and boards
## show what they are to anyone.
func _givers(cam: Camera3D, player: Node3D) -> void:
	if Engine.get_process_frames() >= _work_next:  # (who has work: a dozen times a second; where they stand: every frame)
		_work_next = Engine.get_process_frames() + 6
		_look_for_work(player)
	for one: Variant in _workers:
		if not is_instance_valid(one) or not one.is_inside_tree():
			continue
		var n: Node3D = one
		if n.knocked_out or n.global_position.distance_squared_to(player.global_position) > GIVER_RANGE * GIVER_RANGE or not n.is_visible_in_tree() or cam.is_position_behind(n.global_position):
			continue
		_bang(cam.unproject_position(n.global_position + Vector3(0, 2.45, 0)))
	for one: Variant in _things:
		if not is_instance_valid(one) or not one.is_inside_tree():
			continue
		var b: Node3D = one
		if b.get_meta("kind", "") == "notice" and not cam.is_position_behind(b.global_position):
			_bang(cam.unproject_position(b.global_position + Vector3(0, 2.6, 0)))


func _look_for_work(player: Node3D) -> void:
	_things = Errands.interactables_near(player.global_position, GIVER_RANGE)
	_workers = []
	var day: int = World.clock.day()
	var asked := false
	if Engine.get_process_frames() >= _about_next:  # (who is about at all: asked now and then, not of a whole world of people every frame)
		_about_next = Engine.get_process_frames() + 20
		_about = get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.global_position.distance_squared_to(player.global_position) < (GIVER_RANGE + 8.0) * (GIVER_RANGE + 8.0))
	for one: Variant in _about:
		if not is_instance_valid(one) or not one.is_inside_tree():
			continue
		var n: Node3D = one
		if n.knocked_out or not n.is_visible_in_tree() or n.global_position.distance_squared_to(player.global_position) > GIVER_RANGE * GIVER_RANGE:
			continue
		var work: bool = n.role == "trader" or int(n.get_meta("story_hail", -1)) == day  # (they called out to you)
		if player.asks.has(n.id):
			_has_work.erase(n.id)  # (asked anew once that is done)
		if not work and n.has_method("met") and n.met() and not player.asks.has(n.id) and n.can_talk():  # (information rule: only people you have met)
			var c: Array = _has_work.get(n.id, [-1, false])
			if int(c[0]) != day and not asked:  # (one new person a time: each answer reads the island's folk)
				asked = true
				var region: Dictionary = get_tree().get_first_node_in_group("world_gen").region_of(n) if get_tree().get_first_node_in_group("world_gen") else {}
				c = [day, not Asks.problem(n, Errands._folk(n), region, day).is_empty() or Errands.stories.calls(n)]
				_has_work[n.id] = c
			work = bool(c[1])
		if work:
			_workers.append(n)


func _bang(p: Vector2) -> void:
	_dot(p, 11.5, Color(0, 0, 0, 0.55))
	_dot(p, 10.5, GOLD)
	_dot(p, 8.5, LEATHER)
	_text(_title(), p + Vector2(-4.5, 7.0), "!", 20, GOLD)


func _marker(cam: Camera3D, player: Node3D, pos: Vector3, label: String, mission: bool) -> void:
	var behind := cam.is_position_behind(pos)
	var p := cam.unproject_position(pos)
	var inside := Rect2(Vector2(24, 24), size - Vector2(48, 48)).has_point(p) and not behind
	if not inside:
		if mission:
			_edge_arrow(player, pos, p, behind, label)
		return
	UiTheme.diamond(self, p, 9.0 if mission else 5.0, GOLD if mission else Color(GOLD, 0.75), LEATHER)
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
	draw_polyline(tri, LEATHER, 1.5)
	var inward := e - dir * 34.0
	_ctext(_title(), inward + Vector2(0, -4), label, 18, GOLD)
	_ctext(_body(), inward + Vector2(0, 14), _far(player.global_position.distance_to(pos)), 15, TEXT)


# ---------------------------------------------------------------- bottom

func _stamina(player: Node) -> void:
	var cx := size.x / 2.0
	var by := size.y
	# Stamina (attacks cost it): a rope of slanted ticks.
	var tired: bool = player.tired_left > 0.0
	var frac: float = player.stamina / player.STAMINA_MAX
	var sr := Rect2(cx - 150.0, by - 96.0, 300.0, 5.0)
	_bar(sr, frac, Color(0.95, 0.35, 0.25) if tired and int(main._t * 12.0) % 2 == 0 else Color("#c9943f"), true, true)
	if player.stamina <= 0.0:
		_ctext(_body(), Vector2(cx, sr.position.y - 9.0), tr("worn out!"), 16, DIM)
	# Breath: only under water.
	if main.breath_visible:
		var br := Rect2(cx - 110.0, by - 124.0, 220.0, 9.0)
		_bar(br, player.breath, Color(0.45, 0.85, 0.95))
		_text(_body(), Vector2(br.position.x, br.position.y - 4.0), tr("Breath") + (" (" + tr("drowning!") + ")" if player.breath <= 0.0 else ""), 14, DIM)
	if not player._boat and not player.swimming:
		_fight_pips(player, sr)


## ADR-008, over the stamina rope on the right: your parries as diamonds.
func _fight_pips(player: Node, sr: Rect2) -> void:
	var y := sr.position.y - 17.0
	for i in player.fight.parry_max():
		UiTheme.diamond(self, Vector2(sr.end.x - 8.0 - i * 18.0, y + 3.0), 7.0, Color("#7fc4ff") if i < player.fight.parries() else Color(LEATHER, 0.9), BRASS)


## The weapon slots, like Fortnite: number key, picture, name; the one in your hand is raised and gold.
func _hotbar(player: Node) -> void:
	var bar := _bar_items
	var items: Dictionary = Errands.items.items
	var w := 62.0
	var x: float = size.x / 2.0 - (w + 6.0) * player.SLOTS / 2.0 + 3.0
	var first: int = player.bar_from(bar)
	if first > 0:
		_text(_body(), Vector2(x - 26.0, size.y - 36.0), "+%d" % first, 15, GOLD)
	if bar.size() > first + player.SLOTS:
		_text(_body(), Vector2(x + player.SLOTS * (w + 6.0) + 2.0, size.y - 36.0), "+%d" % (bar.size() - first - player.SLOTS), 15, GOLD)
	bar = bar.slice(first)
	for i in player.SLOTS:
		var used: bool = i < bar.size()
		var id: String = bar[i] if used else ""
		var on: bool = used and id == player.weapon
		var r := Rect2(x + i * (w + 6.0), size.y - (80.0 if on else 72.0), w, 68.0 if on else 60.0)
		if used:
			var body := r.grow(-2.0)
			_shade(body.position.x, body.end.x, body.position.y, body.end.y, Color(LEATHER, 0.35), Color(GOLD, 0.30) if on else Color(LEATHER, 0.72))
			draw_rect(Rect2(body.position.x, body.end.y - (2.0 if on else 1.0), body.size.x, 2.0 if on else 1.0), GOLD if on else Color(GOLD, 0.35))
		else:
			draw_rect(Rect2(r.position.x + 2.0, r.end.y - 3.0, r.size.x - 4.0, 1.0), Color(GOLD, 0.16))
		_text(_body(), r.position + Vector2(8, 19), str(i + 1), 14, GOLD if used else Color(DIM, 0.5))
		if not used:
			continue
		var it: Dictionary = items.get(id, {})
		picture(self, r.get_center() + Vector2(0, -4), str(it.get("look", "fist")), GOLD if on else TEXT)
		_ctext(_body(), Vector2(r.get_center().x, r.end.y - 7.0), tr(str(it.get("name", "Fists"))).get_slice(" ", tr(str(it.get("name", "Fists"))).get_slice_count(" ") - 1).capitalize(), 13, TEXT)
		if it.get("kind") == "thrown":
			_text(_body(), Vector2(r.position.x, r.position.y + 19), str(int(player.bag.get(id, 0))), 15, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, w - 8.0)
		if it.get("kind") == "gun":
			_text(_body(), Vector2(r.position.x, r.position.y + 19), str(int(player.bag.get("shot", 0))), 15, GOLD if player.bag.get("shot", 0) > 0 else Color(1.0, 0.45, 0.35), HORIZONTAL_ALIGNMENT_RIGHT, w - 8.0)
			if player.reload_left > 0.0:
				draw_rect(Rect2(r.position.x + 3.0, r.end.y - 4.0, (w - 6.0) * (1.0 - player.reload_left / float(it.reload)), 3.0), GOLD)


## Little pictures of the things you carry, in lines (the bag draws them too).
static func picture(on: CanvasItem, c: Vector2, look: String, color: Color) -> void:
	match look:
		"knife":
			on.draw_line(c + Vector2(-9, 9), c + Vector2(-3, 3), color, 5.0)
			on.draw_line(c + Vector2(-3, 3), c + Vector2(10, -10), color, 3.0)
		"club":
			on.draw_line(c + Vector2(-12, 12), c + Vector2(2, -2), color, 3.0)
			on.draw_line(c + Vector2(2, -2), c + Vector2(11, -11), color, 8.0)
		"cutlass", "sabre":
			var far := 15.0 if look == "sabre" else 12.0
			on.draw_line(c + Vector2(-13, 13), c + Vector2(-7, 7), color, 4.0)
			on.draw_line(c + Vector2(-12, 2), c + Vector2(-2, 12), color, 3.0)
			on.draw_polyline(PackedVector2Array([c + Vector2(-6, 6), c + Vector2(4, -6), c + Vector2(far, -far)]), color, 4.0 if look == "cutlass" else 2.5)
		"dirk", "throwing_knife":
			on.draw_line(c + Vector2(-9, 9), c + Vector2(-4, 4), color, 4.0)
			on.draw_line(c + Vector2(-8, 1), c + Vector2(-1, 8), color, 2.0)
			on.draw_line(c + Vector2(-4, 4), c + Vector2(12, -12), color, 2.5)
		"rapier", "estoc", "broadsword":
			on.draw_line(c + Vector2(-14, 14), c + Vector2(-8, 8), color, 4.0)
			on.draw_line(c + Vector2(-13, 3), c + Vector2(-3, 13), color, 2.5)
			on.draw_line(c + Vector2(-8, 8), c + Vector2(15, -15), color, 4.5 if look == "broadsword" else 1.8)
		"pike", "harpoon", "boathook", "halberd":
			on.draw_line(c + Vector2(-15, 15), c + Vector2(10, -10), color, 2.0)
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(15, -15), c + Vector2(6, -11), c + Vector2(11, -6)]), color)
			if look == "halberd":
				on.draw_colored_polygon(PackedVector2Array([c + Vector2(3, -3), c + Vector2(0, -13), c + Vector2(8, -8)]), color)
			elif look != "pike":
				on.draw_arc(c + Vector2(4, -10), 5.0, 0.6, 3.4, 8, color, 2.0)
		"axe", "hammer":
			on.draw_line(c + Vector2(-11, 12), c + Vector2(6, -8), color, 3.0)
			if look == "axe":
				on.draw_colored_polygon(PackedVector2Array([c + Vector2(3, -8), c + Vector2(9, -14), c + Vector2(16, -7), c + Vector2(13, 3), c + Vector2(7, -3)]), color)
			else:
				on.draw_line(c + Vector2(-1, -13), c + Vector2(12, -3), color, 7.0)
		"warhammer", "pin":
			on.draw_line(c + Vector2(-12, 12), c + Vector2(6, -6), color, 3.0 if look == "warhammer" else 6.0)
			if look == "warhammer":
				on.draw_line(c + Vector2(-1, -11), c + Vector2(11, 1), color, 8.0)
		"musket", "carbine", "blunderbuss", "dragon":
			var long := 17.0 if look == "musket" else 13.0
			on.draw_line(c + Vector2(-16, 6), c + Vector2(-6, 0), color, 6.0)
			on.draw_line(c + Vector2(-7, 0), c + Vector2(long, -7), color, 2.5)
			if look in ["blunderbuss", "dragon"]:
				on.draw_line(c + Vector2(long - 3, -11), c + Vector2(long + 1, -2), color, 3.0)
		"double_pistol":
			on.draw_line(c + Vector2(-8, -5), c + Vector2(15, -5), color, 3.0)
			on.draw_line(c + Vector2(-8, -1), c + Vector2(15, -1), color, 3.0)
			on.draw_line(c + Vector2(-6, -2), c + Vector2(-12, 10), color, 6.0)
		"grenade":
			on.draw_circle(c + Vector2(-1, 3), 9.0, color)
			on.draw_line(c + Vector2(4, -5), c + Vector2(9, -12), color, 2.0)
		"pistol":
			on.draw_line(c + Vector2(-8, -3), c + Vector2(15, -3), color, 5.0)
			on.draw_line(c + Vector2(-6, -2), c + Vector2(-12, 10), color, 7.0)
			on.draw_arc(c + Vector2(-1, 1), 4.0, 0.0, PI, 8, color, 1.5)
		"food":  # a loaf
			on.draw_circle(c + Vector2(-5, 2), 8.0, color)
			on.draw_circle(c + Vector2(5, 2), 8.0, color)
			for k in 3:
				on.draw_line(c + Vector2(-8 + k * 7.0, -3), c + Vector2(-5 + k * 7.0, 5), Color(LEATHER, 0.9), 2.0)
		"medicine":  # a roll of linen with a cross
			on.draw_rect(Rect2(c + Vector2(-10, -9), Vector2(20, 18)), color)
			on.draw_line(c + Vector2(0, -6), c + Vector2(0, 6), Color("#8a1f22"), 4.0)
			on.draw_line(c + Vector2(-6, 0), c + Vector2(6, 0), Color("#8a1f22"), 4.0)
		"parcel":  # tied with string
			on.draw_rect(Rect2(c + Vector2(-11, -8), Vector2(22, 17)), color)
			on.draw_line(c + Vector2(0, -8), c + Vector2(0, 9), Color(LEATHER, 0.9), 2.0)
			on.draw_line(c + Vector2(-11, 0), c + Vector2(11, 0), Color(LEATHER, 0.9), 2.0)
		"material":  # boards, one on the other
			for k in 3:
				on.draw_rect(Rect2(c + Vector2(-13 + k * 2, -9 + k * 7), Vector2(24, 5)), color)
		"ammo":  # three balls
			for at: Vector2 in [Vector2(-6, 5), Vector2(6, 5), Vector2(0, -5)]:
				on.draw_circle(c + at, 5.5, color)
		"fist":
			picture(on, c, "-", color)
		_:  # a fist
			on.draw_rect(Rect2(c + Vector2(-9, -6), Vector2(18, 13)), color)
			for k in 3:
				on.draw_line(c + Vector2(-4.5 + k * 4.5, -6), c + Vector2(-4.5 + k * 4.5, 0), Color(LEATHER, 0.9), 1.5)


## Eight rows: the key and the name of the attack on it (the empty ones are for powers you make or learn).
func _attack_rows(player: Node) -> Array:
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
			rows = [["attack", "Order: fire!", reload if player.hands() > 0 else 0.3], ["slot_1", tr("Shot: %s, %d left (1, 2, 3)") % [tr(Naval.shot), player._boat.shot], 1.0 if player._boat.shot > 0 else 0.3], ["jump", "Leave the helm", 1.0], ["sprint", Errands.hurry.words(), 1.0], ["interact", tr("Leave the boat"), 1.0]] + ([["time_slower", tr("Slower"), 1.0]] if Errands.hurry.on else [])
		else:
			var gun: Dictionary = player._boat.deck.gun_near(player.position)
			rows = [["attack", tr("Fire the cannon (%d left)") % player._boat.shot, 0.3 if gun.is_empty() or player._boat.shot <= 0 else 1.0 - float(gun.left) / Naval.RELOAD], ["interact", player.deck_prompt(), 1.0]]
			if Naval.in_leap(player):
				rows.append(["jump", "Leap aboard", 1.0])
	elif player.stealth.crouched and player.lock == null:
		rows = [["attack", tr("Strike unseen"), 1.0 if player.stealth.mark() or player.stealth.tricks.below() else 0.3], ["ability_1", tr("Throw a stone"), 1.0 - player.stealth.tricks._throw], ["ability_2", tr("Whistle"), 1.0 - player.stealth.tricks._throw / 1.2], ["lock_on", tr("Mark somebody"), 1.0], ["crouch", tr("Stand up"), 1.0]]
	else:
		var sw: float = 1.0 - player.shockwave_cooldown_left / maxf(float(player._shockwave.cooldown), 0.01)
		var gun: Dictionary = player.held()
		var strike: Array = ["attack", tr("Strike"), 1.0 if player.stamina >= player.STAMINA_ATTACK else 0.3]
		if gun.get("kind") == "gun":
			strike = ["attack", tr("Fire"), 1.0 - player.reload_left / float(gun.reload)]
		var heavy: Array = ["heavy", tr("Butt strike") if gun.get("kind") == "gun" else tr("Heavy blow"), 1.0 if player.stamina >= float(Combat.cfg().heavy.stamina) else 0.3]
		rows = ([["aim", tr("Take aim (hold)"), 1.0]] if gun.get("kind") == "gun" else []) + [strike, heavy, ["block", tr("Guard"), 1.0 - (0.7 if player.stunned_left > 0.0 else 0.0)], ["dodge", tr("Dodge"), 1.0], ["special", tr("Shockwave"), sw]]
		for i in 2:
			var p: Dictionary = player.fight.ability(i)
			if not p.is_empty():
				rows.append(["ability_%d" % (i + 1), tr(p.name), minf(player.stamina / float(p.cost), 1.0)])
		if player.swimming:
			rows.append(["dive", tr("Dive"), 1.0])
	if not player.crew.is_empty() and rows.size() < 9 and not player.climb.active and not Errands.command.hands().is_empty():
		rows.append(["crew_order", tr("Give the sign!") if Errands.command.waiting() else tr("Crew orders (hold)"), 1.0])
	return rows


## Only what you can do now, right-aligned on a soft shadow: the name, and its key in a small gold frame.
func _attack_list() -> void:
	var rows := _rows
	var right := size.x - 26.0
	var y0 := size.y - 22.0 - rows.size() * 27.0
	_veil(Rect2(right - 330.0, y0 - 10.0, 356.0, rows.size() * 27.0 + 32.0), 1, 0.4)
	var font := _body()
	var wide: Array[float] = []
	for k: Array in _keys:
		wide.append(maxf(26.0, font.get_string_size(k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 14.0))
	for turn in 6:  # all frames, then all shadows of the keys, all keys...: what shares a picture is drawn together (the rows never touch)
		for i in rows.size():
			var row: Array = rows[i]
			var y := y0 + i * 27.0
			var dim: bool = row.size() > 3 and row[3]
			var ready := clampf(row[2], 0.0, 1.0)
			var word: String = _keys[i][0]
			var kw := wide[i]
			var kr := Rect2(right - kw, y, kw, 23.0)
			var at := kr.get_center() + Vector2(-150.0, 6.0)
			match turn:
				0:
					draw_rect(kr, Color(GOLD, 0.35) if _keys[i][1] else Color(LEATHER, 0.55))
					draw_rect(kr, Color(GOLD, 0.2 if dim else 0.5), false, 1.0)
				1:
					_halo(font, at, word, 17, 0.5 if dim else GOLD.a, HORIZONTAL_ALIGNMENT_CENTER, 300.0)
				2:
					draw_string(font, at, word, HORIZONTAL_ALIGNMENT_CENTER, 300.0, 17, Color(GOLD, 0.5) if dim else GOLD)
				3:
					_halo(font, Vector2(right - 320.0, y + 17.0), tr(str(row[1])), 18, 0.5 if dim else (TEXT.a if ready >= 1.0 else DIM.a), HORIZONTAL_ALIGNMENT_RIGHT, 310.0 - kw)
				4:
					draw_string(font, Vector2(right - 320.0, y + 17.0), tr(str(row[1])), HORIZONTAL_ALIGNMENT_RIGHT, 310.0 - kw, 18, Color(DIM, 0.5) if dim else (TEXT if ready >= 1.0 else DIM))
				5:
					if ready < 1.0 and not dim:  # filling up again
						draw_line(Vector2(right - kw - 90.0, y + 23.0), Vector2(right - kw - 90.0 + 80.0 * ready, y + 23.0), Color(BRASS, 0.9), 2.0)


const Sailing := preload("res://src/sim/sailing.gd")


## At the helm: a wind rose. The needle is the wind (it blows along the needle), your bow is up; the arc on the right
## is your sail: the gold mark is where it is, the light field where it pulls best. Speed in the middle, her hull below.
func _helm(boat: Node3D) -> void:
	var c := Vector2(132.0, size.y - 190.0)
	_veil(Rect2(0, c.y - 130.0, 330.0, 290.0), -1, 0.5)
	var rad := 84.0
	_dot(c, rad * 0.98, Color(LEATHER, 0.72))
	var fwd: Vector2 = boat.forward_2d()
	var turn := -atan2(fwd.x, -fwd.y)  # the rose turns so that your bow is up: its long points are the compass's
	draw_set_transform(c, turn, Vector2.ONE)
	draw_texture_rect(UiTheme.Gilt.tex("rose"), Rect2(Vector2(-rad, -rad) * 1.06, Vector2(rad, rad) * 2.12), false, Color(0.62, 0.58, 0.54))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for k in 4:
		var a := turn + k * PI / 2.0 - PI / 2.0
		_ctext(_title(), c + Vector2.from_angle(a) * (rad * 0.86) + Vector2(0, 6), WINDS[k * 2], 17, GOLD if k == 0 else TEXT, 40.0)
	var wind: Vector2 = World.wind
	var to := atan2(wind.x, -wind.y) + turn - PI / 2.0  # the way it blows, seen from your deck
	var along := Vector2.from_angle(to)
	var side := along.orthogonal() * 9.0
	var strong := clampf(wind.length(), 0.15, 1.0)
	var blue := Color("#a9cbe0")
	draw_colored_polygon(PackedVector2Array([c + along * rad * 0.80, c - along * rad * 0.70 * strong + side, c - along * rad * 0.52 * strong, c - along * rad * 0.70 * strong - side]), Color(blue, 1.0))
	draw_polyline(PackedVector2Array([c + along * rad * 0.80, c - along * rad * 0.70 * strong + side, c - along * rad * 0.52 * strong, c - along * rad * 0.70 * strong - side, c + along * rad * 0.80]), Color(LEATHER, 0.9), 1.5, true)
	# where the wind comes from: no boat sails into that (2026-12-27: said in words only, nobody understood it)
	draw_arc(c, rad * 0.99, to + PI - 0.5, to + PI + 0.5, 20, Color(0.86, 0.22, 0.16, 0.9), 11.0)
	_ctext(_body(), c - along * rad * 0.60 + Vector2(0, 5), tr("wind"), 16, Color.WHITE, 60.0)
	_dot(c, 21.0, Color(LEATHER, 0.94))
	draw_arc(c, 21.0, 0.0, TAU, 32, BRASS, 1.5, true)
	_ctext(_title(), c + Vector2(0, 7), "%.1f" % absf(boat._speed), 19, GOLD, 60.0)
	var from := -PI * 0.36  # the sail's arc, right of the rose: eased out at the bottom, hauled in at the top
	var angle := Sailing.wind_angle(fwd, World.wind)
	var best := Sailing.ideal_trim(angle)
	var at := func(t: float) -> float: return lerpf(-from, from, t)
	draw_arc(c, rad * 1.27, from, -from, 40, Color(LEATHER, 0.85), 9.0, true)
	draw_arc(c, rad * 1.27, at.call(clampf(best + 0.12, 0.0, 1.0)), at.call(clampf(best - 0.12, 0.0, 1.0)), 16, Color("#6fbf4a", 0.95), 8.0, true)
	var mark: float = at.call(boat.trim)
	draw_line(c + Vector2.from_angle(mark) * rad * 1.17, c + Vector2.from_angle(mark) * rad * 1.40, GOLD, 4.0, true)
	_text(_body(), c + Vector2.from_angle(from) * rad * 1.30 + Vector2(8, 2), "%s  %s" % [key("trim_in"), tr("Pull sail in")], 16, DIM)
	_text(_body(), c + Vector2.from_angle(-from) * rad * 1.30 + Vector2(8, 10), "%s  %s" % [key("trim_out"), tr("Let sail out")], 16, DIM)
	if Errands.guide.glow != "":  # the lesson points at it
		var beat := 0.45 + 0.35 * sin(Time.get_ticks_msec() / 220.0)
		if Errands.guide.glow == "rose":
			draw_arc(c, rad * 1.09, 0.0, TAU, 64, Color(1.0, 0.86, 0.45, beat), 5.0, true)
		else:
			draw_arc(c, rad * 1.40, from - 0.06, -from + 0.06, 40, Color(1.0, 0.86, 0.45, beat), 4.0, true)
	var point := "Wind from behind" if angle < 45.0 else ("Wind from the side: fastest" if angle < 120.0 else ("Almost against the wind" if angle < 150.0 else "Against the wind: turn away"))
	_text(_body(), Vector2(34, size.y - 66.0), tr(point), 17, Color(1.0, 0.6, 0.45) if angle >= 150.0 else TEXT)
	var cue: Dictionary = Errands.guide.cue()
	if not cue.is_empty():  # what to press now, big, where you look
		var mid := Vector2(size.x / 2.0, size.y * 0.24)
		_veil(Rect2(mid.x - 330.0, mid.y - 34.0, 660.0, 50.0), 0, 0.7)
		_ctext(_title(), mid, cue.text, 28, Color("#9fe07a") if cue.good else GOLD, 760.0)
	_bar(Rect2(34, size.y - 57.0, 196, 7), boat.hull / float(boat.stats.hull), Color("#8f6a3a") if boat.hull / float(boat.stats.hull) > 0.35 else Color(0.85, 0.2, 0.15))
