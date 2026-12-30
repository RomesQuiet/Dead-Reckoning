extends Node
## Quick pause (P: the world stands still, no menu) and fast-forward at the helm: 3, 8, 25, 50 or 75 times (Shift: a step faster, Ctrl:
## a step slower, Shift held: normal). Developer, 2026-12-28 and 29: "everything normal but sped up, like a video": the whole engine runs faster
## (picture, physics, controls, the world), only the sound stays. Child "Hurry" of Errands.
## Each physics step covers more time (more steps a frame cost too much: measured); a machine that can't keep up simply
## goes less fast. At 3 and 8 times danger only brings a word of advice; from CAREFUL times up time drops to usual by itself for
## dangers and ships (developer, 2026-12-30), and goes no faster than below that while one is right there.

const STEPS := [3.0, 8.0, 25.0, 50.0, 75.0]
const CAREFUL := 25.0  ## from this speed on it stops by itself
const REACT := 0.6  ## real seconds you should still have when it stops
const THEIRS := 8.0  ## m/s: a ship may come at you as fast as this
const NEAR_SHIP := 400.0
const NEAR_LAND := 260.0
const SHALLOW := -1.6  ## ground higher than this is no water for a hull (sandbars out at sea stay below it)

var on := false
var step := -1  ## which of STEPS you asked for
var _still: CanvasLayer
var _hull := 0.0
var _land := 0.0
var _storm := false
var _look := 0.0
var _held_since := 0
var _told := {}  ## when each kind of advice was last given
var last_why := ""  ## what stopped it by itself the last time
var careful := true  ## (off: only for measuring, tests/probe_fast_steps.gd)
var _met := {}  ## ships already close when you began, or already announced


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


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
		_storm = World.storm > 0.6
		_met = {}
		_told = {}
	if STEPS[n] >= CAREFUL and careful:
		var why := ahead(_player(), STEPS[n])
		if why != "":
			SaveGame.say(tr("Not that fast now: %s.") % why)
			return
	for s: Node3D in _ships(_player(), _reach(_player(), STEPS[n], THEIRS)):  # (those you can see already: you know of them)
		_met[s] = true
	step = n
	on = true
	_run()
	SaveGame.say(tr("Time runs %d times as fast.") % int(STEPS[step]))


## How far off something has to be noticed at this speed, so that there is time left to act.
func _reach(p: Node3D, fast: float, theirs: float) -> float:
	return (250.0 if theirs > 0.0 else 120.0) + p._boat.hit_radius() + (maxf(absf(p._boat._speed), 5.0) + theirs) * fast * REACT


## Every ship and boat afloat within reach, but your own.
func _ships(p: Node3D, reach: float) -> Array:
	return get_tree().get_nodes_in_group("hull").filter(func(s: Node3D) -> bool:
		return s != p._boat and not s.is_queued_for_deletion() and s.is_visible_in_tree() and s.global_position.distance_to(p.global_position) < maxf(reach, NEAR_SHIP))


## A danger that is there right now or lies on your course ("" = none): time does not run at 25 and more while it does.
func ahead(p: Node3D, fast: float) -> String:
	var b: Node3D = p._boat
	if not Naval.fight.is_empty() or b.sinking >= 0.0:
		return tr("there is a fight on")
	if not Errands.mates.trouble.is_empty():
		return tr("trouble with the crew")
	for s: Node3D in get_tree().get_nodes_in_group("order_ship"):
		if s.fighting() or s.waiting():
			return tr("a ship wants something from you")
	var here := Vector2(b.global_position.x, b.global_position.z)
	var bow := Vector2(-b.global_basis.z.x, -b.global_basis.z.z).normalized()
	var reach := _reach(p, fast, 0.0)
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.terrain:
		var ground: RefCounted = gen.terrain.terrain
		for turn: float in [0.0, 0.12, -0.12]:
			var way := bow.rotated(turn)
			var d: float = b.hit_radius()
			while d < reach:
				var at := here + way * d
				if ground.height(at.x, at.y) > SHALLOW:
					return tr("land ahead")
				d += 30.0
	var dangers := get_tree().get_first_node_in_group("hazards")
	for h: Dictionary in dangers._data.values() if dangers else []:  # (those you could see yourself: hazards.gd)
		if h.kind == "squall" and not preload("res://src/sim/navigation.gd").active(h, World.clock.minutes):
			continue
		var to: Vector2 = h.pos - here
		var along := to.dot(bow)
		if along > -float(h.radius) and along < reach + float(h.radius) and absf(to.cross(bow)) < float(h.radius) + b.hit_radius() + 25.0:
			return tr("a squall ahead") if h.kind == "squall" else tr("a reef ahead")
	return ""


## What has just turned up ("" = nothing new): each is told once, then you may speed up again.
func _new(p: Node3D, fast: float) -> String:
	var out := ""
	if p._boat.hull < _hull - 0.5:
		out = tr("she was hit")
	_hull = p._boat.hull
	var stormy: bool = World.storm > 0.6
	if stormy and not _storm:
		out = tr("a storm")
	_storm = stormy
	for s: Variant in _met.keys():  # (long gone: worth a word if they come again)
		if not is_instance_valid(s) or s.global_position.distance_to(p.global_position) > 1700.0:
			_met.erase(s)
	for s: Node3D in _ships(p, _reach(p, fast, THEIRS)):
		if not _met.has(s):
			_met[s] = true
			out = tr("a ship close by")
	return out


func stop() -> void:
	_normal()
	SaveGame.say(tr("Time runs as usual."))


func _run() -> void:
	var fast: float = STEPS[step]
	Engine.time_scale = fast


func _normal() -> void:
	on = false
	step = -1
	Engine.time_scale = 1.0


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
	if STEPS[step] >= CAREFUL and careful:
		if now > _look:
			_look = now + 50
			var why := ahead(p, STEPS[step])
			if why == "":
				why = _new(p, STEPS[step])
			if why != "":
				_normal()
				last_why = why
				SaveGame.hint(tr("Time runs as usual"), why.left(1).to_upper() + why.substr(1) + ".")
				return
	elif now > _look:
		_look = now + 250
		var r := reasons(p)
		for k: String in r:
			if now - int(_told.get(k, -100000)) > 25000:  # (a word now and then, no nagging)
				_told[k] = now
				SaveGame.say(tr("Better slow down: %s. (Ctrl)") % r[k])
	if Engine.time_scale >= 1.0:  # (a hit's tiny freeze and the order wheel have their own)
		Engine.time_scale = STEPS[step]
