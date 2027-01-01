extends Node
## The guided start (2026-12-26; rebuilt 2026-12-28, developer: "way more mechanics in the start town... only then teach sailing, and
## teach to go to the next island and stop the guide"): one thing at a time in the mission tracker, marked in the world. First the town
## (src/sim/first_day.gd: practice with the teacher, the trader, a roof, the stolen purse, the notice board...), then the sailing lesson
## (src/sim/sailing_lesson.gd), then the chart and a letter to the next island. There it ends, for good (player.guide.over).
## Everything can be skipped: it only watches. Child of Errands. What is done is kept in player.guide (saved).

const Day := preload("res://src/sim/first_day.gd")
const Lesson := preload("res://src/sim/sailing_lesson.gd")
const Sailing := preload("res://src/sim/sailing.gd")
const QuestWorld := preload("res://src/view/quest_world.gd")
const TEACHER := "StartMentor"
const LETTER_PAY := 2500
const COMES_ALONG := 90.0  ## metres from the boat at which the teacher still comes aboard with you
var tips: RefCounted = preload("res://src/view/tips.gd").new()
var _step_for := 0.0  ## seconds you have been at this step of the town
var _base := {}  ## what had been counted when the practice began
var _said := -1  ## the step whose words were spoken
var _friends := -1  ## people you knew when you were sent to make a friend
var _spent := -1
var _gun_time := 0.0  ## seconds the cannons have been waiting for you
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
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait <= 0.0 and not p.guide.get("over", false) and teacher() and teacher().dead:  # (nobody left to show you round)
		p.guide.over = true
		p.guide.erase("lesson")
		glow = ""
		_ashore()
	var step: String = p.guide.get("lesson", "")
	if step != "":
		_teach(p, step, delta)
	elif _wait <= 0.0:
		_wait = 0.5
		_watch(p)
		if in_town(p):
			_town(p, 0.5)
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
	if p.guide.get("over", false):
		return {}
	if not m.met():
		return {"title": tr("Find your feet"), "text": _keys(tr("{move_forward} {move_left} {move_back} {move_right} walk, hold {sprint} to run, {jump} jumps. Somebody saw you wash ashore: walk over (the mark shows where) and press {type_message} to talk: type whatever you like.")), "share": -1.0}
	if in_town(p):
		var at := town_step(p)
		var t: Dictionary = Day.STEPS[at]
		var brute := _brute()
		if t.id == "trouble" and brute and brute.action == "attack_player" and brute.global_position.distance_to(p.global_position) < 14.0:
			return {"title": tr("Your first fight"), "text": _keys(tr("Gold glint: press {block} just as the blow lands, and it is parried. Red glint: get out of the way with {dodge}. {attack} strikes, {heavy} breaks a guard.")), "share": -1.0}
		if t.has("drill") and m.global_position.distance_to(p.global_position) > 14.0:
			return {"title": tr("Practice"), "text": tr("Go back to %s: they want to show you how to fight.") % m.real_name, "share": -1.0}
		var share := _drill_share(p, str(t.get("drill", "")))
		return {"title": "%d/%d  %s" % [at + 1, Day.STEPS.size(), _names(tr(str(t.title)), p, m)], "text": _keys(_names(tr(str(t.text)), p, m)), "share": share}
	if not p.guide.get("sails", false):
		return {"title": tr("Learn to sail"), "text": _keys(tr("Go to your boat at the dock (the gold mark) and press {interact} to get on. A short lesson starts by itself, and %s comes along if they are near.")) % m.real_name, "share": -1.0}
	var isl := next_island()
	if isl.is_empty():
		return {}
	if at_sea(p) and not p.guide.get("guns", false):
		return {"title": tr("Your cannons"), "text": _keys(tr("Let go of the wheel with {jump} and walk to a cannon. Aim with the mouse and press {attack}: the ball flies in an arc. With a crew aboard you order a whole broadside from the wheel.")), "share": -1.0}
	if _far(p, isl):
		return {"title": tr("Set a course"), "text": _keys(tr("Press {map} for the map. Right-click %s (the gold mark): a flag goes there, and the way is drawn for you.")) % isl.name, "share": -1.0}
	return {"title": tr("The next island"), "text": _keys(tr("Sail to %s: follow the mark. Slow down near the dock and press {interact} to tie up. After that you are on your own, captain.")) % isl.name, "share": -1.0}


## (What else you have on hand is in the quest log now, src/view/quest_log.gd: the HUD shows only what you follow.)
func other_work() -> String:
	return ""


# ---------------------------------------------------------------- the first morning in town

func in_town(p: Node3D) -> bool:
	var m := teacher()
	return m != null and m.met() and not p.guide.get("off", false) and not p.guide.get("over", false) and not p.guide.get("sails", false) and p.guide.get("lesson", "") == "" and town_step(p) < Day.STEPS.size()


func town_step(p: Node3D) -> int:
	return mini(int(p.guide.get("town", 0)), Day.STEPS.size())


func _names(text: String, p: Node3D, m: Node3D) -> String:
	var to := ""
	for a: Variant in p.asks.values():  # (the first one you took: that is the one it speaks of)
		if to == "" and a is Dictionary and a.get("kind") == "parcel":
			to = str(a.get("target_name", ""))
	return text.replace("{who}", m.real_name).replace("{to}", to)


func _town(p: Node3D, delta: float) -> void:
	var m := teacher()
	if m.memory.has("knows_ropes"):
		_leave_town(p, m, false)
		return
	var at := town_step(p)
	var step: Dictionary = Day.STEPS[at]
	if _said != at:
		_begin_step(p, m, step)
		_said = at
	if p._boat == null:
		_step_for += delta
	if step.has("drill"):
		_practise(p, m, str(step.drill))
	var f := town_facts(p, m)
	var to := Day.next(at, f)
	if to == at and float(step.long) > 0.0 and _step_for > float(step.long):  # (nobody is kept at a step they can't manage)
		to = Day.next(at + 1, f)
		get_node("/root/SaveGame").say(tr("Never mind, you'll pick it up. Let's go on."))
	if to == at:
		return
	preload("res://src/view/sfx.gd").ui(get_tree(), "select_001")
	p.guide.town = to
	_step_for = 0.0
	m.set_meta("drill", str(Day.STEPS[to].get("drill", "")) if to < Day.STEPS.size() else "")
	if m.sparring and (to >= Day.STEPS.size() or not Day.STEPS[to].has("drill")):
		m.end_spar("drill")
		p.gain_xp("board_job")
	if to >= Day.STEPS.size():
		_leave_town(p, m, true)


func _begin_step(p: Node3D, m: Node3D, step: Dictionary) -> void:
	_step_for = 0.0
	_base = p.fight.did.duplicate()
	_friends = _known(p)
	_spent = p.points
	match str(step.id):
		"buy":
			var gift := Errands.Books.pay(m, Errands._region(m), 400)  # (out of their own purse, and the island's)
			p.coins += gift
			get_node("/root/SaveGame").say(tr("%s gave you %d coins.") % [m.real_name, gift])
		"trouble":
			if int(p.bag.get("club", 0)) == 0 and _club_from(Errands._region(m)):
				p.bag.club = 1
				p.select_weapon("club")
	if str(step.say) != "" and not m.knocked_out and m.global_position.distance_to(p.global_position) < 40.0:
		m.say_line(tr(str(step.say)), 6.0)


## Cut from the island's timber, or off a trader's bench if there is none.
func _club_from(region: Dictionary) -> bool:
	if Errands.Books.draw_all(region, "timber", float(Errands.items.items.club.units)):
		return true
	var gen: Node = Errands._gen()
	for s: Dictionary in gen.shops.values() if gen else []:
		if s.island == region.get("name", "") and Errands.Shop.take(s, Errands.Shop.where(s, "club"), "club"):
			return true
	return false


## The teacher spars with you: nobody gets hurt, and they only do what is being practised (npcs/fighter.gd drill()).
func _practise(p: Node3D, m: Node3D, what: String) -> void:
	if m.knocked_out or m.dead:
		return
	var d := m.global_position.distance_to(p.global_position)
	m.set_meta("drill", what)
	if not m.sparring and d < 7.0 and p._boat == null:
		m.start_spar()
		var step: Dictionary = Day.STEPS[town_step(p)]
		m.say_line(tr(str(step.say)), 6.0)



func _count(p: Node3D, what: String) -> int:
	return maxi(int(p.fight.did[what]) - int(_base.get(what, 0)), 0)


func _drill_share(p: Node3D, what: String) -> float:
	match what:
		"hit":
			return (mini(_count(p, "hit"), 3) + mini(_count(p, "heavy"), 1)) / 4.0
		"gold":
			return minf(_count(p, "parry") / 2.0, 1.0)
		"red":
			return minf(_count(p, "dodge") / 2.0, 1.0)
	return -1.0


## People of this island you have talked to, the teacher aside.
func _known(p: Node3D) -> int:
	var m := teacher()
	var n := 0
	for o: Node3D in get_tree().get_nodes_in_group("npc"):
		if o != m and o.role != "trader" and o.met() and o.global_position.distance_to(p.global_position) < 500.0:
			n += 1
	return n


## How it went with the brute: true once he has given in (or is dead), or the purse is out of his pocket.
func _settled(p: Node3D, m: Node3D) -> bool:
	var brute := _brute()
	if brute and brute.out_of_it() and str(brute._last_attacker) == "player" or m.memory.has("defeated_start_brute"):
		p.guide.brute = true
	if brute and p.stealth.practice > 0 and p.stealth._names.has(brute.id):
		if not p.guide.get("purse", false):
			get_node("/root/SaveGame").say(tr("You have the purse, and he never noticed."))
		p.guide.purse = true
	var settled: bool = p.guide.get("brute", false) or p.guide.get("purse", false)
	if settled and m.memory.has("defeated_start_brute") and not m.memory.has("brute_dealt"):
		m.memory.remember("brute_dealt", "player", 1.0)  # (they saw it)
	return settled


func town_facts(p: Node3D, m: Node3D) -> Dictionary:
	var brute := _brute()
	var settled := _settled(p, m)
	var items: Dictionary = get_parent().items.items
	var food: bool = p.bag.keys().any(func(k: String) -> bool: return float(items.get(k, {}).get("heal", 0)) > 0.0)
	var island := _island(p)
	var parcels := false
	if Day.STEPS[town_step(p)].id in ["board", "job"]:
		parcels = QuestWorld.board_jobs(get_parent(), island).any(func(j: Dictionary) -> bool: return j.kind == "parcel")
	var h := p.global_position.y - _ground(p)
	return {"teacher": not m.dead and not m.knocked_out, "hits": _count(p, "hit") + _count(p, "heavy"), "heavies": _count(p, "heavy"), "parries": _count(p, "parry"), "dodges": _count(p, "dodge"),
		"food": food, "ate": p.guide.get("ate", false), "trader": _trader(p) != null, "high": h > 3.4 and p.is_on_floor(), "settled": settled, "refused": m.memory.has("refused_help") and not m.memory.has("promised_help"),
		"brute": brute != null and not brute.dead, "told": p.guide.get("told", false), "points": p.points, "spent": _spent >= 0 and p.points < _spent,
		"board": p.guide.get("board", false), "has_board": QuestWorld.board_of(p, "").is_finite(), "job": p.guide.get("job", false), "parcels": parcels,
		"carrying": p.asks.values().any(func(a: Variant) -> bool: return a is Dictionary and a.get("kind") == "parcel"),
		"friend": _friends >= 0 and _known(p) > _friends, "saved": p.guide.get("saved", false)}


## You open a conversation (dialogue_box.gd): the teacher hears how it went from you.
func met(npc: Node) -> void:
	var p := _player()
	if p == null or npc != teacher() or not _settled(p, npc):
		return
	p.guide.told = true
	if not npc.memory.has("brute_dealt"):
		npc.memory.remember("brute_dealt", "player", 10.0)


func _leave_town(p: Node3D, m: Node3D, learned: bool) -> void:
	p.guide.town = Day.STEPS.size()
	if m.sparring:
		m.end_spar("drill")
	m.remove_meta("drill")
	m.memory.remember("town_done", "player", 1.0)
	if learned:
		QuestWorld.success(get_parent(), tr("You know your way around"), tr("You can fight, climb, sneak, trade and earn your bread. One thing is left: the sea."))
		m.say_line(tr("There is nothing more I can show you on land. Come, let's see how you do on the water!"), 6.0)


# ---------------------------------------------------------------- the way to the next island

func next_island() -> Dictionary:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var m := teacher()
	var near: Array = get_parent()._near_islands(m, 1) if gen and m else []
	return near[0] if not near.is_empty() else {}


## Out of the harbour, with room to fire.
func at_sea(p: Node3D) -> bool:
	if p._boat == null or p._boat.moored:
		return false
	var d := _dock()
	return d == null or p._boat.global_position.distance_to(d.get_meta("to")) > 60.0


## No course set to it yet (your waypoint is not on or near it)?
func _far(p: Node3D, isl: Dictionary) -> bool:
	if float(p.sailed) - _sailed > 600.0 and p._boat != null:
		return false  # (under way already)
	var to: Variant = p.waypoint_pos()
	return to == null or Vector2(to.x - isl.pos[0], to.z - isl.pos[1]).length() > float(isl.radius) * 1.6


func _island(p: Node3D) -> String:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return gen.island_near(p.global_position) if gen else ""


func _trader(p: Node3D) -> Node3D:
	var best: Node3D = null
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.role == "trader" and not n.dead and not n.knocked_out and not n.aboard and n.global_position.distance_to(p.global_position) < 400.0 and (best == null or n.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position)):
			best = n
	return best


func _ground(p: Node3D) -> float:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return gen.terrain.terrain.height(p.global_position.x, p.global_position.z) if gen and gen.get("terrain") else 0.0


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
	for a: String in ["crew_order", "interact", "move_forward", "move_back", "move_left", "move_right", "trim_in", "trim_out", "type_message", "block", "dodge", "attack", "heavy", "map", "map_search", "game_menu", "quick_load", "special", "sprint", "crouch", "aim", "jump", "inventory", "quick_save", "lock_on", "dive", "ability_1", "ability_2"]:
		text = text.replace("{%s}" % a, frame.key(a) if frame else {"game_menu": "Tab"}.get(a, a))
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
	f.crewed = p.hands() > 0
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
	if step != "" or not m.met() or p.guide.get("over", false):
		return []
	if in_town(p):
		return _town_marks(p, m)
	if not p.guide.get("sails", false):
		var b := _boat()
		return [{"name": tr("Your boat"), "pos": b.global_position}] if b else []
	var letter: Array = get_parent().log.marks_of("ask:chain_" + str(m.id))  # (the letter: where it goes)
	var isl := next_island()
	if letter.is_empty() and not isl.is_empty():
		return [{"name": str(isl.name), "pos": Vector3(isl.pos[0], 0.0, isl.pos[1])}]
	return letter


func _town_marks(p: Node3D, m: Node3D) -> Array:
	match str(Day.STEPS[town_step(p)].id):
		"hit", "parry", "dodge", "tell":
			return [] if m.global_position.distance_to(p.global_position) < 8.0 else [{"name": m.real_name, "pos": m.global_position}]
		"buy":
			var t := _trader(p)
			return [{"name": tr("Trader"), "pos": _spot(preload("res://src/view/asking.gd")._work(t))}] if t else []  # (where they trade)
		"climb":
			var best: Node3D = null
			for h: Node3D in get_tree().get_nodes_in_group("building"):
				if best == null or h.global_position.distance_squared_to(p.global_position) < best.global_position.distance_squared_to(p.global_position):
					best = h
			return [{"name": tr("A roof"), "pos": best.global_position + Vector3.UP * 4.0}] if best else []
		"trouble":
			var b := _brute()
			return [{"name": tr("The brute"), "pos": b._home}] if b and not b.dead else []  # (where they told you he hangs about)
		"board", "job":
			var b: Vector3 = QuestWorld.board_of(p, "")
			return [{"name": tr("Notice board"), "pos": b}] if b.is_finite() else []
		"carry":
			var out: Array = []
			for id: String in get_parent().log.people_of("guide"):
				var a: Dictionary = get_parent().log.seek.mark(id)
				if not a.is_empty():
					out.append(a)
			return out
	return []


func _spot(at: Vector2) -> Vector3:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) if gen and gen.get("terrain") else 0.0, at.y)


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
	if p.guide.get("over", false) or p.guide.get("off", false):
		return
	if get_node("/root/World").visited.size() > 1:  # the next island: that was the guide
		p.guide.over = true
		p.guide.sails = true
		if m.sparring:
			m.end_spar("drill")
		QuestWorld.success(get_parent(), tr("The sea is yours"), tr("Nobody will tell you what to do from here on. Notice boards, traders and people with a gold mark have work; ships, islands and trouble you'll find by yourself."))
		return
	if not p.guide.get("sails", false) and float(p.sailed) > 2500.0:
		p.guide.sails = true  # (you found out by yourself)
	if p.guide.get("sails", false) and at_sea(p) and not p.guide.get("guns", false):
		_gun_time += 0.5
		if _gun_time > 75.0:
			p.guide.guns = true  # (not now, then)
	if in_town(p):
		return  # (first the town; whoever sails off anyway is not held back)
	if not p.guide.get("sails", false) and p.guide.get("lesson", "") == "" and p._boat != null and p._boat == _boat() and m.met() and int(p.guide.get("tries", 0)) < 2:
		begin()  # aboard: here we go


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
## They come along: aboard over the rail after you, over to the wheel, and look where you steer (ADR-023: they stood there at once).
func _carry(p: Node3D) -> void:
	var m := teacher()
	if m == null or m.knocked_out or _alone:
		return
	var b: Node3D = p._boat
	if b != null:
		var gangway: Node = get_parent().gangway
		if _aboard == null and not gangway.is_coming(m):
			m.set_physics_process(true)
			m.pastime.stop(m)
			m._leap_up()
			if not Transit.shown():
				_aboard = m
				m.set_meta("guest", true)
				m.set_meta("on_ship", true)
				m.set_physics_process(false)
				b.souls.append([m, b.deck.clamp_to_deck(b.deck.helm + Vector3(-1.0, 0.0, -1.0))])
				return
			gangway.aboard(m, b, func() -> void:
				_aboard = m
				for r: Array in b.souls:
					if r[0] == m:
						r.resize(2)
						r.append(b.deck.clamp_to_deck(b.deck.helm + Vector3(-1.0, 0.0, -1.0))))
			gangway.coming[m].guest = true  # (one of the people on her, not of your crew)
			m.set_meta("guest", true)
		if _aboard == null:
			return
		m.ensure_model()  # (someone the sea carries is not walked by the world, which would have made it)
		m.visible = true
		if b.souls.any(func(r: Array) -> bool: return r[0] == m and r.size() > 2):
			return  # (on the way to their place)
		m.global_rotation.y = lerp_angle(m.global_rotation.y, b.global_rotation.y + (PI * 0.8 if m._bubble_left > 0.0 else 0.35), 0.15)
		if m._rig:
			m._rig.move(Vector3.ZERO, m.global_rotation.y)
			m._rig.loop("Idle_Talking" if m._bubble_left > 0.0 else "Unarmed_Idle")
		m._animate()  # (far off ashore their body was switched off, and only their own legs would switch it on again)
	elif _aboard != null and not p.is_on_floor():
		return
	elif _aboard != null and p.guide.get("lesson", "") == "home":
		_ashore()


const Transit := preload("res://src/view/transit.gd")


## Off the boat at a dock, over the rail. Out at sea they stay aboard until she ties up somewhere (boat.gd _put_ashore).
func _ashore() -> void:
	var m := _aboard
	_aboard = null
	if m == null or not is_instance_valid(m):
		return
	m.remove_meta("guest")
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if not b.souls.any(func(r: Array) -> bool: return r[0] == m):
			continue
		var d: Node3D = b._dock_beside()
		if d or not Transit.shown():
			if d == null:
				d = b._nearest_dock()
			b._off(m, d, 0)
		return
	m.remove_meta("on_ship")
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
	if m.dead:
		return
	var near: Array = get_parent()._near_islands(m, 1)
	if near.is_empty() or p.chains.has(m.id) or m.id in p.chains_done:
		return
	var isl := String(near[0].name)
	var cousin: Node3D = QuestWorld.Hand.receiver(get_parent(), isl, "", true)  # (somebody who really lives there)
	if cousin == null:
		return
	var lives: String = get_parent()._where_lives(cousin, cousin)
	QuestWorld.start_chain(get_parent(), {"giver": m.id, "giver_name": m.real_name, "step": 0, "motive": "letter", "title": "A letter for %s" % isl, "offer": "", "reward": LETTER_PAY, "steps": [
		{"kind": "letter", "island": isl, "target": str(cousin.id), "target_name": cousin.real_name, "stuff": ["cloth", get_parent().Books.draw(get_parent()._region(m), "cloth", 0.1)], "text": "%s gave you a letter for a cousin, %s, who lives %s, on %s. Sail there, ask people for %s, and hand it over." % [m.real_name, cousin.real_name, lives, isl, cousin.real_name.get_slice(" ", 0)], "after": "Look round while you are here: notice boards have paid work, shipyards and docks sell ships."},
		{"kind": "return", "text": "Tell %s the letter has arrived." % m.real_name}]})
	m.say_line(tr("Take this letter to my cousin %s on %s, would you? There's coin in it.") % [cousin.real_name, isl], 6.0)


## A loaded game: nobody is at sea with you any more; an unfinished lesson starts again when you ask.
func reset() -> void:
	_aboard = null
	_held = 0.0
	glow = ""
	_said = -1
	var p := _player()
	if p and p.guide.get("lesson", "") != "":
		p.guide.erase("lesson")
		var m := teacher()
		if m:
			m.memory.entries = m.memory.entries.filter(func(e: Dictionary) -> bool: return e.event != "wants_sailing")
			if not m.has_meta("on_ship"):
				m.global_position = m._home + Vector3.UP * 0.3
