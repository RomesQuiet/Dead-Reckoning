extends RefCounted
## One-shot sound effects (assets/audio/kenney, CC0). Each call makes a player that frees itself.

const DIR := "res://assets/audio/kenney/"

static var _kept := {}  ## path -> sound (Godot forgets a file nobody holds: every step and blow read it from the disk again)


static func _sound(path: String) -> AudioStream:
	if not _kept.has(path):
		_kept[path] = load(path)
	return _kept[path]


## A sound in the world at `where` (gets quieter with distance). Pass several names to pick one at random.
static func at(where: Node3D, names: Array, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not where.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	var n := str(names.pick_random())
	p.stream = _sound(n if n.begins_with("res://") else DIR + n + ".ogg")
	p.unit_size = 10.0 if not n.begins_with("res://") else 60.0  # (cannons carry far)
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.9, 1.1)  # the same sample twice in a row sounds robotic
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.finished.connect(p.queue_free)
	where.get_tree().root.add_child(p)
	p.global_position = where.global_position
	p.play()


## A menu/interface sound (not positional).
static func ui(tree: SceneTree, name: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _sound(DIR + name + ".ogg")
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.finished.connect(p.queue_free)
	tree.root.add_child(p)
	p.play()
