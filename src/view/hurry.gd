extends Node
## Quick pause (P: the world stands still, no menu) and fast-forward at the helm, 3 to 100 times (Shift faster, Ctrl slower, Shift
## held: normal). Developer, 2026-12-28 and 29: "everything normal but sped up, like a video": the whole engine runs faster
## (picture, physics, controls, the world), only the sound stays. Child "Hurry" of Errands.
## Physics steps come more often up to 4 times as many, then each one covers more time; a machine that can't keep up simply
## goes less fast. Fights, storms and land ahead don't switch it off: a word of advice only.

const STEPS := [3.0, 5.0, 10.0, 20.0, 50.0, 100.0]
const NEAR_SHIP := 400.0
const NEAR_LAND := 260.0

var on := false
var step := -1  ## which of STEPS you asked for
var _still: CanvasLayer
var _hull := 0.0
var _land := 0.0
var _look := 0.0
var _held_since := 0
var _told := {}  ## when each kind of advice was last given
var _met := {}  ## ships already close when you began, or already announced
var _ticks := 60
var _most_steps := 4


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ticks = Engine.physics_ticks_per_second
	_most_steps = Engine.max_physics_steps_per_frame


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _unhandled_input(event: InputEvent) -> void:
	if _still and (event.is_action_pressed("quick_pause") or event.is_action_pressed("pause")):
		still(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_pause") and _player() and not get_tree().paused:
		still(true)
		get_viewport().set_input_as_handled()
	elif not event.is_echo() and not get_tree().paused and (event.is_action_pressed("sprint") or on and event.is_action_pressed("time_slower")) and _player() and _player()._boat and _player().at_helm:
		if event.is_action_pressed("sprint"):
			faster()
		else:
			slower()


## The quick pause: a word on the screen, everything stands still, you can go on looking at it.
func still(stop_it: bool) -> void:
	get_tree().paused = stop_it
	if _still:
		_still.queue_free()
		_still = null
	if not stop_it:
		return
	_still = CanvasLayer.new()
	_still.layer = 9
	add_child(_still)
	var l := Label.new()
	l.theme = get_tree().root.theme
	l.theme_type_variation = "Title"
	l.text = tr("Paused")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = 330.0
	_still.add_child(l)
	var how := Label.new()
	how.theme = get_tree().root.theme
	how.text = tr("P: go on")
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	how.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	how.offset_top = 385.0
	_still.add_child(how)


## For the list of keys on the screen.
func words() -> String:
	if not on:
		return tr("Faster time")
	return tr("Time x%d") % int(STEPS[step]) + (", " + tr("faster") if step < STEPS.size() - 1 else "")


## Shift: a step faster.
func faster() -> void:
	set_step(step + 1)


## Ctrl: a step slower; below the slowest, time runs as usual.
func slower() -> void:
	set_step(step - 1)


func set_step(n: int) -> void:
	n = clampi(n, -1, STEPS.size() - 1)
	if n == step:
		return
	if n < 0:
		stop()
		return
	if not on:
		var p := _player()
		_hull = p._boat.hull
		_land = Errands.mates.coast(p.global_position)
		_met = {}
		for s: Node3D in get_tree().get_nodes_in_group("order_ship"):
			if s.global_position.distance_to(p.global_position) < NEAR_SHIP:
				_met[s] = true
		_told = {}
	step = n
	on = true
	_run()
	SaveGame.say(tr("Time runs %d times as fast.") % int(STEPS[step]))


func stop() -> void:
	_normal()
	SaveGame.say(tr("Time runs as usual."))


func _run() -> void:
	var fast: float = STEPS[step]
	Engine.time_scale = fast
	Engine.physics_ticks_per_second = int(_ticks * minf(fast, 4.0))
	Engine.max_physics_steps_per_frame = _most_steps * 3


func _normal() -> void:
	on = false
	step = -1
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = _ticks
	Engine.max_physics_steps_per_frame = _most_steps


## What it would be wise to slow down for: {what: words}. Only advice: how fast you go is your business (developer, 2026-12-29).
func reasons(p: Node3D) -> Dictionary:
	var b: Node3D = p._boat
	var out := {}
	if not Naval.fight.is_empty() or b.sinking >= 0.0:
		out.fight = tr("there is a fight on")
	if b.hull < _hull - 0.5:
		out.hit = tr("she was hit")
	_hull = b.hull
	if not Errands.mates.trouble.is_empty():
		out.crew = tr("trouble with the crew")
	if World.storm > 0.6:
		out.storm = tr("a storm")
	for s: Node3D in get_tree().get_nodes_in_group("order_ship"):
		if s.fighting() or s.waiting():
			out.wants = tr("a ship wants something from you")
		elif not _met.has(s) and s.global_position.distance_to(p.global_position) < NEAR_SHIP:
			_met[s] = true
			out.ship = tr("a ship close by")
	var land: float = Errands.mates.coast(p.global_position)
	if land < NEAR_LAND and _land >= NEAR_LAND:
		out.land = tr("land ahead")
	_land = land
	return out


func _process(_delta: float) -> void:
	if not on:
		return
	var p := _player()
	if p == null or p._boat == null or not p.at_helm or SaveGame.dying:
		_normal()
		return
	if get_tree().paused:
		Engine.time_scale = 1.0
		return
	var now := Time.get_ticks_msec()
	if Input.is_action_pressed("sprint"):  # held: back to normal at once
		if _held_since == 0:
			_held_since = now
		elif now - _held_since > 600:
			_held_since = 0
			stop()
			return
	else:
		_held_since = 0
	if now > _look:
		_look = now + 250
		var r := reasons(p)
		for k: String in r:
			if now - int(_told.get(k, -100000)) > 25000:  # (a word now and then, no nagging)
				_told[k] = now
				SaveGame.say(tr("Better slow down: %s. (Ctrl)") % r[k])
	if Engine.time_scale >= 1.0:  # (a hit's tiny freeze and the order wheel have their own)
		Engine.time_scale = STEPS[step]
