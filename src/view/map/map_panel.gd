extends PanelContainer
## The page beside the chart: a search box, three lists (places, people you met, your flags), the picked one in full,
## and its buttons. Everything on it can be clicked; the lists scroll.

const Atlas := preload("res://src/sim/atlas.gd")
const Customs := preload("res://src/sim/customs.gd")
const MapView := preload("res://src/sim/map_view.gd")
const UiTheme := preload("res://src/view/ui_theme.gd")
const TABS := [["places", "Places"], ["people", "People"], ["flags", "Flags"]]

var map: Control
var tab := "places"
var search_box: LineEdit
var list: ItemList
var info: RichTextLabel
var travel_button: Button
var course_button: Button
var _flag_row: HBoxContainer
var _flag_name: LineEdit
var _tabs := {}
var _rows: Array = []  ## what each line of the list stands for (place number, person, flag number)


func _ready() -> void:
	theme_type_variation = "Slim"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	add_child(v)
	var title := Label.new()
	title.text = tr("THE CHART")
	title.theme_type_variation = "Heading"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	search_box = LineEdit.new()
	search_box.placeholder_text = tr("Find a place or a town (G)")
	search_box.clear_button_enabled = true
	search_box.add_theme_font_size_override("font_size", 21)
	search_box.text_changed.connect(func(_t: String) -> void: rebuild())
	search_box.text_submitted.connect(func(_t: String) -> void:
		if tab == "places" and not _rows.is_empty():
			map.select(_rows[0] if _rows[0] is int else _rows[0].place, true)
		search_box.release_focus())
	search_box.gui_input.connect(func(e: InputEvent) -> void:
		if e.is_action_pressed("ui_cancel"):
			search_box.clear()
			rebuild()
			search_box.release_focus()
			search_box.accept_event())
	v.add_child(search_box)
	var bar := HBoxContainer.new()
	v.add_child(bar)
	for t: Array in TABS:
		var b := _button(tr(t[1]), show_tab.bind(t[0]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		bar.add_child(b)
		_tabs[t[0]] = b
	list = ItemList.new()
	list.focus_mode = Control.FOCUS_NONE
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.size_flags_stretch_ratio = 0.85
	list.add_theme_font_size_override("font_size", 20)
	list.item_clicked.connect(_clicked)
	v.add_child(list)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.focus_mode = Control.FOCUS_NONE
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("normal_font_size", 21)
	info.meta_clicked.connect(_link)
	v.add_child(info)
	_flag_row = HBoxContainer.new()
	v.add_child(_flag_row)
	_flag_name = LineEdit.new()
	_flag_name.placeholder_text = tr("Name this flag")
	_flag_name.max_length = 24
	_flag_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flag_name.add_theme_font_size_override("font_size", 20)
	_flag_name.text_submitted.connect(func(t: String) -> void:
		rename_flag(t)
		_flag_name.release_focus())
	_flag_row.add_child(_flag_name)
	_flag_row.add_child(_button(tr("Remove"), remove_flag))
	var buttons := HBoxContainer.new()
	v.add_child(buttons)
	travel_button = _button(tr("Travel there (Enter)"), func() -> void: map.travel_to_selected())
	course_button = _button(tr("Set course"), func() -> void: map.set_course())
	for b: Button in [travel_button, course_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(b)
	var hint := Label.new()
	hint.text = tr("Right click: flag · R: measure · L: layers · H: hide this page · M: close")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.add_theme_font_size_override("font_size", 16)
	hint.modulate = Color(1, 1, 1, 0.7)
	v.add_child(hint)


func _button(text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # (the keys belong to the chart)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(pressed)
	return b


func search() -> void:
	map.show_panel(true)
	show_tab("places")
	search_box.grab_focus()


func show_tab(which: String) -> void:
	tab = which
	rebuild()


## People you met: [name, minutes, x, z], last seen first.
func met() -> Array:
	var people: Array = []
	for npc: Node in get_tree().get_nodes_in_group("npc"):
		if npc.met() and npc.last_seen_minutes >= 0.0:
			people.append([npc.display_name, npc.last_seen_minutes, npc.last_seen_pos.x, npc.last_seen_pos.z])
	for id: String in World.met_people:  # islanders whose body has gone
		var m: Dictionary = World.met_people[id]
		people.append([m.name, m.minutes, m.x, m.z])
	people.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return people


func flag_name(i: int) -> String:
	var m: Array = map._player().marks[i]
	return String(m[2]) if m.size() > 2 else tr("Flag %d") % (i + 1)


func rename_flag(text: String) -> void:
	var player: Node = map._player()
	if player.waypoint < 0:
		return
	var m: Array = player.marks[player.waypoint]
	player.marks[player.waypoint] = [m[0], m[1]] if text.strip_edges() == "" else [m[0], m[1], text.strip_edges().left(24)]
	map.flags_changed()


func remove_flag() -> void:
	var player: Node = map._player()
	if player.waypoint >= 0:
		player.remove_mark(player.waypoint)
		map.flags_changed()


## The place numbers the search box lets through, in the usual order. Unknown islands have no name to find.
func matching() -> Array:
	var q := search_box.text.strip_edges().to_lower()
	if q == "":
		return map._order
	return map._order.filter(func(i: int) -> bool:
		if not map.known(i):
			return false
		if str(map.places[i].name).to_lower().contains(q):
			return true
		return map.island_of(i).get("towns", []).any(func(t: Dictionary) -> bool: return str(t.get("name", "")).to_lower().contains(q)))


func rebuild() -> void:
	if not map.visible:
		return
	for t: String in _tabs:
		_tabs[t].set_pressed_no_signal(t == tab)
	var player: Node = map._player()
	var at: Vector2 = map.here()
	var scroll := list.get_v_scroll_bar().value
	list.clear()
	_rows = []
	var q := search_box.text.strip_edges().to_lower()
	match tab:
		"places":
			for i: int in matching():
				var p: Dictionary = map.places[i]
				var known: bool = map.known(i)
				_row(i, "%s  ·  %s" % [p.name if known else tr("Unknown island"), MapView.length_text(at.distance_to(p.center))])
				if not known:
					list.set_item_custom_fg_color(list.item_count - 1, Color("#a58f66"))
				var towns: Array = map.island_of(i).get("towns", []) if known else []
				for k in towns.size():  # (each settlement you set foot in: a click picks it, Enter goes there)
					if range(1, towns.size()).any(func(o: int) -> bool: return map.town_known(p.id, o)) and map.town_known(p.id, k) and str(towns[k].get("name", "")) != "":
						_row({"place": i, "town": k}, "      %s" % towns[k].name)
						list.set_item_custom_fg_color(list.item_count - 1, Color("#cdb68c"))
		"people":
			for who: Array in met():
				if q == "" or str(who[0]).to_lower().contains(q):
					var where := Atlas.place_at(map.places, Vector2(who[2], who[3]))
					_row(who, "%s  ·  %s" % [who[0], Atlas.by_id(map.places, where).get("name", tr("at sea"))])
		"flags":
			for i in (player.marks.size() if player else 0):
				_row(i, "%s%s  ·  %s" % ["► " if i == player.waypoint else "", flag_name(i), MapView.length_text(at.distance_to(Vector2(player.marks[i][0], player.marks[i][1])))])
	list.get_v_scroll_bar().value = scroll
	picked()


func _row(what: Variant, text: String) -> void:
	_rows.append(what)
	list.add_item(text)
	list.set_item_tooltip_enabled(list.item_count - 1, false)


func _clicked(index: int, _at: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	search_box.release_focus()
	var what: Variant = _rows[index]
	match tab:
		"places":
			if what is Dictionary:
				map.select(what.place, false)
				map._town = what.town
				_link("town:%d" % what.town)
				picked()
			else:
				map.select(what, true)
		"people": map.fly_to_spot(Vector2(what[2], what[3]), 2.0)
		"flags":
			map.go_to_flag(what)


## Shows the picked place (and marks it in the list).
func picked() -> void:
	if not map.visible:
		return
	var player: Node = map._player()
	var flags := tab == "flags"
	_flag_row.visible = flags and player != null and player.waypoint >= 0
	if _flag_row.visible and not _flag_name.has_focus():
		var m: Array = player.marks[player.waypoint]
		_flag_name.text = m[2] if m.size() > 2 else ""
	var row := _rows.find(map._selected) if tab == "places" else -1
	if tab == "places" and map._town > 0:
		row = _rows.find({"place": map._selected, "town": map._town})
	if flags and player:
		row = player.waypoint
	if row >= 0 and row < list.item_count:
		list.select(row)
		list.ensure_current_is_visible()
	if map._selected >= map.places.size():
		info.text = ""
		return
	var known: bool = map.known(map._selected)
	travel_button.disabled = not known
	var towns: Array = map.island_of(map._selected).get("towns", [])
	travel_button.text = tr("Travel to %s (Enter)") % towns[map._town].name if known and map._town < towns.size() and str(towns[map._town].get("name", "")) != "" else tr("Travel there (Enter)")
	info.text = describe(map._selected)
	info.scroll_to_line(0)


## The picked place in words: only what you saw or were told.
func describe(i: int) -> String:
	var p: Dictionary = map.places[i]
	var known: bool = map.known(i)
	var at: Vector2 = map.here()
	var minutes := Atlas.travel_minutes(at, p.center)
	var out: Array[String] = ["[font_size=30][color=#f3cf85]%s[/color][/font_size]" % (p.name if known else tr("Unknown island"))]
	if map._note != "":
		out.append("[color=#ff9a78]%s[/color]" % map._note)
	if known and p.has("biome"):
		out.append(tr(String(p.biome)) + ("" if p.get("culture_name", "") == "" else " · " + tr(String(p.culture_name))))
	out.append(tr("%s away · about %d h %02d min at sea") % [MapView.length_text(at.distance_to(p.center)), int(minutes / 60.0), int(minutes) % 60])
	if not known:
		out.append(tr("You haven't set foot there."))
		return "\n".join(out)
	if World.seen.has(p.id):  # what you SAW there, last time (nobody tells the map what changed since)
		var seen: Dictionary = World.seen[p.id]
		out.append((tr("ruled by %s") % seen.ruler if seen.ruler != "" else tr("free")) + tr(" · pop %d · food %d days · mood %d%%%s") % [seen.population, int(seen.stock), int(seen.mood * 100.0), tr(" · UNREST") if seen.unrest else ""])
		if seen.has("prices"):
			out.append(tr("meal %d · timber %d · iron %d · cloth %d") % [seen.prices.food, seen.prices.timber, seen.prices.iron, seen.prices.cloth])
		out.append(tr("(seen %s)") % Atlas.seen_text(seen.minutes, World.clock.minutes))
	var player: Node = map._player()
	if player and p.name in player.ways_known:
		var ways: Dictionary = map._gen().ways_of(str(p.name))
		var left := Customs.days_to(ways, int(World.clock.minutes / 1440.0))
		out.append(tr("They greet with \"%s\", wear %s, and keep %s (%s)") % [ways.greet, ways.token.say, ways.feast.name, tr("today") if left == 0 else tr("in %d days") % left])
	var isl: Dictionary = map.island_of(i)
	var towns: Array = isl.get("towns", [])
	if not towns.is_empty():
		out.append("\n[color=#f3cf85]%s[/color]" % tr("Settlements"))
		for k in towns.size():
			if towns[k].get("name", "") != "":
				out.append("[url=town:%d]%s[/url]  [color=#cdb68c]%s[/color]%s" % [k, towns[k].name, tr(String(towns[k].get("rank", ""))), "  [url=go:%d][%s][/url]" % [k, tr("travel here")] if map.town_known(p.id, k) else ""])
	var has: Array[String] = []
	if isl.has("dock"):
		has.append(tr("Docks: %d") % (1 + isl.get("wharves", []).size()))
	for s: Dictionary in isl.get("sites", []):
		has.append("[url=site:%d,%d]%s[/url]" % [int(s.pos[0]), int(s.pos[1]), tr(preload("res://src/view/map/chart_marks.gd").SITE_NAMES[s.kind])])
	if not has.is_empty():
		out.append(" · ".join(has))
	return "\n".join(out)


## A settlement or a place named on the page: the chart flies to it.
func _link(meta: Variant) -> void:
	var what := str(meta)
	if what.begins_with("go:"):
		map._town = int(what.substr(3))
		map.travel_to_selected()
	elif what.begins_with("town:"):
		var town: Dictionary = map.island_of(map._selected).towns[int(what.substr(5))]
		map.fly_to_spot(Vector2(town.pos[0], town.pos[1]), maxf(float(town.radius) * 2.4 / maxf(map.view.size.y, 1.0), 0.5))
	elif what.begins_with("site:"):
		var xy := what.substr(5).split(",")
		map.fly_to_spot(Vector2(float(xy[0]), float(xy[1])), 0.8)
