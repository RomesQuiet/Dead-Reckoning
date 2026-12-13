extends SceneTree
## Windowed probe: level + health bar over a hurt soldier and a ship. Usage: -- /abs/prefix

var _t := 0
var _main: Node
var _cam: Camera3D


func _initialize() -> void:
	_main = load("res://tests/fixtures/handmade_world.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_t += 1
	if _t == 30:
		var ship: Node3D = load("res://src/view/pirate_ship.gd").new()
		ship.crew_id = "none"
		ship.home = Vector2(0, -90)
		_main.add_child(ship)
		ship.global_position = Vector3(8, -0.3, -75)
		ship.hit(30, false)
		var who: Node3D = root.get_node("Naval").hand(1, Vector3(0, 0.1, -4))
		who.power = 4.0
		who.health.current = int(who.health.maximum * 0.6)
		who.set_physics_process(false)
		who.notice(100.0)
		_cam = Camera3D.new()
		_main.add_child(_cam)
		_cam.look_at_from_position(Vector3(-1.5, 2.2, 1.0), Vector3(1.0, 2.5, -10))
	if _t > 30:
		_cam.current = true
		paused = false
	if _t == 150:
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + ".png")
		return true
	return false
