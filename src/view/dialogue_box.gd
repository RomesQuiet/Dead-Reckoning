extends PanelContainer
## Shows a conversation; the player picks with keys 1-4, or presses T to type freely (AI talk), Esc leaves.
## The world pauses while it's open. Logic: src/sim/dialogue.gd (scripted) and src/sim/npc_talk.gd (AI).

const Dialogue := preload("res://src/sim/dialogue.gd")
const NpcTalk := preload("res://src/sim/npc_talk.gd")
const Social := preload("res://src/sim/social.gd")
const LABEL_SLOT := 0  ## AI server slots: one per request kind, so each keeps its cache
const REPLY_SLOT := 1

var _npc: Node
var _choices: Array = []
var _history: Array = []  ## [[player line, reply], ...] for this conversation only
var _selected := 0  ## highlighted choice (arrows / D-pad + Enter / A)
var busy := false  ## waiting for the AI (reflection.gd waits for this too)

@onready var _label: Label = $Box/Label
@onready var _text_box: LineEdit = $Box/Input


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep working while the world is paused
	visible = false
	_text_box.text_submitted.connect(func(text: String) -> void: say(text))


func open(npc: Node) -> void:
	_npc = npc
	_history = []
	npc.talked()
	get_tree().paused = true
	Engine.max_fps = 10  # world is frozen anyway; frees the 2-core CPU for the AI (14 s -> ~4 s per reply)
	_show(Dialogue.start_node(npc.dialogue, npc.memory))
	if can_type() and Llm.is_ready():
		_warm_up(npc)


## Pre-loads this character's prompts into the AI (1-token answers) while the player reads, so typing is faster.
## (Warming up earlier, while walking, was tried: with the world running the AI gets ~1/3 speed and FPS dips.)
## shortcut: first line ~6-9 s on the 2017 MacBook; save/restore slot caches per character if it bothers.
func _warm_up(npc: Node) -> void:
	var label_body := NpcTalk.label_request(npc.talk, npc.display_name, "Hi")
	label_body.max_tokens = 1
	await Llm.chat(label_body, LABEL_SLOT)  # one at a time: 2 cores can't do both faster
	var reply_body := NpcTalk.reply_request(npc.talk, npc.display_name, npc.memory, Llm.config, [], "Hi", "none")
	reply_body.max_tokens = 1
	Llm.chat(reply_body, REPLY_SLOT)


func choose(index: int) -> void:
	if not _npc or index >= _choices.size():
		return
	var act: String = _choices[index].get("action", "")
	if act == "":
		_show(Dialogue.choose(_choices[index], _npc.memory))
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
				npc.start_spar()
			else:
				npc.say_line(tr("A fight? No thanks, not today."))


## Choices everyone has (Phase 1.5): friends can come along; anyone can be asked for a friendly fight.
func _extra_choices() -> Array:
	var extra: Array = []
	if _npc.following:
		extra.append({"text": "Wait here.", "action": "stay"})
	elif Social.is_friend(_npc.memory.opinion_of("player")):
		extra.append({"text": "Come with me.", "action": "follow"})
	if not _npc.sparring:
		extra.append({"text": "Fancy a friendly fight?", "action": "spar"})
	return extra


func close() -> void:
	visible = false
	_text_box.visible = false
	_npc = null
	get_tree().paused = false
	Engine.max_fps = 0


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
		return
	busy = true
	_text_box.editable = false
	_label.text = tr("You:  %s\n\n%s is thinking...") % [text, npc.display_name]
	var label := NpcTalk.parse_label(npc.talk, await Llm.chat(NpcTalk.label_request(npc.talk, npc.display_name, text), LABEL_SLOT))
	var remembered := NpcTalk.apply(npc.talk, label, npc.memory)
	var reply := NpcTalk.clean(await Llm.chat(NpcTalk.reply_request(
		npc.talk, npc.display_name, npc.memory, Llm.config, _history, text, label), REPLY_SLOT), npc.display_name)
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
	_label.text = tr("You:  %s\n%s:  %s%s") % [text, npc.display_name, reply, note]
	_text_box.edit()


func _show(node_id: String) -> void:
	if node_id == "":
		close()
		return
	_choices = Dialogue.choices(_npc.dialogue, node_id, _npc.memory)
	if _choices.is_empty():
		_choices = [{"text": "Leave"}]
	_choices = _choices + _extra_choices()  # after the story choices, so keys 1-4 keep their meaning
	_text_box.placeholder_text = tr("Type what you say, then Enter  (Esc leaves)")
	_selected = 0
	_node_id = node_id
	_redraw()
	visible = true


var _node_id := ""


func _redraw() -> void:
	var vars := Dialogue.template_vars(_npc.display_name, _npc.memory, World.clock.hour(), _npc.doing)
	for key: String in ["player_feeling", "time_of_day", "doing"]:
		vars[key] = tr(vars[key])
	var text: String = "%s:  %s\n" % [_npc.display_name, Dialogue.fill(tr(_npc.dialogue.nodes[_node_id].text), vars)]
	for i in _choices.size():
		text += "\n %s %d)  %s" % ["▶" if i == _selected else "  ", i + 1, Dialogue.fill(tr(_choices[i].text), vars)]
	if can_type():
		text += "\n      " + tr("T)  Say something (type)")
	_label.text = text


func _type() -> void:
	_choices = []
	_text_box.visible = true
	_text_box.edit()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):  # before the text box sees it: one Esc always leaves
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _text_box.visible:
		return  # typing: number keys go into the text box
	if event.is_action_pressed("type_message") and can_type():
		_type()
		get_viewport().set_input_as_handled()
		return
	for i in 4:
		if event.is_action_pressed("choice_%d" % (i + 1)):
			choose(i)
			get_viewport().set_input_as_handled()
			return
	# Controller / arrows: move the highlight, confirm with Enter or (A).
	if _choices.size() > 0 and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):
		_selected = posmod(_selected + (1 if event.is_action_pressed("ui_down") else -1), _choices.size())
		_redraw()
		get_viewport().set_input_as_handled()
	elif _choices.size() > 0 and event.is_action_pressed("ui_accept"):
		choose(_selected)
		get_viewport().set_input_as_handled()
