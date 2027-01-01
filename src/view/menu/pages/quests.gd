extends "res://src/view/menu/pages/page.gd"
## Quests: everything you have on hand in one list (Errands.log, src/view/quest_log.gd), the picked one in full beside it.
## ONE of them is followed: only that one shows while you play. A double click, Enter or the button follows it; again = nothing.

const KINDS := [["guide", "Getting started"], ["story", "Stories"], ["quest", "Quests"], ["ask", "Favours"], ["job", "Jobs"], ["letter", "Letters and parcels"], ["map", "Treasure maps"]]

static var picked := ""
var _list: VBoxContainer
var _card: VBoxContainer
var _note := ""


func build() -> void:
	var h := side_by_side(44)
	_list = column(h, 560.0, 1.0, 6)
	_card = column(h, 0.0, 1.0, 10)
	if picked == "" or Errands.log.all().all(func(q: Dictionary) -> bool: return q.id != picked):
		picked = str(Errands.log.tracked().get("id", ""))
	refresh()
	MenuUI.arrive(_list.get_children())


func refresh() -> void:
	empty(_list)
	empty(_card)
	var all: Array = Errands.log.all()
	if picked == "" and not all.is_empty():
		picked = all[0].id
	if all.is_empty():
		line(_list, tr("Nothing to do just now. Talk to people, or read a notice board: they know what needs doing."), true)
	var seen := {}
	for kind: Array in KINDS + [["", "Other"]]:
		var here: Array = all.filter(func(q: Dictionary) -> bool: return not seen.has(q.id) and (q.kind == kind[0] or kind[0] == ""))
		if here.is_empty():
			continue
		heading(_list, tr(kind[1]))
		for q: Dictionary in here:
			seen[q.id] = true
			var b := row(_list, "Quest_" + str(q.id).validate_node_name(), sign_(34.0, _mark.bind(bool(q.tracked), str(q.kind))), q.title, _short(str(q.goal)), str(q.left), q.id == picked, _pick.bind(q.id))
			b.gui_input.connect(func(e: InputEvent) -> void:
				if e is InputEventMouseButton and e.double_click and e.button_index == MOUSE_BUTTON_LEFT:
					_follow(q.id))
	_past()
	for q: Dictionary in all:
		if q.id == picked:
			_show(q)


func _short(s: String) -> String:
	return s.get_slice("\n", 0)


func _pick(id: String) -> void:
	picked = id
	_note = ""
	refresh()


func _follow(id: String) -> void:
	Errands.log.track("" if Errands.log.tracked().get("id", "") == id else id)
	picked = id
	refresh()


## A full diamond on the one you follow, an open one on the others.
func _mark(on: Control, c: Vector2, tracked: bool, _kind: String) -> void:
	if tracked:
		on.draw_circle(c, 14.0, Color(Ui.BRASS_LIGHT, 0.16))
	Ui.diamond(on, c, 9.0, Ui.BRASS_LIGHT if tracked else Color(Ui.LEATHER, 1.0), Color(Ui.BRASS_LIGHT, 0.8))


func _show(q: Dictionary) -> void:
	heading(_card, q.title).autowrap_mode = TextServer.AUTOWRAP_WORD
	MenuUI.flourish(_card, 220.0)
	var facts: Array[String] = []
	if int(q.pay) > 0:
		facts.append(tr("%d coins") % int(q.pay))
	if str(q.left) != "":
		facts.append(tr("%s left") % str(q.left))
	if not facts.is_empty():
		line(_card, "   ·   ".join(facts), true)
	line(_card, str(q.text))
	if str(q.goal) != "":
		var next := MenuUI.card(_card, tr("Next"))
		line(next, str(q.goal))
	if q.kind == "story":
		_tale(str(q.id))
	if _note != "":
		line(_card, _note).add_theme_color_override("font_color", Color("#ff9a78"))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_card.add_child(bar)
	var f := MenuUI.button(bar, tr("Stop following") if q.tracked else tr("Follow this"), _follow.bind(q.id))
	f.name = "Follow"
	if not q.marks.is_empty():
		MenuUI.button(bar, tr("Show on the map"), func() -> void:
			var at: Vector3 = q.marks[0].pos
			menu._page("map")
			var map: Control = menu._map()
			if map:
				map.fly_to_spot(Vector2(at.x, at.z), 1.4)).name = "OnMap"
	if q.can_drop:
		var g := MenuUI.button(bar, tr("Give it up"), func() -> void: pass)
		g.name = "GiveUp"
		g.pressed.connect(func() -> void:
			if g.text != tr("Sure? Give it up"):  # (asks once, on the button itself)
				g.text = tr("Sure? Give it up")
				return
			_note = Errands.log.give_up(q.id)
			picked = ""
			refresh())


## A story as you would tell it: what happened so far, what you know, whom you could suspect.
func _tale(id: String) -> void:
	var s: Dictionary = {}
	for key: String in p.stories:
		if id == key or id == "story_" + key or id == "story:" + key:
			s = p.stories[key]
	if s.is_empty():
		return
	var tale: Node = Errands.stories
	if not s.known.is_empty():
		var c := MenuUI.card(_card, tr("What you know"))
		for k: String in s.known:
			line(c, "·  " + k)
	if not s.truth in ["you", "payer"]:
		var c := MenuUI.card(_card, tr("Who it could be"))
		for who: Array in tale.suspects(s):
			line(c, "%s: %s" % who)
		if not s.crew.is_empty():
			line(c, tr("%s alone, with nobody's help") % str(s.crew.captain))


## What is behind you: the stories you were in, the quests you finished.
func _past() -> void:
	var done: Array = Quests.quests.filter(func(q: Dictionary) -> bool: return Quests.state.get(q.id) == "done")
	if done.is_empty() and p.stories_told.is_empty():
		return
	heading(_list, tr("Behind you"))
	for key: String in p.stories_told:
		line(_list, "%s: %s" % [p.stories_told[key].title, p.stories_told[key].end], true)
	for q: Dictionary in done:
		line(_list, tr(q.title), true)
