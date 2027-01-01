extends "res://tests/test_base.gd"
## NOT headless: a robot plays the game the way you do. It only presses keys, moves the mouse and turns the wheel (real input
## events, no function of the game is called to play), and what it sees is the player's own camera and HUD. Its keys are drawn on the film.
## Godot --path . --resolution 1920x1080 --write-movie /abs/x.avi --fixed-fps 60 --script tests/probe_player.gd -- town,shore,sail,...
## (what is set up before a scene, like the hour or which town it starts in, is not played.) Prints "ROLL name first" and "CUT name last".

const FPS := 60
const Waves := preload("res://src/sim/waves.gd")
const Pathing := preload("res://src/sim/pathing.gd")

var gen: Node
var hands: Control
var down := {}   ## what is pressed now: name -> true
var cursor := Vector2(960, 540)
var _sway := 0.0


## The keys and the mouse, drawn over the film.
class Hands:
	extends Control
	var probe: Object

	func _process(_d: float) -> void:
		queue_redraw()

	func _cap(at: Vector2, size_: Vector2, text: String) -> void:
		var on: bool = probe.down.has(text)
		var r := Rect2(at, size_)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.95, 0.8, 0.45, 0.92) if on else Color(0, 0, 0, 0.42)
		box.border_color = Color(1, 1, 1, 0.55)
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		draw_style_box(box, r)
		var f := get_theme_default_font()
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_string(f, at + Vector2((size_.x - w) / 2.0, size_.y / 2.0 + 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.BLACK if on else Color(1, 1, 1, 0.9))

	func _draw() -> void:
		var o := Vector2(28.0, size.y - 120.0)
		var k := Vector2(38, 38)
		_cap(o + Vector2(126, 0), k, "W")
		for i in 3:
			_cap(o + Vector2(84 + 42 * i, 42), k, "ASD"[i])
		_cap(o + Vector2(0, 42), Vector2(78, 38), "Shift")
		_cap(o + Vector2(214, 42), Vector2(84, 38), "Space")
		_cap(o + Vector2(304, 0), Vector2(34, 38), "L")
		_cap(o + Vector2(340, 0), Vector2(34, 38), "R")
		_cap(o + Vector2(304, 42), Vector2(70, 38), "Mouse")
		var x := 0.0
		for name_: String in probe.down:  # whatever else is held
			if not name_ in ["W", "A", "S", "D", "Shift", "Space", "L", "R", "Mouse"]:
				_cap(o + Vector2(214 + x, 0), Vector2(maxf(38.0, 14.0 + name_.length() * 10.0), 38), name_)
				x += 60.0
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			var c: Vector2 = probe.cursor * size.x / 1920.0
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(0, 24), c + Vector2(6, 18), c + Vector2(17, 17)]), Color.WHITE)
			draw_polyline(PackedVector2Array([c, c + Vector2(0, 24), c + Vector2(6, 18), c + Vector2(17, 17), c]), Color.BLACK, 1.5)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func secs(t: float) -> void:
	for k in int(t * FPS):
		await process_frame


# ---- the hands ----

const KEYS := {"Shift": KEY_SHIFT, "Space": KEY_SPACE, "Ctrl": KEY_CTRL, "Tab": KEY_TAB, "Esc": KEY_ESCAPE, "Enter": KEY_ENTER}


func press(k: String, on := true) -> void:
	if on == down.has(k):
		return
	if on:
		down[k] = true
	else:
		down.erase(k)
	if k == "L" or k == "R":
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT if k == "L" else MOUSE_BUTTON_RIGHT
		m.pressed = on
		m.position = cursor
		m.global_position = cursor
		Input.parse_input_event(m)
		return
	var e := InputEventKey.new()
	e.physical_keycode = KEYS.get(k, OS.find_keycode_from_string(k))
	e.keycode = e.physical_keycode
	e.pressed = on
	Input.parse_input_event(e)


func tap(k: String, t := 0.09) -> void:
	press(k)
	await secs(t)
	press(k, false)
	await process_frame


func let_go() -> void:
	for k: String in down.keys():
		press(k, false)


## one letter after the other, as fast as somebody who can type
func write(text: String) -> void:
	for c in text:
		for on: bool in [true, false]:
			var e := InputEventKey.new()
			e.keycode = OS.find_keycode_from_string(c.to_upper())
			e.unicode = c.unicode_at(0) if on else 0
			e.pressed = on
			Input.parse_input_event(e)
			await process_frame
		await secs(0.03 + 0.04 * absf(sin(c.unicode_at(0) * 7.0)))


func mouse(by: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.relative = by
	m.position = cursor
	m.global_position = cursor
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if down.has("L") else 0
	Input.parse_input_event(m)
	if by.length() > 1.5:
		down["Mouse"] = true
	else:
		down.erase("Mouse")


func wheel(up: bool, times: int, gap := 0.12) -> void:
	for k in times:
		for on: bool in [true, false]:
			var m := InputEventMouseButton.new()
			m.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
			m.pressed = on
			m.position = cursor
			m.global_position = cursor
			Input.parse_input_event(m)
		down["Mouse"] = true
		await secs(gap)
	down.erase("Mouse")


## the pointer on a screen (a map, a menu), slowing down at the end
func point(to: Vector2, t := 0.6) -> void:
	var from := cursor
	for k in int(t * FPS):
		var now := from.lerp(to, smoothstep(0.0, 1.0, (k + 1.0) / (t * FPS)))
		var by := now - cursor
		cursor = now
		mouse(by)
		await process_frame
	down.erase("Mouse")


## turns the view by so many degrees with the mouse
func look(right: float, up := 0.0, t := 0.8) -> void:
	var done := 0.0
	var n := int(t * FPS)
	for k in n:
		var s := smoothstep(0.0, 1.0, (k + 1.0) / n)
		mouse(Vector2(deg_to_rad(right), -deg_to_rad(up)) * (s - done) / player.mouse_sensitivity)
		done = s
		await process_frame
	down.erase("Mouse")


## a little of the way towards looking at a place: called every frame (gain = how eager the wrist is)
func aim(at: Vector3, pitch := -0.12, gain := 0.09) -> float:
	var to: Vector3 = at - player.global_position
	var off := wrapf(atan2(-to.x, -to.z) - player._yaw, -PI, PI)
	_sway += 0.02
	var yaw := clampf(off * gain, -0.055, 0.055) + sin(_sway * 1.7) * 0.0006
	var pit := clampf((pitch - player._pitch) * 0.05, -0.02, 0.02)
	mouse(Vector2(-yaw, -pit) / player.mouse_sensitivity)
	return off


# ---- the feet ----

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, gen.terrain.terrain.height(p.x, p.y), p.y)


func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## Walks (or runs) to a place round whatever stands in the way, looking where it goes. `also` is called every frame; true = enough.
func go(goal: Vector2, run_ := false, near := 1.5, most := 25.0, also := Callable()) -> bool:
	var eyes: Node = null
	for n: Node in get_nodes_in_group("npc"):
		if n.has_method("_is_blocked") and n.is_inside_tree():
			eyes = n
			break
	var way := PackedVector2Array()
	var age := 99.0
	var last := player.global_position
	var stuck := 0.0
	for k in int(most * FPS):
		var here := flat(player.global_position)
		if here.distance_to(goal) < near or also.is_valid() and also.call():
			press("W", false)
			press("Shift", false)
			return true
		age += 1.0 / FPS
		if age > 1.5 and is_instance_valid(eyes):
			var to := here + (goal - here).limit_length(26.0)
			way = Pathing.find(here, to, eyes._is_blocked)
			age = 0.0
		while way.size() > 1 and here.distance_to(way[0]) < 1.3:
			way.remove_at(0)
		var next := way[0] if not way.is_empty() else goal
		var off := absf(aim(Vector3(next.x, 0, next.y)))
		press("W", off < 1.0)
		press("Shift", run_ and off < 0.6)
		if k % 30 == 29:
			stuck = stuck + 0.5 if player.global_position.distance_to(last) < 0.4 else 0.0
			last = player.global_position
			if stuck >= 1.0:  # what anybody does: hop and step aside
				press("A" if int(k / 30) % 2 else "D")
				await tap("Space")
				await secs(0.4)
				press("A", false)
				press("D", false)
				age = 99.0
				stuck = 0.0
		await process_frame
	press("W", false)
	press("Shift", false)
	return false


# ---- the scenes ----

func run() -> void:
	gen = main.get_node("Generated")
	AudioServer.set_bus_mute(0, false)  # (a film run plays into the file, not out of the speakers)
	var what := OS.get_cmdline_user_args()[0]
	var settings := root.get_node("Settings")
	settings.path = "user://test_settings.json"
	settings.set_value("preset", OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "high")
	settings.values.talk_choices = "few"
	if OS.get_environment("DR_NO_AI") != "":
		settings.values.ai_quality = "off"
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var layer := CanvasLayer.new()
	layer.layer = 90
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(layer)
	hands = Hands.new()
	hands.probe = self
	hands.set_anchors_preset(Control.PRESET_FULL_RECT)
	hands.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hands)
	hands.theme = root.theme
	cheat("time 9.5; weather clear")
	await secs(6.0)
	for s: String in what.split(","):
		await call("_" + s)
		let_go()
		print("CUT %s %d" % [s, Engine.get_process_frames()])
	print("PROBE done")


func cheat(line: String) -> void:
	main.get_node("HUD/CheatConsole").run(line)
	root.get_node("World").cheated = false


func roll(name_: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("ROLL %s %d mouse %d" % [name_, Engine.get_process_frames(), Input.mouse_mode])


func middle() -> Vector2:
	var t: Dictionary = gen.world.islands[0].towns[0]
	return Vector2(t.pos[0], t.pos[1])


func put(p: Vector2, towards: Vector2) -> void:
	player.global_position = ground(p) + Vector3.UP * 0.3
	player.velocity = Vector3.ZERO
	var to := towards - p
	player._yaw = atan2(-to.x, -to.y)
	player._pitch = -0.12
	player._apply_camera_rotation()


## a morning in the start town: a look round, a word with somebody, a run through the streets with something to vault
func _town() -> void:
	var m := middle()
	await secs(4.0)
	if OS.get_environment("DR_NO_AI") == "":  # (the film's clock runs slower than the helper's: wait in real time)
		var from := Time.get_ticks_msec()
		while not root.get_node("Llm").is_ready() and Time.get_ticks_msec() - from < 240000:
			OS.delay_msec(100)
			await process_frame
		print("AI ", root.get_node("Llm").status, " ", root.get_node("Llm").tier)
	roll("town")
	await look(-55, 4, 1.3)
	await secs(0.3)
	await look(100, -3, 1.8)
	var who: Node3D = null
	for n: Node3D in get_nodes_in_group("npc"):
		if n.is_physics_processing() and n.can_talk() and n.has_model() and n.role != "soldier" and not n.pastime.seated and n.global_position.distance_to(player.global_position) < 60.0 and (who == null or n.global_position.distance_to(player.global_position) < who.global_position.distance_to(player.global_position)):
			who = n
	if who != null:
		print("TALK to ", who.name, " ", who.role)
		for k in 6:
			if await go(flat(who.global_position), false, 2.4, 5.0, func() -> bool: return player.global_position.distance_to(who.global_position) < 2.6):
				break
		for k in 40:
			aim(who.global_position)
			await process_frame
		await tap("T")
		await secs(2.0)
		var box: Node = get_first_node_in_group("dialogue_box")
		print("BOX ", box.is_open())
		if box.is_open():
			if OS.get_environment("DR_NO_AI") == "":
				await tap("T")
				await secs(0.4)
				await write("good morning! which way is the dock?")
				await secs(0.3)
				await tap("Enter")
				for k in 200:  # (their answer comes in real seconds)
					OS.delay_msec(40)
					await process_frame
				await secs(3.0)
			else:  # (the way is answered by the game's own rules)
				await tap("T")
				await secs(0.4)
				await write("good morning! which way is the dock?")
				await secs(0.3)
				await tap("Enter")
				await secs(5.0)
			await tap("Esc")
			await secs(0.5)
	await go(m, true, 6.0, 12.0)
	# something low to jump over at a run
	var low: Node3D = null
	for n: Node3D in get_nodes_in_group("prop"):
		if n.is_inside_tree() and ("Bench" in n.name or "Barrel" in n.name or "Crate" in n.name or "Trough" in n.name) and flat(n.global_position).distance_to(m) < 90.0 and (low == null or n.global_position.distance_to(player.global_position) < low.global_position.distance_to(player.global_position)):
			low = n
	if low != null:
		print("OVER ", low.name)
		var over := flat(low.global_position)
		await go(over + (flat(player.global_position) - over).normalized() * 7.0, true, 2.0, 8.0)
		press("W")
		press("Shift")
		for k in int(2.2 * FPS):
			var ahead := over - flat(player.global_position)
			if ahead.length() > 1.6 and k < 100:
				aim(low.global_position)
			if ahead.length() < 2.4 and not down.has("Space"):
				press("Space")
			elif down.has("Space") and ahead.length() > 2.6:
				press("Space", false)
			await process_frame
		press("Space", false)
	var d: Node3D = get_nodes_in_group("dock")[0]
	await go(flat(d.get_meta("from")), true, 4.0, 8.0)
	await look(40, 2, 1.0)
	await secs(0.6)


## the nearest sand from the town: where it is, and which way the sea is
func beach() -> Array:
	var isle: Dictionary = gen.world.islands[0]
	var mid := Vector2(isle.pos[0], isle.pos[1])
	var g: RefCounted = gen.terrain.terrain
	var best := INF
	var out := []
	for k in 64:
		var d := Vector2.from_angle(k * TAU / 64.0)
		var r := 60.0
		while r < 700.0 and g.height(mid.x + d.x * r, mid.y + d.y * r) > -0.4:
			r += 1.0
		var p := mid + d * r
		var rise: float = absf(g.height(p.x - d.x * 8.0, p.y - d.y * 8.0) - g.height(p.x + d.x * 12.0, p.y + d.y * 12.0) - 2.2)
		for dock: Node3D in get_nodes_in_group("dock"):
			if flat(dock.global_position).distance_to(p) < 60.0:
				rise += 5.0
		if r < 699.0 and rise < best:
			best = rise
			out = [p, d]
	return out


## down the beach into the surf, through the breakers, a swim, a dive, and out again
func _shore() -> void:
	var b := beach()
	var p: Vector2 = b[0]
	var out: Vector2 = b[1]
	var world := root.get_node("World")
	world.wind_locked = true
	world.wind = -out * 0.9
	Waves.locked_state = 1.9
	put(p - out * 30.0 + out.orthogonal() * 6.0, p)
	await secs(9.0)
	roll("shore")
	await look(-25, 3, 1.0)
	await look(25, -3, 0.8)
	await go(p - out * 3.0, true, 1.5, 9.0)
	await secs(2.5)
	press("W")
	var fell := false
	for k in int(13.0 * FPS):
		aim(ground(p + out * 80.0))
		press("Shift", player.swimming and k % 240 < 150)
		if not fell and player.get("knocked") == true:
			fell = true
		await process_frame
	press("Shift", false)
	print("SWIM ", player.swimming, " out ", (flat(player.global_position) - p).dot(out))
	await look(0, -22, 0.7)
	press("Ctrl")
	await secs(3.0)
	press("Ctrl", false)
	await look(60, 18, 1.2)
	press("Space")
	await secs(2.6)
	press("Space", false)
	press("W", false)
	await go(p - out * 8.0, true, 2.0, 24.0)
	await look(170, 4, 1.6)
	await secs(1.5)


## the chart: open it, zoom, drag, search a place, the ruler, and close it
func _map() -> void:
	cheat("reveal")
	await secs(1.0)
	roll("map")
	await secs(0.8)
	await tap("M")
	await secs(2.0)
	await point(Vector2(1100, 520))
	await wheel(false, 7)
	await secs(1.0)
	press("L")
	await point(Vector2(820, 620), 0.9)
	press("L", false)
	await secs(0.5)
	await tap("G")
	await secs(0.4)
	var name_: String = gen.world.islands[4].name
	await write(name_.left(5).to_lower())
	await secs(0.7)
	await tap("Enter")
	await secs(2.5)
	await point(Vector2(1050, 540))
	await wheel(true, 9, 0.16)
	await secs(2.2)
	await point(Vector2(1180, 470), 0.7)
	await wheel(true, 5, 0.2)
	await secs(2.0)
	await tap("K")  # the ruler
	await secs(1.2)
	await tap("K")
	# the right button held on a place you know: you go there
	var map: Control = get_first_node_in_group("map_screen")
	var to := {}
	for e: Dictionary in map.known_places():
		if e.kind == "town" and map.can_go(e) and flat(player.global_position).distance_to(e.pos) > 2500.0 and (to.is_empty() or flat(player.global_position).distance_to(e.pos) < flat(player.global_position).distance_to(to.pos)):
			to = e
	if to.is_empty():
		print("nowhere to go")
		return
	map.view.focus(to.pos, 9.0)
	await secs(2.0)
	var chart: Control = map._c
	await point(chart.get_global_transform_with_canvas() * map.view.to_screen(to.pos) * 1920.0 / root.get_visible_rect().size.x, 0.8)
	await secs(0.4)
	press("R")
	await secs(2.2)
	press("R", false)
	await secs(7.0)
	await look(70, 3, 1.8)
	await secs(1.0)


## along the dock, aboard, and out to sea with the wind getting up
func _sail() -> void:
	player.guide.sails = true
	var d: Node3D = get_nodes_in_group("dock")[0]
	var a := flat(d.get_meta("from"))
	var b := flat(d.get_meta("to"))
	put(a - (b - a).normalized() * 6.0, b)
	var world := root.get_node("World")
	world.wind_locked = true
	world.wind = ((b - a).normalized() + (b - a).normalized().orthogonal() * 0.7).normalized() * 0.75
	Waves.locked_state = 1.1
	await secs(6.0)
	roll("sail")
	var ship := flat(boat.global_position)
	var by := Geometry2D.get_closest_point_to_segment(ship, a, b)
	press("W")
	for k in int(14.0 * FPS):
		aim(Vector3(by.x, 0, by.y))
		press("Shift", flat(player.global_position).distance_to(by) > 6.0)
		if flat(player.global_position).distance_to(by) < 1.6:
			break
		await process_frame
	press("Shift", false)
	press("W", false)
	for k in 45:
		aim(boat.global_position)
		await process_frame
	await tap("E")
	await secs(1.2)
	print("ABOARD ", player._boat != null)
	press("W")
	await secs(1.0)
	var out := (b - a).normalized()
	for k in int(24.0 * FPS):
		var head := -boat.global_basis.z
		var turn := wrapf(atan2(-out.x, -out.y) - atan2(-head.x, -head.z), -PI, PI)
		press("A", turn > 0.12 and k % 40 < 32)
		press("D", turn < -0.12 and k % 40 < 32)
		if k < 9 * FPS:
			aim(player.global_position + head * 30.0, -0.16, 0.04)
		elif k < 14 * FPS:
			mouse(Vector2(6.0, 0.3))
		elif k < 19 * FPS:
			mouse(Vector2(-6.4, -0.3))
		else:
			aim(player.global_position + head * 30.0, -0.10, 0.04)
		if k > 8 * FPS:
			Waves.locked_state = minf(Waves.locked_state + 0.0016, 2.6)
		await process_frame
	await secs(2.0)


## the same boat in a storm, far out
func _storm() -> void:
	player.guide.sails = true
	player.global_position = boat.seat.global_position  # (at the wheel already: else they walk aboard first)
	player._toggle_boat(boat)
	boat.moored = false
	boat.global_position = Vector3(9000, boat.global_position.y, 9000)
	cheat("weather storm")
	Waves.locked_state = 3.6
	press("W")
	await secs(12.0)
	roll("storm")
	for k in int(22.0 * FPS):
		var head := -boat.global_basis.z
		press("A", k % 300 > 60 and k % 300 < 120)
		press("D", k % 300 > 200 and k % 300 < 250)
		if k % 720 < 420:
			aim(player.global_position + head * 30.0, -0.12, 0.04)
		else:
			mouse(Vector2(5.0, 0.0))
		await process_frame


## swords with the brute: lock on, wait for the gold, parry, strike; step back from the red
func _fight() -> void:
	var m := middle()
	var at := m + Vector2(6.0, -9.0)
	put(at, m)
	player.bag = {"sabre": 1, "pistol": 1, "shot": 12}
	player.power()
	player.health.maximum = 400
	player.health.current = 400
	var b: Node3D = gen.get_node("StartBrute")
	b.visible = true
	b.ensure_model()
	b.global_position = ground(at + (m - at).normalized() * 9.0) + Vector3.UP * 0.1
	b._home = b.global_position
	b.set_physics_process(true)
	b.weapon = "broadsword"
	b.power = 14.0
	b.health.maximum = 260
	b.health.current = 260
	b.hunts = true
	b.set_meta("refused", Time.get_ticks_msec() + 600000)
	await secs(2.0)
	for n: Node3D in get_nodes_in_group("npc"):  # (nobody walks into the picture)
		if n != b and n.global_position.distance_to(player.global_position) < 40.0:
			n.global_position += Vector3(60.0, 1.0, 0.0)
	roll("fight")
	await tap("2")
	await secs(0.4)
	await tap("X")
	for k in int(26.0 * FPS):
		if not is_instance_valid(b) or b.knocked_out or b.dead:
			break
		var d := b.global_position.distance_to(player.global_position)
		var red: bool = b._windup_left > 0.0 and b._attack_kind in ["whirl", "quake", "heavy", "lunge", "shove", "knockdown"]
		if player.lock == null and k % 60 == 30:
			await tap("X")
		press("Q", not red and b._windup_left > 0.0 and b._windup_left < 0.16)
		press("S", red)
		press("Ctrl", red and b._windup_left < 0.3)
		press("W", not red and d > 2.3)
		press("A", not red and d <= 2.6 and k % 200 < 70)
		if not red and b._windup_left <= 0.0 and d < 2.6 and k % 26 == 0:
			await tap("L", 0.06)
		await process_frame
	let_go()
	await secs(2.0)


## the biggest town on a wet night, at a run
func _night() -> void:
	var big: Dictionary = gen.world.islands[0].towns[0]
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.towns:
			if int(t.get("houses", 0)) > int(big.get("houses", 0)):
				big = t
	var m := Vector2(big.pos[0], big.pos[1])
	print("CITY ", big.name, " ", big.houses)
	cheat("time 20.6; weather rain")
	var best := []
	for p: Dictionary in gen.world.props:
		if p.type == "path" and p.has("from"):
			for ends: Array in [[p.from, p.to], [p.to, p.from]]:
				var f := Vector2(ends[0][0], ends[0][1])
				var away := f.distance_to(m)
				if away > 90.0 and away < 170.0 and (best.is_empty() or absf(away - 130.0) < absf(best[0].distance_to(m) - 130.0)):
					best = [f, Vector2(ends[1][0], ends[1][1])]
	gen.terrain.stand_on(best[0])
	put(best[0], m)
	await secs(14.0)
	put(best[0], m)
	await secs(2.0)
	roll("night")
	await look(35, 4, 1.0)
	await look(-50, -2, 1.3)
	await go(m, false, 60.0, 9.0)
	await go(m, true, 5.0, 26.0)
	await look(150, 6, 2.5)
	await secs(1.0)


## the sailing lesson, by somebody who knows nothing: it does what the big line says, and nothing else
func _lesson() -> void:
	var m: Node3D = gen.get_node("StartMentor")
	m.talked()
	m.memory.remember("defeated_start_brute", "player", 5.0)
	var d: Node3D = get_nodes_in_group("dock")[0]
	var a := flat(d.get_meta("from"))
	var b := flat(d.get_meta("to"))
	var world := root.get_node("World")
	world.wind_locked = true
	world.wind = ((b - a).normalized() + (b - a).normalized().orthogonal() * 0.5).normalized() * 0.8
	Waves.locked_state = 1.0
	player.global_position = boat.global_position + Vector3.UP
	m.global_position = player.global_position + Vector3(1, 0, 1)
	await secs(3.0)
	await tap("E")
	await secs(1.0)
	roll("lesson")
	var guide: Node = root.get_node("Errands").guide
	var was := ""
	for k in int(75.0 * FPS):
		var step: String = player.guide.get("lesson", "")
		if step != was:
			print("STEP ", step, " after ", snappedf(k / float(FPS), 0.1), " s")
			was = step
		if step == "home":
			break
		var c: Dictionary = guide.cue()
		var says: String = c.get("text", "")
		if k % 120 == 0:
			var f: Dictionary = guide.facts(player)
			print("DOES ", step, " angle ", roundi(f.angle), " speed ", snappedf(f.speed, 0.1), " trim ", snappedf(f.trim, 0.01), "/", snappedf(f.best, 0.01), " at ", boat.global_position.round(), " says ", says)
		press("W", not says.contains("backwards"))
		press("S", says.contains("backwards"))
		press("A", says.contains("turn left"))
		press("D", says.contains("turn right"))
		press("X", says.contains("pull the sail in"))
		press("Z", says.contains("let the sail out"))
		aim(player.global_position - boat.global_basis.z * 30.0, -0.2, 0.05)
		await process_frame
	let_go()
	await secs(3.0)


## leaving the wheel at sea and walking the deck: along the rail, round the mast, up to the guns
func _deck() -> void:
	player.guide.sails = true
	var look_ := OS.get_environment("SHIP")
	if look_ != "":
		boat.apply_class(look_, {})
	player.global_position = boat.seat.global_position  # (at the wheel already: else they walk aboard first)
	player._toggle_boat(boat)
	boat.moored = false
	boat.global_position = Vector3(9000, boat.global_position.y, 9000)
	Waves.locked_state = 2.2
	press("W")
	await secs(9.0)
	roll("deck")
	await secs(3.0)
	await tap("Space")
	press("W", false)
	for way: Array in [["W", 2.5, 0.0], ["D", 1.2, 0.0], ["W", 1.5, 0.0], ["S", 3.0, 0.0], ["A", 2.0, 0.0], ["W", 3.5, 25.0], ["S", 2.0, 0.0]]:
		if way[2] != 0.0:
			await look(way[2], 0.0, 0.6)
		press(way[0])
		await secs(way[1])
		press(way[0], false)
		await secs(0.2)
		print("AT ", player.position.snapped(Vector3.ONE * 0.01), " planks ", snappedf(boat.deck.height(player.position.x, player.position.z), 0.01))
	await look(140, -14, 2.0)
	await secs(1.0)


## a fine afternoon in the start town that turns: clouds, wind, rain, a thunderstorm; and the rainbow after it
func _wland() -> void:
	var sky: Node = gen.sky
	cheat("time 16.5; weather clear")
	await secs(5.0)
	roll("wland")
	await look(-60, 6, 1.6)
	await secs(1.5)
	sky.force_weather = "storm"
	var m := middle()
	var d: Node3D = get_nodes_in_group("dock")[0]
	await go(m + (flat(d.global_position) - m).normalized() * 30.0, false, 3.0, 9.0)
	await look(70, 8, 1.6)
	await secs(3.0)
	await go(m, true, 7.0, 8.0)
	sky.strike(player.global_position + Vector3(-sin(player._yaw), 0, -cos(player._yaw)) * 900.0, true)
	await secs(3.5)
	await go(m + (flat(d.global_position) - m).normalized() * 34.0, true, 3.0, 9.0)
	await look(0, 10, 0.8)
	await secs(5.0)
	sky.force_weather = "clear"
	root.get_node("World").clock.minutes += 40.0
	await secs(4.0)
	for k in int(16.0 * FPS):  # with your back to the sun, up a little
		var sun: Vector3 = sky._sun.global_basis.z
		aim(player.global_position - Vector3(sun.x, 0, sun.z) * 50.0, 0.16, 0.03)
		press("W", k > 240 and k < 660)
		await process_frame
	press("W", false)
	await secs(1.0)


## the same at your helm: a squall comes over the sea, lightning, and it clears
func _wsea() -> void:
	var sky: Node = gen.sky
	player.guide.sails = true
	player.global_position = boat.seat.global_position  # (at the wheel already: else they walk aboard first)
	player._toggle_boat(boat)
	boat.moored = false
	boat.global_position = Vector3(3000, boat.global_position.y, 3000)
	cheat("time 16.5; weather clear")
	Waves.locked_state = 1.2
	press("W")
	await secs(8.0)
	roll("wsea")
	for k in int(46.0 * FPS):
		var t := k / float(FPS)
		if k == 4 * FPS:
			sky.force_weather = "storm"
		if k == 33 * FPS:
			sky.force_weather = "clear"
			root.get_node("World").clock.minutes += 40.0
		Waves.locked_state = lerpf(1.2, 3.0, smoothstep(6.0, 20.0, t) * smoothstep(44.0, 34.0, t))
		var head := -boat.global_basis.z
		if k == 19 * FPS or k == 26 * FPS:
			var ahead := -player.get_viewport().get_camera_3d().global_basis.z
			sky.strike(player.global_position + Vector3(ahead.x, 0, ahead.z).normalized() * 1100.0, true)
		var c: Dictionary = root.get_node("Errands").guide.cue()
		press("X", str(c.get("text", "")).contains("pull the sail in"))
		press("Z", str(c.get("text", "")).contains("let the sail out"))
		if t < 33.0:
			aim(player.global_position + head.rotated(Vector3.UP, sin(t * 0.25) * 0.9) * 30.0, -0.02, 0.03)
		else:
			var sun: Vector3 = sky._sun.global_basis.z
			aim(player.global_position - Vector3(sun.x, 0, sun.z) * 50.0, 0.10, 0.03)
		await process_frame


## snow on an island of the north
func _wsnow() -> void:
	var at := Vector2.INF
	for isl: Dictionary in gen.world.islands:
		if isl.get("biome", "") == "snowy" and not isl.towns.is_empty() and at == Vector2.INF:
			at = Vector2(isl.towns[0].pos[0], isl.towns[0].pos[1])
	print("SNOW at ", at)
	if at == Vector2.INF:
		return
	gen.terrain.stand_on(at + Vector2(30, 10))
	put(at + Vector2(30, 10), at)
	cheat("time 10.5; weather rain")
	await secs(16.0)
	put(at + Vector2(30, 10), at)
	await secs(1.5)
	roll("wsnow")
	await look(40, 6, 1.5)
	await look(-60, 0, 1.8)
	await go(at, false, 5.0, 10.0)
	await look(160, 4, 2.5)
	await secs(1.0)


## the things in your hands, one after the other, seen from the front (2026-12-30)
func _hold() -> void:
	var m := middle()
	var at := m
	for k in 24:
		var p := m + Vector2.from_angle(TAU * k / 24.0) * 60.0
		if gen.terrain.terrain.height(p.x, p.y) > 1.5 and not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ground(p) + Vector3.UP * 20, ground(p) + Vector3.UP * 0.4, 1)):
			at = p
			break
	put(at, m)
	player.bag = {"cutlass": 1, "sabre": 1, "pistol": 1, "musket": 1, "pike": 1, "axe": 1, "shot": 12}
	player.weapon = ""
	await secs(2.0)
	await look(165.0, 0.0, 0.5)
	roll("hold")
	press("S")
	await secs(1.2)
	press("S", false)
	for k in ["2", "3", "4", "5", "6"]:
		await tap(k)
		await secs(1.3)
		press("S")
		await secs(1.6)
		press("S", false)
		await secs(0.5)


## a townsman goes up a house, and you after him
func _climb() -> void:
	var who: CharacterBody3D = null
	for n: Node in get_nodes_in_group("npc"):
		if n is CharacterBody3D and n.is_physics_processing() and not n.pastime.seated and n.global_position.distance_to(player.global_position) < 70.0:
			who = n
			break
	var best: Array = []
	for b: Node3D in get_nodes_in_group("building"):
		if who == null or b.global_position.distance_to(player.global_position) > 90.0:
			continue
		for k in 4:
			var d := Vector3.FORWARD.rotated(Vector3.UP, k * PI / 2.0 + b.global_rotation.y)
			var from := b.global_position - d * 14.0
			var hit: Dictionary = who.scaling._ray(ground(flat(from)) + Vector3.UP, ground(flat(from)) + Vector3.UP + d * 14.0)
			if hit.is_empty():
				continue
			var foot := ground(flat(hit.position - d * 0.7))
			var way: Array = who.scaling.plan(foot, d, 1.2, 9.0)
			if way.size() > (best[0].size() if best else 6):
				best = [way, foot, d]
	if best.is_empty():
		print("nothing to climb")
		return
	var foot: Vector3 = best[1]
	var d: Vector3 = best[2]
	put(flat(foot - d * 8.0 + d.cross(Vector3.UP) * 3.0), flat(foot + d.cross(Vector3.UP) * 4.0))
	who.global_position = foot - d * 0.3
	who.set_physics_process(true)
	await secs(1.5)
	roll("climb")
	who.scaling._begin(best[0], false)
	await secs(1.5)
	await look(0.0, 12.0, 0.8)
	for k in int(7.0 * FPS):
		if not who.scaling.active:
			break
		await process_frame
	await secs(0.5)
	await look(0.0, -12.0, 0.6)
	await go(flat(foot - d * 0.6), false, 0.8, 6.0)
	press("W")
	await tap("Space")
	for k in int(9.0 * FPS):
		if player.global_position.y > (best[0][-1][0] as Vector3).y - 0.4 and player.is_on_floor():
			break
		aim(foot + d * 4.0, 0.0)
		await process_frame
	press("W", false)
	await look(160.0, -8.0, 2.0)
	await secs(1.0)


## every page of the game menu, turned with E; then the settings
func _menus() -> void:
	player.bag = {"sabre": 1, "pistol": 1, "musket": 1, "axe": 1, "shot": 12, "meal": 3, "bandage": 2, "throwing_knife": 4, "letter": 1}
	player.weapon = "sabre"
	player.coins = 640
	player.xp = 900
	player.points = 2
	player.fight.xp = {"fists": 12, "blades": 190, "guns": 35}
	var near: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role != "trader" and n.island != "" and not n.dead and n.get_meta("row", -1) < 0 and not str(n.name).begins_with("Start"))
	for n: Node in near.slice(0, 3):
		root.get_node("Errands").sign_on(n)
	await secs(7.0)
	roll("menus")
	await secs(0.6)
	await tap("Tab")
	await secs(2.5)
	var pause: Node = root.get_node("Pause")
	for name_: String in ["quests", "bag", "character", "crew", "prices", "fame"]:
		await tap("E")
		await secs(2.0)
		if name_ == "character":
			await _still("loadout")
			await tap("2")
			await secs(2.2)
			await _still("skills")
			await tap("3")
			await secs(2.2)
			await _still("you")
		else:
			await _still(name_)
		print("PAGE ", name_, " ", pause._tab)
	await tap("Tab")
	await secs(0.5)
	await tap("Esc")
	await secs(1.8)
	await _still("settings")
	await tap("Esc")
	await secs(0.6)


## a picture of what stands on the screen, without the keys
func _still(name_: String) -> void:
	hands.visible = false
	await process_frame
	await process_frame
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_environment("SHOTS"), name_], 0.9)
	hands.visible = true


## open ground at the edge of the start town
func _meadow() -> Vector2:
	var m := middle()
	for k in 24:
		var p := m + Vector2.from_angle(TAU * k / 24.0) * 78.0
		if gen.terrain.terrain.height(p.x, p.y) > 1.5 and not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ground(p) + Vector3.UP * 20, ground(p) + Vector3.UP * 0.4, 1)):
			return p
	return m


## beaten, he gives in: on his knees, and what becomes of him is up to you
func _mercy() -> void:
	var m := middle()
	var at := m + Vector2(6.0, -9.0)  # (on the square: nothing grows in the picture)
	put(at, m)
	player.bag = {"club": 1}
	player.health.maximum = 400
	player.health.current = 400
	var b: Node3D = gen.get_node("StartBrute")
	b.visible = true
	b.ensure_model()
	b.global_position = ground(at + (m - at).normalized() * 7.0) + Vector3.UP * 0.1
	b._home = b.global_position
	b.set_physics_process(true)
	b.weapon = "club"
	b.coins = 60.0
	b.health.maximum = 130
	b.health.current = 130
	b.traits.bravery = 0.2
	b.hunts = true
	b.set_meta("refused", Time.get_ticks_msec() + 600000)
	await secs(2.0)
	for n: Node3D in get_nodes_in_group("npc"):  # (nobody walks into the picture)
		if n != b and n.global_position.distance_to(player.global_position) < 40.0:
			n.global_position += Vector3(60.0, 1.0, 0.0)
	roll("mercy")
	await tap("2")
	await secs(0.4)
	await tap("X")
	for k in int(20.0 * FPS):
		if not is_instance_valid(b) or b.out_of_it():
			break
		var d := b.global_position.distance_to(player.global_position)
		press("Q", b._windup_left > 0.0 and b._windup_left < 0.16)
		press("W", d > 2.1)
		if b._windup_left <= 0.0 and d < 2.5 and k % 34 == 0:
			await tap("L", 0.06)
		await process_frame
	let_go()
	print("GAVE IN ", b.given_up, " dead ", b.dead)
	await secs(0.8)
	await look(38, -6, 1.2)  # (he kneels beside you in the picture, not behind you)
	await secs(2.0)
	await tap("E")  # his club
	await secs(1.2)
	await tap("E")
	await secs(3.5)
	await tap("1")
	await secs(4.0)


## whatever stands about breaks if you hit it hard enough, and stays broken
func _smash() -> void:
	var what: Node3D = null
	var stall: Node3D = null
	for n: Node3D in get_nodes_in_group("prop"):
		if not "Stall" in str(n.name) or flat(n.global_position).distance_to(middle()) > 120.0:
			continue
		for b: Node3D in n.find_children("*", "StaticBody3D", true, false):
			if "arrel" in str(b.name) and what == null:
				what = b
				stall = n
	if what == null:
		print("nothing to break")
		return
	var c := flat(what.global_position)
	var out := (c - flat(stall.global_position)).normalized()
	put(c + out * 3.2, c)
	player.bag = {"axe": 1}
	await secs(4.0)
	for n: Node3D in get_nodes_in_group("npc"):  # (nobody near the grenades)
		if n.global_position.distance_to(player.global_position) < 40.0:
			n.global_position += Vector3(60.0, 1.0, 0.0)
	roll("smash")
	await tap("2")
	await secs(0.8)
	await _stand_off(what, 1.2)
	for k in 6:
		await tap("L", 0.06)
		await secs(1.1)
		if not is_instance_valid(what):
			break
	print("BROKEN ", not is_instance_valid(what), " from ", flat(player.global_position).distance_to(c))
	await secs(3.0)


## straight up to a thing, eyes on it
func _stand_off(thing: Node3D, far: float) -> void:
	for f in 240:
		if not is_instance_valid(thing):
			break
		var d := flat(thing.global_position).distance_to(flat(player.global_position))
		press("W", d > far)
		aim(thing.global_position, -0.2)
		if d <= far and f > 40:
			break
		await process_frame
	await tap("W", 0.1)  # (blows go where the body faces: it turns with the last step)
	let_go()
	await secs(0.3)


## up through a town that climbs, to what it is known by
func _hills() -> void:
	var best := {}
	for p: Dictionary in gen.world.props:
		if p.type == "landmark":
			var t: Dictionary = gen.town_at(Vector3(p.pos[0], 0.0, p.pos[1]))
			if not t.is_empty() and t.get("houses") != null and (best.is_empty() or float(t.get("crown", [0, 0, 0.0])[2]) > float(best.crown)):
				best = {"p": p, "crown": float(t.get("crown", [0, 0, 0.0])[2]), "t": t}
	if best.is_empty():
		print("no monument")
		return
	var at := Vector2(best.p.pos[0], best.p.pos[1])
	var sq := Vector2(best.t.pos[0], best.t.pos[1])
	print("HILLS ", best.t.get("name", ""), " crown ", best.crown)
	gen.terrain.stand_on(sq)
	put(sq, at)
	await secs(14.0)
	put(sq + (at - sq).normalized() * 6.0, at)
	await secs(3.0)
	roll("hills")
	await look(-70, 4, 1.6)
	await look(70, -2, 1.6)
	await go(at, true, 16.0, 24.0)
	await look(0.0, 16.0, 1.2)
	press("D")
	for k in int(5.0 * FPS):
		aim(ground(at), 0.12)
		await process_frame
	press("D", false)
	await look(170, -12, 2.4)
	await secs(2.0)


## what you buy is carried down to your ship
func _loads() -> void:
	var errands := root.get_node("Errands")
	var isle: String = gen.world.islands[0].name
	errands._region_named(isle).market.cloth = 500.0
	player.coins = 100000
	boat.cargo = {}
	var trader: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == "trader" and n.island == isle and n.get_meta("row", -1) < 0)[0]
	var near: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role != "trader" and n.island == isle and not n.dead and n.get_meta("row", -1) < 0 and not str(n.name).begins_with("Start"))
	var dock: Node3D = boat._nearest_dock()
	var from: Vector3 = dock.get_meta("from")
	var along := ((dock.get_meta("to") as Vector3) - from).normalized()
	var store := flat(from - along * 9.0)
	trader.global_position = ground(store) + Vector3.UP * 0.3
	trader._home = trader.global_position
	put(store + Vector2(2.0, 2.0), flat(trader.global_position))
	await secs(6.0)
	for n: Node3D in near.slice(0, 3):
		errands.sign_on(n)
		n.global_position = player.global_position + Vector3(randf_range(-2.0, 2.0), 0.3, randf_range(1.5, 3.0))
	for k in 5:
		errands._cargo_trade(trader, boat, "cloth", true)
	errands._box().close()
	print("TO CARRY ", errands.quay.goods())
	await secs(1.0)
	roll("loads")
	var one := func() -> Node3D:
		for n: Variant in errands.quay._carriers:
			if is_instance_valid(n) and n.has_meta("carries"):
				return n
		return null
	for k in int(34.0 * FPS):
		var n: Node3D = one.call()
		if n:
			var d := flat(n.global_position).distance_to(flat(player.global_position))
			aim(n.global_position, -0.16)
			press("W", d > 5.0)
			press("Shift", d > 9.0)
		else:
			press("W", false)
			press("Shift", false)
		await process_frame
	let_go()
	print("IN THE HOLD ", boat.cargo)
	await secs(1.0)
