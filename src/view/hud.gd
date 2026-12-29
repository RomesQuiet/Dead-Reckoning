extends Label
## HUD info strip + prompts + hit flash; the sketched HUD itself (bars, banner, attack list) is src/view/hud_frame.gd. F3 adds the debug overlay.
## All player-facing text goes through tr() (data/text/pt_PT.json).

const Sailing := preload("res://src/sim/sailing.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Factions := preload("res://src/sim/factions.gd")
const Navigation := preload("res://src/sim/navigation.gd")

const Frame := preload("res://src/view/hud_frame.gd")

var frame: Control  ## the sketched HUD (src/view/hud_frame.gd): bars, banner, hotbar...
var _under: ColorRect  ## blue-green tint when the camera is under the water
var _prompt: Label
var popup: Label
var _popup_left := 0.0
var _flash: ColorRect
var _where := ""  ## the street you're on, read off its signs ("Tar Lane, Harbour Quarter")
var _where_left := 0.0
var _menu_open := false


func _ready() -> void:
	var deals: Control = preload("res://src/view/coin_box.gd").new()
	get_parent().add_child.call_deferred(deals)
	theme_type_variation = "HudPanel"  # (src/view/ui_theme.gd) this label is now just the info strip under the banner
	for c in get_parent().get_children():  # a CanvasLayer doesn't pass the window's theme down: give it to each panel
		if c is Control:
			c.theme = get_tree().root.theme
	_place_tag.call_deferred()
	var eye := preload("res://src/view/stealth_hud.gd").new()
	eye.name = "Eye"
	get_parent().add_child.call_deferred(eye)
	_under = ColorRect.new()
	_under.set_anchors_preset(Control.PRESET_FULL_RECT)
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.color = Color(0.05, 0.3, 0.35, 0.45)
	_under.visible = false
	get_parent().add_child.call_deferred(_under)
	get_parent().move_child.call_deferred(_under, 0)  # under the bars and text
	frame = Frame.new()
	frame.hud = self
	frame.theme = get_tree().root.theme
	get_parent().add_child.call_deferred(frame)
	get_parent().move_child.call_deferred(frame, 1)  # above the water tint, under every panel
	var overhead: Control = preload("res://src/view/overhead.gd").new()  # (names and words over heads)
	get_parent().add_child.call_deferred(overhead)
	get_parent().move_child.call_deferred(overhead, 2)  # over the marks and bars: nothing crosses the letters
	add_to_group("hud")
	_flash = ColorRect.new()  # screen-wide tint when you're hurt
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(0, 0, 0, 0)
	_flash.visible = false  # (an invisible sheet over the whole screen is still painted)
	get_parent().add_child.call_deferred(_flash)
	_prompt = Label.new()  # what you can do right now: bottom centre ("E  Open your chest")
	_prompt.theme_type_variation = "HudPanel"
	_prompt.theme = get_tree().root.theme
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.offset_top = -140
	_prompt.offset_bottom = -140
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.visible = false
	get_parent().add_child.call_deferred(_prompt)
	popup = Label.new()  # fame and great news: upper middle, a few seconds, never pauses
	popup.theme_type_variation = "HudPanel"
	popup.theme = get_tree().root.theme
	popup.add_theme_stylebox_override("normal", preload("res://src/view/ui_theme.gd").slim(0.95, Vector2(30, 18)))  # (a box, not a veil)
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	popup.custom_minimum_size = Vector2(620, 0)
	popup.add_theme_font_size_override("font_size", 28)
	popup.anchor_left = 0.5
	popup.anchor_right = 0.5
	popup.anchor_top = 0.2
	popup.anchor_bottom = 0.2
	popup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.visible = false
	get_parent().add_child.call_deferred(popup)


## The alpha tag ("Dead Reckoning · alpha 0.5.0") sits bottom-left: the bottom right belongs to the attack list.
func _place_tag() -> void:
	var l: Label = preload("res://src/view/ui_theme.gd").tag(get_parent())
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	l.grow_horizontal = Control.GROW_DIRECTION_END


var _flag_text := ""


## The ship flag in view: named if you know it, described if you don't (information rule).
func _flag_line(gen: Node, player: Node) -> String:
	if gen == null or not gen.has_method("flag_in_view"):
		return ""
	var s: Node3D = gen.flag_in_view(player.global_position, get_viewport().get_camera_3d())
	if s == null:
		return ""
	var key: String = s.get_meta("flying")
	var does := ""
	if "plan" in s:  # what you can see it doing, and how far off
		does = " - %s, %d m" % [{"loop": "patrolling", "moor": "at anchor", "route": "under way"}.get(s.plan.get("kind", ""), "under way"), int(s.global_position.distance_to(player.global_position))]
	if player.flags_known.has(key):
		return tr("Flag: %s") % gen.flag_name(key) + does
	return tr("Unknown flag: %s") % preload("res://src/sim/flags.gd").describe(gen.flag_design(key)) + does


var _ask_left := 0.0
var _talkers: Array = []
var _act := ""
var _said := ""  ## the message the strip shows


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	_popup_left -= delta / maxf(Engine.time_scale, 1.0)
	if _popup_left <= 0.0 and popup.is_inside_tree():
		popup.visible = not SaveGame.popups.is_empty()
		if popup.visible:
			var next: Array = SaveGame.popups.pop_front()
			popup.text = "%s\n%s" % [String(next[0]).to_upper(), next[1]]
			popup.reset_size()
			_popup_left = 6.0
	_where_left -= delta / maxf(Engine.time_scale, 1.0)
	if _where_left <= 0.0:
		_where_left = 0.5
		var gen := get_tree().get_first_node_in_group("world_gen")
		_where = gen.street_at(player.global_position) if gen and not player._boat else ""
		_flag_text = _flag_line(gen, player)
	var cam := get_viewport().get_camera_3d()
	_under.visible = cam != null and get_tree().get_first_node_in_group("post_fx") == null and cam.global_position.y < player.water_surface(cam.global_position) - 0.1  # (post_fx.gd draws the real underwater view)
	_ask_left -= delta / maxf(Engine.time_scale, 1.0)
	if _ask_left <= 0.0:  # who you could talk to and what E does: ten times a second is as good as every frame (it was over 1 ms of each)
		_ask_left = 0.1
		_talkers = player.talk_candidates()
		_act = Errands.prompt(player)
	elif SaveGame.message == _said:
		return  # (the words below change with these; a new message is shown at once)
	_said = SaveGame.message
	var talkers: Array = _talkers.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	var npc: Node = talkers[0] if not talkers.is_empty() else null
	if npc and npc.has_method("notice"):
		npc.notice(0.5)  # the one you are about to talk to: their level and health
	# The info strip (under the banner): only what the sketch has no place for. Empty = hidden.
	var lines: Array[String] = []
	var status := ""
	if Llm.status != "ready" and Settings.values.ai_quality != "off":
		status += "%s: %s" % [tr("AI talk"), Llm.status + (" (%s)" % tr(Llm.tier) if Llm.tier else "")]
	if Llm.download not in ["", "done"]:
		status += ("    " if status != "" else "") + tr("Getting the better AI: %s") % Llm.download
	if World.cheated:
		status += ("    " if status != "" else "") + "[CHEATS]"
	if status != "":
		lines.append(status)
	if player._boat:
		var hold := _hold_text(player._boat).trim_prefix("  |  ").strip_edges()  # (wind, sail, speed and hull: the wind rose, hud_frame.gd _helm)
		if hold != "":
			lines.append(hold)
	if _flag_text != "":
		lines.append(_flag_text)
	if SaveGame.message:
		lines.append(SaveGame.message)
	if SaveGame.data_problems:
		lines.append(tr("DATA ERRORS: %d (see the log)") % SaveGame.data_problems.size())
	var strip := "\n".join(lines) + (_debug_text() if World.debug_overlay else "")
	if strip != text:  # (setting the text lays the panel out again: only when it changed)
		text = strip
		size = Vector2.ZERO  # shrink the panel to its text
	visible = strip != "" and not _menu_open
	var vp := get_viewport().get_visible_rect().size
	position = Vector2(16, 230) if World.debug_overlay else Vector2((vp.x - size.x) / 2.0, 104.0)
	var rows: Array[String] = []
	var act := _act
	if act != "":
		rows.append("%s  %s" % [_key("interact"), act])
	if npc:
		rows.append(tr("%s  Talk (%d nearby)") % [_key("type_message"), talkers.size()])
	var prompt_text := "\n".join(rows)
	if prompt_text != _prompt.text:
		_prompt.text = prompt_text
		_prompt.size = Vector2.ZERO
	_prompt.visible = not rows.is_empty() and not get_tree().paused and not _menu_open


## Paused (the map, a talk, a menu) this script stands still: a prompt left on the screen would shine through.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and _prompt:
		_prompt.visible = false
	elif what == NOTIFICATION_UNPAUSED:
		_ask_left = 0.0  # (shown again at once)


## The game menu hides the whole HUD behind its book.
func menu_open(on: bool) -> void:
	_menu_open = on
	_ask_left = 0.0
	if frame:
		frame.visible = not on
	_prompt.visible = false


## A quick colour wash over the screen (taking a hit).
func flash(color: Color) -> void:
	_flash.color = color
	_flash.visible = true
	var fade := create_tween()
	fade.tween_property(_flash, "color:a", 0.0, 0.3)
	fade.tween_callback(func() -> void: _flash.visible = _flash.color.a > 0.0)


## The key (or pad button) of an action, for prompts: "E", "T"... (src/view/hud_frame.gd reads the InputMap).
func _key(action: String) -> String:
	return frame.key(action)


## Factions you've joined and your rank in each (src/sim/factions.gd).
func _memberships(player: Node) -> String:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or player.member_of.is_empty():
		return ""
	var parts: Array = []
	for fid: String in player.member_of:
		if gen.politics.factions.has(fid):
			var f: Dictionary = gen.politics.factions[fid]
			parts.append("%s: %s" % [f.name.capitalize(), Factions.rank(gen.faction_config, f, player.reputation.get(fid, 0.0))])
	return "    " + ", ".join(parts)


## F3: every character's decision, routine and needs (readability for reviews and tuning). English only.
func _debug_text() -> String:
	var t := "\n\n[F3 debug]  FPS %d  AI %s  seed %d  simulation depth %s  reflections queued %d" % [Engine.get_frames_per_second(), Llm.status, World.world_seed, Reflection.depth(), Reflection.queue.size()]
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen:
		for f: Dictionary in gen.politics.get("factions", {}).values():
			t += "\n{%s} strength %.0f  wealth %.0f  rules %d  leader %s  you %+d" % [f.name, f.strength, f.wealth,
				Factions.holdings(gen.ledger, f.id).size(), f.leader, int(get_tree().get_first_node_in_group("player").reputation.get(f.id, 0.0))]
		for r: Dictionary in gen.ledger.values():
			t += "\n[%s] pop %d  food %.1f days  price %.1f  wealth %.0f  mood %.2f%s" % [r.name, r.population,
				Ledger.stock(r), Ledger.price(r),
				r.wealth, r.mood, "  UNREST" if r.unrest else ""]
	for npc in get_tree().get_nodes_in_group("npc"):
		t += "\n%s: %s / %s  hunger %.2f  rest %.2f  opinion %+d  goal %s  coins %d%s  %s" % [npc.real_name, npc.action, npc.doing if npc.doing else "-",
			npc.needs.hunger, npc.needs.rest, int(npc.memory.opinion_of("player")), npc.goal, int(npc.coins),
			"  debts %d" % int(npc.debts.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0)) if not npc.debts.is_empty() else "",
			npc.life_log[-1].text if not npc.life_log.is_empty() else ""]
	return t


## Your navigation skill (own experience + best navigator): the higher, the fewer reefs and squalls.
## The hold, and a merchant ship alongside you could board (ADR-001).
func _hold_text(boat: Node) -> String:
	var t := ""
	if not boat.cargo.is_empty():
		t += "  |  " + tr("hold: %s (%d free)") % [", ".join(boat.cargo.keys().map(func(g: String) -> String: return "%d %s" % [boat.cargo[g], g])), boat.hold_free()]
	var player := get_tree().get_first_node_in_group("player")
	var s: Node = Errands.ship_alongside(player) if player else null
	if s:
		if s.is_in_group("pirate_ship"):
			t += "\n" + tr("E: board the crippled pirate ship and fight for its plunder")
		elif s.is_in_group("traffic_boat"):
			t += "\n" + tr("E: board the crippled fishing boat. It's a crime.")
		elif s.is_in_group("order_ship"):
			t += "\n" + (tr("E: board the crippled ship and fight its crew") if s.disabled() else tr("E: hail the ship"))
		elif s.surrendered():
			t += "\n" + tr("E: board the merchant ship: it has struck its colours (%d %s)") % [int(s.ship.amount), s.ship.good]
		else:
			t += "\n" + tr("E: board the merchant ship and fight its crew (%d %s). It's a crime.") % [int(s.ship.amount), s.ship.good]
	if player and player.at_helm and player.hands() > 0:
		t += "\n" + (tr("Attack: fire the cannons") if Naval._reload_left <= 0.0 else tr("Reloading... %.0fs") % Naval._reload_left)
	return t
