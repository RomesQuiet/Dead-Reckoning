extends Control
## The skill tree (developer, 2026-12-31): four trunks side by side. Your body (the five stats, points from levels) and the
## three ways to fight (mastery grows by doing; it opens moves and twists, and gives points for perks). Light runs up the
## branches that are open; what you can learn now breathes. A press picks a node; character.gd shows it and learns it.

signal changed

const Combat := preload("res://src/sim/combat.gd")
const Prog := preload("res://src/sim/progression.gd")
const Ui := preload("res://src/view/ui_theme.gd")
const Frame := preload("res://src/view/hud_frame.gd")
const SAYS := {"strength": "You hit harder.", "toughness": "More health.", "agility": "You can dodge again sooner.", "seamanship": "Your ship sails faster.", "charisma": "Better prices, and people listen."}
const ICON := {"fists": "fist", "blades": "sabre", "guns": "pistol"}

static var picked := "root_body"
var p: Node
var _nodes: Array = []  ## {id: key, kind, at: Vector2 (0..1), r, title, text, open, ...}
var _links: Array = []  ## [key, key]
var _buttons := {}
var _t := 0.0


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_lay)
	refresh()


func node(key: String) -> Dictionary:
	for n: Dictionary in _nodes:
		if n.key == key:
			return n
	return {}


func refresh() -> void:
	_nodes = []
	_links = []
	_add("root_body", "body", "body", Vector2(0.125, 0.86), 34.0, tr("Your body"), tr("Every level gives you points to raise what you are."), true)
	var stats: Array = Prog.cfg().stats
	for i in stats.size():
		var at := Vector2(0.125 + (0.066 if i % 2 else -0.066) * (1.0 if i < 4 else 0.0), 0.66 - 0.21 * (i / 2))
		var n := _add("stat_" + stats[i], "stat", stats[i], at, 27.0, tr(str(stats[i]).capitalize()), tr(SAYS.get(stats[i], "")), int(p.stats[stats[i]]) > 0)
		n.can = p.points > 0 and int(p.stats[stats[i]]) < int(Prog.cfg().max_stat)
		n.count = str(int(p.stats[stats[i]]))
		_links.append(["root_body" if i < 2 else "stat_" + stats[i - 2], n.key])
	var x := 0.375
	for style: String in Combat.cfg().styles:
		var s: Dictionary = Combat.cfg().styles[style]
		var have: int = p.fight.level(style)
		_add("root_" + style, "style", style, Vector2(x, 0.86), 34.0, tr(str(s.name)), tr("The way you fight with these. It grows as you use it."), true)
		var below := "root_" + style
		for i in s.bases.size():
			var b: Dictionary = s.bases[i]
			var n := _add("move_" + b.id, "move", b.id, Vector2(x, 0.68 - 0.27 * i), 30.0, tr(str(b.name)), tr(str(b.text)), have >= int(b.from))
			n.merge({"style": style, "from": int(b.from), "cost": int(b.cost), "on": p.fight.made[style].any(func(m: Dictionary) -> bool: return m.base == b.id)})
			_links.append([below, n.key])
			below = n.key
		for i in s.perks.size():
			var k: Dictionary = s.perks[i]
			var got: int = p.fight.ranks_of(k.id)
			var n := _add("perk_" + k.id, "perk", k.id, Vector2(x + (0.066 if i else -0.066), 0.545), 25.0, tr(str(k.name)), tr(str(k.text)), got > 0)
			n.merge({"style": style, "ranks": int(k.ranks), "count": "%d/%d" % [got, int(k.ranks)], "can": Combat.can_buy(k.id, p.fight.xp, p.fight.perks)}, true)
			_links.append(["move_" + s.bases[0].id, n.key])
		var rooms: Array = Combat.cfg().twist_room
		for i in 3:  # the levels at which a technique can take one twist more
			var from := rooms.find(float(i + 1)) if rooms.has(float(i + 1)) else rooms.find(i + 1)
			var n := _add("twist_%s_%d" % [style, i], "twist", str(i), Vector2(x + [-0.066, 0.066, 0.066][i], [0.275, 0.275, 0.06][i]), 17.0, tr(["One twist", "Two twists", "Three twists"][i]), tr("A twist changes a technique: heavier, longer, cheaper... You choose them on the technique itself."), have >= from)
			n.merge({"style": style, "from": from})
			_links.append(["move_" + s.bases[1 if i < 2 else 2].id, n.key])
		x += 0.25
	for n: Dictionary in _nodes:
		if not _buttons.has(n.key):
			var b := Button.new()
			b.name = {"stat": "Raise_", "perk": "Perk_", "move": "Move_", "twist": "Room_"}.get(n.kind, "Root_") + (n.id if n.kind != "twist" else n.style + n.id)
			b.flat = true
			for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
				b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			b.pressed.connect(func() -> void:
				picked = n.key
				preload("res://src/view/sfx.gd").ui(get_tree(), "click_001")
				changed.emit())
			b.focus_entered.connect(func() -> void:
				picked = n.key
				changed.emit())
			add_child(b)
			_buttons[n.key] = b
	if node(picked).is_empty():
		picked = "root_body"
	_lay()


func _add(key: String, kind: String, id: String, at: Vector2, r: float, title: String, text: String, open: bool) -> Dictionary:
	var n := {"key": key, "kind": kind, "id": id, "at": at, "r": r, "title": title, "text": text, "open": open, "can": false, "count": "", "hot": 0.0}
	_nodes.append(n)
	return n


func _lay() -> void:
	for n: Dictionary in _nodes:
		var b: Button = _buttons[n.key]
		b.position = n.at * size - Vector2(n.r, n.r)
		b.size = Vector2(n.r, n.r) * 2.0


func _process(delta: float) -> void:
	_t += delta
	for n: Dictionary in _nodes:
		var b: Button = _buttons[n.key]
		n.hot = move_toward(n.hot, 1.0 if b.is_hovered() or n.key == picked else 0.0, delta * 6.0)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var at := {}
	for n: Dictionary in _nodes:
		at[n.key] = n
	for l: Array in _links:
		var a: Dictionary = at[l[0]]
		var b: Dictionary = at[l[1]]
		var from: Vector2 = a.at * size
		var to: Vector2 = b.at * size
		var way := (to - from).normalized()
		from += way * a.r
		to -= way * b.r
		draw_line(from, to, Color(Ui.TEXT, 0.13), 2.0, true)
		if b.open or b.can:
			draw_line(from, to, Color(Ui.BRASS_LIGHT, 0.75 if b.open else 0.3), 2.0, true)
			var run := fposmod(_t * 0.35 + hash(l[1]) % 100 / 100.0, 1.0)  # light climbs the branch
			draw_circle(from.lerp(to, run), 2.5, Color(Ui.BRASS_LIGHT, sin(run * PI)))
	for n: Dictionary in _nodes:
		_medal(n, font)


func _medal(n: Dictionary, font: Font) -> void:
	var c: Vector2 = n.at * size
	var r: float = n.r * (1.0 + 0.08 * n.hot)
	if n.can:  # you could learn it now: it breathes
		draw_circle(c, r + 5.0 + 3.0 * sin(_t * 3.0), Color(Ui.BRASS_LIGHT, 0.13))
	draw_circle(c, r, Color(Ui.LEATHER, 0.92))
	if n.open:
		draw_circle(c, r, Color(Ui.BRASS_LIGHT, 0.10 + 0.10 * n.hot))
	var rim := Ui.BRASS_LIGHT if n.open or n.key == picked else Color(Ui.TEXT, 0.28 + 0.3 * n.hot)
	draw_arc(c, r, 0.0, TAU, 48, rim, 2.5 if n.key == picked else 1.5, true)
	if n.key == picked:
		draw_arc(c, r + 5.0, 0.0, TAU, 48, Color(Ui.BRASS_LIGHT, 0.4), 1.0, true)
	var share := -1.0
	match str(n.kind):
		"style":
			var g: Array = Combat.progress(int(p.fight.xp[n.id]))
			share = float(g[0]) / g[1] if g[1] > 0 else 1.0
		"body":
			var g: Vector2i = Prog.progress(p.xp)
			share = float(g.x) / g.y
		"perk":
			share = float(p.fight.ranks_of(n.id)) / int(n.ranks)
	if share >= 0.0:
		draw_arc(c, r - 5.0, -PI / 2.0, -PI / 2.0 + TAU * share, 40, Ui.BRASS_LIGHT, 3.0, true)
	var ink := Ui.BRASS_LIGHT if n.open else Color(Ui.TEXT, 0.4)
	match str(n.kind):
		"style": Frame.picture(self, c, ICON.get(n.id, "fist"), ink)
		"body": _words(font, c + Vector2(0, 9), str(Prog.level_for(p.xp)), 26, ink)
		"stat": _words(font, c + Vector2(0, 8), n.count, 22, ink)
		"perk": _words(font, c + Vector2(0, 6), n.count, 17, ink)
		"move": _move_icon(c, n.id, ink)
		"twist": _words(font, c + Vector2(0, 6), "+" + str(int(n.id) + 1), 16, ink)
	if n.kind != "twist":
		_words(font, c + Vector2(0, r + 21.0), n.title, 18, Ui.BRASS_LIGHT if n.key == picked else (Ui.TEXT if n.open or n.can else Color(Ui.TEXT, 0.5)))
	if n.get("on", false):  # on one of your keys
		Ui.diamond(self, c + Vector2(r * 0.75, -r * 0.75), 5.0, Ui.BRASS_LIGHT, Ui.LEATHER)


func _words(font: Font, at: Vector2, s: String, px: int, color: Color) -> void:
	draw_string_outline(font, at - Vector2(90, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 180, px, 8, Color(Ui.LEATHER, 0.85))
	draw_string(font, at - Vector2(90, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 180, px, color)


## A move in a few strokes.
func _move_icon(c: Vector2, id: String, col: Color) -> void:
	match id:
		"kick":
			draw_polyline(PackedVector2Array([c + Vector2(-12, -10), c + Vector2(-2, -2), c + Vector2(-6, 12)]), col, 4.0, true)
			draw_polyline(PackedVector2Array([c + Vector2(-2, -2), c + Vector2(13, -5), c + Vector2(14, -11)]), col, 4.0, true)
		"second_wind", "quick_load":
			draw_arc(c, 11.0, -PI * 0.4, PI * 1.35, 24, col, 3.0, true)
			var e := c + Vector2.from_angle(-PI * 0.4) * 11.0
			draw_colored_polygon(PackedVector2Array([e + Vector2(-9, -5), e + Vector2(3, -6), e + Vector2(0, 6)]), col)
		"palm":
			draw_circle(c + Vector2(0, 5), 7.0, col)
			for k in 4:
				draw_line(c + Vector2(-6 + k * 4, 2), c + Vector2(-7 + k * 4.6, -12), col, 3.0, true)
		"lunge":
			draw_line(c + Vector2(-14, 6), c + Vector2(13, -5), col, 3.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(17, -7), c + Vector2(7, -9), c + Vector2(10, 1)]), col)
		"whirlwind":
			for k in 3:
				draw_arc(c, 5.0 + k * 4.5, k * 2.0, k * 2.0 + PI * 1.3, 20, col, 2.5, true)
		"cut":
			draw_arc(c + Vector2(-10, 8), 20.0, -PI * 0.55, 0.15, 20, col, 4.0, true)
		"deadeye":
			draw_arc(c, 10.0, 0, TAU, 28, col, 2.0, true)
			for k in 4:
				var d := Vector2.from_angle(k * PI / 2.0)
				draw_line(c + d * 6.0, c + d * 15.0, col, 2.0, true)
		"volley":
			for k in 2:
				draw_line(c + Vector2(-13, -5 + k * 10), c + Vector2(7, -5 + k * 10), col, 3.5, true)
				draw_circle(c + Vector2(13, -5 + k * 10), 2.8, col)
		_:
			Frame.picture(self, c, "fist", col)
