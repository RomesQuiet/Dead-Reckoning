extends SceneTree
## Windowed probe: a ship with her name and bar, then going down. Usage: -- /abs/prefix

var _t := 0
var _main: Node
var _ship: Node3D
var _cam: Camera3D


func _initialize() -> void:
	_main = load("res://tests/fixtures/handmade_world.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_t += 1
	if _t == 30:
		_ship = load("res://src/view/pirate_ship.gd").new()
		_ship.crew_id = "none"
		_ship.home = Vector2(0, -90)
		_main.add_child(_ship)
		_ship.global_position = Vector3(0, -0.3, -90)
		_ship.set_physics_process(false)
		_ship.hit(70, false)
		_ship._tag.say("Pirates", float(_ship.hull) / float(_ship.HULL))
		_cam = Camera3D.new()
		_main.add_child(_cam)
		_cam.look_at_from_position(Vector3(34, 12, -62), Vector3(0, 8, -90))
	if _t > 30:
		_cam.current = true
		var menu := root.get_node_or_null("Pause")
		if menu and paused:
			paused = false
	if _t == 150:
		_shot("afloat")
		_ship.set_physics_process(true)
		_ship.hit(1000, false)
	if _t == 900:
		_shot("sinking")
		return true
	return false


func _shot(name: String) -> void:
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "_" + name + ".png")
