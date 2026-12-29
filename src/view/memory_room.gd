extends Node
## Clears .NET's memory while a menu, a talk or a loading screen hides it, instead of in the middle of play (src/bridge/MemoryBridge.cs).

const EVERY := 0.5
var _left := EVERY
var _hidden := 0.0
var room: RefCounted = load("res://src/bridge/MemoryBridge.cs").new()


func _process(delta: float) -> void:
	_hidden = _hidden + delta if get_tree().paused else 0.0
	_left -= delta
	if _left <= 0.0 and get_tree().get_first_node_in_group("world_gen"):
		_left = EVERY
		room.Look(_hidden > 0.6)  # (after the menu has faded in)
