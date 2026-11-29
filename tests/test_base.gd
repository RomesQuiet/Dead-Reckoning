extends SceneTree
## Base for headless tests: subclasses override run() and use wait() / check().
## Run one:  Godot --headless --path . --script tests/test_x.gd
## Run all:  tests/run_all.sh

var main: Node
var player: CharacterBody3D
var boat: CharacterBody3D
var _failed := false


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	main = load("res://src/view/main.tscn").instantiate()
	root.add_child(main)
	player = main.get_node("Player")
	boat = main.get_node("Boat")
	await run()
	print("RESULT: " + ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)


func run() -> void:
	pass


func wait(physics_frames: int) -> void:
	for i in physics_frames:
		await physics_frame


func check(ok: bool, message: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + message)
	if not ok:
		_failed = true


## Most tests don't want enemies wandering in and punching the player.
func remove_enemies() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await wait(1)
