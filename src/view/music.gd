extends Node
## Autoload "Music": the soundtrack follows what you're doing (title, fight, sea, night, town, wild), fading from one
## to the next, and the world's own sounds (waves, gulls, crickets, rain). Files: assets/audio/cc0 (CC0).

const DIR := "res://assets/audio/cc0/"
const TRACKS := {"title": ["title_1.ogg"], "fight": ["battle_1.mp3"], "sea": ["sea_1.ogg", "sea_2.ogg"], "night": ["night_1.ogg", "night_2.ogg"],
	"town": ["town_1.ogg", "town_2.ogg"], "wild": ["wild_1.ogg", "wild_2.ogg"]}
const FADE := 2.5  ## seconds
const SETTLE := 4.0  ## a new mood must last this long (walking a town's edge doesn't flip the music); fights don't wait

var mood := ""
var players: Array[AudioStreamPlayer] = []  ## two, to cross-fade
var crickets: AudioStreamPlayer
var rain: AudioStreamPlayer
const Sfx := preload("res://src/view/sfx.gd")
var scape: Node  ## what the place sounds like (soundscape.gd)
var _on := 0
var _pick := 0
var _wanted := ""
var _wanted_for := 0.0
var _look := 0.0
var _wave := 2.0
var _gull := 6.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Sfx.channels()
	Sfx.warm()
	for list: Array in TRACKS.values():
		for file: String in list:
			ResourceLoader.load_threaded_request(DIR + "music/" + file)
	for k in 2:
		var p := _player_of("")
		p.volume_db = -60.0
		p.bus = "Music"
		players.append(p)
	crickets = _player_of("ambience/crickets.mp3")
	rain = _player_of("ambience/rain.ogg")
	for loop in [crickets, rain]:
		loop.stream.loop = true
		loop.volume_db = -14.0
	for k in range(1, 5):
		for what: String in ["ambience/wave_%d.wav", "ambience/gull_%d.wav"]:
			_kept[what % k] = load(DIR + what % k)
	scape = preload("res://src/view/soundscape.gd").new()
	scape.name = "Soundscape"
	add_child(scape)


var _kept := {}  ## waves and gulls: nobody else holds them, so each cry was read from disk again (up to 16 ms, 2026-12-29)


func _player_of(file: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if file != "":
		if not _kept.has(file):
			_kept[file] = load(DIR + file)
		p.stream = _kept[file]
	p.bus = "World"
	add_child(p)
	return p


func _process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		var want := mood_now()
		_wanted_for = _wanted_for + 0.5 if want == _wanted else 0.0
		_wanted = want
		if want != mood and (mood == "" or want in ["fight", "title"] or _wanted_for >= SETTLE):
			play(want)
		_world_sounds()
	var level := linear_to_db(maxf(float(get_node("/root/Settings").values.music_volume), 0.0001))
	for k in 2:
		var p := players[k]
		p.volume_db = move_toward(p.volume_db, level - 6.0 if k == _on else -60.0, delta * 54.0 / FADE)
		if k != _on and p.playing and p.volume_db <= -59.0:
			p.stop()
	if mood != "" and not players[_on].playing and players[_on].stream:
		_pick += 1
		_start(players[_on])


func play(next: String) -> void:
	mood = next
	_on = 1 - _on
	_pick += 1
	_start(players[_on])


var _songs := {}  ## read in the background at the start, and kept (a song read when the mood changed was a 40 ms hitch, as a fight began)


func _start(p: AudioStreamPlayer) -> void:
	var list: Array = TRACKS[mood]
	var path: String = DIR + "music/" + list[_pick % list.size()]
	if not _songs.has(path):
		_songs[path] = ResourceLoader.load_threaded_get(path)
	p.stream = _songs[path]
	p.play()


## What the music should be for what is happening around you.
func mood_now() -> String:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return "title"
	if _fighting(p):
		return "fight"
	if p._boat:
		return "sea"
	var hour: float = get_node("/root/World").clock.hour()
	if hour >= 20.0 or hour < 6.0:
		return "night"
	var gen := get_tree().get_first_node_in_group("world_gen")
	return "town" if gen and not gen.town_at(p.global_position).is_empty() else "wild"


func _fighting(p: Node3D) -> bool:
	for n: Node3D in get_tree().get_nodes_in_group("enemy"):
		if n.global_position.distance_to(p.global_position) < 25.0:
			return true
	for s: Node3D in get_tree().get_nodes_in_group("order_ship"):
		if s.engaged() and s.global_position.distance_to(p.global_position) < 350.0:
			return true
	return false


## Waves and gulls by the sea, crickets on land at night, rain when it rains.
func _world_sounds() -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var gen := get_tree().get_first_node_in_group("world_gen")
	var ground: RefCounted = gen.terrain.terrain if gen and gen.get("terrain") else null
	var by_sea := false
	var night := false
	if p:
		var hour: float = get_node("/root/World").clock.hour()
		night = hour >= 20.0 or hour < 5.5
		by_sea = p._boat != null or p.swimming
		for k in 8:
			if by_sea or ground == null:
				break
			var at := p.global_position + Vector3(40.0, 0, 0).rotated(Vector3.UP, k * PI / 4.0)
			by_sea = ground.height(at.x, at.z) < -0.4
	_keep(crickets, p != null and night and p._boat == null)
	_keep(rain, gen != null and gen.get("sky") != null and gen.sky.rain_now > 0.08 and not gen.sky.snowing)
	_wave -= 0.5
	if by_sea and _wave <= 0.0:
		_wave = randf_range(3.0, 6.0)
		_once("ambience/wave_%d.wav" % randi_range(1, 4), -12.0)
	_gull -= 0.5
	if by_sea and not night and _gull <= 0.0:
		_gull = randf_range(8.0, 20.0)
		_once("ambience/gull_%d.wav" % randi_range(1, 4), -16.0)


func _keep(loop: AudioStreamPlayer, on: bool) -> void:
	if on != loop.playing:
		if on:
			loop.play()
		else:
			loop.stop()


func _once(file: String, db: float) -> void:
	var p := _player_of(file)
	p.volume_db = db
	p.finished.connect(p.queue_free)
	p.play()
