extends RefCounted
## One-shot sounds (2026-12-26: a real sound system). `play` takes a FAMILY from the table below: one of its takes is
## chosen, never the same twice in a row, a little higher or lower each time, muffled when a wall stands between, and
## not made at all when it is too far off to be heard. The sounds are our own (tools/sound/make_sounds.py). Loops and
## everything that belongs to a place: src/view/soundscape.gd.

const MADE := "res://assets/audio/made/"
const KENNEY := "res://assets/audio/kenney/"
## family -> [takes, loudness (dB), metres at which it is as loud as that, metres beyond which it isn't made, how much the pitch varies]
const FAMILIES := {
	"step_dirt": [5, -13.0, 4.0, 26.0, 0.10], "step_grass": [5, -15.0, 4.0, 22.0, 0.10], "step_sand": [5, -15.0, 4.0, 22.0, 0.08], "step_stone": [5, -13.0, 4.5, 30.0, 0.08],
	"step_wood": [5, -11.0, 4.5, 30.0, 0.08], "step_water": [5, -11.0, 5.0, 32.0, 0.10],
	"swing": [4, -10.0, 5.0, 30.0, 0.10], "swing_heavy": [3, -7.0, 6.0, 35.0, 0.08], "punch": [4, -5.0, 6.0, 40.0, 0.10], "punch_heavy": [3, -3.0, 7.0, 50.0, 0.08],
	"cut": [3, -4.0, 6.0, 40.0, 0.08], "clang": [4, -7.0, 9.0, 80.0, 0.06], "parry": [3, -4.0, 10.0, 90.0, 0.04], "guard": [3, -6.0, 6.0, 40.0, 0.08],
	"draw": [2, -11.0, 4.0, 22.0, 0.06], "fall": [3, -7.0, 6.0, 40.0, 0.08], "pistol": [3, -1.0, 22.0, 450.0, 0.05], "cannon": [3, 2.0, 60.0, 260.0, 0.05],
	"cannon_far": [3, 0.0, 260.0, 3500.0, 0.08], "ball": [2, -8.0, 10.0, 80.0, 0.08], "splinter": [3, -4.0, 14.0, 220.0, 0.08], "crash": [3, 0.0, 26.0, 500.0, 0.08],
	"splash": [4, -8.0, 8.0, 80.0, 0.12], "splash_big": [3, -3.0, 20.0, 300.0, 0.10], "creak": [6, -13.0, 9.0, 60.0, 0.12], "flap": [4, -12.0, 10.0, 80.0, 0.12],
	"sail": [3, -8.0, 14.0, 120.0, 0.10], "door_open": [3, -13.0, 5.0, 30.0, 0.08], "door_close": [3, -10.0, 6.0, 40.0, 0.08], "hammer_iron": [4, -9.0, 12.0, 140.0, 0.03],
	"hammer_wood": [4, -9.0, 11.0, 130.0, 0.06], "saw": [2, -14.0, 8.0, 60.0, 0.05], "whistle": [2, -9.0, 9.0, 60.0, 0.05], "bell": [1, -4.0, 70.0, 900.0, 0.0], "coins": [3, -12.0, 4.0, 20.0, 0.06],
	"thunder": [3, -5.0, 400.0, 9000.0, 0.10], "heart": [1, -6.0, 4.0, 20.0, 0.0],
	"glint": [2, -12.0, 6.0, 40.0, 0.04],
	"bird0": [3, -19.0, 10.0, 90.0, 0.06], "bird1": [3, -20.0, 10.0, 90.0, 0.06], "bird2": [3, -18.0, 10.0, 90.0, 0.06], "bird3": [3, -20.0, 10.0, 90.0, 0.06], "owl": [2, -15.0, 16.0, 160.0, 0.05],
}
const VOICES := 36  ## at once; quiet families give way first
const QUIET := ["step_", "bird", "creak", "flap"]

static var _kept := {}  ## path -> sound (Godot forgets a file nobody holds: every step and blow read it from the disk again)
static var _last := {}  ## family -> the take played last
static var _idle: Array = []  ## players that have finished, used again
static var playing := 0
static var heard := {}  ## family -> how often it was made (tests)


## The channels: World (everything in it: muffled under water, echoing in a room), Music, Interface; a limiter over all, so a
## broadside doesn't crackle.
static func channels() -> void:
	if AudioServer.get_bus_index("World") >= 0:
		return
	for b: String in ["World", "Music", "Interface"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var world := AudioServer.get_bus_index("World")
	var dull := AudioEffectLowPassFilter.new()
	dull.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(world, dull, 0)
	AudioServer.set_bus_effect_enabled(world, 0, false)
	var room := AudioEffectReverb.new()
	room.room_size = 0.32
	room.damping = 0.55
	room.wet = 0.20
	room.dry = 0.92
	room.predelay_msec = 12.0
	AudioServer.add_bus_effect(world, room, 1)
	AudioServer.set_bus_effect_enabled(world, 1, false)
	var top := AudioEffectHardLimiter.new()
	top.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, top)


static func sound(path: String) -> AudioStream:
	if not _kept.has(path):
		_kept[path] = ResourceLoader.load_threaded_get(path) if _asked.has(path) else load(path)
	return _kept[path]


static var _asked := {}


## Reads every sound in the background (4 MB), so that no first creak of a door costs a frame.
static func warm() -> void:
	for f: String in FAMILIES:
		for k in int(FAMILIES[f][0]):
			var path := MADE + (f + ".ogg" if int(FAMILIES[f][0]) == 1 else "%s_%d.ogg" % [f, k + 1])
			if not _asked.has(path) and ResourceLoader.load_threaded_request(path) == OK:
				_asked[path] = true


static func take(family: String) -> String:
	var many: int = FAMILIES[family][0]
	if many == 1:
		return MADE + family + ".ogg"
	var k := randi_range(1, many - 1)
	if k >= int(_last.get(family, 0)):
		k += 1  # (any but the last one)
	k = clampi(k, 1, many)
	_last[family] = k
	if family == "cannon" and k == 3:  # (a real one among ours: assets/audio/cc0/LICENSE.txt)
		return "res://assets/audio/cc0/ambience/cannon.ogg"
	return MADE + "%s_%d.ogg" % [family, k]


## The family's sound at a node, or at a place in the world.
static func play(where: Variant, family: String, louder := 0.0, pitch := 1.0) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or (where is Node3D and not where.is_inside_tree()):
		return
	var at: Vector3 = where.global_position if where is Node3D else where
	var f: Array = FAMILIES[family]
	var cam := tree.root.get_camera_3d()
	var far := cam.global_position.distance_to(at) if cam else 0.0
	if far > float(f[3]):
		return
	if playing >= VOICES or (playing >= VOICES * 0.6 and QUIET.any(func(q: String) -> bool: return family.begins_with(q))):
		return
	heard[family] = int(heard.get(family, 0)) + 1
	var p: AudioStreamPlayer3D = null
	while p == null and not _idle.is_empty():
		var was: Variant = _idle.pop_back()
		p = was if is_instance_valid(was) and was.is_inside_tree() else null
	if p == null:
		p = AudioStreamPlayer3D.new()
		p.bus = "World"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.attenuation_filter_db = -18.0
		p.panning_strength = 0.9
		p.finished.connect(func() -> void:
			playing -= 1
			_idle.append(p))
		p.tree_exiting.connect(func() -> void:
			if p.playing:
				playing -= 1)
		tree.root.add_child(p)
	p.stream = sound(take(family))
	p.volume_db = float(f[1]) + louder
	p.unit_size = float(f[2])
	p.max_db = float(f[1]) + louder + 2.0
	p.pitch_scale = pitch * (1.0 + randf_range(-1.0, 1.0) * float(f[4]))
	p.attenuation_filter_cutoff_hz = 1400.0 if cam and far > 3.0 and far < 120.0 and _walled(cam, at) else 9000.0
	p.global_position = at
	playing += 1
	p.play()


## Is there a wall between? (Then the high notes stay behind it.)
static func _walled(cam: Camera3D, at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position, at + Vector3.UP * 0.5, 1)
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and (hit.position as Vector3).distance_to(at) > 1.5


## A gun: close by its crack, from afar a rumble that comes late.
static func gun(where: Vector3) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var cam := tree.root.get_camera_3d() if tree else null
	var far := cam.global_position.distance_to(where) if cam else 0.0
	var go := func() -> void:
		if far < 240.0:
			play(where, "cannon")
		if far > 120.0:
			play(where, "cannon_far")
	if far < 60.0 or DisplayServer.get_name() == "headless":
		go.call()
	else:
		tree.create_timer(minf(far / 340.0, 6.0)).timeout.connect(go)


## A menu/interface sound (not positional).
static func ui(tree: SceneTree, name: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = sound(KENNEY + name + ".ogg") if not FAMILIES.has(name) else sound(take(name))
	if FAMILIES.has(name):
		p.volume_db = FAMILIES[name][1]
	p.bus = "Interface" if AudioServer.get_bus_index("Interface") >= 0 else "Master"
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.finished.connect(p.queue_free)
	tree.root.add_child(p)
	p.play()
