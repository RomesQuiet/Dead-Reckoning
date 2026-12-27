extends Node
## The guided start (2026-12-26, developer: "update quests and the guided part of the game"): what a newcomer should do next,
## shown in the mission tracker and marked in the world, one thing at a time: meet the teacher, learn to parry and dodge in
## the first fight, the sailing lesson with the teacher aboard (src/sim/sailing_lesson.gd), a letter to carry to the first
## island. Everything can be skipped: it only watches, and says no more once you go your own way. Child of Errands.
## What is done is kept in player.guide (saved).

const Lesson := preload("res://src/sim/sailing_lesson.gd")
const Sailing := preload("res://src/sim/sailing.gd")
const QuestWorld := preload("res://src/view/quest_world.gd")
const TEACHER := "StartMentor"
const LETTER_PAY := 2500
const COMES_ALONG := 90.0  ## metres from the boat at which the teacher still comes aboard with you
var tips: RefCounted = preload("res://src/view/tips.gd").new()
var _alone := false  ## a lesson without the teacher: the tracker says it all
var _sailed := 0.0

var _held := 0.0  ## seconds the step's thing has been going on
var _wrong := 0.0  ## seconds it hasn't
var _away := 0.0
var _aboard: Node3D  ## the teacher, while on your deck
var _wait := 0.0
var glow := ""  ## what the HUD lights up: "rose", "trim"


func _process(delta: float) -> void:
	var p := _player()
	if p == null or get_tree().paused:
		return
	_wait -= delta
	var step: String = p.guide.get("lesson", "")
	if step != "":
		_teach(p, step, delta)
	elif _wait <= 0.0:
		_wait = 0.5
		_watch(p)
		tips.tick(p, self, 0.5)


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func teacher() -> Node3D:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return gen.get_node_or_null(TEACHER) as Node3D if gen else null


# ---------------------------------------------------------------- what the tracker shows

## {title, text, share 0..1} of the one thing to do now, or {} (then the tracker shows your missions).
func now() -> Dictionary:
	var p := _player()
	var m := teacher()
	if p == null or m == null or p.guide.get("off", false):
		return {}
	var step: String = p.guide.get("lesson", "")
	if step != "":
		var s: Dictionary = Lesson.STEPS[Lesson.index(step)]
		return {"title": tr(String(s.title)), "text": _keys(tr(String(s.text))), "share": clampf(_held / float(s.hold), 0.0, 1.0) if float(s.hold) > 0.0 else -1.0}
	var who: String = m.real_name if m.met() else tr("the one waving at you")
	if not m.met():
		return {"title": tr("Find your feet"), "text": _keys(tr("Somebody saw you wash ashore. Walk over (the mark shows where) and press {type_message} to talk.")), "share": -1.0}
	if m.memory.has("promised_help") and not m.memory.has("defeated_start_brute"):
		var brute: Node3D = _brute()
		if brute and brute.global_position.distance_to(p.global_position) < 14.0:
			return {"title": tr("Your first fight"), "text": _keys(tr("Gold glint: press {block} just as the blow lands, and it is parried. Red glint: get out of the way with {dodge}. {attack} strikes, {heavy} breaks a guard.")), "share": -1.0}
		return {}
	if not p.guide.get("sails", false):  # part of the tour: nobody has to ask for it (developer, 2026-12-27)
		return {"title": tr("Learn to sail"), "text": _keys(tr("Go to your boat at the dock (the gold mark) and press {interact} to get on. A short lesson starts by itself, and %s comes along if they are near.")) % who, "share": -1.0}
	return _next_goal(p)


## After the first morning: one goal after the other, each with a mark to walk to, until you have done everything once.
## Nothing here while you have a job on: then the job shows. (It used to stop at the notice board.)
const GOALS := [
	["board", "Find paid work", "Work is posted on the notice board in town: follow the mark, stand right in front of it and press {interact}."],
	["job", "Take a job", "Pick one of the jobs on the board. What it pays and how long you have stands beside it."],
	["favour", "Somebody's trouble", "People with a gold mark over them have something on their mind. Ask."],
	["yard", "Where ships are born", "Something stands on the slip at the shipyard. Go and see what, and whose."],
	["hand", "Hire a hand", "You have coins to spare. Talk to people ({type_message}) and ask one to sail with you: a crew trims the sails and mans the guns."],
	["ship", "Make her yours", "A shipyard paints your boat, puts her name on her stern and fits better sails, rudder and guns."],
	["cargo", "Buy low, sell dear", "Goods are dearer on one island than on the next. Ask a trader \"Any cargo to carry?\": they pay you to take a load over. (Boat at the dock? Then \"Trade cargo\" buys and sells on your own account.)"],
	["far", "See another island", "Open the map ({map}), pick an island and set a course. Every one has its own people, prices and trouble."],
	["hail", "A word across the water", "Not every sail is an enemy. Come alongside one that keeps the peace, and call over."],
	["climb", "Get above it all", "Walls, roofs, mastheads: most things here can be climbed. Find something high and look round."],
	["move", "A move of your own", "You fight better than you did. Put a technique together (Esc, Combat), and try it on somebody who deserves it."],
	["flag", "Make a name", "Raise a flag of your own (Esc, Character), or ask a Marine or a pirate captain to take you in."]]


func _goal_done(p: Node3D, id: String) -> bool:
	if p.guide.get(id, false):
		return true
	match id:
		"board":
			return p.guide.get("job", false)
		"hand":
			return not p.crew.is_empty()
		"ship":
			return p.ship_look.name != "" or not p.upgrades.is_empty() or p.ship_class != "boat"
		"far":
			return get_node("/root/World").visited.size() > 1
		"favour":
			return p.asks.keys().any(func(k: Variant) -> bool: return not (p.asks[k] is Dictionary and p.asks[k].has("board"))) or not p.chains.is_empty()
		"yard":
			return _yard(p).is_finite() and _yard(p).distance_to(p.global_position) < 26.0
		"cargo":
			var b := _boat()
			return b != null and not b.bought.is_empty() or p.asks.keys().any(func(k: Variant) -> bool: return str(k).begins_with("cargo_"))
		"climb":
			return p.climb.active and p.global_position.y - _ground(p) > 4.0
		"move":
			for style: String in p.fight.made:
				if p.fight.made[style].any(func(t: Dictionary) -> bool: return not t.twists.is_empty()):
					return true
		"flag":
			return p.flag_up or not p.member_of.is_empty() or int(p.pirate_crew) >= 0
	return false


func _goal(p: Node3D) -> Array:
	for g: Array in GOALS:  # (what you do on your own way counts, whatever the tracker shows)
		if not p.guide.get(g[0], false) and _goal_done(p, g[0]):
			p.guide[g[0]] = true
	if not p.asks.is_empty() or not p.job.is_empty():
		return []
	for g: Array in GOALS:
		if p.guide.get(g[0], false) or not _in_season(p, g[0]):
			continue  # (done, or not yet: something else first)
		return g
	return []


## Is this the moment for it? What makes no sense yet is not shown, and nobody is told why.
func _in_season(p: Node3D, id: String) -> bool:
	match id:
		"hand":
			return p.coins >= 3000
		"yard":
			return _yard(p).is_finite()
		"ship":
			return p.coins >= 2500 and _yard(p).is_finite()
		"cargo":
			return p.coins >= 1500
		"hail":
			return p._boat != null and get_node("/root/World").visited.size() > 1
		"move":
			return p.fight.xp.keys().any(func(s: String) -> bool: return p.fight.level(s) >= 1)
	return true


func _ground(p: Node3D) -> float:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return gen.terrain.terrain.height(p.global_position.x, p.global_position.z) if gen and gen.get("terrain") else 0.0


func _next_goal(p: Node3D) -> Dictionary:
	var g := _goal(p)
	return {} if g.is_empty() else {"title": tr(g[1]), "text": _keys(tr(g[2])), "share": -1.0}


## The shipyard on the island you are on (INF = none).
func _yard(p: Node3D) -> Vector3:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var i: int = gen.island_index(gen.island_near(p.global_position)) if gen else -1
	if i >= 0:
		for s: Dictionary in gen.world.islands[i].get("sites", []):
			if s.kind == "shipyard":
				return Vector3(s.pos[0], float(s.get("y", 0.0)), s.pos[1])
	return Vector3(INF, INF, INF)


func _keys(text: String) -> String:
	var hud := get_tree().get_first_node_in_group("hud")
	var frame: Variant = hud.get("frame") if hud else null
	for a: String in ["interact", "move_forward", "move_back", "move_left", "move_right", "trim_in", "trim_out", "type_message", "block", "dodge", "attack", "heavy", "map", "crouch", "aim", "jump", "inventory", "quick_save"]:
		text = text.replace("{%s}" % a, frame.key(a) if frame else a)
	return text


var _moving_at := 0
var _stuck_till := 0


## The big line on the screen while you steer: what to press right now ({} = nothing).
func cue() -> Dictionary:
	var p := _player()
	if p == null or p._boat == null or p._boat.sinking >= 0.0:
		return {}
	var f := facts(p)
	f.wants = Input.is_action_pressed("move_forward")
	var now_ := Time.get_ticks_msec()
	if not f.wants or float(f.get("speed", 0.0)) > 0.7 or (p._boat._fend == Vector3.ZERO and p._boat.get_slide_collision_count() == 0):  # (a big ship is slow to start: that is not stuck)
		_moving_at = now_
	if now_ - _moving_at > 2200:  # held down, and going nowhere
		_stuck_till = now_ + 3500
		_moving_at = now_
	f.stuck = now_ < _stuck_till
	f.crewed = not p.crew.is_empty()
	var c: Dictionary = Lesson.cue(p.guide.get("lesson", ""), f)
	return {} if c.is_empty() else {"text": _keys(tr(String(c.text))), "good": c.good}


## The one mark for it in the world and on the map.
func markers() -> Array:
	var p := _player()
	var m := teacher()
	if p == null or m == null or p.guide.get("off", false):
		return []
	var step: String = p.guide.get("lesson", "")
	if step == "board":
		var b := _boat()
		return [{"name": tr("Your boat"), "pos": b.global_position}] if b else []
	if step == "home":
		var d := _dock()
		return [{"name": tr("The dock"), "pos": d.get_meta("to")}] if d else []
	if step == "" and not m.met():
		return [{"name": tr("Somebody"), "pos": m.global_position}]
	if step == "" and not p.guide.get("sails", false) and not (m.memory.has("promised_help") and not m.memory.has("defeated_start_brute")):
		var b := _boat()
		return [{"name": tr("Your boat"), "pos": b.global_position}] if b else []
	if step != "" or not m.met() or (m.memory.has("promised_help") and not m.memory.has("defeated_start_brute")):
		return []
	var g := _goal(p)
	if not g.is_empty() and g[0] in ["board", "job"]:
		var b: Vector3 = preload("res://src/view/quest_world.gd").board_of(p, "")
		return [{"name": tr("Notice board"), "pos": b}] if b.is_finite() else []
	if not g.is_empty() and g[0] == "cargo":
		var best: Node3D = null
		for n: Node3D in get_tree().get_nodes_in_group("npc"):
			if n.role == "trader" and not n.dead and not n.aboard and n.global_position.distance_to(p.global_position) < 900.0 and (best == null or n.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position)):
				best = n
		return [{"name": tr("Trader"), "pos": best.global_position}] if best else []
	if not g.is_empty() and g[0] in ["ship", "yard"]:
		return [{"name": tr("Shipyard"), "pos": _yard(p)}]
	return []


func _brute() -> Node3D:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return gen.get_node_or_null("StartBrute") as Node3D if gen else null


func _boat() -> Node3D:
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if not b.prize:
			return b
	return null


func _dock() -> Node3D:
	var b := _boat()
	return b._nearest_dock() if b else null


# ---------------------------------------------------------------- before and after the lesson

func _watch(p: Node3D) -> void:
	var m := teacher()
	if m == null:
		return
	if m.memory.has("wants_sailing") and not p.guide.get("sails", false) and not get_tree().paused:
		begin()
	if m.memory.has("can_sail_already") and not p.guide.get("sails", false):
		p.guide.sails = true
		_letter(p, m)
	if not p.guide.get("sails", false) and p.guide.get("lesson", "") == "" and p._boat != null and p._boat == _boat() and m.met() and int(p.guide.get("tries", 0)) < 2:
		begin()  # aboard: here we go
	if not p.guide.get("sails", false) and p.guide.get("lesson", "") == "" and float(p.sailed) > 2500.0:
		p.guide.sails = true  # (you found out by yourself)


func begin() -> void:
	var p := _player()
	var m := teacher()
	p.guide.lesson = "board"
	_held = 0.0
	_wrong = 0.0
	_sailed = float(p.sailed)
	_alone = m == null or m.knocked_out or m.dead or p._boat != null and m.global_position.distance_to(p._boat.global_position) > COMES_ALONG
	_say("board")


func _say(id: String) -> void:
	var m := teacher()
	if m and is_instance_valid(m) and not m.knocked_out and not _alone:
		m.say_line(tr(String(Lesson.STEPS[Lesson.index(id)].say)), 5.0)


# ---------------------------------------------------------------- the lesson

func facts(p: Node3D) -> Dictionary:
	var b: Node3D = p._boat
	if b == null:
		var mine := _boat()
		return {"aboard": false, "moored": mine != null and mine.moored}
	var here := Vector2(b.global_position.x, b.global_position.z)
	var wind: Vector2 = get_node("/root/World").wind_at(here)
	var fwd: Vector2 = b.forward_2d()
	var angle := Sailing.wind_angle(fwd, wind)
	var clear := 999.0
	var sea := 0.0
	var d := _dock()
	if d:
		var from := Vector2(d.get_meta("from").x, d.get_meta("from").z)
		var to := Vector2(d.get_meta("to").x, d.get_meta("to").z)
		clear = Geometry2D.get_closest_point_to_segment(here, from, to).distance_to(here)
		sea = rad_to_deg(fwd.angle_to(to - from))
	return {"clear": clear, "sea": sea, "aboard": true, "helm": p.at_helm, "speed": absf(b._speed), "angle": angle, "trim": b.trim, "best": Sailing.ideal_trim(angle), "side": signf(fwd.cross(wind)), "moored": b.moored}


func _teach(p: Node3D, step: String, delta: float) -> void:
	var s: Dictionary = Lesson.STEPS[Lesson.index(step)]
	var f := facts(p)
	glow = str(s.glow)
	_carry(p)
	if step != "board" and step != "home" and not f.aboard:  # overboard, or gone ashore half way
		_away += delta
		if _away > 25.0:
			stop(false)
		return
	_away = 0.0
	if float(p.sailed) - _sailed > 2500.0:  # (off on a voyage of their own: they can sail)
		stop(false)
		p.guide.sails = true
		return
	if p._boat and p._boat.sinking >= 0.0:
		stop(false)
		return
	if Lesson.doing(step, f):
		_held += delta
		_wrong = 0.0
	else:
		_held = maxf(_held - delta * 0.7, 0.0)
		_wrong += delta
		if _wrong > 11.0:
			_wrong = 0.0
			var word := Lesson.help(step, f)
			var m := teacher()
			if word != "" and _alone:
				get_node("/root/SaveGame").say(tr(word))
			elif word != "" and m:
				m.say_line(tr(word), 4.0)
	if _held >= float(s.hold) and Lesson.doing(step, f):
		_next(p, step, f)


func _next(p: Node3D, step: String, f: Dictionary) -> void:
	preload("res://src/view/sfx.gd").ui(get_tree(), "select_001")
	_held = 0.0
	_wrong = 0.0
	var i := Lesson.index(step) + 1
	if i >= Lesson.STEPS.size():
		stop(true)
		return
	p.guide.lesson = Lesson.STEPS[i].id
	_say(p.guide.lesson)


## They come along: standing by the mast, looking where you steer.
func _carry(p: Node3D) -> void:
	var m := teacher()
	if m == null or m.knocked_out or _alone:
		return
	if p._boat != null:
		if _aboard == null:
			_aboard = m
			m.set_physics_process(false)
			m.set_meta("on_ship", true)
			m.pastime.stop(m)
			m._leap_up()
		var b: Node3D = p._boat
		m.ensure_model()  # (someone the sea carries is not walked by the world, which would have made it)
		var at: Vector3 = b.deck.global_transform * b.deck.clamp_to_deck(b.deck.helm + Vector3(-1.0, 0.0, -1.0))
		m.global_position = at
		m.global_rotation.y = b.global_rotation.y + (PI * 0.8 if m._bubble_left > 0.0 else 0.35)
		if m._rig:
			m._rig.move(Vector3.ZERO, m.global_rotation.y)
			m._rig.loop("Idle_Talking" if m._bubble_left > 0.0 else "Unarmed_Idle")
		m.visible = true
		m._animate()  # (far off ashore their body was switched off, and only their own legs would switch it on again)
	elif _aboard != null and not p.is_on_floor():
		return
	elif _aboard != null and p.guide.get("lesson", "") == "home":
		_ashore()


func _ashore() -> void:
	var m := _aboard
	_aboard = null
	if m == null or not is_instance_valid(m):
		return
	var p := _player()
	m.remove_meta("on_ship")
	var d := _dock()
	var near: bool = d != null and p.global_position.distance_to(d.get_meta("to")) < 60.0
	m.global_position = (d.get_meta("from") as Vector3).lerp(d.get_meta("to"), 0.5) + Vector3.UP * 0.2 if near else m._home + Vector3.UP * 0.3
	m.set_physics_process(true)


## done = the whole lesson; else it is broken off, and can be asked for again.
func stop(done: bool) -> void:
	var p := _player()
	var m := teacher()
	glow = ""
	p.guide.erase("lesson")
	_ashore()
	if m == null:
		return
	m.memory.entries = m.memory.entries.filter(func(e: Dictionary) -> bool: return e.event != "wants_sailing")
	if not done:
		p.guide.tries = int(p.guide.get("tries", 0)) + 1
		get_node("/root/SaveGame").say(tr("The lesson is broken off. It goes on when you board your boat again."))
		return
	p.guide.sails = true
	if not _alone:
		m.memory.remember("taught_you", "player", 6.0)
	for k in 3:
		p.gain_xp("voyage")
	QuestWorld.success(get_parent(), tr("You can sail"), tr("Wind from the side is fastest. Keep the gold line in the green. Never steer into the red: go around it in zigzags."))
	_letter(p, m)


## Something to carry: the first voyage of your own.
func _letter(p: Node3D, m: Node3D) -> void:
	var near: Array = get_parent()._near_islands(m, 1)
	if near.is_empty() or p.chains.has(m.id) or m.id in p.chains_done:
		return
	var isl := String(near[0].name)
	QuestWorld.start_chain(get_parent(), {"giver": m.id, "giver_name": m.real_name, "step": 0, "motive": "letter", "title": "A letter for %s" % isl, "offer": "", "reward": LETTER_PAY, "steps": [
		{"kind": "visit", "island": isl, "text": "%s gave you a letter for a cousin on %s. Sail there and tie up at its dock (the map shows it)." % [m.real_name, isl], "after": "The harbour hands take the letter: they know the cousin. Look round while you are here: notice boards have paid work, shipyards and docks sell ships."},
		{"kind": "return", "text": "Tell %s the letter has arrived." % m.real_name}]})
	m.say_line(tr("Take this letter to my cousin on %s, would you? There's coin in it.") % isl, 5.0)


## A loaded game: nobody is at sea with you any more; an unfinished lesson starts again when you ask.
func reset() -> void:
	_aboard = null
	_held = 0.0
	glow = ""
	var p := _player()
	if p and p.guide.get("lesson", "") != "":
		p.guide.erase("lesson")
		var m := teacher()
		if m:
			m.memory.entries = m.memory.entries.filter(func(e: Dictionary) -> bool: return e.event != "wants_sailing")
			m.global_position = m._home + Vector3.UP * 0.3
