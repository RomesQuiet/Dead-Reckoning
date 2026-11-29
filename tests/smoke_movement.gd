extends SceneTree
## Headless smoke test. Run: Godot --headless --path . --script tests/smoke_movement.gd
## Checks the player lands, walks, jumps, then boards the boat, sails and leaves it.

var _frames := 0
var _player: CharacterBody3D
var _boat: CharacterBody3D
var _main: Node
var _start := Vector3.ZERO
var _failed := false


func _initialize() -> void:
	var main: Node = load("res://src/view/main.tscn").instantiate()
	root.add_child(main)
	_main = main
	_player = main.get_node("Player")
	_boat = main.get_node("Boat")


func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_failed = true


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames == 60:
		_check(_player.is_on_floor(), "player rests on the ground")
		_start = _player.global_position
		Input.action_press("move_forward")
	elif _frames == 120:
		var moved := _player.global_position.distance_to(_start)
		_check(moved > 3.0, "walking forward moved %.1f units" % moved)
		Input.action_release("move_forward")
		Input.action_press("jump")
	elif _frames == 130:
		_check(_player.global_position.y > 0.3, "jump raised player to y=%.2f" % _player.global_position.y)
		Input.action_release("jump")
	elif _frames == 240:
		_check(_player.is_on_floor(), "player lands again")
		_player.global_position = Vector3(0, 0, -29.5)  # shore next to the boat
	elif _frames == 260:
		_player._toggle_boat()
		_check(_player.get_parent() == _boat.seat, "player boards boat")
		_start = _boat.global_position
		Input.action_press("move_forward")
	elif _frames == 380:
		var sailed := _boat.global_position.distance_to(_start)
		_check(sailed > 5.0, "boat sailed %.1f units" % sailed)
		Input.action_release("move_forward")
		_player._toggle_boat()
		_check(_player.get_parent() == _main and not _player.get_node("CollisionShape3D").disabled, "player leaves boat")
		quit(1 if _failed else 0)
	return false
