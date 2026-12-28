extends Node
## What the place you are in sounds like (2026-12-26; child of the autoload Music): wind by its strength, surf from where
## the shore is, rivers, falls, fires and fountains near you, a street's murmur by how many people are really in it, smiths
## and shipwrights at each stroke, birds by day and owls by night, sails and timbers, everybody's steps on what they walk
## on, the church bell, thunder in a storm. In a room it echoes and the weather stays outside; under water all is dull.
## Nothing here is made up: a silent street IS empty. Cheap: places are looked at twice a second, in turns.

const Sfx := preload("res://src/view/sfx.gd")
const Sailing := preload("res://src/sim/sailing.gd")
const SEA := -0.4
const STEPS_WITHIN := 22.0
## What the body is at -> [sound, first stroke after, seconds between strokes] (src/view/pastime.gd "clip")
const WORK := {"hammering": ["hammer_iron", 0.4, 0.95], "chop_wood": ["hammer_wood", 0.9, 1.9]}

var loops := {}  ## name -> AudioStreamPlayer (all round you)
var spots := {}  ## name -> AudioStreamPlayer3D (from somewhere)
var _to := {}  ## loop -> the loudness it is going to, dB
var _look := 0.0
var _turn := 0
var _walkers: Array = []  ## who is near enough to hear their steps
var _went := {}  ## walker -> [last place, metres since the last step, left foot?]
var _strokes := {}  ## worker -> seconds to the next stroke
var _bird := 3.0
var _creak := 4.0
var _flap := 1.0
var _thunder := 12.0
var _beat := 0.0
var _hour := -1
var _coins := -1
var _shore := Vector3.INF
var _stream := Vector3.INF
var _was_in := false
var _was_under := false
var _odd := false
var _saved := 0.0
var _rest := 0.0
var _now := {}  ## loop -> its loudness now, dB
var _paved := {}  ## square metre of a town -> a street? (other people's steps only)
var _paved_of := 0
var _down := true
var _up := 0.0  ## seconds in the air


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n: String in ["wind_low", "wind_high", "roof_rain", "under"]:
		var p := AudioStreamPlayer.new()
		p.bus = "Master" if n == "under" else "World"
		_begin(p, n)
		loops[n] = p
	for n: String in ["surf", "river", "waterfall", "fire", "murmur", "rush"]:
		var p := AudioStreamPlayer3D.new()
		p.bus = "World"
		p.unit_size = {"surf": 22.0, "river": 7.0, "waterfall": 18.0, "fire": 3.5, "murmur": 9.0, "rush": 9.0}[n]
		p.max_distance = {"surf": 260.0, "river": 70.0, "waterfall": 320.0, "fire": 30.0, "murmur": 80.0, "rush": 90.0}[n]
		p.attenuation_filter_db = -14.0
		p.panning_strength = 0.7
		_begin(p, n)
		spots[n] = p


func _begin(p: Node, name_: String) -> void:
	var s: AudioStreamOggVorbis = load(Sfx.MADE + name_ + ".ogg")
	s.loop = true
	p.stream = s
	p.volume_db = -60.0
	add_child(p)
	_to[name_] = -60.0
	_now[name_] = -60.0


func _player_of(n: String) -> Node:
	return loops[n] if loops.has(n) else spots[n]


## How loud it should be, 0 = silent .. 1 = as loud as `full` dB.
func _want(n: String, share: float, full: float) -> void:
	_to[n] = -60.0 if share <= 0.02 else full + linear_to_db(clampf(share, 0.02, 1.0))


func level(n: String) -> float:
	return float(_to.get(n, -60.0))


func _process(delta: float) -> void:
	for n: String in _to:
		var to: float = _to[n]
		if _now[n] == to and _look > 0.0:  # (there already: only looked after now and then)
			continue
		var p := _player_of(n)
		if _now[n] != to:
			_now[n] = move_toward(_now[n], to, delta * (60.0 if n == "under" else 22.0))
			p.volume_db = _now[n]
		if p.playing != (p.volume_db > -55.0):
			if p.playing:
				p.stop()
			else:
				p.play(randf() * p.stream.get_length())
	var me := get_tree().get_first_node_in_group("player") as Node3D
	var gen := get_tree().get_first_node_in_group("world_gen")
	if me == null or gen == null or gen.get("terrain") == null or gen.terrain.terrain == null:
		for n: String in _to:
			_to[n] = -60.0
		_rooms(null)
		return
	_odd = not _odd  # (half of it one frame, half the next: a sixtieth of a second late, half the work)
	if not _odd:
		_rooms(me)
	if get_tree().paused:
		return
	_look -= delta
	if _look <= 0.0:
		_look = 0.125
		_turn = (_turn + 1) % 4
		match _turn:
			0: _weather(me, gen)
			1: _waters(me, gen.terrain)
			2: _people(me)
			3: _bell(me, gen)
	_saved += delta
	_rest += delta
	if _odd:
		_steps(me, gen, _saved)
		_work(_saved)
		_saved = 0.0
	else:
		_nature(me, gen, _rest)
		_ship(me, _rest)
		_body(me, _rest)
		_rest = 0.0


# ---------------------------------------------------------------- rooms and water

func _rooms(me: Node3D) -> void:
	var world := AudioServer.get_bus_index("World")
	if world < 0:
		return
	var inside: bool = me != null and me.get("indoors") != null
	if inside != _was_in:
		_was_in = inside
		AudioServer.set_bus_effect_enabled(world, 1, inside)
	var cam := get_viewport().get_camera_3d()
	var under: bool = me != null and cam != null and cam.global_position.y < me.water_surface(cam.global_position) - 0.1
	if under != _was_under:
		_was_under = under
		(AudioServer.get_bus_effect(world, 0) as AudioEffectLowPassFilter).cutoff_hz = 420.0
		AudioServer.set_bus_effect_enabled(world, 0, under)
		_want("under", 1.0 if under else 0.0, -9.0)


# ---------------------------------------------------------------- the weather, twice a second

func _weather(me: Node3D, gen: Node) -> void:
	var world := get_node("/root/World")
	var blow: float = clampf(world.wind.length(), 0.0, 1.4)
	var storm: float = world.storm
	var inside: bool = me.indoors != null
	var high := clampf((me.global_position.y - 40.0) / 120.0, 0.0, 0.5)  # (the tops are windy)
	var hush := 0.25 if inside else 1.0
	_want("wind_low", (0.12 + 0.75 * blow + high + 0.4 * storm) * hush, -13.0)
	_want("wind_high", maxf(blow - 0.55, 0.0) * 1.3 * hush + (storm * 0.8 + high * 0.7) * hush, -14.0)
	var rains: float = float(gen.sky.rain_now) if gen.get("sky") else 0.0
	_want("roof_rain", rains if inside else 0.0, -11.0)


# ---------------------------------------------------------------- the waters round you

func _waters(me: Node3D, view: Node) -> void:
	var ground: RefCounted = view.terrain
	var here := me.global_position
	var best := INF
	var shore := Vector3.INF
	var stream_d := INF
	var stream := Vector3.INF
	var afloat: bool = me.get("_boat") != null
	for r: float in [9.0, 26.0, 60.0, 130.0]:
		for k in 10:
			var a := (k + (r * 0.1)) * TAU / 10.0
			var x := here.x + cos(a) * r
			var z := here.z + sin(a) * r
			var h: float = ground.height_fast(x, z)
			var wet: bool = h < SEA
			if wet != afloat and r < best and (h > -8.0 or not afloat):  # (from the land where the water begins, from the water where the land does)
				best = r
				shore = Vector3(x, SEA, z)
			if h > SEA and r < 61.0 and r < stream_d:
				var top: float = ground.water_at(x, z)
				if top > SEA + 0.05 and top > h and ground.flow_at(x, z, Vector2.ZERO).length() > 0.15:
					stream_d = r
					stream = Vector3(x, top, z)
		if best < INF and stream_d < INF:
			break
	_shore = shore
	_stream = stream
	var swell: float = clampf(float(preload("res://src/sim/waves.gd").state) / 3.0, 0.25, 1.4)
	var hush := 0.35 if me.indoors != null else 1.0
	_place("surf", shore, clampf(0.35 + 0.5 * swell, 0.0, 1.0) * hush, -7.0)
	_place("river", stream, 0.9 * hush, -9.0)
	var fall := Vector3.INF
	var fall_d := 300.0
	var power := 1.0
	for f: Dictionary in view.falls:
		var d: float = (f.foot as Vector3).distance_to(here)
		if d < fall_d:
			fall_d = d
			fall = f.foot
			power = float(f.power)
	_place("waterfall", fall, clampf(power * 0.6, 0.3, 1.0) * hush, -5.0)
	var fire := Vector3.INF
	var fire_d := 26.0
	var fountain := Vector3.INF
	var fountain_d := 40.0
	for s: Node3D in get_tree().get_nodes_in_group("sound_spot"):
		var d := s.global_position.distance_to(here)
		if s.get_meta("sound") == "fire" and d < fire_d:
			fire_d = d
			fire = s.global_position
		elif s.get_meta("sound") == "river" and d < fountain_d:
			fountain_d = d
			fountain = s.global_position + Vector3.UP
	_place("fire", fire, 1.0, -9.0)
	if fountain != Vector3.INF and fountain_d < stream_d:
		_place("river", fountain, 0.6 * hush, -11.0)


func _place(n: String, at: Vector3, share: float, full: float) -> void:
	if not at.is_finite():
		_to[n] = -60.0
		return
	var p: AudioStreamPlayer3D = spots[n]
	p.global_position = at if not p.playing or p.global_position.distance_to(at) > 120.0 else p.global_position.lerp(at, 0.5)  # (it slides along the shore with you)
	_want(n, share, full)


# ---------------------------------------------------------------- people

func _people(me: Node3D) -> void:
	_walkers = [me]
	var middle := Vector3.ZERO
	var many := 0.0
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if not n.is_physics_processing() or n.knocked_out:
			continue
		var d := n.global_position.distance_to(me.global_position)
		if d < STEPS_WITHIN:
			_walkers.append(n)
		if d < 45.0 and n.doing != "sleep" and not n.has_meta("on_ship"):
			var w := (1.0 - d / 60.0) * (2.0 if n.pastime.kind == "chat" else 1.0)
			middle += n.global_position * w
			many += w
	for w: Variant in _went.keys():
		if not is_instance_valid(w) or not w in _walkers:
			_went.erase(w)
	if many < 3.0:  # two people don't murmur
		_to["murmur"] = -60.0
	else:
		_place("murmur", middle / many + Vector3.UP * 1.6, clampf((many - 2.0) / 14.0, 0.0, 1.0) * (0.3 if me.indoors != null else 1.0), -10.0)


## Everybody's feet, by how far they really went since the last step.
func _steps(me: Node3D, gen: Node, delta: float) -> void:
	for w: Variant in _walkers:
		if not is_instance_valid(w) or not w.is_inside_tree():
			continue
		var at: Vector3 = w.global_position
		if not _went.has(w):
			_went[w] = [at, 0.0]
			continue
		var s: Array = _went[w]
		var moved := Vector2(at.x - s[0].x, at.z - s[0].z).length()
		s[0] = at
		if w == me:
			var down: bool = w.is_on_floor()
			if down and not _down and not w.swimming:  # you land
				Sfx.play(at, "step_" + ground_under(w, gen), clampf(_up * 9.0, 0.0, 7.0), 0.85)
			_down = down
			_up = 0.0 if down else _up + delta
		if moved > 1.0 or moved < 0.004 or w.swimming or not w.is_on_floor():
			continue
		s[1] += moved
		var fast: float = Vector2(w.velocity.x, w.velocity.z).length()
		var stride := clampf(0.42 + 0.2 * fast, 0.55, 1.7)
		if s[1] < stride:
			continue
		s[1] = 0.0
		var ground := ground_under(w, gen)
		if w == me:
			me.stealth.step(fast, ground)  # (they have ears: ADR-012)
		Sfx.play(at, "step_" + ground, clampf(fast * 1.2 - 3.0, -3.0, 4.0) + (0.0 if w == me else -3.0) - (9.0 if w == me and me.stealth.crouched else 0.0), lerpf(0.94, 1.06, float(posmod(hash(str(w.name)), 100)) / 100.0))


## What somebody walks on: wood, stone, water, sand, grass or dirt.
func ground_under(w: Node3D, gen: Node) -> String:
	var at := w.global_position
	if w.get("indoors") != null or w.has_meta("on_ship") or (w.has_method("_under_roof") and w._under_roof()):
		return "wood"
	if w.water_surface(at) > at.y + 0.04 if w.has_method("water_surface") else gen.terrain.terrain.water_at(at.x, at.z) > at.y + 0.04:
		return "water"
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.DOWN * 0.7, 5)
	var hit := w.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and not str(hit.collider.name).begins_with("Chunk_"):
		var n := str(hit.collider.name)
		return "stone" if n.contains("Wall") or n.contains("Bridge") or n.contains("Tower") or n.contains("Stone") or n.contains("Marine") else "wood"
	var town: Dictionary = gen.town_at(at)
	if not town.is_empty() and _on_street(w, gen):
		return "stone" if str(town.get("rank", "")) in ["town", "city"] else "dirt"
	var h := at.y
	if h < 1.9:
		return "sand"
	var steep: float = w.get_floor_normal().y if w.has_method("get_floor_normal") else 1.0
	return "stone" if steep < 0.80 else ("grass" if town.is_empty() else "dirt")


## A town has hundreds of streets to measure against, and twenty people walk past you: theirs is remembered by the metre.
## Yours is always asked (the ground you tread on is heard: stealth).
func _on_street(w: Node3D, gen: Node) -> bool:
	var at := w.global_position
	if w.is_in_group("player"):
		return gen.street_at(at) != ""
	var world_id: int = gen.terrain.terrain.get_instance_id()
	if world_id != _paved_of or _paved.size() > 4000:
		_paved_of = world_id
		_paved.clear()
	var cell := Vector2i(floori(at.x), floori(at.z))
	if not _paved.has(cell):
		_paved[cell] = gen.street_at(at) != ""
	return _paved[cell]


## Hammers and axes, at each stroke of whoever swings them.
func _work(delta: float) -> void:
	for w: Variant in _walkers:
		if not is_instance_valid(w) or w.get("pastime") == null:
			continue
		var p: RefCounted = w.pastime
		if not WORK.has(p.clip) or not p.there(w):
			_strokes.erase(w)
			continue
		var how: Array = WORK[p.clip]
		var left := float(_strokes.get(w, how[1])) - delta
		if left <= 0.0:
			left = float(how[2]) * randf_range(0.92, 1.1)
			var iron: bool = how[0] == "hammer_iron" and not w.has_meta("shipwright")
			Sfx.play(w.global_position + Vector3.UP * 0.7, "hammer_iron" if iron else "hammer_wood")
		_strokes[w] = left
	for w: Variant in _strokes.keys():
		if not is_instance_valid(w):
			_strokes.erase(w)


# ---------------------------------------------------------------- birds, owls, thunder, the bell

func _nature(me: Node3D, gen: Node, delta: float) -> void:
	var world := get_node("/root/World")
	var hour: float = world.clock.hour()
	_bird -= delta
	if _bird <= 0.0:
		var rains: float = float(gen.sky.rain_now) if gen.get("sky") else 0.0
		var at := me.global_position + Vector3(randf_range(-32.0, 32.0), randf_range(4.0, 9.0), randf_range(-32.0, 32.0))
		var land: bool = gen.terrain.terrain.height_fast(at.x, at.z) > 1.5 and me.get("_boat") == null
		if hour >= 5.0 and hour < 20.0:
			_bird = randf_range(1.6, 5.0) if hour < 8.5 else randf_range(3.5, 11.0)  # (they sing in the morning)
			if land and rains < 0.3 and world.storm < 0.4:
				Sfx.play(at, "bird%d" % randi_range(0, 3), -6.0 if me.indoors != null else 0.0)
		else:
			_bird = randf_range(18.0, 50.0)
			if land and gen.town_at(me.global_position).is_empty() and rains < 0.3:
				Sfx.play(at, "owl")


## The bell of the town you are near: three strokes at six, noon and six.
func _bell(me: Node3D, gen: Node) -> void:
	var now := int(get_node("/root/World").clock.hour())
	if now == _hour:
		return
	var first := _hour < 0
	_hour = now
	if first or not now in [6, 12, 18]:
		return
	for isl: Dictionary in gen.world.islands:
		if Vector2(me.global_position.x - isl.pos[0], me.global_position.z - isl.pos[1]).length() > float(isl.radius) + 900.0:
			continue
		for town: Dictionary in isl.get("towns", []):
			var at := Vector3(town.pos[0], float(town.get("height", 2.0)) + 14.0, town.pos[1])
			if str(town.get("rank", "")) in ["town", "city"] and at.distance_to(me.global_position) < 880.0:
				for k in 3:
					get_tree().create_timer(0.2 + 2.6 * k).timeout.connect(func() -> void: Sfx.play(at, "bell"))
				return


# ---------------------------------------------------------------- aboard

func _ship(me: Node3D, delta: float) -> void:
	var boat: Variant = me.get("_boat")
	if boat == null or not is_instance_valid(boat):
		boat = get_tree().get_first_node_in_group("boat")
		if boat == null or boat.global_position.distance_to(me.global_position) > 45.0:
			_to["rush"] = -60.0
			return
	var fast := absf(float(boat._speed))
	_place("rush", boat.global_position + boat.global_basis.z * -2.0, clampf(fast / 8.0, 0.0, 1.0), -8.0)
	(spots["rush"] as AudioStreamPlayer3D).pitch_scale = clampf(0.85 + fast * 0.03, 0.85, 1.25)
	var rough: float = clampf(float(preload("res://src/sim/waves.gd").state) / 3.0, 0.1, 1.5)
	_creak -= delta * (0.35 + rough + fast * 0.05)
	if _creak <= 0.0:
		_creak = randf_range(2.0, 6.0)
		Sfx.play(boat.global_position + boat.global_basis * Vector3(randf_range(-1.5, 1.5), 1.5, randf_range(-3.0, 3.0)), "creak", clampf(rough * 4.0 - 3.0, -3.0, 4.0))
	if me.get("_boat") == boat:  # a sail set wrong flogs: you hear it before you read it
		var wind: Vector2 = get_node("/root/World").wind
		var ahead := Vector2(-boat.global_basis.z.x, -boat.global_basis.z.z)
		var angle: float = Sailing.wind_angle(ahead, wind)
		var off := 1.0 - Sailing.trim_efficiency(float(boat.trim), angle)
		_flap -= delta * (0.25 + 3.0 * off) * (0.3 + wind.length())
		if _flap <= 0.0:
			_flap = randf_range(0.5, 1.4)
			Sfx.play(boat.global_position + Vector3.UP * 5.0, "sail" if off > 0.35 else "flap", off * 6.0 - 3.0)


# ---------------------------------------------------------------- you

func _body(me: Node3D, delta: float) -> void:
	var share := float(me.health.current) / maxf(float(me.health.maximum), 1.0)
	if share < 0.25 and share > 0.0:
		_beat -= delta
		if _beat <= 0.0:
			_beat = lerpf(0.62, 1.0, share / 0.25)
			Sfx.ui(get_tree(), "heart")
	if _coins >= 0 and int(me.coins) != _coins:
		Sfx.ui(get_tree(), "coins")
	_coins = int(me.coins)
