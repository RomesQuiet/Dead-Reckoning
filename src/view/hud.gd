extends Label
## HUD: health + guard bars, clock, AI status, sailing info, quests, messages. F3 adds the debug overlay.
## All player-facing text goes through tr() (data/text/pt_PT.json).

const Sailing := preload("res://src/sim/sailing.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Factions := preload("res://src/sim/factions.gd")
const Navigation := preload("res://src/sim/navigation.gd")

var _hp_bar: ProgressBar
var _guard_bar: ProgressBar
var _stamina_bar: ProgressBar  ## shown only in the water / while it fills back up
var _breath_bar: ProgressBar  ## shown only while you hold your breath
var _under: ColorRect  ## blue-green tint when the camera is under the water
var _prompt: Label
var _flash: ColorRect
var _where := ""  ## the street you're on, read off its signs ("Tar Lane, Harbour Quarter")
var _where_left := 0.0


func _ready() -> void:
	theme_type_variation = "HudPanel"  # (src/view/ui_theme.gd)
	for c in get_parent().get_children():  # a CanvasLayer doesn't pass the window's theme down: give it to each panel
		if c is Control:
			c.theme = get_tree().root.theme
	preload("res://src/view/ui_theme.gd").tag.call_deferred(get_parent())  # "alpha" corner tag
	_hp_bar = _bar(Color(0.85, 0.2, 0.2), 0)
	_guard_bar = _bar(Color(0.3, 0.55, 0.95), 1)
	_stamina_bar = _bar(Color(0.9, 0.75, 0.2), -1)
	_breath_bar = _bar(Color(0.55, 0.85, 0.95), -2)
	_under = ColorRect.new()
	_under.set_anchors_preset(Control.PRESET_FULL_RECT)
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.color = Color(0.05, 0.3, 0.35, 0.45)
	_under.visible = false
	get_parent().add_child.call_deferred(_under)
	get_parent().move_child.call_deferred(_under, 0)  # under the bars and text
	add_to_group("hud")
	_flash = ColorRect.new()  # screen-wide tint when you're hurt
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(0, 0, 0, 0)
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
	_prompt.offset_top = -120
	_prompt.offset_bottom = -120
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.visible = false
	get_parent().add_child.call_deferred(_prompt)


func _bar(color: Color, row: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(260, 18)
	# Anchored to the bottom-left corner so it stays there at any window size (HP above Guard).
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 16
	bar.offset_right = 276
	bar.offset_bottom = -16.0 - (1 - row) * 26
	bar.offset_top = bar.offset_bottom - 18
	var label := Label.new()  # the numbers, drawn on the bar
	label.name = "Value"
	label.theme_type_variation = "BarText"
	label.theme = get_tree().root.theme
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(label)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	get_parent().add_child.call_deferred(bar)
	return bar


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	_where_left -= delta
	if _where_left <= 0.0:
		_where_left = 0.5
		var gen := get_tree().get_first_node_in_group("world_gen")
		_where = gen.street_at(player.global_position) if gen and not player._boat else ""
	_hp_bar.max_value = player.health.maximum
	_hp_bar.value = player.health.current
	_guard_bar.max_value = 100
	_guard_bar.value = player.guard
	_guard_bar.modulate = Color(1, 0.5, 0.5) if player.stunned_left > 0.0 else Color.WHITE
	_hp_bar.get_node("Value").text = "%s %d / %d" % [tr("HP"), player.health.current, player.health.maximum]
	_guard_bar.get_node("Value").text = tr("Guard") + (" " + tr("(BROKEN!)") if player.stunned_left > 0.0 else "")
	_stamina_bar.visible = player.stamina < player.STAMINA_MAX - 0.01
	_stamina_bar.max_value = player.STAMINA_MAX
	_stamina_bar.value = player.stamina
	_stamina_bar.get_node("Value").text = tr("Stamina") + (" " + tr("(worn out!)") if player.stamina <= 0.0 else "")
	_breath_bar.visible = player.breath < 0.999
	_breath_bar.max_value = 1.0
	_breath_bar.value = player.breath
	_breath_bar.get_node("Value").text = tr("Breath") + (" " + tr("(drowning!)") if player.breath <= 0.0 else "")
	var cam := get_viewport().get_camera_3d()
	_under.visible = cam != null and cam.global_position.y < player.water_surface(cam.global_position) - 0.1
	var npc: Node = player.talk_target()
	var special := tr("ready") if player.shockwave_cooldown_left == 0.0 else "%.0fs" % ceilf(player.shockwave_cooldown_left)
	text = (tr("Esc: menu & controls") + "    " + tr("M: map") + "    " + tr("I: bag") + ("    F1: cheats" if OS.is_debug_build() else "") + ("    [CHEATS]" if World.cheated else "") + "\n"
		+ World.clock.text() + ("    " + _where if _where != "" else "") + (("    %s: %s" % [tr("AI talk"), Llm.status + (" (%s)" % tr(Llm.tier) if Llm.tier else "")]) if Llm.status != "ready" else "")
		+ (("    " + tr("Getting the better AI: %s") % Llm.download) if Llm.download not in ["", "done"] else "")
		+ "    " + tr("Lv %d") % preload("res://src/sim/progression.gd").level_for(player.xp) + (("  (" + tr("%d points: Esc > Character") % player.points + ")") if player.points > 0 else "")
		+ "    %s %d" % [tr("Coins"), player.coins] + _memberships(player)
		+ ("\n" + _sailing_text(player._boat) + _nav_text() if player._boat else "\n%s: %s" % [tr("Shockwave"), special])
		+ ("\n\n" + SaveGame.message if SaveGame.message else "")
		+ ("\n\n" + tr("QUESTS") + Quests.log_text() + Errands.log_text() if Quests.log_text() + Errands.log_text() else "")
		+ ("\n\n" + tr("DATA ERRORS: %d (see the log)") % SaveGame.data_problems.size() if SaveGame.data_problems else "")
		+ (_debug_text() if World.debug_overlay else ""))
	size = Vector2.ZERO  # shrink the panel to its text
	var lines: Array[String] = []
	var act: String = Errands.prompt(player)
	if act != "":
		lines.append("%s  %s" % [_key("interact"), act])
	if npc:
		lines.append(tr("%s  Talk (%d nearby)") % [_key("type_message"), player.talk_candidates().size()])
	_prompt.text = "\n".join(lines)
	_prompt.visible = not lines.is_empty() and not get_tree().paused
	_prompt.size = Vector2.ZERO


## A quick colour wash over the screen (taking a hit).
func flash(color: Color) -> void:
	_flash.color = color
	create_tween().tween_property(_flash, "color:a", 0.0, 0.3)


## The key (or pad button) of an action, for prompts: "E", "T"... or the pad's face button when a pad is connected.
func _key(action: String) -> String:
	if not Input.get_connected_joypads().is_empty():
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton:
				return ["A", "B", "X", "Y"][clampi(e.button_index, 0, 3)]
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string(e.physical_keycode if e.physical_keycode != 0 else e.keycode)
	return "?"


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
func _nav_text() -> String:
	var hz := get_tree().get_first_node_in_group("hazards")
	if hz == null:
		return ""
	var skill: float = hz.current_skill()
	return "  |  " + tr("navigation %d%% (dangers x%.2f)") % [int(skill * 100.0), Navigation.rate(skill) / Navigation.BASE_RATE]


func _sailing_text(boat: Node) -> String:
	var angle := Sailing.wind_angle(boat.forward_2d(), World.wind)
	var point := "downwind" if angle < 45.0 else ("reaching" if angle < 120.0 else ("close-hauled" if angle < 150.0 else "INTO THE WIND (rowing)"))
	return tr("Sailing %s  |  wind %d%%  |  trim %d%% (best %d%%, Z/X)  |  speed %.1f  |  hull %d%%") % [tr(point),
		int(World.wind.length() * 100), int(boat.trim * 100), int(Sailing.ideal_trim(angle) * 100), absf(boat._speed), int(boat.hull)] + _hold_text(boat)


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
		elif s.surrendered():
			t += "\n" + tr("E: board the merchant ship: it has struck its colours (%d %s)") % [int(s.ship.amount), s.ship.good]
		else:
			t += "\n" + tr("E: board the merchant ship and fight its crew (%d %s). It's a crime.") % [int(s.ship.amount), s.ship.good]
	t += "\n" + (tr("Attack: fire the cannons") if Naval._reload_left <= 0.0 else tr("Reloading... %.0fs") % Naval._reload_left)
	return t
