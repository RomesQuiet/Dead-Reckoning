extends PanelContainer
## Shows a conversation; the player picks with keys 1-4 (Esc leaves). The world pauses while it's open.
## All logic is in src/sim/dialogue.gd; this only displays it.

const Dialogue := preload("res://src/sim/dialogue.gd")

var _npc: Node
var _choices: Array = []

@onready var _label: Label = $Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep working while the world is paused
	visible = false


func open(npc: Node) -> void:
	_npc = npc
	get_tree().paused = true
	_show(Dialogue.start_node(npc.dialogue, npc.memory))


func choose(index: int) -> void:
	if _npc and index < _choices.size():
		_show(Dialogue.choose(_choices[index], _npc.memory))


func close() -> void:
	visible = false
	_npc = null
	get_tree().paused = false


func is_open() -> bool:
	return visible


func _show(node_id: String) -> void:
	if node_id == "":
		close()
		return
	_choices = Dialogue.choices(_npc.dialogue, node_id, _npc.memory)
	if _choices.is_empty():
		_choices = [{"text": "Leave"}]
	var text: String = "%s:  %s\n" % [_npc.display_name, _npc.dialogue.nodes[node_id].text]
	for i in _choices.size():
		text += "\n   %d)  %s" % [i + 1, _choices[i].text]
	_label.text = text
	visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	for i in 4:
		if event.is_action_pressed("choice_%d" % (i + 1)):
			choose(i)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
