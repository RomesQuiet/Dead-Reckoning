extends RefCounted
## What someone does when nothing presses (developer, 2026-12-10; "a lot less like NPCs", 2026-12-25). Free time: they
## sit down on a bench, lean on a railing, look over a stall, read the notices, stop for a chat in twos and threes,
## drink, sing. At work: their trade, at a small workplace of its own. What there is to do is data/pastimes.json; who
## does what comes from the person and a count (no random draws). The walking is character.gd's, the body rig.gd's.

const Talk := preload("res://src/view/talk.gd")
const Customs := preload("res://src/sim/customs.gd")
const Data := preload("res://src/sim/data.gd")
const Traits := preload("res://src/sim/traits.gd")
const Worksite := preload("res://src/view/worksite.gd")
const NEAR_SPOT := 14.0  ## how far from their place they go for something to do
const ARRIVED := 0.40

static var _data := {}
static var _taken := {}  ## a place -> who has it

var kind := ""  ## what they are doing ("" = nothing); "chat" is between people
var at_work := false
var open := false  ## free for something, when they last thought about it (a soldier on the march is not)
var spot := Vector3.INF  ## where they stand for it
var yaw := 0.0
var place: Node3D  ## the seat, the railing, the stall (null = anywhere)
var partner: Node3D  ## chat: who they look at when they talk
var circle: Array = []  ## chat: everyone in it
var clip := ""  ## what the body goes on doing there ("" = just standing)
var held := ""  ## what this puts in their hand
var seated := false  ## on a seat: the clip moves the body, the physics rests
var left := 0.0
var _seat := Vector3.ZERO
var _gate := Vector3.INF  ## the open side of it: they come to the front of a bench, to the back of a counter
var _entry := {}
var _next := 0.0
var _step := 0
var _rest := 2.0
var _count := 0
var _time := 0.0
var _until := 0.0  ## while they sit down or get up
var _rising := false
var _site: Node3D
var _held := 0.0  ## seconds on the way there without getting anywhere
var _held_at := Vector3.ZERO
var _turn := 0


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Data.load_json("res://data/pastimes.json")
	return _data


static func _roll(who: Node, what: String, n: int) -> int:
	return posmod(hash("%s/%s" % [who.name, what]), maxi(n, 1))


## Let go of everything. Someone on a seat gets up first (quickly, if something presses).
func stop(who: Node3D = null) -> void:
	if place != null and is_instance_valid(place) and _taken.get(place) != null and (who == null or _taken[place] == who):
		_taken.erase(place)
	if seated and who:
		_get_off(who, 0.7)
	for o: Variant in circle:
		if is_instance_valid(o) and o != who and o.pastime.circle.has(who):
			o.pastime.circle.erase(who)
			if o.pastime.circle.size() < 2:
				o.pastime.left = 0.0
	circle = []
	place = null
	partner = null
	kind = ""
	clip = ""
	held = ""
	at_work = false
	spot = Vector3.INF
	_entry = {}
	_site = null  # (it stays where it is: worksite.gd)


## Call each time they think (twice a second). `free` = idle, and somewhere near you.
func think(who: Node3D, delta: float, free: bool, hour: float) -> void:
	_time += delta
	open = free
	if not free:
		if kind != "" or seated:
			stop(who)
		return
	var working := _works(who)
	if kind != "" and kind != "chat" and at_work != working:
		_finish(who)  # the hour struck
	if kind != "":
		_go_on(who, delta)
		return
	if seated:
		return
	if not working and Vector2(who._home.x - who.global_position.x, who._home.z - who.global_position.z).length() > NEAR_SPOT:
		return  # on their way: they get there first
	_rest -= delta
	if _rest > 0.0:
		return
	_count += 1
	_rest = 2.0 + float(_roll(who, "rest%d" % _count, 50)) / 10.0
	if working:
		_work(who)
	else:
		_choose(who, hour)


static func _works(who: Node3D) -> bool:
	return who.doing == "work" and not who.on_errand


# ---------------------------------------------------------------- choosing

func _weigh(who: Node3D, e: Dictionary, hour: float, rain: float) -> float:
	if e.has("hours") and (hour < float(e.hours[0]) or hour >= float(e.hours[1])):
		return 0.0
	if e.has("roles") and not who.role in e.roles:
		return 0.0
	if e.has("meta") and not who.has_meta(e.meta):  # (shipwrights at their yard)
		return 0.0
	var w := float(e.weight) * lerpf(1.0, float(e.get("rain", 1.0)), clampf(rain, 0.0, 1.0))
	for t: String in e.get("traits", []):
		w *= 0.3 + 1.4 * Traits.of(who.traits, t)
	return w


const FEASTING := {"song": 9.0, "dance": 12.0, "drink": 6.0, "chat": 1.5}  ## how many times as often on a feast day
var _ways := {}
var _feast := false


func _choose(who: Node3D, hour: float) -> void:
	if not who._stats.get("stroll", false):
		return  # someone with a post of their own stays at it
	var all: Dictionary = data().free
	var weights := {}
	_ways = Talk.ways(who)
	_feast = not _ways.is_empty() and Customs.feasting(_ways, who.get_node("/root/World").clock.minutes)
	var gen: Node = who.get_tree().get_first_node_in_group("world_gen")
	var times: float = preload("res://src/sim/times.gd").weight(gen.times_of(who.island)) if gen and gen.has_method("times_of") else 0.0
	for k: String in all:
		if who.doing == "eat" and not k in ["sit", "ground", "chat", "drink", "squat"]:
			continue
		var w := _weigh(who, all[k], hour, who._rain_here) * float(_ways.get("fond", {}).get(k, 1.0)) * (float(FEASTING.get(k, 1.0)) if _feast else 1.0)
		if times < 0.0 and k in ["song", "dance", "drink"]:  # (nobody sings on an empty stomach; they sit about, and read the board for work)
			w *= maxf(1.0 + times * 1.1, 0.0)
		elif times < -0.25 and k in ["notices", "ground", "wait"]:
			w *= 1.0 - times * 1.5
		elif times > 0.2 and k in ["browse", "drink", "song"]:
			w *= 1.0 + times
		if w > 0.0:
			weights[k] = w
	for attempt in 4:
		var sum := 0.0
		for k: String in weights:
			sum += weights[k]
		if sum <= 0.0:
			return
		var at := float(_roll(who, "pastime%d_%d" % [_count, attempt], 10000)) / 10000.0 * sum
		var picked := ""
		for k: String in weights:
			at -= weights[k]
			if at <= 0.0:
				picked = k
				break
		if picked != "" and _begin(who, picked, all[picked]):
			return
		weights.erase(picked)


## Where to walk now: first the open side of the place, then the place.
func goal(who: Node3D) -> Vector3:
	if _gate.is_finite():
		var here := Vector2(who.global_position.x, who.global_position.z)
		if here.distance_to(Vector2(_gate.x, _gate.z)) < 0.55 or here.distance_to(Vector2(spot.x, spot.z)) < 0.55:
			_gate = Vector3.INF
			return spot
		return _gate
	return spot


## The free places of one kind near `who`'s own spot; one of the nearest three, so they don't all want the same.
func _find(who: Node3D, use: String, reach: float) -> Node3D:
	var near: Array = []
	var land: Node = who.get_node_or_null("../Land")
	for s: Node3D in who.get_tree().get_nodes_in_group("spot"):
		if s.get_meta("use") == use and s.is_inside_tree() and is_free(s):
			var d: float = Vector2(s.global_position.x - who._home.x, s.global_position.z - who._home.z).length()
			if d < reach and absf(s.global_position.y - who.global_position.y) < 4.0 and not (land and land.shuns(who, s.global_position)):
				near.append([d, s])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var open: Array = []
	for n: Array in near:  # (the nearest first: whether a crate stands in the way is a ray and a ball each, and three are enough)
		var s: Node3D = n[1]
		var stand := s.global_position - s.global_basis.z * (0.7 if use == "seat" else 0.0)
		if not who._is_blocked_shared(Vector2(stand.x, stand.z)):
			open.append(s)
			if open.size() == 3:
				break
	if open.is_empty():
		return null
	return open[_roll(who, "which%d" % _count, open.size())]


static func is_free(s: Node3D) -> bool:
	var by: Variant = _taken.get(s)
	return by == null or not is_instance_valid(by) or by.pastime.place != s


func _begin(who: Node3D, k: String, e: Dictionary) -> bool:
	if k == "chat":
		return _find_company(who)
	var where: Node3D = null
	if e.get("at", "") != "":
		where = _find(who, e.at, NEAR_SPOT)
		if where == null:
			return false
	var secs: Array = e.secs
	start(who, k, e, where, float(secs[0]) + (float(secs[1]) - float(secs[0])) * _roll(who, "long%d" % _count, 100) / 100.0)
	return true


## Set them to it. `where` = one of the places (or null: here).
func start(who: Node3D, k: String, e: Dictionary, where: Node3D, seconds: float) -> void:
	stop(who)
	kind = k
	_entry = e
	left = seconds
	held = e.get("held", "")
	if held == "goblet" and not _pays(who):  # (an empty purse or an empty store: they only sit with the others)
		held = ""
		_entry = e.merged({"clips": e.clips.filter(func(c: String) -> bool: return not c in ["drink", "cup", "drunk_talk"]) + ["idle_foldarms"]}, true)
	_step = _roll(who, "step%d" % _count, 97)
	_next = 0.0
	clip = ""
	_gate = Vector3.INF
	if where == null:
		spot = who.global_position
		yaw = who.rotation.y
		return
	_taken[where] = who
	place = where
	yaw = where.global_rotation.y
	_seat = where.global_position
	spot = _seat
	if e.has("enter"):  # stand before the seat first, one step from it
		var out := 0.5
		if who._rig:
			out = maxf(who._rig.body.Travel(e.enter, false).z, 0.3)
		spot = _seat + _ahead() * out
	_gate = spot + _ahead() * (0.75 if e.has("enter") else -0.75)


## A drink costs them a few coins, and the island what is in it.
static func _pays(who: Node3D) -> bool:
	if not who.is_inside_tree() or who.coins < CUP:
		return false
	var r: Dictionary = preload("res://src/view/matter.gd").region(who.get_tree(), who.global_position)
	if r.is_empty():
		return true  # (no books there: a test, a deck)
	if not preload("res://src/sim/books.gd").draw_all(r, "food", 0.1):
		return false
	who.coins -= CUP
	preload("res://src/sim/books.gd").give(r, CUP)
	return true


const CUP := 4.0  ## coins


func start_sit(who: Node3D, s: Node3D, seconds: float) -> void:
	start(who, "sit", data().free.sit, s, seconds)


func _ahead() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


# ---------------------------------------------------------------- work

func _work(who: Node3D) -> void:
	var all: Dictionary = data().work
	var trade: String = who.role if all.has(who.role) and who.role != "" else (who.produces if all.has(who.produces) else "")
	var e: Dictionary = all[trade]
	var where: Node3D = null
	var roams: bool = who._stats.get("stroll", false)
	if e.get("at", "") != "" and roams:
		where = _find(who, e.at, 45.0 if e.at in ["fish", "sea"] else 25.0)
	start(who, "work", e, where, INF)
	at_work = true
	if where:
		held = e.get("held_there", held)
	else:
		if e.has("site"):
			var to := Vector3(who._home.x - who.global_position.x, 0.0, who._home.z - who.global_position.z)
			spot = Vector3(who._home.x, who.global_position.y, who._home.z) if to.length() > 1.6 else who.global_position
			var way := atan2(-to.x, -to.z) if to.length() > 1.6 else who.rotation.y  # (set up facing the way they come)
			for turn: float in [0.0, PI / 2.0, -PI / 2.0, PI]:  # with room before them
				yaw = way + turn
				var front := spot + _ahead() * 1.0
				if not who._is_blocked_shared(Vector2(front.x, front.z)):
					break
			_site = Worksite.at_work(who, e.site, spot, yaw)
			if _site == null and DisplayServer.get_name() != "headless":  # (nothing to work with yet: they wait about till it can be set up)
				stop(who)
				_rest = 5.0
				return
			if _site:
				spot = Vector3(_site.global_position.x, spot.y, _site.global_position.z)
				yaw = _site.global_rotation.y
			if _site and e.get("seated", false):
				_seat = spot


## Between bouts of work: soldiers walk their round, others shift a few steps.
func _round(who: Node3D) -> void:
	var a := float(_roll(who, "round%d" % (_step % 4), 628)) / 100.0
	var r := 4.0 + _roll(who, "far%d" % (_step % 4), 60) / 10.0
	var to: Vector3 = who._home + Vector3(cos(a), 0.0, sin(a)) * r
	if not who._is_blocked_shared(Vector2(to.x, to.z)):
		spot = Vector3(to.x, who.global_position.y, to.z)
		yaw = atan2(-(to.x - who._home.x), -(to.z - who._home.z))


# ---------------------------------------------------------------- company

func _find_company(who: Node3D) -> bool:
	for o: Node3D in who.get_tree().get_nodes_in_group("npc"):
		if o == who or o.knocked_out or not o.pastime.open or o.action != "idle" or o.doing == "sleep" or o.pastime.seated or not o.is_physics_processing():
			continue
		if o.global_position.distance_to(who.global_position) > 12.0:
			continue
		if o.pastime.kind == "chat" and o.pastime.circle.size() == 2 and o.pastime.left > 10.0:
			_join(who, o)
			return true
		if o.pastime.kind == "chat":
			continue
		if Traits.of(o.traits, "sociability") > (0.55 if o.pastime.kind == "work" else 0.3):  # (on their way somewhere: they stop for a word)
			start_chat(who, o, 22.0 + _roll(who, "talk%d" % _count, 32))
			return true
	return false


func start_chat(who: Node3D, other: Node3D, seconds: float) -> void:
	var people := [who, other]
	for p: Node3D in people:
		p.pastime.stop(p)
	for p: Node3D in people:
		p.pastime.kind = "chat"
		p.pastime.circle = people.duplicate()
		p.pastime.left = seconds
		p.pastime._next = 0.0
		p.pastime.at_work = _works(p)
	_ring(people)


func _join(who: Node3D, one: Node3D) -> void:
	var people: Array = one.pastime.circle + [who]
	stop(who)
	kind = "chat"
	left = one.pastime.left
	at_work = _works(who)
	_next = 0.0
	for p: Node3D in people:
		p.pastime.circle = people.duplicate()
	_ring(people)


## Everyone a pace apart round the same middle, facing in.
static func _ring(people: Array) -> void:
	var middle := Vector3.ZERO
	for p: Node3D in people:
		middle += p.global_position
	middle /= people.size()
	var apart: Vector3 = people[1].global_position - people[0].global_position
	var a := atan2(apart.x, apart.z) + PI if Vector2(apart.x, apart.z).length() > 0.1 else 0.0
	var r := 0.62 if people.size() == 2 else 0.86
	for i in people.size():
		var p: Node3D = people[i]
		var out := Vector3(sin(a + TAU * i / people.size()), 0.0, cos(a + TAU * i / people.size()))
		p.pastime.spot = middle + out * r
		p.pastime.spot.y = p.global_position.y
		p.pastime.yaw = atan2(out.x, out.z)
		p.pastime.partner = people[(i + 1) % people.size()]


## Whose turn it is to talk: everyone in the circle works it out the same way.
func speaker() -> Node3D:
	var alive := circle.filter(func(p: Variant) -> bool: return is_instance_valid(p))
	return alive[_turn % alive.size()] if not alive.is_empty() else null


func _converse(who: Node3D, delta: float) -> void:
	circle = circle.filter(func(p: Variant) -> bool: return is_instance_valid(p) and p.pastime.kind == "chat")
	if circle.size() < 2:
		left = 0.0
		return
	if not circle.all(func(p: Node3D) -> bool: return p.pastime.there(p)):
		clip = ""
		return
	_next -= delta
	if _next > 0.0:
		return
	var lead: Node3D = circle[0]
	if lead == who:  # one of them keeps time for all
		_turn += 1 + (_roll(who, "turn%d" % _step, 5) / 4)
		_step += 1
		var secs := 3.0 + _roll(who, "say%d" % _step, 30) / 10.0
		for p: Node3D in circle:
			p.pastime._turn = _turn
			p.pastime._next = secs
			p.pastime._step = _step
		var says := speaker()
		says.pastime._speak(says, secs)
		for p: Node3D in circle:
			if p != says:
				p.pastime._hear(p, says)


func _speak(who: Node3D, secs: float) -> void:
	var moods: Dictionary = data().moods
	var clips: Array = []
	for m: Array in moods.talk:
		if m[0] == "" or Traits.of(who.traits, m[0]) >= float(m[1]):
			clips = m[2]
			break
	clip = clips[_roll(who, "tone%d" % _step, clips.size())]
	partner = circle[(circle.find(who) + 1 + _roll(who, "to%d" % _step, circle.size() - 1)) % circle.size()]
	if partner == who:
		partner = circle[(circle.find(who) + 1) % circle.size()]
	if who._rig:
		who._rig.say(secs * 0.85)
	who.small_talk(circle, _step, secs)


func _hear(who: Node3D, says: Node3D) -> void:
	var moods: Dictionary = data().moods
	partner = says
	clip = moods.listen[_roll(who, "ear%d" % _step, moods.listen.size())]
	if _roll(who, "answer%d" % _step, 100) < 34 and who._rig:
		var a: String = moods.answers[_roll(who, "which answer%d" % _step, moods.answers.size())]
		if a == "laugh" and Traits.of(who.traits, "humor") < 0.4:
			a = "agree_1"
		who._rig.gesture(a)


# ---------------------------------------------------------------- doing it

func _go_on(who: Node3D, delta: float) -> void:
	if not seated and not there(who):
		_held = _held + delta if who.global_position.distance_to(_held_at) < 0.15 else 0.0
		_held_at = who.global_position
		if _held > 3.0:  # something in the way that they won't get round
			_held = 0.0
			var short := Vector2(who.global_position.x - spot.x, who.global_position.z - spot.z).length()
			if short < (2.4 if kind == "chat" else 1.4) and not _entry.has("enter"):
				spot = who.global_position  # near enough: here, then
				_gate = Vector3.INF
			else:  # something else, then (for work: another place for it)
				_count += 1
				stop(who)
				return
	if kind == "chat":
		left -= delta
		if left <= 0.0:
			_finish(who)
		else:
			_converse(who, delta)
		return
	if seated:
		if _time < _until:
			return
		if _rising:
			_get_off(who, 0.0)
			stop(who)
			return
	if not there(who) and not seated:
		left -= delta * 0.25  # (somebody in the way for ever: give up in the end)
		if left < -30.0:
			stop(who)
		return
	left -= delta
	if left <= 0.0:
		_finish(who)
		return
	if (_entry.has("enter") or (_entry.get("seated", false) and _site)) and not seated:
		if who._rig == null or who._rig.body.Askew > 0.35:
			return  # still turning round
		_sit(who)
		return
	_next -= delta
	if _next <= 0.0:
		_another(who)


func _finish(who: Node3D) -> void:
	if seated and not _rising and who._rig:
		_rising = true
		_until = _time + who._rig.stand(_entry.get("leave", "stand_up"))
		return
	if kind == "browse" and is_instance_valid(place):  # they have seen something they like
		var gen: Node = who.get_tree().get_first_node_in_group("world_gen")
		if gen and gen.has_node("TradePosts"):
			gen.get_node("TradePosts").shopper(who, place.get_parent())
	stop(who)
	_rest = 2.0 + _roll(who, "after%d" % _count, 60) / 10.0


## The next thing in the list: something that goes on is held, something short is done once.
func _another(who: Node3D) -> void:
	var clips: Array = _entry.get("clips_there", _entry.clips) if place else _entry.clips
	if clips.is_empty():
		return
	_step += 1
	var c: String = clips[_step % clips.size()]
	var secs: Array = _entry.secs
	_next = float(secs[0]) * 0.6 + _roll(who, "bout%d" % _step, 100) / 100.0 * (float(secs[1]) - float(secs[0])) * 0.6
	if who._rig == null or who._rig.body.Loops(c):
		clip = c
	else:
		if not seated and at_work:
			clip = ""
		who._rig.gesture(c)
		_next = maxf(who._rig.body.Seconds(c) + 0.6, 2.0)
	if _entry.get("rounds", false) and who._stats.get("stroll", false) and _step % 2 == 0:
		_round(who)


func _sit(who: Node3D) -> void:
	seated = true
	_rising = false
	var enter: String = _entry.get("enter", "sit_down")
	clip = _entry.clips[_step % _entry.clips.size()]
	if not who._rig.body.Loops(clip):
		clip = _entry.clips[0]
	_until = _time + who._rig.sit(who, _seat, yaw, enter, clip)
	_next = 6.0 + _roll(who, "first%d" % _count, 60) / 10.0
	who.rotation.y = yaw


## Off the seat, onto their feet in front of it.
func _get_off(who: Node3D, hurry: float) -> void:
	seated = false
	_rising = false
	if who._rig == null or not who.is_inside_tree():
		return
	var ahead: float = maxf(who._rig.body.Travel(_entry.get("leave", "stand_up"), true).z, 0.35)
	var by := _ahead() * ahead
	who.global_position += by
	who._rig.body.Free()
	who._rig.body.Quit()
	who._rig.body.Shift(by)


func there(who: Node3D) -> bool:
	return kind != "" and (seated or Vector2(who.global_position.x - spot.x, who.global_position.z - spot.z).length() < ARRIVED)


## What the body does once they are there.
func pose(_who: Node3D) -> String:
	return clip
