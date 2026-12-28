extends PanelContainer
## Shows a conversation; the player picks with keys 1-4, or presses T to type freely (AI talk), Esc leaves.
## The TALK BUTTON (T, or the right stick click) opens it from anywhere: first a list of the people who just said
## something to you and everyone you can talk to nearby; you pick who (no "walk up and press E").
## The world pauses while it's open. Logic: src/sim/dialogue.gd (scripted) and src/sim/npc_talk.gd (AI).

const Customs := preload("res://src/sim/customs.gd")
const Dialogue := preload("res://src/sim/dialogue.gd")
const NpcTalk := preload("res://src/sim/npc_talk.gd")
const Social := preload("res://src/sim/social.gd")
const Living := preload("res://src/sim/living.gd")
const Factions := preload("res://src/sim/factions.gd")
const Traits := preload("res://src/sim/traits.gd")
const Speech := preload("res://src/view/speech.gd")
const Talk := preload("res://src/view/talk.gd")
const Deeds := preload("res://src/view/deeds.gd")
const Bargain := preload("res://src/sim/bargain.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const SPOKEN_SECONDS := 20.0  ## a line said in conversation stays up this long (the world is paused meanwhile anyway)
## A navigator's price depends on what they think of you: a friend sails cheap, a stranger dear,
## and someone who dislikes you won't sail with you at any price.
const HIRE_PRICES := [[30.0, 1500], [10.0, 3000], [0.0, 6000]]  ## [min opinion, coins]
const Thread_ := preload("res://src/sim/talk_thread.gd")
const Acts := preload("res://src/view/talk_acts.gd")
const TALK_SLOT := 1  ## the AI server's slot of the conversation (0: quests, reflections)

var _npc: Node
var _choices: Array = []
var _history: Array = []  ## [[player line, reply], ...] for this conversation only
var _selected := 0  ## highlighted choice (arrows / D-pad + Enter / A)
var busy := false  ## waiting for the AI (reflection.gd waits for this too)
var talks := 0  ## conversations opened this session (the HUD's "What now?" hint, src/sim/hints.gd)
var first_words_msec := 0  ## when the last reply's first words showed (tests/probe_talk_player.gd prints it)
var last_label := ""  ## what the AI made of the last typed line (tests/probe_talk_lab.gd prints it)
var _picker: Array = []  ## talk button: the people to choose from (empty = not picking)
var _menu_text := ""  ## a menu (shop, bag, chest...: menu()) instead of a dialogue node
var last_line := ""  ## the last thing someone said to you (it floats over them, not in this box)
var _speaker: Node3D  ## who is talking: a character, a ship or a yard

@onready var _label: RichTextLabel = $Box/Label  ## (a RichTextLabel: long menus scroll, 2026-12-13)
@onready var _text_box: LineEdit = $Box/Input


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep working while the world is paused
	# The sketched talk box: wide, over the stamina bar and the mode circles (src/view/hud_frame.gd), room above them.
	offset_left = 90.0
	offset_right = -90.0
	offset_top = -350.0
	offset_bottom = BOTTOM
	grow_vertical = Control.GROW_DIRECTION_BEGIN  # a long list grows upward, never over the bottom HUD
	visible = false
	visibility_changed.connect(func() -> void:  # the "T Talk" prompt would sit on top of the box
		var hud := get_tree().get_first_node_in_group("hud")
		if hud and visible:
			hud._prompt.visible = false)
	visibility_changed.connect(queue_redraw)
	visibility_changed.connect(func() -> void:  # (2026-12-16) the box rises into place instead of popping
		if visible:
			modulate.a = 0.0  # (only the light: sliding it as well fought with the box's growing, and pushed a long list off the screen)
			create_tween().tween_property(self, "modulate:a", 1.0, 0.16))
	resized.connect(queue_redraw)
	var look: StyleBox = preload("res://src/view/ui_theme.gd").slim(0.95, Vector2(38, 28))
	look.fill = Color("#2c0f13")
	look.silk = 0.12
	add_theme_stylebox_override("panel", look)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE  # (the wheel moves the highlight, and the list goes with it)
	_text_box.text_submitted.connect(func(text: String) -> void: say(text))


const BOTTOM := -110.0


## (2026-12-16) The box is as tall as what it holds (it was 240 px for two choices), up to 420; past that it scrolls.
func _process(_delta: float) -> void:
	if not visible:
		return
	var want := clampf(_label.get_content_height() + (_text_box.size.y + 6.0 if _text_box.visible else 0.0) + 64.0, 110.0, maxf(get_viewport().get_visible_rect().size.y - 330.0, 300.0))  # (as tall as there is room for, under the banner)
	if absf(offset_bottom - offset_top - want) > 1.0 or offset_bottom != BOTTOM:
		offset_bottom = BOTTOM
		offset_top = BOTTOM - want


## The talk button: who do you want to talk to?
func open_picker() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or SaveGame.dying or player.is_busy():
		return
	var candidates: Array = player.talk_candidates()
	if preload("res://src/view/quarrels.gd").give_in(player):  # (in a fight T is a way out of it)
		return
	if candidates.is_empty():
		SaveGame.say(tr("Nobody close enough to talk to."))
		return
	var aimed := _aimed_at(candidates)  # (2026-12-16) T talks straight to whoever you look at, or the only one there
	if aimed != null or candidates.size() == 1:
		open(aimed if aimed != null else candidates[0])
		return
	_picker = candidates
	_npc = null
	_selected = 0
	_text_box.visible = false
	get_tree().paused = true
	_redraw_picker()
	visible = true


## The candidate closest to the middle of the screen, within 6 m and 20 degrees of where the camera looks; or null.
func _aimed_at(candidates: Array) -> Node:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	var look := -cam.global_transform.basis.z
	var best: Node = null
	var best_dot := cos(deg_to_rad(20.0))
	for npc: Node3D in candidates:
		var to := npc.global_position + Vector3(0, 1.2, 0) - cam.global_position
		var d := look.dot(to.normalized())
		if d > best_dot and npc.global_position.distance_to(get_tree().get_first_node_in_group("player").global_position) < 6.0:
			best = npc
			best_dot = d
	return best


func _redraw_picker() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var text := tr("Who do you talk to?") + "\n"
	_head_lines = text.count("\n") + 1
	for i in _picker.size():
		var npc: Node3D = _picker[i]
		var who: String = npc.display_name if npc.display_name != tr("Stranger") else tr("Someone")
		if not npc.shown().is_empty() and npc.display_name == tr("Stranger"):
			who += " (%s)" % ", ".join(npc.shown().map(func(f: String) -> String: return tr(f)))
		var said := ""
		if npc.last_spoke_msec >= 0 and Time.get_ticks_msec() - npc.last_spoke_msec < 30000:
			said = "  \"%s\"" % npc._bubble.text
		text += "\n %s %d)  %s%s  (%d m)" % ["▶" if i == _selected else "  ", i + 1, who, said, int(player.global_position.distance_to(npc.global_position))]
	_label.text = text
	_keep_in_view.call_deferred(_picker.size())


func _pick(index: int) -> void:
	if index < _picker.size():
		var npc: Node = _picker[index]
		_picker = []
		open(npc)


func open(npc: Node) -> void:
	talks += 1
	_picker = []
	_npc = npc
	_history = []
	npc.talked()
	_attend(npc)
	Errands.guide.met(npc)
	get_tree().paused = true
	Engine.max_fps = 30  # world is frozen anyway; frees the CPU/GPU for the AI (10 made the box and the streamed words choppy)
	_show(Dialogue.start_node(npc.dialogue, npc.memory))
	if can_type() and Llm.is_ready():
		_warm_up(npc)


## Someone has something to say as they reach you: over their head, no box (T answers).
func greet(npc: Node) -> void:
	var node := Dialogue.start_node(npc.dialogue, npc.memory)
	if node != "":
		npc.say_line(_line_of(npc, node), 8.0)
		last_line = npc._bubble.text


## What `npc` says at dialogue node `node_id`, ready to read.
func _line_of(npc: Node, node_id: String) -> String:
	var vars := Dialogue.template_vars(npc.display_name, npc.memory, World.clock.hour(), npc.busy_with())
	for key: String in ["player_feeling", "time_of_day", "doing"]:
		vars[key] = tr(vars[key])
	vars.news = Talk.news(npc)
	vars.merge(npc._stats.get("vars", {}))  # what this person knows (the mentor: where the brute is)
	var text: String = Talk.fill_chatter(tr(npc.dialogue.nodes[node_id].text), npc)
	return Dialogue.fill(text, vars).strip_edges()


## Words go over the speaker's head (never in the box).
func _speak(line: String) -> void:
	last_line = line
	if not is_instance_valid(_speaker) or line == "":
		return
	if _speaker.has_method("say_line"):
		_speaker.say_line(line, SPOKEN_SECONDS)
	else:
		Speech.over(_speaker, line, 9.0, SPOKEN_SECONDS)


## Both of you turn to each other, so you can read what they say.
func _attend(who: Node3D) -> void:
	_hush()
	_speaker = who
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	player.look_toward(who.global_position)
	if who.has_method("in_talk"):
		who.in_talk(true)
		who.face_towards(player.global_position)


func _hush() -> void:
	if is_instance_valid(_speaker) and _speaker.has_method("in_talk"):
		_speaker.in_talk(false)
	_speaker = null


## Who you talk to, on a small gilded plate over the top edge.
func _draw() -> void:
	var Ui := preload("res://src/view/ui_theme.gd")
	var who: String = (_npc.display_name if _npc != null else tr("Talk"))
	var font := get_theme_font("font", "Title")
	var w := maxf(font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 130.0, 260.0)
	var tab := Rect2((size.x - w) / 2.0, -30.0, w, 46.0)
	if _name_plate == null:
		_name_plate = Ui.plate(Color("#3a1216"))
	draw_style_box(_name_plate, tab)
	draw_string(font, Vector2(tab.position.x, tab.position.y + 31.0), who, HORIZONTAL_ALIGNMENT_CENTER, w, 23, Ui.BRASS_LIGHT)
	var bar := _label.get_v_scroll_bar()  # more above, more below: a small gold arrow, and what turns the page
	var over := _label.get_content_height() - _label.size.y
	if over > 2.0:
		var x := size.x / 2.0
		if bar.value > 2.0:
			draw_colored_polygon([Vector2(x - 11, 27), Vector2(x + 11, 27), Vector2(x, 17)], Ui.BRASS_LIGHT)
		if bar.value < over - 2.0:
			draw_colored_polygon([Vector2(x - 11, size.y - 27), Vector2(x + 11, size.y - 27), Vector2(x, size.y - 17)], Ui.BRASS_LIGHT)
			draw_string(get_theme_default_font(), Vector2(size.x - 330.0, size.y - 14.0), tr("Mouse wheel or arrows: more"), HORIZONTAL_ALIGNMENT_RIGHT, 300.0, 16, Ui.BRASS_LIGHT)


var _name_plate: StyleBox


## The conversation as the AI has it (talk_thread.gd): made when the box opens, read by the model while you read their greeting, and kept
## for a while after, so coming back a moment later costs nothing.
var _thread: Thread_
var _thread_npc: Node
var _thread_choices: Array = []
var _thread_near: Array = []
var _thread_at := 0.0
var _reading := false


## Prices in a choice may move; what counts is which choices there are.
static func _words(c: Dictionary) -> String:
	return str(c.text).get_slice("(", 0)


func _same_talk(npc: Node) -> bool:
	return _thread != null and _thread_npc == npc and World.clock.minutes - _thread_at < 20.0 and _thread_choices.map(_words) == _all_choices.map(_words)


func _start_thread(npc: Node) -> void:
	_thread_at = World.clock.minutes
	if _same_talk(npc):
		_thread_choices = _all_choices  # (fresh callables behind the same words)
		return
	_thread_npc = npc
	_thread_choices = _all_choices
	_thread_near = Deeds.people_near(npc)
	var talk := Acts.with_acts(NpcTalk.with_deeds(NpcTalk.with_choices(npc.talk, _all_choices)))  # anything you could pick, you can just say
	var known := Errands.mates.note(npc) + _goal_note(npc) + _between_note(npc) + _home_note(npc) + _traits_note(npc) + _world_note(npc) + Acts.company(npc, _thread_near) + preload("res://src/view/wrongs.gd").ai_note(get_tree().get_first_node_in_group("world_gen"), npc)
	var day := Living.day_text(npc, World.clock.minutes)
	if day != "":
		known += " Your own day (it happened to YOU, not said by the player): %s" % day.trim_prefix("Earlier today you: ")
	known += " Your memories of the player: %s" % NpcTalk.memory_lines(npc.memory, Llm.config.memory_text) + Acts.heard(npc)
	_thread = Thread_.new(talk, npc.display_name, known, Llm.config.rules, _thread_near.map(func(n: Node) -> String: return String(n.display_name)))


func _warm_up(npc: Node) -> void:
	var before := _thread
	_start_thread(npc)
	if _thread == before:
		return  # (you only turned round: they still know what you were talking about)
	_reading = true
	await Llm.recall(Thread_.common(Llm.config.rules), TALK_SLOT)
	await Llm.write(_thread.parts.duplicate(), TALK_SLOT, "", {}, 0)
	_reading = false


## A long talk is read again from its last lines on (some 3 s), while you read their answer and type yours.
func _reread(th: Thread_) -> void:
	_reading = true
	await Llm.recall(Thread_.common(Llm.config.rules), TALK_SLOT)
	await Llm.write(th.parts.duplicate(), TALK_SLOT, "", {}, 0)
	_reading = false


## A menu in the box (src/view/errands.gd: shop, bag, chest, favours): choices are {"text", "call": Callable};
## the callable decides what's next (another menu, or close()). npc may be null (your bag).
func menu(text: String, choices: Array, speaker: Node = null) -> void:
	_picker = []
	_npc = speaker if speaker != null and speaker.has_method("say_line") else null
	if speaker != null:  # the first line is what they SAY (over their head); the rest is for your eyes, here
		if speaker != _speaker:
			_attend(speaker)
		var said := text.get_slice("\n", 0)
		var colon := said.find(":  ")
		said = said.substr(colon + 3) if colon >= 0 else said
		_speak(said.trim_prefix("\"").trim_suffix("\""))
		text = text.substr(text.get_slice("\n", 0).length()).strip_edges()
	_menu_text = text
	_choices = choices
	_selected = 0
	_text_box.visible = false
	get_tree().paused = true
	_redraw()
	visible = true


func choose(index: int) -> void:
	if index < _choices.size():
		_run(_choices[index])


func _run(choice: Dictionary) -> void:
	if choice.has("call"):
		choice.call.call()
		return
	if not _npc:
		return
	var act: String = choice.get("action", "")
	if act == "":
		_show(Dialogue.choose(choice, _npc.memory))
		return
	var npc := _npc
	close()
	match act:
		"follow":
			npc.following = true
			npc.say_line(tr("Lead the way!"))
		"stay":
			npc.following = false
			npc.say_line(tr("I'll wait here."))
		"spar":
			if Social.accepts_spar(npc._stats.traits, npc.memory.opinion_of("player")):
				if Traits.of(npc.traits, "pride") >= 0.65:
					npc.learn("proud")  # "Me? Lose to you?"
				npc.start_spar()
			else:
				npc.say_line(tr("A fight? No thanks, not today."))
		"hire":
			npc.say_line(hire(npc).line, 7.0)
		"join":  # every path is hard: they only take you once your name means something to them
			var gen := get_tree().get_first_node_in_group("world_gen")
			var player := get_tree().get_first_node_in_group("player")
			var f: Dictionary = gen.politics.factions[npc.faction]
			var known: Dictionary = gen.known_at(gen.island_of(npc))  # what THEY know of you, not your worldwide name
			var rep: float = known.rep.get(f.id, 0.0)
			var why := Factions.join_refusal(gen.faction_config, gen.politics, f.id, rep, known.members.filter(func(m: String) -> bool: return m in player.member_of))
			if why != "":
				npc.say_line(tr(why), 6.0)
			elif player.join_block(f.id) != "":
				SaveGame.say(player.join_block(f.id))
			elif player.flag_up:  # ADR-007: warned first
				menu(tr("Joining %s takes your own flag down.") % f.name, [
					{"text": tr("Take it down and join."), "call": func() -> void:
						close()
						_enlist(npc, f)},
					{"text": tr("Keep my flag."), "call": close}])
			else:
				_enlist(npc, f)


func _enlist(npc: Node, f: Dictionary) -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var player := get_tree().get_first_node_in_group("player")
	player.join_faction(f.id)
	npc.say_line(tr("Welcome. Don't make us regret it."), 5.0)
	SaveGame.say(tr("You joined %s as %s.") % [f.name, Factions.rank(gen.faction_config, f, player.reputation.get(f.id, 0.0))])


func navigator_price(npc: Node) -> int:
	var price := 6000
	for p: Array in HIRE_PRICES:
		if npc.memory.opinion_of("player") >= p[0]:
			price = p[1]
			break
	return int(round(price * Traits.price_factor(npc.traits) / 10.0)) * 10  # a greedy navigator asks more


## Asks a navigator to join your crew. Returns {"ok", "line" (what they say), "note" (for the AI reply)}.
func hire(npc: Node) -> Dictionary:
	var captain := get_tree().get_first_node_in_group("player")
	var opinion: float = npc.memory.opinion_of("player")
	if opinion < 0.0:
		return {"ok": false, "line": tr("Sail with you? After what you've done? Never."), "note": "The player asked you to join their crew. You refused: you don't like them."}
	if npc.id in captain.crew:
		return {"ok": false, "line": tr("I'm in your crew already, captain."), "note": "You are in the player's crew already."}
	if captain.crew.size() >= Errands.crew_size:
		return {"ok": false, "line": tr("Your boat's full, captain. No room for me."), "note": "The player asked you to join, but there is no room on their ship."}
	var price := navigator_price(npc)
	if captain.coins < price:
		var cheaper := tr(" Get to know me better and it's cheaper.") if price > 1500 else ""
		return {"ok": false, "line": tr("I'll navigate for you, but it's %d coins. You have %d.%s") % [price, captain.coins, cheaper],
			"note": "The player asked you to join their crew. You'd do it for %d coins, but they only have %d." % [price, captain.coins]}
	captain.coins -= price
	Errands.sign_on(npc)  # (they walk with you to the ship: they used to vanish where they stood)
	SaveGame.say(tr("%s joined your crew as navigator for %d coins (skill %d%%).") % [npc.real_name, price, int(npc.navigation * 100.0)])
	return {"ok": true, "line": tr("Deal. I'll get my charts."), "note": "The player hired you as their navigator for %d coins. You agreed and are joining their crew now." % price}


## Choices everyone has (Phase 1.5): friends can come along; anyone can be asked for a friendly fight.
func _extra_choices() -> Array:
	var extra: Array = []
	if _npc.aboard:  # at sea: ship's business and small talk (what belongs ashore waits for the shore)
		return Errands.mates.choices(_npc) + [{"text": "Ask about something.", "generic": true, "opens": true, "call": Talk.ask_menu.bind(self, _npc)},
			{"text": "Say something to them.", "generic": true, "opens": true, "call": Talk.say_menu.bind(self, _npc)}]
	if _npc.following:
		extra.append({"text": "Wait here.", "action": "stay"})
	elif Social.is_friend(_npc.memory.opinion_of("player")):
		extra.append({"text": "Come with me.", "action": "follow", "generic": true})
	if not _npc.sparring:
		extra.append({"text": "Fancy a friendly fight?", "action": "spar", "generic": true})
	if _npc.navigation > 0.0 and not _npc.aboard and not _npc.id in get_tree().get_first_node_in_group("player").crew:
		extra.append({"text": tr("Join my crew as navigator. (%d coins)") % navigator_price(_npc), "action": "hire", "generic": true})
	var gen := get_tree().get_first_node_in_group("world_gen")
	if _npc.faction != "" and gen and gen.politics.factions.has(_npc.faction):
		var secret: bool = _npc._stats.get("secret", false)
		if not secret or Social.is_friend(_npc.memory.opinion_of("player")):  # a secret rebel only trusts a friend with it
			if secret:
				_npc.learn(_npc._stats.get("faction_label", _npc.faction))  # they just told you, quietly
			extra.append({"text": tr("I want to join %s.") % gen.politics.factions[_npc.faction].name, "action": "join", "generic": true})
	extra.append({"text": "Ask about something.", "generic": true, "opens": true, "call": Talk.ask_menu.bind(self, _npc)})
	extra.append({"text": "Say something to them.", "generic": true, "opens": true, "call": Talk.say_menu.bind(self, _npc)})
	return Errands.choices_for(_npc) + extra


func close() -> void:
	_hush()
	_picker = []
	_menu_text = ""
	visible = false
	_text_box.visible = false
	_npc = null
	get_tree().paused = false
	Engine.max_fps = get_node("/root/Settings").fps_cap()  # back to your own cap


func is_open() -> bool:
	return visible


func can_type() -> bool:
	return _npc != null and not _npc.talk.is_empty() and Llm.status in ["starting", "ready"]


## Free talk: the AI picks which allowed event (if any) happened, memory updates, then the character replies.
func say(text: String) -> void:
	text = text.strip_edges()
	if text == "" or busy or not _npc:
		return
	var npc := _npc
	_text_box.clear()
	if not Llm.is_ready():
		_label.text = tr("%s doesn't seem to hear you.  (AI: %s, try again in a few seconds)") % [npc.display_name, Llm.status]
		_speak("...")
		return
	Acts.hear(npc, text)
	busy = true
	first_words_msec = 0
	_text_box.editable = false
	_label.text = tr("You:  %s") % text
	_speak("...")
	var read := Bargain.read(text)
	var ways := Talk.ways(npc)
	if not ways.is_empty() and text.length() < 40 and Customs.greets(text, ways) != 0:  # greeted their way (or another island's)
		_plainly(npc, text, {"ok": false, "line": Talk.greeted(npc, Customs.greets(text, ways)), "note": "The player greeted you the way people do on your island." if Customs.greets(text, ways) > 0 else ""})
		return
	var ordered: Dictionary = Errands.command.heard(npc, text)  # the captain speaks to one of the crew
	if not ordered.is_empty():
		_plainly(npc, text, ordered)
		return
	var small := Acts.plain(npc, text)  # a bet, a loan, "give it back": what anybody tries
	if not small.is_empty():
		_plainly(npc, text, small)
		return
	var told := Bargain.orders(text)  # said so plainly that it is done or refused, never only talked about
	if told != "" and not (read.yes and str(Deeds.bargain(npc).get("deed", "")) == told):  # ("ok, join me then" is a yes)
		_plainly(npc, text, Deeds.ask(npc, told, Deeds.whom(npc, text) if told in Deeds.Persuasion.TARGETED else null, float(read.number), {"text": text}))
		return
	var plain := Deeds.answer(npc, text)  # in the middle of a bargain a yes is a yes: no AI needed to hear it
	if plain.is_empty():
		plain = Errands.mates.heard(npc, text)  # an order to one of your crew
	if plain.is_empty() and read.confess:
		plain = _confess(npc)
	if plain.is_empty() and read.crew and not read.confess and npc.can_talk():
		plain = Deeds.ask(npc, "crew", null, float(read.number))
	if plain.is_empty() and not Bargain.says(text, Bargain.NOT_THAT) and Bargain.says(text, "\\b(join me|come (with|along with) me|follow me|travel with me)\\b"):
		plain = Deeds.ask(npc, "follow", null, float(read.number))
	if not plain.is_empty():
		_plainly(npc, text, plain)
		return
	var pick := Bargain.picks(text, _all_choices, Acts.with_acts(npc.talk).events)  # plain enough to need no AI: "any work for me?", "let's trade", "I'll deal with him"
	if pick.has("choice"):
		busy = false
		_text_box.editable = true
		last_label = "choice_%d" % pick.choice
		_run(_all_choices[pick.choice])
		return
	if Acts.EVENTS.get(pick.get("label", ""), {}).get("bare", false):
		Acts.feel(npc, pick.label)
		_plainly(npc, text, Acts.act(npc, pick.label, text).merged({} if pick.label == "asks_way" else {"ok": false}, true))  # (only who walks off with you ends the talk)
		last_label = pick.label
		return
	if pick.has("label"):
		last_label = pick.label
		NpcTalk.apply(npc.talk, pick.label, npc.memory)
	while _reading:  # (still reading who they are: you were quicker than that)
		await get_tree().process_frame
	if not _same_talk(npc):
		await _warm_up(npc)
	var th := _thread
	# One request says what your line was; the next goes straight on from there with their answer, word by word.
	var first: Dictionary = await Llm.write(th.line(text), TALK_SLOT, Thread_.grammar(th.talk, th.names), {"temperature": 0.0}, 28)
	if _npc != npc:
		busy = false
		_text_box.editable = true
		_thread = null  # (what the slot holds is not what we wrote down)
		return
	th.wrote_label(first)
	var said := th.read(first.get("text", ""))
	var label: String = said.label
	if pick.has("label") and label != pick.label:
		label = pick.label
		th.unlabel("The player means it: %s" % npc.talk.events[label].means)
	if label in ["insult", "threat"] and read.about_me:
		label = "none"  # ("I'm a brute" is about yourself, not about them)
	if NpcTalk.choice_index(label) >= 0 and not Bargain.could_be(text, str(_thread_choices[NpcTalk.choice_index(label)].text)):
		label = "none"
		th.unlabel("That was a question about you, answer it.")
	if NpcTalk.choice_index(label) >= 0 and not text.contains("?") and Bargain.says(text, "^\\s*(hi|hello|hey|good (morning|day|evening|afternoon)|greetings|ahoy)\\b"):
		label = "none"  # (a greeting asks for nothing)
		th.unlabel("That was only a greeting.")
	last_label = label
	if NpcTalk.choice_index(label) >= 0:
		busy = false
		_text_box.editable = true
		th.close("")
		th.note("The player asked: \"%s\"." % text)
		_run(_thread_choices[NpcTalk.choice_index(label)])
		return
	var remembered := NpcTalk.apply(npc.talk, label, npc.memory)
	Acts.feel(npc, label)
	var deed := {}
	if label == "hire" and not npc.aboard:  # they name a price first, and wait for your yes
		deed = Deeds.ask(npc, "crew", null, 0.0)
	elif label == "asks_deed":  # the AI only says WHAT was asked; persuasion.gd decides (src/view/deeds.gd)
		if said.deed.is_empty():
			deed = {"ok": false, "line": tr("Say that again? What do you want me to do?"), "note": ""}
		else:
			var at: int = said.deed.target
			if at < 0 and Bargain.says(text, "\\b(next to you|beside you|over there|that (man|woman|one|guy|person|fool)|those|him|her|them|nearest|closest)\\b"):
				at = 0  # (they mean whoever stands nearest)
			var whom: Variant = _thread_near[at] if at >= 0 and at < _thread_near.size() else null
			deed = Deeds.ask(npc, said.deed.deed, whom if is_instance_valid(whom) else null, said.deed.offer, {"text": text})
	elif Acts.EVENTS.get(label, {}).get("bare", false):
		deed = Acts.act(npc, label, text)
	# What the game decided is said in the game's own words, so it is true (the AI said "thirty" for 300, and told of a voyage that never was).
	var reply: String = deed.get("line", "")
	if deed.is_empty():
		reply = await _speak_on(npc, th)
		if _npc == npc and NpcTalk.bad_reply(reply, text, _history):  # once more; then a plain line rather than a broken one
			var again: Dictionary = await Llm.write(th.line("(Say that differently, in your own voice. Offer nothing and promise nothing, only talk.)"), TALK_SLOT, Thread_.grammar(th.talk, th.names), {"temperature": 0.0}, 28)
			th.wrote_label(again)
			reply = await _speak_on(npc, th)
			if NpcTalk.bad_reply(reply, text, _history):
				reply = Talk.line(npc, "act_shrug")
	else:
		th.close("")
		th.note("You answered: \"%s\" %s" % [reply, deed.get("note", "")])
	for event: String in remembered:
		th.note(Llm.config.memory_text.get(event, "You will remember this of the player: %s." % event.replace("_", " ")))
	busy = false
	_text_box.editable = true
	if _npc != npc:
		return  # conversation was closed while it was thinking
	if reply == "":
		reply = "..."
	_history.append([text, reply])
	var note := ""
	for event: String in remembered:
		note += tr("\n   (%s will remember that: %s %+d)") % [npc.display_name, event.replace("_", " "), remembered[event]]
	_speak(reply)
	_label.text = tr("You:  %s") % text + note
	_text_box.edit()
	if th.shorten_early():
		_reread(th)


## The game's own answer to what you typed, in plain words.
func _plainly(npc: Node, text: String, said: Dictionary) -> void:
	busy = false
	_text_box.editable = true
	_history.append([text, said.line])
	last_label = "bargain"
	if _thread != null and _thread_npc == npc:
		_thread.note("The player said: \"%s\" You answered: \"%s\" %s" % [text, said.line, said.get("note", "")])
	_speak(said.line)
	_label.text = tr("You:  %s") % text
	if said.get("spar", false):
		close()
		npc.start_spar()
	elif said.get("over", false) or said.ok:
		_text_box.edit()
		var lines := _history.size()
		await get_tree().create_timer(1.6, true, false, true).timeout
		if _npc == npc and not busy and _history.size() == lines and _text_box.text == "":  # (unless you are already saying the next thing: it was swallowed)
			close()  # it is agreed: on with it
	else:
		_text_box.edit()


func _confess(npc: Node) -> Dictionary:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return gen.get_node("Land").thefts.confess(npc) if gen and gen.has_node("Land") else {}


## Their answer, from after the label on: over their head as it comes. Returns it cleaned.
func _speak_on(npc: Node, th: Thread_) -> String:
	var grow := func(so_far: String) -> bool:
		if _npc != npc:
			return false
		first_words_msec = first_words_msec if first_words_msec > 0 else Time.get_ticks_msec()
		var shown := _fresh(npc, NpcTalk.clean(so_far, npc.display_name, true))
		if shown != "":
			_speak(shown)
		return true
	var out: Dictionary = await Llm.write(th.parts.duplicate(), TALK_SLOT, "", Llm.config.get("sampling", {"temperature": 0.7}).merged({"stop": ["<|im_end|>", "\n", "|"]}, true), int(Llm.config.reply_tokens), grow)
	if _npc != npc:
		_thread = null
		return ""
	th.wrote(out.get("tokens", []), out.get("text", ""))
	th.used = int(out.get("used", 0))
	return _fresh(npc, NpcTalk.clean(out.get("text", ""), npc.display_name))


func _fresh(npc: Node, reply: String) -> String:
	var ways := Talk.ways(npc)
	reply = NpcTalk.honest(reply)
	if reply == "":
		return ""
	return NpcTalk.fresh(reply, _history.map(func(h: Array) -> String: return str(h[1])), [ways.greet, ways.oath, ways.saying, ways.bye] if not ways.is_empty() else [])


## What there is between you, said plainly: with nothing said, the AI told of voyages you never made together.
static func _between_note(npc: Node) -> String:
	var me := npc.get_tree().get_first_node_in_group("player")
	if npc.id in me.crew:
		return " You are a member of the player's crew."
	return " You have never sailed or travelled with the player and are not in their crew." if not npc.memory.has("joined_crew") else " You once sailed in the player's crew; not any more."


## Where this person lives and works, for the AI: they know their own streets, so they can give directions.
func _home_note(npc: Node) -> String:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or not npc._stats.has("home"):
		return ""
	var home := Vector3(npc._stats.home[0], float(npc._stats.get("home_y", 0.0)), npc._stats.home[1])
	var street: String = gen.street_at(home)
	var town: Dictionary = gen.town_at(home)
	var out := ""
	if street != "":
		out += " You live on %s%s." % [street, (" in " + String(town.name)) if town.get("name", "") != "" else ""]
	for slot: Dictionary in npc._stats.get("routine", []):
		if slot.get("doing", "") == "work":
			var work: String = gen.street_at(Vector3(slot.place[0], home.y, slot.place[1]))
			if work != "":
				out += " You work on %s." % work
			break
	return out


## What this person knows of the world, for the AI (2026-12-13: with nothing to go on, every model invented
## continents and pirates called Blackbeard). Only what reached them (information rule): their own island, its dock and
## shipyard, the islands near it (sailors and traders know further), the pirates on their island's notice board, who
## rules them, the date. The model is told these are the only places and names it may use.
const KNOWS_KM := {"": 25.0, "trader": 80.0, "navigator": 120.0, "pirate": 80.0, "soldier": 60.0, "fisher": 40.0}


func _world_note(npc: Node) -> String:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or not gen.world.has("islands"):
		return ""
	var here_name: String = gen.island_of(npc)
	var here: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		if isl.name == here_name:
			here = isl
	if here.is_empty():
		return ""
	var at := Vector2(here.pos[0], here.pos[1])
	var day: int = World.clock.day()
	var out := " WHAT YOU KNOW (true; never invent other places, rulers or famous people; speak of these only when the talk is about them):"
	var ruler: Dictionary = gen.ruler_of(gen.region_of(npc))
	out += " You are on %s%s." % [here_name, (", ruled by " + String(ruler.get("name", ""))) if ruler.get("name", "") != "" else ", which no one rules"]
	out += " Today is day %d of year %d." % [(day - 1) % 365 + 1, (day - 1) / 365 + 1]
	if here.has("dock"):
		out += " The dock is %s; boats are sold there." % gen.directions(npc.global_position, Vector3(here.dock[0], 0, here.dock[1]))
	for s: Dictionary in here.get("sites", []):
		if s.kind == "shipyard":
			out += " A shipyard builds ships %s." % gen.directions(npc.global_position, Vector3(s.pos[0], 0, s.pos[1]))
			break
	var reach: float = float(KNOWS_KM.get(npc.role, KNOWS_KM[""])) * 1000.0
	var known: Array = []
	for isl: Dictionary in gen.world.islands:
		var d := at.distance_to(Vector2(isl.pos[0], isl.pos[1]))
		if isl.name != here_name and d < reach:
			known.append({"name": isl.name, "d": d, "dir": WorldGen.compass(Vector2(isl.pos[0], isl.pos[1]) - at), "r": float(isl.radius)})
	if known.is_empty():
		out += " You know of no other island."
	else:
		known.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d)
		out += " The nearest island is %s, %d km %s." % [known[0].name, int(round(known[0].d / 1000.0)), known[0].dir]
		out += " Islands you know: " + ", ".join(known.slice(0, 4).map(func(k: Dictionary) -> String: return "%s (%d km %s)" % [k.name, int(round(k.d / 1000.0)), k.dir])) + "."
		known.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.r > b.r)
		var big: Dictionary = known[0] if known[0].r > float(here.radius) else here
		out += " The biggest island you have heard of is %s." % big.name
	var posters: Array = gen.board_posters(here_name)
	posters.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.bounty) > float(b.bounty))
	if posters.is_empty():
		out += " No pirate's name has reached this island."
	else:
		out += " Pirates named on the notice board here: " + ", ".join(posters.slice(0, 2).map(func(p: Dictionary) -> String: return "%s of %s (bounty %d)" % [p.title, p.name, int(p.bounty)])) + "."
	out += " The Marines are the navy that hunts pirates. Nobody here sells sea charts. There are no inns: whoever needs a bed rents a house (a sign hangs by its door)."
	if npc.role == "trader":
		out += " You ARE the trader here: you yourself sell food, bandages, swords, guns and goods; whoever wants to buy says so."
	var me := get_tree().get_first_node_in_group("player") as Node3D
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if not b.prize and b.global_position.distance_to(me.global_position) < 400.0:  # (she lies there for all to see)
			out += " The player's own ship, a %s, lies at the shore here; she has room for a crew of %d." % [str(preload("res://src/sim/order.gd").ship(b.ship_class).label).to_lower(), Errands.crew_size]
	if gen.has_node("Land"):
		out += gen.get_node("Land").ai_note(npc)
	var ways := Talk.ways(npc)
	if not ways.is_empty():
		out += Customs.ai_note(ways, World.clock.minutes)
	return out


## The extra traits (data/traits.json) that stand out, for the AI: "You are also devout, sly."
static func _traits_note(npc: Node) -> String:
	var words := Traits.describe_extra(npc.traits)
	return (" You are also %s." % words) if words != "" else ""


## A notable's goal, for the AI (ADR-003): what they came for, so the reply tells the real story.
static func _goal_note(npc: Node) -> String:
	match String(npc.get_meta("goal", "")):
		"revenge": return " You came looking for the player to pay them back for what they did to you; you are angry and won't be talked out of it easily."
		"collect": return " You came looking for the player because they owe you; you want your money back."
		"repay": return " You came looking for the player to thank them for what they did for you."
	return ""


func _show(node_id: String) -> void:
	if node_id == "":
		close()
		return
	_choices = Dialogue.choices(_npc.dialogue, node_id, _npc.memory)
	if _choices.is_empty():
		_choices = [{"text": "Leave"}]
	_all_choices = _choices + _extra_choices()  # after the story choices, so keys 1-4 keep their meaning
	_choices = _all_choices
	var mode: String = Settings.values.get("talk_choices", "few")
	if can_type() and mode == "few":  # the always-there asks ("got any work?") you just say in your own words
		_choices = _all_choices.filter(func(c: Dictionary) -> bool: return not c.get("generic", false))
	elif can_type() and mode == "off":
		_choices = []
	_menu_text = ""
	_text_box.placeholder_text = tr("Type what you say, then Enter  (Esc leaves)")
	_selected = 0
	_node_id = node_id
	_speak(_line_of(_npc, node_id))
	_redraw()
	visible = true
	if _choices.is_empty() and can_type():
		_type()


var _node_id := ""
var _all_choices: Array = []  ## every choice, shown or not: what you type can match any of them


## The box: only what YOU can say.
func _redraw() -> void:
	var lines: Array = []
	if _menu_text != "":
		lines.append(_menu_text)
	var vars := {}
	if _npc != null and _menu_text == "":
		vars = Dialogue.template_vars(_npc.display_name, _npc.memory, World.clock.hour(), _npc.busy_with())
		for key: String in ["player_feeling", "time_of_day", "doing"]:
			vars[key] = tr(vars[key])
		vars.merge(_npc._stats.get("vars", {}))
	_head_lines = "\n".join(lines).count("\n") + 1 if not lines.is_empty() else 0
	for i in _choices.size():
		lines.append(" %s %d)  %s" % ["▶" if i == _selected else "  ", i + 1, Dialogue.fill(tr(_choices[i].text), vars)])
	if _menu_text == "" and can_type() and not _text_box.visible:
		lines.append("      " + tr("T)  Say anything (type)"))
	_label.text = "\n".join(lines)
	_keep_in_view.call_deferred(_choices.size())


var _head_lines := 0  ## lines of text over the choices


## Long lists scroll: the highlighted choice stays in the middle of the box, whatever stands over the list. (2026-12-26:
## it counted one line for the text on top; with four, the choice you were on lay below the edge.)
func _keep_in_view(count: int) -> void:
	await get_tree().process_frame  # (the text is laid out, the box has its height)
	if not visible or count == 0:
		return
	var bar := _label.get_v_scroll_bar()
	var line := _head_lines + _selected
	var room := _label.size.y
	if _label.get_content_height() <= room + 2.0:
		bar.value = 0.0
	else:
		bar.value = _label.get_paragraph_offset(clampi(line, 0, _label.get_paragraph_count() - 1)) - room * 0.45 if _selected > 0 else 0.0
	queue_redraw()


## Moves the highlight by one (arrows, D-pad, mouse wheel).
func _step(by: int) -> void:
	if not _picker.is_empty():
		_selected = posmod(_selected + by, _picker.size())
		_redraw_picker()
	elif not _choices.is_empty():
		_selected = posmod(_selected + by, _choices.size())
		_redraw()


func _type() -> void:
	_choices = []
	_text_box.visible = true
	_text_box.edit()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):  # before the text box sees it: one Esc always leaves
		close()
		get_viewport().set_input_as_handled()


static func _wants_step(event: InputEvent) -> int:
	if event.is_action_pressed("ui_down", true) or event.is_action_pressed("weapon_next"):
		return 1
	if event.is_action_pressed("ui_up", true) or event.is_action_pressed("weapon_prev"):
		return -1
	return 0


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		if event.is_action_pressed("type_message") and not get_tree().paused:
			open_picker()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("inventory") and not get_tree().paused:
			Errands.open_bag()
			get_viewport().set_input_as_handled()
		return
	if not _picker.is_empty():
		for i in 9:
			if event.is_action_pressed("choice_%d" % (i + 1)):
				_pick(i)
				get_viewport().set_input_as_handled()
				return
		if _wants_step(event) != 0:
			_step(_wants_step(event))
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_accept") or event.is_action_pressed("type_message"):
			_pick(_selected)
			get_viewport().set_input_as_handled()
		return
	if _text_box.visible:
		return  # typing: number keys go into the text box
	if event.is_action_pressed("type_message") and can_type() and _menu_text == "":
		_type()
		get_viewport().set_input_as_handled()
		return
	for i in 9:
		if event.is_action_pressed("choice_%d" % (i + 1)):
			choose(i)
			get_viewport().set_input_as_handled()
			return
	# Controller / arrows: move the highlight, confirm with Enter or (A).
	if _choices.size() > 0 and _wants_step(event) != 0:
		_step(_wants_step(event))
		get_viewport().set_input_as_handled()
	elif _choices.size() > 0 and event.is_action_pressed("ui_accept"):
		choose(_selected)
		get_viewport().set_input_as_handled()
