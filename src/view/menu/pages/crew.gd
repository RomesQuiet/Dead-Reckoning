extends "res://src/view/menu/pages/page.gd"
## Your crew (developer, 2026-12-31: "create a crew specific page"): everybody who sails with you, the picked one standing
## before you with their mood, their trade, their pay and their post aboard, and how the ship's stores and wages are.

const Stage := preload("res://src/view/menu/stage.gd")
const Looks := preload("res://src/view/people/looks.gd")
const Traits := preload("res://src/sim/traits.gd")

static var picked := ""
var _list: VBoxContainer
var _card: VBoxContainer
var _mid: Control
var _shown := "-"
var _note := ""


func build() -> void:
	var mates: Array = Errands.crew_mates()
	_stores(mates)
	var h := side_by_side(30)
	_list = column(h, 430.0, 1.0, 6)
	_mid = Control.new()
	_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mid.clip_contents = true
	h.add_child(_mid)
	_card = column(h, 460.0, 1.0, 8)
	refresh()
	MenuUI.arrive(_list.get_children())


## Along the top: how many, what they eat, what they cost, what you owe.
func _stores(mates: Array) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	add_child(bar)
	var wages: int = mates.reduce(func(a: int, n: Node) -> int: return a + Errands.mates.wage(n), 0)
	var days: float = p.stores / maxf(p.crew.size(), 1.0)
	for f: Array in [[tr("Crew"), "%d / %d" % [p.crew.size(), Errands.crew_size], float(p.crew.size()) / maxf(Errands.crew_size, 1.0)],
			[tr("Food aboard"), tr("%.1f days") % days, days / 10.0], [tr("Wages a day"), tr("%d coins") % wages, -1.0],
			[tr("You owe them"), tr("%d coins") % Errands.mates.owed(), -1.0], [tr("Their strength"), "%.0f" % p.crew_power(), -1.0]]:
		var c := MenuUI.card(bar)
		c.add_theme_constant_override("separation", 0)
		c.add_child(MenuUI._tag(f[0]))
		var v := Label.new()
		v.text = f[1]
		v.theme_type_variation = "Heading"
		c.add_child(v)
		var m := Control.new()
		m.custom_minimum_size = Vector2(0, 6)
		if f[2] >= 0.0:
			m.draw.connect(func() -> void:
				m.draw_rect(Rect2(0, 2, m.size.x, 3), Color(Ui.TEXT, 0.12))
				m.draw_rect(Rect2(0, 2, m.size.x * clampf(f[2], 0.0, 1.0), 3), Ui.BRASS_LIGHT if f[2] > 0.25 else Color("#d8604a")))
		c.add_child(m)


func _mate() -> Node:
	for n: Node in Errands.crew_mates():
		if n.id == picked:
			return n
	return null


func refresh() -> void:
	empty(_list)
	empty(_card)
	var mates: Array = Errands.crew_mates()
	if mates.is_empty():
		line(_list, tr("Nobody yet. Talk to people you get on with and ask them to sail with you; a navigator keeps you clear of squalls and reefs."), true)
		return
	if _mate() == null:
		picked = mates[0].id
	for n: Node in mates:
		row(_list, "Mate_" + str(n.id).validate_node_name(), sign_(38.0, _face.bind(_like(n))), n.real_name, "%s   ·   %s" % [_trade(n), _where(n)], "", n.id == picked, func() -> void:
			picked = n.id
			_note = ""
			refresh())
	_show(_mate())


func _like(n: Node) -> float:
	return n.memory.opinion_of("player")


func _trade(n: Node) -> String:
	return capital(tr(str(n.role)) if str(n.role) != "" else tr("sailor"))


func _where(n: Node) -> String:
	if n.aboard:
		return tr(Errands.mates.rules.posts[str(Errands.mates.book(n.id).post)].does)
	if n.knocked_out:
		return tr("cannot move")
	if n.following:
		var doing: String = Errands.command.doing(n)
		return tr("with you") + ("  (%s)" % doing if doing != "" else "")
	var gen := get_tree().get_first_node_in_group("world_gen")
	var at: String = gen.island_near(n.global_position) if gen else ""
	return tr("waits at %s") % (at if at != "" else tr("sea"))


func _mood(like: float) -> String:
	return tr("devoted to you") if like >= 60.0 else (tr("content") if like >= 15.0 else (tr("uneasy") if like >= 0.0 else tr("close to leaving")))


## A ring that is fuller and brighter the better they like you.
func _face(on: Control, c: Vector2, like: float) -> void:
	var share := clampf((like + 40.0) / 120.0, 0.03, 1.0)
	var col := Ui.BRASS_LIGHT if like >= 15.0 else (Ui.DIM if like >= 0.0 else Color("#d8604a"))
	on.draw_arc(c, 14.0, 0.0, TAU, 32, Color(Ui.TEXT, 0.14), 3.0, true)
	on.draw_arc(c, 14.0, -PI / 2.0, -PI / 2.0 + TAU * share, 32, col, 3.0, true)
	on.draw_circle(c + Vector2(0, -3), 4.0, col)
	on.draw_arc(c + Vector2(0, 9), 6.5, PI, TAU, 12, col, 3.0, true)


func _show(n: Node) -> void:
	if _shown != n.id and DisplayServer.get_name() != "headless":
		_shown = n.id
		empty(_mid)
		var gen := get_tree().get_first_node_in_group("world_gen")
		var home: String = n.home_island if n.aboard else n.island
		var look := Looks.of_stats(n._stats, gen.culture_of(home) if gen and gen.has_method("culture_of") else "", gen.ways_of(home) if gen and gen.has_method("ways_of") else {})
		var held := str(Errands.items.items.get(str(n.weapon), {}).get("look", n.weapon)) if str(n.get("weapon")) != "" else ""
		var st := Stage.person(look, 0.0, held)
		st.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_mid.add_child(st)
		st.modulate.a = 0.0
		st.create_tween().tween_property(st, "modulate:a", 1.0, 0.25)
	heading(_card, n.real_name)
	line(_card, "%s   ·   %s" % [_trade(n), _where(n)], true)
	var like := _like(n)
	MenuUI.meter(_card, tr("Feels"), (like + 40.0) / 120.0, "%+d" % int(like))
	line(_card, capital(_mood(like)), true)
	MenuUI.meter(_card, tr("Health"), float(n.health.current) / maxf(n.health.maximum, 1.0), "%d" % int(n.health.current))
	MenuUI.meter(_card, tr("Strength"), clampf(log(maxf(n.power, 1.0)) / log(60.0), 0.05, 1.0), "%.1f" % float(n.power))
	if n.navigation > 0.0:
		MenuUI.meter(_card, tr("Navigator"), n.navigation, "%d%%" % int(n.navigation * 100.0))
	line(_card, tr("Wages: %d coins a day") % Errands.mates.wage(n) + ("   ·   " + tr("you owe %d") % int(Errands.mates.book(n.id).owed) if int(Errands.mates.book(n.id).owed) > 0 else ""), true)
	heading(_card, tr("Post aboard"))
	var posts: Dictionary = Errands.mates.rules.posts
	for post: String in posts:
		var now: bool = str(Errands.mates.book(n.id).post) == post
		var b := MenuUI.button(_card, tr(posts[post].name), func() -> void:
			_note = "\"%s\"" % Errands.mates.order(n, post)
			refresh())
		b.name = "Post_" + (post if post != "" else "any")
		b.theme_type_variation = "RowOn" if now else "Row"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if _note != "":
		line(_card, _note, true)
