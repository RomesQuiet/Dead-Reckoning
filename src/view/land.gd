extends Node
## People and the land they live on (ADR-013; rules src/sim/land.gd, words data/land.json), node Generated/Land. Three depths, by how
## near you are and what you had to do with it (developer, 2026-12-26):
##  - near you: who saw what happened is kept by name, it passes from mouth to mouth in their talk, they walk to the spots they are fond
##    of, keep off a place where somebody died, mourn there, remark on what they pass;
##  - on islands you have left: only that it happened and how far word of it has got (a share of the people, worked out from the days);
##  - what a stranger knows of the land is stored nowhere: it follows from who they are and where they live.
## And it wears off: what happened is struck from the books after some days, sooner if it had nothing to do with you.

const Land := preload("res://src/sim/land.gd")
const Data := preload("res://src/sim/data.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const KINDS := ["kill", "fight", "pirates", "ruin", "sunk", "theft"]
var thefts: RefCounted = preload("res://src/view/thefts.gd").new(self)  ## what you took, and who knows of it
const LASTS := {"kill": 16.0, "fight": 4.0, "pirates": 9.0, "ruin": 14.0, "sunk": 7.0}  ## days
const YOURS := 2.5  ## times as long if you did it, or it befell somebody you had to do with
const MOST := 14  ## per island

var gen: Node
var of := {}  ## island index -> [features]; only of islands near you
var happened := {}  ## island name -> [{event, who, x, z, minutes, you, knows: [ids], word}] (saved)
var _job: Array = []
var _wait := 0.0
var _count := 0
var _last_word := -100000
var told_to := {}  ## island name -> the day up to which its past has been told (saved)
var _outing_day := {}  ## person id -> the day of their last walk
var _day := -1


func _exit_tree() -> void:
	if not _job.is_empty():
		WorkerThreadPool.wait_for_task_completion(_job[0])


func _process(delta: float) -> void:
	if not _job.is_empty() and WorkerThreadPool.is_task_completed(_job[0]):
		WorkerThreadPool.wait_for_task_completion(_job[0])
		of[_job[1].island] = _job[1].out
		_past(_job[1].island)
		_job = []
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0 or gen == null or gen.world.is_empty() or gen.terrain == null or gen.terrain.terrain == null:
		return
	_wait = 1.5
	var me := get_tree().get_first_node_in_group("player") as Node3D
	if me == null:
		return
	_count += 1
	thefts.tick(me)
	_near(Vector2(me.global_position.x, me.global_position.z))
	var day: int = _now_day()
	if day != _day:
		_day = day
		forget(float(get_node("/root/World").clock.minutes))
	if me.get("_boat") == null:
		_remark(me)
		if _count % 3 == 0:
			_outings(me)


func _now_day() -> int:
	return get_node("/root/World").clock.day()


## The islands you are by get their land named; those left far behind let go of it (it can always be worked out again).
func _near(here: Vector2) -> void:
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		var far := here.distance_to(Vector2(isl.pos[0], isl.pos[1])) - float(isl.radius) * 1.25
		if far > 2500.0 and of.has(i):
			of.erase(i)
			_summarise(str(isl.name))
		elif far < 600.0 and not of.has(i) and _job.is_empty():
			var view: Node = gen.get_node_or_null("Places")
			if view == null or not view.of.has(i) or (view.of[i].is_empty() and _count % 8 != 0):
				continue  # (its landmarks are being worked out)
			var out := {"island": i}
			var places: Array = view.of[i]
			_job = [WorkerThreadPool.add_task(_make.bind(out, i, places, view.family_names(isl)), false, "the land's names"), out]
			_arrive(str(isl.name))
			return


func _make(out: Dictionary, i: int, places: Array, names: Array) -> void:
	out.out = Land.make(int(gen.world.seed), i, gen.world.islands[i], gen.terrain.terrain, gen.terrain._biomes[i], places, names)


## At once (tests).
func name_now(i: int) -> Array:
	if not of.has(i):
		var view: Node = gen.get_node("Places")
		if not view.of.has(i) or view.of[i].is_empty():
			view.of[i] = view.Places.make(int(gen.world.seed), i, gen.world.islands[i], gen.terrain.terrain, view.family_names(gen.world.islands[i]))
		var out := {}
		_make(out, i, view.of[i], view.family_names(gen.world.islands[i]))
		of[i] = out.out
	return of[i]


func features(npc: Node) -> Array:
	return of.get(gen.island_index(gen.island_of(npc)), [])


func _home(npc: Node) -> Vector2:
	var h: Variant = npc._stats.get("home")
	return Vector2(h[0], h[1]) if h is Array else Vector2(npc.global_position.x, npc.global_position.z)


func known(npc: Node) -> Array:
	return Land.known(features(npc), npc.id, _home(npc), npc.role, npc.traits)


func haunt(npc: Node) -> Dictionary:
	return Land.haunt(known(npc), npc.id, _home(npc), npc.role)


## "by the Crooked Oak", for directions ("" = nothing named near it).
func by(island: int, at: Vector3, far := 70.0) -> String:
	var f := Land.by(of.get(island, []), Vector2(at.x, at.z), far)
	return "" if f.is_empty() else tr("by %s") % _the(str(f.name))


static func _the(name: String) -> String:
	return name.replace("The ", "the ") if name.begins_with("The ") else name


# ---------------------------------------------------------------- what happened, and who knows

## Something worth remembering at a place. seers: those who were there for it.
func note(event: String, at: Vector3, who: String, by_you: bool, seers: Array) -> void:
	if not event in KINDS:
		return
	var isl: String = gen.island_near(at)
	if isl == "":
		return
	var now: float = get_node("/root/World").clock.minutes
	var all: Array = happened.get(isl, [])
	for e: Dictionary in all:
		if e.event == event and now - float(e.minutes) < 60.0 and Vector2(e.x - at.x, e.z - at.z).length() < 15.0:
			for n: Node in seers:
				if not n.id in e.knows:
					e.knows.append(n.id)
			return  # (the same brawl)
	var me := get_tree().get_first_node_in_group("player")
	var yours: bool = by_you or me != null and me.global_position.distance_to(at) < 60.0 or gen_met(who)
	all.append({"event": event, "who": who, "x": at.x, "z": at.z, "minutes": now, "you": yours, "mine": by_you, "knows": seers.map(func(n: Node) -> String: return str(n.id)), "word": 0.0})
	if all.size() > MOST:  # the least of it goes first
		all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _left(a, now) > _left(b, now))
		all.resize(MOST)
	happened[isl] = all


## Have you ever had to do with somebody of this name?
func gen_met(who: String) -> bool:
	return who != "" and get_node("/root/World").met_people.values().any(func(m: Variant) -> bool: return m is Dictionary and str(m.get("name", "")) == who)


## Days until it is forgotten.
static func _left(e: Dictionary, now: float) -> float:
	return float(LASTS.get(e.event, 5.0)) * (YOURS if e.you else 1.0) - (now - float(e.minutes)) / 1440.0


func forget(now: float) -> void:
	for isl: String in happened.keys():
		happened[isl] = happened[isl].filter(func(e: Dictionary) -> bool: return _left(e, now) > 0.0)
		if happened[isl].is_empty():
			happened.erase(isl)
	for id: String in _outing_day.keys():
		if int(_outing_day[id]) < _now_day() - 3:
			_outing_day.erase(id)


## You have left: names of those who know are let go, only how many of them there were stays.
func _summarise(isl: String) -> void:
	for e: Dictionary in happened.get(isl, []):
		e.word = maxf(float(e.word), clampf(0.04 * e.knows.size(), 0.0, 0.5))
		e.knows = e.knows.filter(func(id: String) -> bool: return gen_known(id))  # (people you have to do with keep theirs)


func gen_known(id: String) -> bool:
	var me := get_tree().get_first_node_in_group("player")
	return me != null and (id in me.crew or me.asks.has(id) or gen.pinned(id) or get_node("/root/World").met_people.has(id))


## Back after days: word has gone round meanwhile.
func _arrive(isl: String) -> void:
	var now: float = get_node("/root/World").clock.minutes
	for e: Dictionary in happened.get(isl, []):
		e.word = maxf(float(e.word), clampf((now - float(e.minutes)) / 1440.0 * 0.3, 0.0, 0.9))


## What went on here while nobody was looking (developer, 2026-12-26: "data the player doesn't know may be created for the close-up
## simulation. So there is story."). Told once, when you come: only days you were not there for, only what the books allow (the
## crews that really lie here, a town that is really poor or hungry, families that really live here), and it takes nothing from the
## books: those who died are not among the living counted now. From then on it is what happened: saved, and known to people.
func _past(i: int) -> void:
	var isl: Dictionary = gen.world.islands[i]
	var name := str(isl.name)
	var today := _now_day()
	var since := maxi(int(told_to.get(name, today - 10)), today - 10)
	told_to[name] = today
	if isl.get("towns", []).is_empty() or today <= since:
		return
	var town: Dictionary = isl.towns[0]
	var region: Dictionary = gen.ledger.get(isl.get("id", "gen_%d" % i), {})
	var poor := clampf(1.0 - float(region.get("wealth", 1000.0)) / 1500.0, 0.0, 1.0)
	var crews: Array = []
	if gen.order:
		crews = gen.order.Drawable(float(isl.pos[0]), float(isl.pos[1]), float(isl.radius) + 1500.0, float(get_node("/root/World").clock.minutes), 60, -1).filter(func(e: Dictionary) -> bool: return e.kind == "pirate" and int(e.island) == i and int(e.to) < 0)
	var guarded: bool = isl.get("sites", []).any(func(s: Dictionary) -> bool: return s.kind != "shipyard")
	var spots: Array = town.get("spots", [])
	var folk: Array = gen.world.get("people", []).filter(func(p: Dictionary) -> bool: return str(p.get("stats", p).get("island", "")) == name)
	var all: Array = happened.get(name, [])
	for day in range(since, today):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([int(gen.world.seed), name, day, "past"])
		var roll := rng.randf()
		var brutes: Array = crews.filter(func(e: Dictionary) -> bool: return e.nature in ["cruel", "conqueror", "greedy"])
		var kind := ""
		if not brutes.is_empty() and roll < (0.10 if guarded else 0.22):
			kind = "pirates"
		elif roll < 0.13 + 0.10 * poor:
			kind = "kill"
		elif roll < 0.38 + 0.22 * poor:
			kind = "fight"
		if kind == "" or all.size() >= MOST - 3:
			continue
		var at := Vector2(town.pos[0], town.pos[1])
		if not spots.is_empty() and rng.randf() < 0.75:
			var s: Array = spots[rng.randi() % spots.size()]
			at = Vector2(s[0], s[1])
		elif not of.get(i, []).is_empty():
			var f: Dictionary = of[i][rng.randi() % of[i].size()]
			if at.distance_to(Vector2(f.pos.x, f.pos.z)) < 700.0:
				at = Vector2(f.pos.x, f.pos.z)
		var e := {"event": kind, "who": "", "x": at.x, "z": at.y, "minutes": (day + rng.randf()) * 1440.0, "you": false, "knows": [], "word": clampf(0.35 + 0.12 * (today - day), 0.0, 0.9), "looked": true}
		if kind == "kill" and not folk.is_empty():
			var kin: Dictionary = folk[rng.randi() % folk.size()].get("stats", folk[0])  # one of a family that lives here still
			var first: Array = gen._config.first_names
			e.who = "%s %s" % [first[rng.randi() % first.size()], str(kin.get("name", "x Marlow")).get_slice(" ", 1)]
			if folk.any(func(p: Dictionary) -> bool: return str(p.get("stats", p).get("name", "")) == e.who):
				continue  # (that one is alive)
			e.kin = [str(kin.get("id", ""))] + (kin.get("family", []) as Array)
			e.knows = e.kin.duplicate()
			if not brutes.is_empty() and rng.randf() < 0.6:
				var c: Dictionary = brutes[rng.randi() % brutes.size()]
				e.by = str(c.name)
				e.crew = int(c.id)
		elif kind == "pirates":
			var c: Dictionary = brutes[rng.randi() % brutes.size()]
			e.who = str(c.name)
			e.crew = int(c.id)
			e.by = str(c.name)
		all.append(e)
	if not all.is_empty():
		happened[name] = all


func knows(npc: Node, e: Dictionary) -> bool:
	return npc.id in e.knows or posmod(hash([npc.id, e.minutes]), 100) < float(e.word) * 100.0


func told_of(npc: Node) -> Array:
	return happened.get(npc.island, []).filter(func(e: Dictionary) -> bool: return knows(npc, e))


## One tells the others in a talk: they know it from then on. Returns the words, or "" (nothing new to them).
func pass_on(says: Node, circle: Array) -> String:
	for e: Dictionary in told_of(says):
		var fresh := false
		for o: Variant in circle:
			if is_instance_valid(o) and o != says and not knows(o, e):
				e.knows.append(o.id)
				fresh = true
		if fresh:
			return words(e, "told", says)
	return ""


func words(e: Dictionary, pool: String, npc: Node) -> String:
	var list: Array = Land.cfg()[pool].get(e.event, [])
	if list.is_empty():  # (a theft: thefts.gd has the details)
		return tr("Things go missing here. Somebody helps themself.")
	var days := int((float(get_node("/root/World").clock.minutes) - float(e.minutes)) / 1440.0)
	var ago: Dictionary = Land.cfg().ago
	var when: String = ago.today if days <= 0 else (ago.yesterday if days == 1 else (str(ago.days).replace("{n}", str(days)) if days < 8 else ago.weeks))
	var at := Vector3(e.x, 0, e.z)
	var where := by(gen.island_index(npc.island), at)
	if where == "":
		where = gen.directions(npc.global_position, at)
	var out := str(list[posmod(hash([npc.id, e.minutes]), list.size())]).replace("{who}", str(e.who) if str(e.who) != "" else "somebody").replace("{ago}", when).replace("{where}", where)
	if e.event == "kill" and str(e.get("by", "")) != "":
		out += " " + tr("They say it was %s.") % e.by
	return out.left(1).to_upper() + out.substr(1)


## Nobody lingers where they know somebody was killed the last day or two (pastime.gd).
func shuns(npc: Node, at: Vector3) -> bool:
	for e: Dictionary in happened.get(npc.island, []):
		if e.event == "kill" and Vector2(e.x - at.x, e.z - at.z).length() < 7.0 and float(get_node("/root/World").clock.minutes) - float(e.minutes) < 2160.0 and knows(npc, e):
			return true
	return false


# ---------------------------------------------------------------- walks

## Now and then one of them walks to a spot they are fond of, or to where they lost somebody; a woodcutter to a tree that really
## stands there. Only people awake near you, and each at most once a day.
func _outings(me: Node3D) -> void:
	var hour: float = get_node("/root/World").clock.hour()
	if hour < 7.0 or hour > 20.5 or (gen.sky and gen.sky.rain_now > 0.3):
		return
	var day := _now_day()
	var out := 0
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.has_meta("outing"):
			_walk(n)
			out += 1
	if out >= 5:
		return
	var all: Array = get_tree().get_nodes_in_group("npc")
	for k in (12 if not all.is_empty() else 0):
		var n: Node3D = all[(_count * 5 + k * 7) % all.size()]
		if not n.is_physics_processing() or n.knocked_out or n.action != "idle" or not n._stats.get("stroll", false) or n.on_errand or n.following or n.has_meta("marching") or n.has_meta("shipwright") or n.aboard or not n.doing in ["work", "stroll"] or n.role in gen.KEEP_THEIR_POST \
				or int(_outing_day.get(n.id, -1)) == day or n.pastime.kind == "chat":
			continue
		var cuts: bool = n.role == "woodcutter" and n.doing == "work"
		_outing_day[n.id] = day
		if not cuts and posmod(hash([n.id, day, "outing"]), 100) >= 40:
			continue
		var f := {}
		for e: Dictionary in told_of(n):  # somebody of theirs died there
			if e.event == "kill" and n.family.any(func(id: Variant) -> bool: return str(id) in e.get("kin", [])):
				f = {"id": "mourn", "kind": "graves", "name": e.who, "pos": Vector3(e.x, n.global_position.y, e.z)}
		if f.is_empty() and cuts:
			for g: Dictionary in known(n):
				if g.kind == "tree" and _home(n).distance_to(Vector2(g.pos.x, g.pos.z)) < Land.HAUNT:
					f = g
		if f.is_empty() and not cuts:
			f = haunt(n)
		if f.is_empty():
			continue
		send(n, f, 55.0 + posmod(hash([n.id, day]), 50))
		return


func send(n: Node3D, f: Dictionary, minutes: float) -> void:
	n.set_meta("outing", {"id": f.id, "kind": f.kind, "name": f.name, "x": f.pos.x, "z": f.pos.z, "look": f.get("at", f.pos), "until": get_node("/root/World").clock.minutes + minutes, "there": false})
	n.pastime.stop(n)
	n._update_routine()


const DOES := {"tree": ["sit_ground_idle", "look_1", "think"], "graves": ["pray", "kneel", "tired_hunched"], "shrine": ["pray", "kneel", "look_2"], "chapel": ["pray", "look_1"], "bay": ["idle_foldarms", "look_3", "sit_ground_idle"],
	"river": ["squat", "look_1", "sit_ground_idle"], "lake": ["sit_ground_idle", "idle_foldarms", "think"], "": ["idle_foldarms", "look_1", "think", "look_3"]}


func _walk(n: Node3D) -> void:
	var o: Dictionary = n.get_meta("outing")
	if n.knocked_out or n.following or float(get_node("/root/World").clock.minutes) > float(o.until):
		n.remove_meta("outing")
		n.pastime.stop(n)
		n._update_routine()
		return
	if n.action == "idle" and not n.pastime.kind in ["haunt", "chat"] and Vector2(n.global_position.x - float(o.x), n.global_position.z - float(o.z)).length() < 3.2:
		var cuts: bool = n.role == "woodcutter" and o.kind == "tree"
		n.pastime.start(n, "haunt", {"clips": ["chop_tree"] if cuts else DOES.get(o.kind, DOES[""]), "held": "axe" if cuts else "", "weight": 1, "secs": [30, 60]}, null, 40.0)
		var look: Vector3 = o.look
		n.pastime.yaw = atan2(-(look.x - n.global_position.x), -(look.z - n.global_position.z)) if Vector2(look.x - n.global_position.x, look.z - n.global_position.z).length() > 0.5 else n.rotation.y
		if not o.there:
			o.there = true
			if not cuts and o.id != "mourn" and n.global_position.distance_to(get_tree().get_first_node_in_group("player").global_position) < 12.0:
				_say(n, Land.why(n.id, {"id": o.id, "kind": o.kind, "name": _the(str(o.name))}))


# ---------------------------------------------------------------- words in passing

func _say(n: Node3D, text: String) -> void:
	if text == "" or Time.get_ticks_msec() - _last_word < 16000 or n._bubble_left > 0.0:
		return
	_last_word = Time.get_ticks_msec()
	n.say_line(text.left(1).to_upper() + text.substr(1), 5.0, false)


## Somebody close to you passes a spot that means something to them, or walks with you past something they know.
func _remark(me: Node3D) -> void:
	if Time.get_ticks_msec() - _last_word < 16000:
		return
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.global_position.distance_squared_to(me.global_position) > 100.0 or not n.is_physics_processing() or n.knocked_out or not n.action in ["idle", "follow"] or n.pastime.kind == "chat" or not n.can_talk():
			continue
		if posmod(hash([n.id, _count / 6]), 100) > (55 if n.following else 14):
			continue
		var at := Vector2(n.global_position.x, n.global_position.z)
		for e: Dictionary in told_of(n):
			if at.distance_to(Vector2(e.x, e.z)) < 9.0:
				_say(n, words(e, "happened", n))
				return
		var f := Land.by(features(n), at, 45.0 if n.following else 16.0)
		if not f.is_empty() and not n.has_meta("said_" + str(f.id).validate_node_name()):
			n.set_meta("said_" + str(f.id).validate_node_name(), true)
			var pool: Array = Land.cfg().past.get(f.kind, Land.cfg().past[""])
			var fond := haunt(n)
			_say(n, Land.why(n.id, {"id": f.id, "kind": f.kind, "name": _the(str(f.name))}) if not fond.is_empty() and fond.id == f.id else str(pool[posmod(hash([n.id, f.id]), pool.size())]).replace("{place}", _the(str(f.name))))
			return


# ---------------------------------------------------------------- what they tell you

## A place they know and you have not found, the likes of which are worth a walk ({} = none).
func tip(npc: Node, me: Node) -> Dictionary:
	var some: Array = known(npc).filter(func(f: Dictionary) -> bool: return f.get("place", false) and not str(f.id).substr(1) in me.places and not _marked(me, f))
	return {} if some.is_empty() else some[posmod(hash([npc.id, _now_day()]), some.size())]


func onto_map(me: Node, f: Dictionary) -> void:
	if not _marked(me, f):
		me.found_places.append([str(f.name), float(f.pos.x), float(f.pos.z), str(f.id).substr(1) if f.get("place", false) else str(f.id), false])  # (heard of: you can't travel there yet)
		get_node("/root/Errands").known._touch()


static func _marked(me: Node, f: Dictionary) -> bool:
	return me.found_places.any(func(k: Array) -> bool: return k[0] == f.name and Vector2(k[1] - f.pos.x, k[2] - f.pos.z).length() < 60.0)


func overheard(me: Node, npc: Node) -> void:
	var said := pass_on(npc, npc.pastime.circle)
	if said == "":
		var f := tip(npc, me)
		if f.is_empty():
			return
		onto_map(me, f)
		var pool: Array = Land.cfg().overheard
		said = str(pool[posmod(hash([npc.id, f.id]), pool.size())]).replace("{place}", _the(str(f.name))).replace("{dir}", WorldGen.compass(Vector2(f.pos.x - npc.global_position.x, f.pos.z - npc.global_position.z)).capitalize())
		get_node("/root/SaveGame").say(tr("Overheard: %s is on your map.") % f.name)
	npc.say_line(said, 5.0, false)


## For the AI: true things about the land and what happened here (they may tell them, never invent others).
func ai_note(npc: Node) -> String:
	var here := Vector2(npc.global_position.x, npc.global_position.z)
	var some := known(npc)
	some.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return here.distance_to(Vector2(a.pos.x, a.pos.z)) < here.distance_to(Vector2(b.pos.x, b.pos.z)))
	var out := ""
	if not some.is_empty():
		out = " Places you know here: " + ", ".join(some.slice(0, 5).map(func(f: Dictionary) -> String: return "%s (a %s, %d m %s)" % [f.name, str(f.kind).replace("_", " "), int(here.distance_to(Vector2(f.pos.x, f.pos.z)) / 10.0) * 10, WorldGen.compass(Vector2(f.pos.x, f.pos.z) - here)])) + "."
	var fond := haunt(npc)
	if not fond.is_empty():
		out += " Your favourite is %s: \"%s\"" % [fond.name, Land.why(npc.id, fond)]
	for e: Dictionary in told_of(npc).slice(-2):
		out += " You know this happened: " + words(e, "told", npc)
	return out


# ---------------------------------------------------------------- saved

func save_state() -> Dictionary:
	return {"all": happened.duplicate(true), "told_to": told_to.duplicate(), "thefts": thefts.save_state()}


func load_state(d: Variant) -> void:
	happened = {}
	told_to = {}
	of.clear()
	thefts.load_state(d.get("thefts") if d is Dictionary else null)
	if d is Dictionary and d.get("told_to") is Dictionary:
		for k: Variant in d.told_to:
			if k is String and (d.told_to[k] is float or d.told_to[k] is int):
				told_to[k] = int(d.told_to[k])
	d = d.get("all") if d is Dictionary else null
	for isl: Variant in d if d is Dictionary else {}:
		if not isl is String or not d[isl] is Array:
			continue
		var list: Array = []
		for e: Variant in (d[isl] as Array).slice(0, MOST):
			if e is Dictionary and e.get("event") in KINDS and ["x", "z", "minutes"].all(func(k: String) -> bool: return e.get(k) is float or e.get(k) is int):
				var kept := {"by": str(e.get("by", "")).left(60), "looked": e.get("looked") == true, "mine": e.get("mine") == true}
				if e.get("crew") is float or e.get("crew") is int:
					kept.crew = int(e.crew)
				list.append({"event": e.event, "who": str(e.get("who", "")).left(40), "x": float(e.x), "z": float(e.z), "minutes": float(e.minutes), "you": e.get("you") == true, "word": clampf(float(e.word) if e.get("word") is float else 0.0, 0.0, 1.0),
					"knows": (e.knows as Array).filter(func(k: Variant) -> bool: return k is String).slice(0, 200) if e.get("knows") is Array else [], "kin": (e.kin as Array).filter(func(k: Variant) -> bool: return k is String).slice(0, 20) if e.get("kin") is Array else []}.merged(kept))
		if not list.is_empty():
			happened[isl] = list
