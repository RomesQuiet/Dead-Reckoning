extends SceneTree
## Headless smoke test. Run: Godot --headless --path . --script tests/smoke_movement.gd
## Checks the player lands on the ground, walks forward, and can jump.

var _frames := 0
var _player: CharacterBody3D
var _start := Vector3.ZERO
var _failed := false


func _initialize() -> void:
	var main: Node = load("res://src/view/main.tscn").instantiate()
	root.add_child(main)
	_player = main.get_node("Player")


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
		quit(1 if _failed else 0)
	return false
