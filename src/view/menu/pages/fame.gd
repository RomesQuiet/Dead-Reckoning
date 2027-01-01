extends "res://src/view/menu/pages/page.gd"
## Fame: what the world knows of you (your own knowledge, the information rule), each power under its flag; and who is
## famous at sea: the Marines' top brass (everyone hears of them) and the pirates known where you are.

const Factions := preload("res://src/sim/factions.gd")
const Order := preload("res://src/sim/order.gd")


func build() -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var h := side_by_side(44)
	var you := column(h, 0.0, 1.0)
	heading(you, p.title())
	var ids: Array = p.reputation.keys()
	for list: Array in [p.member_of, p.bounty.keys()]:
		for id: String in list:
			if not id in ids:
				ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return p.reputation.get(a, 0.0) > p.reputation.get(b, 0.0))
	var shown := 0
	for id: String in ids:
		if gen == null or not gen.politics.get("factions", {}).has(id):
			continue
		var f: Dictionary = gen.politics.factions[id]
		var sub: Array[String] = []
		if id in p.member_of:
			sub.append(tr("you are %s") % Factions.rank(gen.faction_config, f, p.reputation.get(id, 0.0)))
		if p.bounty.get(id, 0.0) > 0.0:
			sub.append(tr("bounty %d") % int(p.bounty[id]))
		var card := MenuUI.card(you)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 14)
		card.add_child(top)
		top.add_child(_flag(gen, "faction:" + id))
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 0)
		top.add_child(words)
		line(words, str(f.name).capitalize())
		if not sub.is_empty():
			line(words, "   ·   ".join(sub), true)
		var rep := float(p.reputation.get(id, 0.0))
		_scale(card, rep)
		shown += 1
	if shown == 0:
		line(you, tr("Nobody knows your name yet."), true)
	if gen == null or gen.order == null:
		return
	if p.marine_post != "" or "navy" in p.member_of:
		line(you, tr("The Marines: %s") % tr(Order.marine_rank(p.reputation.get("navy", 0.0), p.marine_post)))
	if int(p.pirate_crew) >= 0:
		var crew: Dictionary = gen.order.CrewInfo(int(p.pirate_crew))
		if not crew.is_empty():
			line(you, tr("Your crew: %s, captain %s   ·   you are %s") % [String(crew.name).capitalize(), crew.captain.name, tr(Order.pirate_post(p.crew_standing))])
	var sea := column(h, 0.0, 1.2)
	heading(sea, tr("Famous at sea"))
	var posts: Dictionary = Order.cfg().marines.posts
	var top_brass := [posts.vice_admiral.label, posts.admiral.label, posts.commander.label]
	var brass := 0
	for n: Dictionary in gen.order.Notables(400):
		if brass < 5 and top_brass.any(func(l: String) -> bool: return String(n.what).begins_with(l)):
			row(sea, "Brass%d" % brass, _flag(gen, "faction:navy", 42.0), n.title, n.what, "", false, func() -> void: pass).mouse_filter = Control.MOUSE_FILTER_IGNORE
			brass += 1
	var here: int = gen.island_index(gen.island_near(p.global_position))
	var heard: Array = gen.order.KnownAt(here, World.clock.minutes, 6) if here >= 0 else []
	for c: Dictionary in heard:
		row(sea, "Crew%d" % int(c.id), _flag(gen, "crew:%d" % int(c.id), 42.0), c.captain.title, "%s %s (%s)" % [tr("captain of"), String(c.name).capitalize(), tr(String(c.tier_label))],
			"%s %s" % [Errands._money(float(c.bounty)), tr("coins")], false, func() -> void: pass).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if brass == 0 and heard.is_empty():
		line(sea, tr("You haven't heard of anyone yet."), true)
	MenuUI.arrive(you.get_children() + sea.get_children())


func _flag(gen: Node, key: String, wide := 60.0) -> Control:
	var t := TextureRect.new()
	t.texture = gen.flag_texture(key)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.custom_minimum_size = Vector2(wide, wide * 0.66)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## From hated to loved, you on it.
func _scale(on: Control, rep: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 24)
	c.draw.connect(func() -> void:
		var w := c.size.x
		c.draw_rect(Rect2(0, 11, w, 2), Color(Ui.TEXT, 0.16))
		c.draw_rect(Rect2(w / 2.0 - 0.5, 5, 1, 14), Color(Ui.TEXT, 0.35))
		var x := w / 2.0 * (1.0 + clampf(rep / 100.0, -1.0, 1.0))
		c.draw_rect(Rect2(minf(x, w / 2.0), 10, absf(x - w / 2.0), 4), Ui.BRASS_LIGHT if rep >= 0.0 else Color("#d8604a"))
		Ui.diamond(c, Vector2(x, 12), 6.0, Ui.BRASS_LIGHT if rep >= 0.0 else Color("#d8604a"), Ui.LEATHER)
		c.draw_string(c.get_theme_default_font(), Vector2(clampf(x + 12.0, 0.0, w - 44.0), 9), "%+d" % int(rep), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Ui.DIM))
	on.add_child(c)
