extends RefCounted
## People answer when you ask after somebody or some place (ADR-023, developer, 2026-12-31: "most people get always confused when we ask about
## locations (and people too)"). What was asked: src/sim/whereabouts.gd. Here is what THIS person can know of it (their town, their
## neighbours, their trade, whom they see right now: the information rule), the way there in words (src/sim/way_words.gd), a mark on your
## map, and the offer to walk with you. No AI is needed for any of it. Static.

const W := preload("res://src/sim/whereabouts.gd")
const Way := preload("res://src/sim/way_words.gd")
const Bargain := preload("res://src/sim/bargain.gd")
const Traits := preload("res://src/sim/traits.gd")
const Describe := preload("res://src/view/people/describe.gd")
const Talk := preload("res://src/view/talk.gd")
const Shop := preload("res://src/sim/shop.gd")
const MARKED := 3  ## places somebody told you of, kept on the map as flags at a time

static var _towns := {}  ## town key -> {net, houses, marks}, worked out when first asked about
static var _of: Dictionary = {}


static func _t(s: String) -> String:
	return str(TranslationServer.translate(s))


static func _gen(npc: Node) -> Node:
	return npc.get_tree().get_first_node_in_group("world_gen")


static func _me(npc: Node) -> Node3D:
	return npc.get_tree().get_first_node_in_group("player")


static func _errands(npc: Node) -> Node:
	return npc.get_node("/root/Errands")


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# ---------------------------------------------------------------- the answer

## {} = not a question about people or places. Else {ok, line, note, ...} like talk_acts.gd's.
static func answer(npc: Node3D, text: String) -> Dictionary:
	if _gen(npc) == null:
		return {}
	var yes := _yes(npc, text)
	if not yes.is_empty():
		return yes
	var q := W.ask(text)
	var again: Dictionary = npc.get_meta("which", {})
	if q.is_empty() and not again.is_empty():  # "Which Anna? Anna Reed, or Anna Tar?" - "Reed"
		var i := W.names_in(text, again.names)
		if i.size() == 1 and text.length() < 60:
			q = again.q.duplicate()
			q.what = str(again.names[i[0]]).to_lower()
	npc.remove_meta("which")
	if q.is_empty():
		return {}
	var out := _answer(npc, q, text)
	if out.is_empty():
		return {}
	if not out.has("ok"):
		out.ok = false
	out.line = Talk._upper_first(str(out.line))
	out.note = out.get("note", "The player asked about a person or a place and you told them what you know: \"%s\"" % out.line)
	return out


static func _say(npc: Node, kind: String, words := {}) -> String:
	var s := Talk.line(npc, kind)
	for k: String in words:
		s = s.replace("{%s}" % k, str(words[k])).replace("{%s}" % k.capitalize(), Talk._upper_first(str(words[k])))
	return s


static func _answer(npc: Node3D, q: Dictionary, text: String) -> Dictionary:
	var like: float = npc.memory.opinion_of("player")
	match str(q.kind):
		"who_you":
			var said := _say(npc, "ask_me", {"name": npc.real_name, "trade": _trade(npc.role, true), "town": _town_name(npc, _home(npc))})
			npc.talked()
			return {"line": said}
		"job_you":
			npc.talked()
			var kind := "job_" + str(npc.role)
			return {"line": Talk.line(npc, kind if Talk.lines().has(kind) else "job_other")}
		"live_you":
			if like <= -10.0 or not npc._stats.has("home"):
				return {"line": _say(npc, "ask_refuse" if npc._stats.has("home") else "ask_newcomer")}
			if q.get("what", "") != "":
				return {} if W.ask(text).get("kind") == "lead" else {"line": _say(npc, "ask_my_home", {"way": way(npc, _home(npc), true)})}
			return {"line": _say(npc, "ask_my_home", {"way": way(npc, _home(npc), true)})}
		"work_you":
			return {"line": _say(npc, "ask_my_work", {"way": way(npc, _work(npc), false)})}
		"here":
			return _here(npc)
		"islands":
			return _islands(npc)
		"are_you":
			if W.names_in(str(q.what), [npc.real_name]).size() == 1:
				npc.talked()
				return {"line": _say(npc, "ask_me_yes", {"name": npc.real_name})}
			npc.talked()
			var other := _person(npc, q, text, true)
			return {"line": _say(npc, "ask_me_no", {"me": npc.real_name}) + ((" " + other.line) if other.has("line") else "")}
		"who_that", "is_that":
			return _that_one(npc, q, text)
		"buy":
			return _sells(npc, str(q.what))
		"lead":
			return _lead(npc, q, text)
	# where / who / seen / looks
	var what := str(q.what)
	if not W.him(what) and not (W.place(what) == "" and W.role(what) == ""):
		var by_name := _known_name(npc, what)  # ("Cooper" may be a trade or a person: a whole name that lives here wins)
		if by_name.is_empty():
			return _place_words(npc, what, q)
	var spot := {} if W.him(what) else _named_place(npc, what)
	if not spot.is_empty():
		return _to(npc, spot, _say(npc, "ask_place", {"place": spot.name, "way": spot.way}))
	return _person(npc, q, text)


# ---------------------------------------------------------------- whom they mean

## Everybody of this island they could mean: [{id, name, role, home, work, family, node (or null), start, many}].
static func refs(npc: Node, what: String) -> Array:
	var gen := _gen(npc)
	var here: String = gen.island_of(npc)
	var all: Array = gen._people.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree() and (n.island == here or n.aboard and n.home_island == here) and n != npc)
	var hits := W.names_in(what, all.map(func(n: Node) -> String: return str(n.real_name)))
	var out: Array = hits.map(func(i: int) -> Dictionary: return ref(all[i]))
	var whole := what.split(" ", false).size() > 1
	if out.is_empty() or not whole and out.size() < 3:  # (one of the many who has no body just now)
		for r: Dictionary in gen.people_named(here, what, 4):
			if not out.any(func(o: Dictionary) -> bool: return o.id == r.id) and r.id != npc.id:
				out.append({"id": r.id, "name": r.name, "role": r.role, "home": Vector2(r.home[0], r.home[1]), "work": Vector2(r.work[0], r.work[1]), "family": r.family, "node": null, "start": int(r.start_work), "info": r})
	return out


static func ref(n: Node) -> Dictionary:
	return {"id": str(n.id), "name": str(n.real_name), "role": str(n.role), "home": _home(n), "work": _work(n), "family": n.family, "node": n, "start": _start(n)}


static func _home(n: Node) -> Vector2:
	var h: Variant = n._stats.get("home")
	for s: Dictionary in n._routine:  # (whoever moved house has it there)
		if s.get("doing", "") == "sleep" or s.get("doing", "") == "eat" and not h is Array:
			return Vector2(s.place[0], s.place[1])
	return Vector2(h[0], h[1]) if h is Array else _flat(n.global_position)


static func _work(n: Node) -> Vector2:
	for s: Dictionary in n._routine:
		if s.get("doing", "") == "work":
			return Vector2(s.place[0], s.place[1])
	return _home(n)


static func _start(n: Node) -> int:
	for s: Dictionary in n._routine:
		if s.get("doing", "") == "work":
			return int(s.from)
	return 8


static func _facts(npc: Node, r: Dictionary) -> Dictionary:
	var gen := _gen(npc)
	return {"id": r.id, "role": r.role, "home": r.home, "work": r.work, "family": r.family, "island": gen.island_of(npc), "town": _town_name(npc, r.home), "sociability": 0.5}


## How well this person knows that one (whereabouts.gd acquainted), and whether they see them now.
static func knows(npc: Node, r: Dictionary) -> String:
	var gen := _gen(npc)
	if r.node != null and sees(npc, r.node):
		return "sees" if _acquainted(npc, r) != "" else "stranger"
	return _acquainted(npc, r)


static func _acquainted(npc: Node, r: Dictionary) -> String:
	var s := _facts(npc, ref(npc))
	s.sociability = Traits.of(npc.traits, "sociability")
	s.memories = npc.memory.has_about("family", r.id) or not is_zero_approx(npc.memory.opinion_of(r.id)) or npc.id in _me(npc).crew and r.id in _me(npc).crew
	s.newcomer = not npc._stats.has("home") or npc.has_meta("pirate_of") or npc.has_meta("unit") or npc.has_meta("soldier_of")
	return W.acquainted(s, _facts(npc, r))


## Both awake, near enough, and nothing in between.
static func sees(npc: Node3D, who: Node3D) -> bool:
	return not who.aboard and who.is_visible_in_tree() and npc.global_position.distance_to(who.global_position) < 25.0 and npc.sees(who.global_position)


static func _known_name(npc: Node, what: String) -> Array:
	var all := refs(npc, what)
	return all.filter(func(r: Dictionary) -> bool: return str(r.name).to_lower() == what) if what.contains(" ") else []


static func _spoke_of(npc: Node, id: String) -> void:
	npc.set_meta("asked_of", [id, float(npc.get_node("/root/World").clock.minutes)])


## The one you two spoke of last, a moment ago.
static func spoken_of(npc: Node) -> Node3D:
	var last: Array = npc.get_meta("asked_of", [])
	return _node(npc, str(last[0])) if last.size() == 2 and float(npc.get_node("/root/World").clock.minutes) - float(last[1]) < 15.0 else null


## Whom "him" means: whoever they were asked about last, else the one you are after.
static func _him(npc: Node) -> Dictionary:
	var last := spoken_of(npc)
	if last:
		return ref(last)
	var sought: Array = _errands(npc).log.seek.sought()
	if sought.size() >= 1:
		var n := _node(npc, sought[0])
		if n and n != npc:
			return ref(n)
	return {}


static func _node(npc: Node, id: String) -> Node3D:
	return _errands(npc).QuestWorld._person(npc.get_tree(), id)


## The one meant: {ref}, or {line} when they have to ask back or know nobody.
static func pick(npc: Node, what: String, text: String) -> Dictionary:
	if W.him(what):
		var h := _him(npc)
		return {"ref": h} if not h.is_empty() else {"line": _t("Who? Give me a name.")}
	var all := refs(npc, what)
	if all.is_empty():
		var sort := by_looks(npc, what)
		return {"ref": sort, "sort": true} if not sort.is_empty() else {}
	if all.size() > 1:
		var sought: Array = _errands(npc).log.seek.sought()
		var mine := all.filter(func(r: Dictionary) -> bool: return r.id in sought)
		if mine.size() == 1:
			all = mine
	if all.size() > 1:  # only those this person has heard of
		var some := all.filter(func(r: Dictionary) -> bool: return knows(npc, r) != "")
		if not some.is_empty():
			all = some
	if all.size() == 1:
		return {"ref": all[0]}
	if all.size() > 3:
		return {"line": _say(npc, "ask_many", {"name": what.capitalize()})}
	npc.set_meta("which", {"names": all.map(func(r: Dictionary) -> String: return r.name), "q": W.ask(text) if not W.ask(text).is_empty() else {"kind": "where", "what": what}})
	return {"line": _say(npc, "ask_which", {"list": _t(", or ").join(all.map(func(r: Dictionary) -> String: return "%s (%s)" % [r.name, _trade(r.role)]))})}


## "A man with a red beard": somebody of the town they know who fits, best first. {} = nobody.
static func by_looks(npc: Node, said: String) -> Dictionary:
	var best := {}
	var most := 1
	var gen := _gen(npc)
	for n: Variant in gen._people:
		if not is_instance_valid(n) or n == npc or n.island != npc.island or n.dead or n.global_position.distance_to(npc.global_position) > 400.0:
			continue
		var fit := Describe.fits(Describe.of(n), said)
		if fit > most and knows(npc, ref(n)) != "":
			most = fit
			best = ref(n)
	return best


## Where they'd say that person is: {pos, name, exact r, how: "sees" | "home" | "now" | "far" | "unsure"}.
static func believed(npc: Node, r: Dictionary, level: String, at := "") -> Dictionary:
	var gen := _gen(npc)
	var hour: float = npc.get_node("/root/World").clock.hour()
	var works: bool = hour >= r.start and hour < r.start + 10.0 and not (hour >= 12.0 and hour < 13.0)
	var home_town := _town_name(npc, r.home)
	var out := {"pos": r.home, "r": 14.0, "how": "home", "door": true}
	if level == "sees":
		return {"pos": _flat(r.node.global_position), "r": 0.0, "how": "sees", "door": false}
	if home_town != _town_name(npc, _flat(npc.global_position)) and home_town != "":
		out = {"pos": r.home, "r": 20.0 if level in ["family", "close"] else 45.0, "how": "far", "door": level in ["family", "close"]}
		if level == "island":  # the town, no more
			var town: Dictionary = gen.town_at(Vector3(r.home.x, 0, r.home.y))
			if not town.is_empty():
				out = {"pos": Vector2(town.pos[0], town.pos[1]), "r": float(town.radius), "how": "far", "door": false}
		return out
	if level in ["island"]:
		var k := posmod(hash([npc.id, r.id, "vague"]), 628) / 100.0
		return {"pos": r.home + Vector2.from_angle(k) * 22.0, "r": 45.0, "how": "unsure", "door": false}
	if level == "town" and W.mistaken(str(npc.id), str(r.id), Traits.of(npc.traits, "patience")):  # sure of it, and it was the next street
		var k := posmod(hash([npc.id, r.id, "vague"]), 628) / 100.0
		return {"pos": r.home + Vector2.from_angle(k) * 40.0, "r": 45.0, "how": "unsure", "door": false}
	if at == "" and works and (r.work as Vector2).distance_to(r.home) > 12.0 and level in ["family", "close"] or at == "work":
		return {"pos": r.work, "r": 18.0, "how": "now", "door": false}
	return out


static func _person(npc: Node3D, q: Dictionary, text: String, quiet := false) -> Dictionary:
	var what := str(q.what)
	if W.names_in(what, [npc.real_name]).size() == 1 and refs(npc, what).filter(func(r: Dictionary) -> bool: return r.id in _errands(npc).log.seek.sought()).is_empty() and not W.him(what):
		npc.talked()
		return {} if quiet else {"line": _say(npc, "ask_me_yes", {"name": npc.real_name})}
	if npc.memory.opinion_of("player") <= -12.0:
		return {"line": _say(npc, "ask_refuse")}
	var p := pick(npc, what, text)
	if p.has("line"):
		return {"line": p.line}
	if p.is_empty():
		if not q.get("name", false):
			return {"line": _say(npc, "ask_seen_none")} if q.kind == "seen" else {}
		return {"line": _nobody(npc, what.capitalize())}
	var r: Dictionary = p.ref
	_spoke_of(npc, r.id)
	var level := knows(npc, r)
	if r.node != null and r.node.dead and level != "":
		return {"line": _say(npc, "ask_dead", {"name": r.name})}
	if r.node != null and r.node.aboard:
		return {"line": _say(npc, "ask_gone_to_sea", {"name": r.name})} if level != "" else {"line": _nobody(npc, r.name)}
	if level in ["", "stranger"]:
		return {"line": _nobody(npc, r.name)}
	var b := believed(npc, r, level, str(q.get("at", "")))
	var words := {"name": r.name, "town": _town_name(npc, r.home), "trade": _trade(r.role), "way": way(npc, b.pos, b.door), "home": way(npc, r.home, true)}
	match str(q.kind):
		"looks":
			if level == "island":
				return {"line": _say(npc, "ask_looks_no", {"name": r.name})}
			told(npc, r, b)
			return {"line": _say(npc, "ask_looks", {"name": r.name, "looks": looks_of(npc, r)}), "note": "You described %s to the player." % r.name}
		"who":
			var line := _say(npc, "ask_who_far" if b.how == "far" else "ask_who", words.merged({"trade": _trade(r.role, true), "way": words.home}, true))
			var bit := opinion(npc, r)
			told(npc, r, believed(npc, r, level, "home") if b.how != "sees" else b)
			if b.how == "sees":
				named(r.node)
				line = _say(npc, "ask_sees", words) + " " + words.trade.left(1).to_upper() + words.trade.substr(1) + "."
			return {"line": line + ((" " + bit) if bit != "" else "")}
		"seen":
			if p.get("sort", false):
				told(npc, r, b)
				return _to(npc, {"pos": b.pos, "name": r.name, "way": words.way}, _say(npc, "ask_seen_sort", words))
			told(npc, r, b)
			if b.how == "sees":
				named(r.node)
				return _to(npc, {"pos": b.pos, "name": r.name, "way": words.way}, _say(npc, "ask_seen_now", words))
			var crossed: bool = b.how == "now" and (r.work as Vector2).distance_to(_work(npc)) < 60.0 or (r.home as Vector2).distance_to(_home(npc)) < 35.0
			return _to(npc, {"pos": b.pos, "name": r.name, "way": words.way}, _say(npc, "ask_seen" if crossed else "ask_seen_not", words if crossed else words.merged({"way": words.home}, true)))
	told(npc, r, b)
	var kind := {"sees": "ask_sees", "home": "ask_home", "now": "ask_now", "far": "ask_far", "unsure": "ask_unsure"}[b.how] as String
	if b.how == "sees":
		named(r.node)
	if b.how == "now" and q.get("at", "") == "" and posmod(hash([npc.id, r.id]), 2) == 0:
		kind = "ask_both"
	return _to(npc, {"pos": b.pos, "name": r.name, "way": words.way}, _say(npc, kind, words))


## They don't know: who would.
static func _nobody(npc: Node, name: String) -> String:
	var gen := _gen(npc)
	var best: Node3D = null
	for n: Variant in gen._people:
		if is_instance_valid(n) and n != npc and n.role in ["trader", "official"] and n.island == npc.island and not n.dead and not n.aboard and _town_name(npc, _home(n)) == _town_name(npc, _flat(npc.global_position)):
			best = n
	if best == null:
		return _say(npc, "ask_unknown_alone", {"name": name})
	return _say(npc, "ask_unknown", {"name": name, "who": _t("%s, the %s (%s)") % [best.real_name, _t(str(best.role)), way(npc, _work(best), false)]})


static func opinion(npc: Node, r: Dictionary) -> String:
	if r.id in npc.family:
		return _say(npc, "ask_like_family", {"name": r.name})
	var like: float = npc.memory.opinion_of(r.id)
	return _say(npc, "ask_like_good" if like > 0.0 else "ask_like_bad", {"name": r.name}) if absf(like) >= 8.0 else ""


static func looks_of(npc: Node, r: Dictionary) -> String:
	if r.node != null:
		return Describe.words(r.node)
	var gen := _gen(npc)
	var stats: Dictionary = gen.WorldGen.background_stats(gen._config, r.info)
	return Describe.line(Describe.from(r.id, Describe.Looks.of_stats(stats, gen.culture_of(npc.island), gen.ways_of(npc.island)), r.name, str(stats.model).get_file().begins_with("Female")))


## You know now who that is: their name stands over their head.
static func named(n: Node) -> void:
	if n != null and n._stats.get("hidden_name", false) and not n.memory.has("introduced"):
		n.memory.remember("introduced", "player", 1.0)
		n._refresh_name()
		n._update_label()


## What they told you about somebody you are looking for: the search gets smaller; about anybody else: a flag on your map.
static func told(npc: Node, r: Dictionary, b: Dictionary) -> void:
	if not _errands(npc).log.seek.hear(r.id, b.pos, float(b.r), b.how, str(npc.display_name)) and b.how != "sees":
		flag(npc, r.name, b.pos)


# ---------------------------------------------------------------- the one over there

static func _that_one(npc: Node3D, q: Dictionary, text: String) -> Dictionary:
	var me := _me(npc)
	if q.kind == "is_that":  # "is this Hill Road?"
		var here := _is_here(npc, str(q.what))
		if not here.is_empty():
			return here
	var near: Array = npc.get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n != npc and not n.aboard and n.is_visible_in_tree() and n.global_position.distance_to(me.global_position) < 28.0 and npc.sees(n.global_position))
	var said := str(q.what) if q.kind == "who_that" else ""
	if Bargain.says(said, "\\b(he|his)\\b"):
		said = "that man"
	elif Bargain.says(said, "\\b(she|her)\\b"):
		said = "that woman"
	near = near.filter(func(n: Node3D) -> bool: return Describe.fits(Describe.of(n), said) >= 0)
	if near.is_empty():
		return {"line": _say(npc, "ask_that_nobody")}
	var cam := npc.get_viewport().get_camera_3d()
	var score := func(n: Node3D) -> float:
		var look: float = (-cam.global_basis.z).dot(cam.global_position.direction_to(n.global_position + Vector3.UP)) if cam else 0.0
		return (20.0 * look if look > 0.9 else 0.0) - n.global_position.distance_to(npc.global_position) * 0.4
	var them: Node3D = near[0]
	for n: Node3D in near:
		if score.call(n) > score.call(them):
			them = n
	npc.attention.look(them, 3.0)
	var r := ref(them)
	if _acquainted(npc, r) == "":
		return {"line": _say(npc, "ask_that_unknown")}
	_spoke_of(npc, r.id)
	named(them)
	told(npc, r, {"pos": _flat(them.global_position), "r": 0.0, "how": "sees"})
	if q.kind == "is_that":
		return {"line": _say(npc, "ask_is_that_yes" if W.names_in(str(q.what), [r.name]).size() == 1 else "ask_is_that_no", {"name": r.name})}
	var bit := opinion(npc, r)
	return {"line": _say(npc, "ask_that", {"name": r.name, "trade": _trade(r.role, true)}) + ((" " + bit) if bit != "" else "")}


# ---------------------------------------------------------------- places

## A street, a quarter, a town, a landmark or another island by its name, somewhere on this island: {pos, name, way}.
static func _named_place(npc: Node3D, what: String) -> Dictionary:
	var gen := _gen(npc)
	var isl := _isle(npc)
	var here := _flat(npc.global_position)
	var best := {}
	var far := INF
	for town: Dictionary in isl.get("towns", []):
		var c := Vector2(town.pos[0], town.pos[1])
		if _same(what, str(town.get("name", ""))):
			return {"pos": c, "name": town.name, "way": way(npc, c, false), "stop": 12.0}
		for prop: Dictionary in gen._streets.get(town.get("streets_key", ""), []):
			if _same(what, str(prop.street)):
				var p := Geometry2D.get_closest_point_to_segment(here, Vector2(prop.from[0], prop.from[1]), Vector2(prop.to[0], prop.to[1]))
				if p.distance_to(here) < far:
					far = p.distance_to(here)
					best = {"pos": p, "name": str(prop.street)}
		for d: Variant in town.get("districts", []):
			var name := str(d.get("name", "")) if d is Dictionary else str(d)
			if _same(what, name):
				var turn: float = float(town.districts[0].get("from", 0.0)) + TAU * (town.districts.find(d) + 0.5) / town.districts.size() if d is Dictionary else 0.0
				var p := c + Vector2.from_angle(turn) * float(town.radius) * 0.55 if d is Dictionary else c
				best = {"pos": p, "name": name}
	if not best.is_empty():
		best.way = way(npc, best.pos, false)
		return best
	var land := Talk._land(npc)
	if land:
		for f: Dictionary in land.known(npc):
			if _same(what, str(f.name)):
				return {"pos": Vector2(f.pos.x, f.pos.z), "name": land._the(str(f.name)), "way": way(npc, Vector2(f.pos.x, f.pos.z), false)}
	for o: Dictionary in gen.world.islands:
		if _same(what, str(o.name)) and o.name != isl.get("name", ""):
			var d := Vector2(o.pos[0], o.pos[1]) - Vector2(isl.pos[0], isl.pos[1])
			return {"pos": Vector2(o.pos[0], o.pos[1]), "name": o.name, "far": true, "way": _t("over the sea, %d km %s of here. You need a boat for that") % [maxi(int(round(d.length() / 1000.0)), 1), _t(W.side(d))]}
	return {}


## The same name, however they wrote it ("tanners row" for "Tanners' Row"); a street may be called by its first word alone.
static func _same(what: String, name: String) -> bool:
	var a := what.to_lower().replace("'", "").trim_prefix("the ").strip_edges()
	var b := name.to_lower().replace("'", "").trim_prefix("the ").strip_edges()
	if a == "" or b.length() < 3:
		return false
	return a == b or a.length() > 5 and W.off(a, b) <= (1 if b.length() < 10 else 2) or b.begins_with(a + " ") and a.length() > 3 and a.contains(" ")


static func _isle(npc: Node) -> Dictionary:
	var gen := _gen(npc)
	var i: int = gen.island_index(gen.island_of(npc))
	return gen.world.islands[i] if i >= 0 else {}


## A kind of place or a trade ("the smith", "a bed", "the market").
static func _place_words(npc: Node3D, what: String, q := {}) -> Dictionary:
	var id := W.place(what)
	if id == "":
		return _trade_words(npc, W.role(what), what)
	var here := _flat(npc.global_position)
	match id:
		"island":
			return _islands(npc)
		"sleep":
			var h := _to_let(npc)
			return {"line": _say(npc, "ask_sleep_none")} if h.is_empty() else _to(npc, h, _say(npc, "ask_sleep", {"way": h.way}))
		"healer":
			var t := _trader(npc, "bandage")
			return {"line": _say(npc, "ask_trade_none", {"trade": _t("doctor")})} if t.is_empty() else _to(npc, t, _say(npc, "ask_healer", t))
		"eat":
			return _sells(npc, "food")
		"trader":
			if npc.role == "trader":
				return {"line": Talk._t("You're looking at the trader. Ask me to trade.")}
			var t := _trader(npc, "")
			return {"line": _say(npc, "ask_trade_none", {"trade": _t("trader")})} if t.is_empty() else _to(npc, t, _say(npc, "ask_trade", t.merged({"trade": _t("trader")})))
		"boat":
			for b: Node3D in npc.get_tree().get_nodes_in_group("boat"):
				if not b.prize:
					var d := _flat(b.global_position)
					if d.distance_to(here) > 1500.0:
						return {"line": _t("Your boat? She isn't at this island, not that I've seen.")}
					var w := way(npc, d, false)
					flag(npc, _t("Your boat"), d)
					return {"line": _say(npc, "ask_boat", {"way": w})}
			return {"line": _t("Your boat? I've seen none that's yours.")}
	var spot := place(npc, id)
	if spot.is_empty() and id == "town":
		return {"line": _t("This is the only town on the island.")}
	if spot.is_empty():
		return {"line": _say(npc, "ask_place_none", {"place": W._re("^(the|a|an) ").sub(_place_name(id), "")})}
	return _to(npc, spot, _say(npc, "ask_place", {"place": spot.name, "way": spot.way}))


static func _place_name(id: String) -> String:
	return _t({"dock": "the dock", "shipyard": "the shipyard", "board": "the notice board", "law": "the Marines", "market": "the market", "square": "the square", "graves": "the graveyard", "chapel": "the chapel", "beach": "the beach", "water": "the river", "town": "the next town", "sight": "a sight worth seeing"}.get(id, id))


## {pos, name, way, stop} of the nearest such place on their island, or {}.
static func place(npc: Node3D, id: String) -> Dictionary:
	var gen := _gen(npc)
	var isl := _isle(npc)
	if isl.is_empty():
		return {}
	var here := _flat(npc.global_position)
	var spots: Array = []  # [pos, name]
	match id:
		"dock":
			for a: Variant in [isl.get("dock")] + isl.get("wharves", []):
				var p: Variant = a.get("pos", a.get("to")) if a is Dictionary else a
				if p is Array and p.size() >= 2:
					spots.append([Vector2(p[0], p[1]), _t("the dock")])
		"shipyard", "law":
			for s: Dictionary in isl.get("sites", []):
				if (s.kind == "shipyard") == (id == "shipyard"):
					spots.append([Vector2(s.pos[0], s.pos[1]), _place_name(id), float(s.get("radius", 20.0)) * 0.9])
		"board":
			for prop: Dictionary in boards(npc):
				spots.append([Vector2(prop.pos[0], prop.pos[1]), _t("the notice board")])
		"square", "market":
			for town: Dictionary in isl.get("towns", []):
				var c := Vector2(town.pos[0], town.pos[1])
				var stalls: Array = _town(npc, town).stalls
				if id == "square" and town.get("kind", "town") == "town" or id == "market" and not stalls.is_empty():
					spots.append([c if id == "square" else stalls[0], _place_name(id) if _t("the market") != "" else "", 9.0])
		"town":
			var mine: String = gen.town_at(npc.global_position).get("name", "")
			for town: Dictionary in isl.get("towns", []):
				if town.get("name", "") != mine and town.get("name", "") != "":
					spots.append([Vector2(town.pos[0], town.pos[1]), str(town.name), 14.0])
		"water":
			for l: Dictionary in isl.get("lakes", []):
				spots.append([Vector2(l.pos[0], l.pos[1]) + (here - Vector2(l.pos[0], l.pos[1])).normalized() * (float(l.r) + 3.0), _t("the lake")])
			for rv: Dictionary in isl.get("rivers", []):
				for k in range(0, rv.pts.size(), 3):
					spots.append([Vector2(rv.pts[k][0], rv.pts[k][1]), _t("the river")])
		"graves", "chapel", "beach":
			for n: Node in npc.get_tree().get_nodes_in_group("grave") if id == "graves" else []:
				spots.append([_flat(n.global_position), _t("the graves")])
			var land := Talk._land(npc)
			for f: Dictionary in land.known(npc) if land else []:
				if str(f.kind) in {"graves": ["graves"], "chapel": ["chapel", "shrine"], "beach": ["bay"]}[id]:
					spots.append([Vector2(f.pos.x, f.pos.z), land._the(str(f.name))])
			if id == "beach" and spots.is_empty() and isl.has("dock"):
				spots.append([Vector2(isl.dock[0], isl.dock[1]), _t("the shore by the dock")])
		"sight":
			var land := Talk._land(npc)
			var some: Array = land.known(npc).filter(func(f: Dictionary) -> bool: return here.distance_to(Vector2(f.pos.x, f.pos.z)) < 320.0 and here.distance_to(Vector2(f.pos.x, f.pos.z)) > 15.0) if land else []
			if not some.is_empty():
				var f: Dictionary = some[posmod(hash([npc.id, "sight"]), some.size())]
				spots.append([Vector2(f.pos.x, f.pos.z), land._the(str(f.name))])
	var best: Array = []
	for s: Array in spots:
		if best.is_empty() or here.distance_to(s[0]) < here.distance_to(best[0]):
			best = s
	return {} if best.is_empty() else {"pos": best[0], "name": best[1], "way": way(npc, best[0], false), "stop": best[2] if best.size() > 2 else 6.0}


static func boards(npc: Node) -> Array:
	var gen := _gen(npc)
	_errands(npc).QuestWorld.board_of(_me(npc), "")  # (it picks them out of the thousands of props)
	return _errands(npc).QuestWorld._boards.filter(func(p: Dictionary) -> bool: return p.get("island", "") == gen.island_of(npc))


## A house with a sign by its door: to rent or to buy.
static func _to_let(npc: Node3D) -> Dictionary:
	var gen := _gen(npc)
	var here := _flat(npc.global_position)
	var best := {}
	var far := 1500.0
	for town: Dictionary in _isle(npc).get("towns", []):
		for h: Dictionary in _town(npc, town).houses:
			if h.sale and here.distance_to(h.pos) < far and _me(npc).home != h.name:
				far = here.distance_to(h.pos)
				best = h
	return {} if best.is_empty() else {"pos": best.door, "name": _t("A house to rent"), "way": way(npc, best.door, true)}


## {pos, name, way, has} of a trader they know, one that has `item` if any does.
static func _trader(npc: Node3D, item: String) -> Dictionary:
	var gen := _gen(npc)
	var posts: Node = gen.get_node_or_null("TradePosts")
	var best := {}
	var score := INF
	for n: Variant in gen._people:
		if not is_instance_valid(n) or n.role != "trader" or n == npc or n.island != npc.island or n.dead or n.aboard:
			continue
		var d: float = _work(n).distance_to(_flat(npc.global_position))
		var has: bool = item == "" or posts != null and Shop.where(posts.of(n), item) != ""
		if d + (0.0 if has else 5000.0) < score:
			score = d + (0.0 if has else 5000.0)
			best = {"pos": _work(n), "name": n.real_name, "has": has, "id": n.id}
	if not best.is_empty():
		best.way = way(npc, best.pos, false)
	return best


static func _sells(npc: Node3D, what: String) -> Dictionary:
	if npc.role == "trader":
		return {}  # (their own wares: talk_acts.gd)
	var acts: GDScript = load("res://src/view/talk_acts.gd")
	var ware: Array = acts.ware_in(_errands(npc), what)
	var id := str(ware[0])
	var word := str(ware[1]) if id != "" else what
	if id == "" and W.place(what) in ["eat", "healer"]:
		id = "meal" if W.place(what) == "eat" else "bandage"
	if id == "":
		return {} if W.place(what) == "" and W.role(what) == "" else _place_words(npc, what)
	if id in ["fish", "meal"]:
		word = "food"
		id = "meal"
	var t := _trader(npc, id)
	if t.is_empty():
		return {"line": _say(npc, "ask_sells_none")}
	return _to(npc, t, _say(npc, "ask_sells" if t.has else "ask_sells_not", t.merged({"ware": word})))


## Somebody of a trade: a real one, or plainly that there is none.
static func _trade_words(npc: Node3D, role: String, _what: String) -> Dictionary:
	var gen := _gen(npc)
	if role == "smith":
		var t := _trader(npc, "")
		return {"line": _say(npc, "ask_trade_none", {"trade": _t("smith")})} if t.is_empty() else _to(npc, t, _say(npc, "ask_smith", t))
	if role == npc.role:
		return {"line": _say(npc, "ask_me", {"name": npc.real_name, "trade": _trade(role, true), "town": _town_name(npc, _home(npc))})}
	var best := {}
	var far := INF
	for n: Variant in gen._people:
		if is_instance_valid(n) and n.role == role and n != npc and n.island == npc.island and not n.dead and not n.aboard:
			var r := ref(n)
			var level := knows(npc, r)
			if level in ["", "stranger", "island"]:
				continue
			var d: float = (r.home as Vector2).distance_to(_flat(npc.global_position))
			if d < far:
				far = d
				best = r.merged({"level": level})
	if best.is_empty():
		if role == "official":
			var ruler: Dictionary = gen.ruler_of(gen.region_of(npc))
			return {"line": _say(npc, "ask_ruler", {"name": ruler.name}) if ruler.get("name", "") != "" else _say(npc, "ask_ruler_none")}
		return {"line": _say(npc, "ask_trade_none", {"trade": _trade(role)})}
	var b := believed(npc, best, best.level)
	_spoke_of(npc, best.id)
	told(npc, best, b)
	if b.how == "sees":
		named(best.node)
	return _to(npc, {"pos": b.pos, "name": best.name, "way": way(npc, b.pos, b.door)}, _say(npc, "ask_trade", {"name": best.name, "trade": _trade(role), "way": way(npc, b.pos, b.door)}), false)


static func _here(npc: Node3D) -> Dictionary:
	var gen := _gen(npc)
	var town: Dictionary = gen.town_at(npc.global_position)
	var street: String = gen.street_at(npc.global_position)
	if town.get("name", "") == "":
		var t := place(npc, "town")
		return {"line": _say(npc, "ask_here_wild", {"island": gen.island_of(npc), "town": t.name, "way": t.way})} if not t.is_empty() else {"line": _t("This is %s.") % gen.island_of(npc)}
	return {"line": _say(npc, "ask_here", {"town": town.name, "island": gen.island_of(npc), "street": (_t("We're standing on %s.") % street.get_slice(",", 0)) if street != "" else ""}).strip_edges()}


static func _is_here(npc: Node3D, what: String) -> Dictionary:
	var gen := _gen(npc)
	var spot := _named_place(npc, what)
	if spot.is_empty() and not _same(what, gen.island_of(npc)):
		return {}
	var street: String = gen.street_at(npc.global_position)
	var town: String = gen.town_at(npc.global_position).get("name", "")
	if _same(what, gen.island_of(npc)) or _same(what, town) or street != "" and Array(street.split(", ")).any(func(s: String) -> bool: return _same(what, s)):
		return {"line": _say(npc, "ask_here_yes")}
	return _to(npc, spot, _say(npc, "ask_here_no", {"here": street.get_slice(",", 0) if street != "" else (town if town != "" else gen.island_of(npc)), "way": "%s: %s." % [Talk._upper_first(str(spot.name)), spot.way]}))


static func _islands(npc: Node3D) -> Dictionary:
	var gen := _gen(npc)
	var isl := _isle(npc)
	var at := Vector2(isl.pos[0], isl.pos[1])
	var all: Array = gen.world.islands.filter(func(o: Dictionary) -> bool: return o.name != isl.name)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return at.distance_to(Vector2(a.pos[0], a.pos[1])) < at.distance_to(Vector2(b.pos[0], b.pos[1])))
	if all.is_empty():
		return {}
	var d := Vector2(all[0].pos[0], all[0].pos[1]) - at
	var more: Array = all.slice(1, 3).map(func(o: Dictionary) -> String: return "%s (%s)" % [o.name, _t(W.side(Vector2(o.pos[0], o.pos[1]) - at))])
	return {"line": _say(npc, "ask_islands", {"name": all[0].name, "km": maxi(int(round(d.length() / 1000.0)), 1), "side": _t(W.side(d)), "more": _t(" and ").join(more)})}


# ---------------------------------------------------------------- the way, in words

## A town as somebody who lives there has it in their head: its streets, doors, and what stands about.
static func _town(npc: Node, town: Dictionary) -> Dictionary:
	var gen := _gen(npc)
	if not is_same(_of, gen.world):
		_of = gen.world
		_towns.clear()
	var key := str(town.pos)
	if _towns.has(key):
		return _towns[key]
	var c := Vector2(town.pos[0], town.pos[1])
	var out := {"houses": [], "marks": [], "stalls": []}
	for p: Dictionary in gen.world.props:
		if not p.get("type", "") in ["house", "tower", "landmark", "board", "stall"] or not p.has("pos"):
			continue
		var at := Vector2(p.pos[0], p.pos[1])
		if at.distance_squared_to(c) > (float(town.radius) + 25.0) * (float(town.radius) + 25.0):
			continue
		match str(p.type):
			"house":
				var yaw := deg_to_rad(float(p.get("rot", 0.0)))
				out.houses.append({"pos": at, "door": at + Vector2(sin(yaw), cos(yaw)) * (float(p.size[2]) * 0.5 + 1.2), "street": str(p.get("street", "")), "name": str(p.name), "sale": p.get("for_sale", false)})
			"tower":
				if str(p.name).begins_with("GenWell"):
					out.marks.append({"pos": at, "name": "the fountain" if int(p.get("houses", 0)) >= 20 else "the well"})
				elif float(p.get("height", 0.0)) > 5.0:
					out.marks.append({"pos": at, "name": "the tower"})
			"landmark":
				out.marks.append({"pos": at, "name": "the monument"})
			"board":
				out.marks.append({"pos": at, "name": "the notice board"})
			"stall":
				out.stalls.append(at)
				out.marks.append({"pos": at, "name": "the market stalls"})
	out.net = Way.net(gen._streets.get(town.get("streets_key", ""), []).map(func(p: Dictionary) -> Dictionary: return {"street": str(p.street), "a": Vector2(p.from[0], p.from[1]), "b": Vector2(p.to[0], p.to[1])}),
		{"pos": c, "r": float(town.get("square_r", 14.0))} if town.get("kind", "town") == "town" else {})
	_towns[key] = out
	return out


## The way there from where they stand: by the streets if there are any, else the side, how far, and what stands by it.
static func way(npc: Node3D, to: Vector2, door: bool) -> String:
	return way_from(npc, _flat(npc.global_position), to, door)


static func way_from(npc: Node, here: Vector2, to: Vector2, door: bool) -> String:
	var gen := _gen(npc)
	var d := to - here
	if d.length() < 7.0:
		return _t("right here")
	var town: Dictionary = gen.town_at(Vector3(to.x, 0, to.y))
	var mine: Dictionary = gen.town_at(Vector3(here.x, 0, here.y))
	var far := _t("%s, about %d metres") % [_t(W.side(d)), W.about(d.length())]
	if d.length() < 22.0:
		return _t("just %s, %d steps") % [_t(W.side(d)), maxi(int(d.length() * 1.3), 5)]
	if town.is_empty():
		var by: String = gen.get_node("Land").by(gen.island_index(gen.island_near(Vector3(to.x, 0, to.y))), Vector3(to.x, 0, to.y)) if gen.has_node("Land") else ""
		return far + (", " + by if by != "" else "")
	var t := _town(npc, town)
	var house := _house_by(t.houses, to) if door else -1
	if town == mine:
		var w := Way.words(t.net, t.houses, t.marks, here, to, house)
		return w if w != "" else _street_or(gen, far, to)
	var gate := here + (Vector2(town.pos[0], town.pos[1]) - here) * maxf(1.0 - float(town.radius) / maxf(here.distance_to(Vector2(town.pos[0], town.pos[1])), 1.0), 0.0)
	var star: AStar2D = t.net.star
	if star.get_point_count() > 0:
		gate = star.get_point_position(star.get_closest_point(gate))
	var inside := Way.words(t.net, t.houses, t.marks, gate, to, house)
	return far + ", " + _t("in %s") % town.get("name", "?") + (". " + _t("There: %s") % inside if inside != "" and door else "")


static func _street_or(gen: Node, far: String, to: Vector2) -> String:
	var street: String = gen.street_at(Vector3(to.x, 0, to.y)).get_slice(",", 0)
	return far + ((", " + _t("on %s") % street) if street != "" else "")


static func _house_by(houses: Array, to: Vector2) -> int:
	var best := -1
	var near := 9.0
	for i in houses.size():
		var d: float = (houses[i].door as Vector2).distance_to(to)
		if d < near:
			near = d
			best = i
	return best


static func _town_name(npc: Node, at: Vector2) -> String:
	return str(_gen(npc).town_at(Vector3(at.x, 0, at.y)).get("name", ""))


static func _trade(role: String, whole := false) -> String:
	var word := _t({"mentor": "fisher", "brute": "trouble-maker", "thug": "trouble-maker", "official": "official", "soldier": "Marine", "": "islander"}.get(role, role))
	if not whole:
		return word
	return Talk._upper_first((_t("an %s") if word[0].to_lower() in ["a", "e", "i", "o", "u"] else _t("a %s")) % word)


# ---------------------------------------------------------------- on your map, and by the hand

## The answer to where something is: they point, it is on your map, and they may offer to come along.
static func _to(npc: Node3D, spot: Dictionary, line: String, mark := true) -> Dictionary:
	var here := _flat(npc.global_position)
	if npc._rig and not npc.pastime.seated and here.distance_to(spot.pos) > 7.0:
		npc._rig.gesture("interact")  # (an arm out, that way)
	if not spot.get("far", false) and mark and not _errands(npc).log.seek.about(str(spot.name)):
		flag(npc, Talk._upper_first(str(spot.name)), spot.pos)
	if not spot.get("far", false) and here.distance_to(spot.pos) > 25.0 and willing(npc, here.distance_to(spot.pos)) and not npc.has_meta("leads"):
		npc.set_meta("offers", {"pos": spot.pos, "name": spot.name, "stop": float(spot.get("stop", 4.0)), "until": float(npc.get_node("/root/World").clock.minutes) + 30.0})
		line += " " + _say(npc, "ask_offer")
	return {"line": line}


static func willing(npc: Node, d: float) -> bool:
	var like: float = npc.memory.opinion_of("player")
	return like >= -8.0 and not npc.role in ["soldier", "trader"] and npc.doing != "sleep" and like / 60.0 + 0.5 * Traits.of(npc.traits, "kindness") + 0.25 * Traits.of(npc.traits, "sociability") - d / 1200.0 >= (0.6 if npc.pastime.seated else 0.28)


## "Yes, please" to "Shall I take you?".
static func _yes(npc: Node3D, text: String) -> Dictionary:
	var o: Dictionary = npc.get_meta("offers", {})
	if o.is_empty():
		return {}
	var said := Bargain.read(text)
	if float(o.until) < float(npc.get_node("/root/World").clock.minutes) or said.drop:
		npc.remove_meta("offers")
		return {} if not said.drop else {"ok": false, "line": _t("As you like."), "note": ""}
	if not (said.yes or Bargain.says(text, "\\b(yes|please|lead (on|the way)|show me|take me( there)?|after you|come( with me)?|go ahead)\\b")) or not (W.ask(text).is_empty() or points_back(text)) or text.length() > 60:
		return {}
	return go(npc)


## They walk ahead of you to what they offered.
static func go(npc: Node3D) -> Dictionary:
	var o: Dictionary = npc.get_meta("offers", {})
	npc.remove_meta("offers")
	if o.is_empty():
		return {}
	return load("res://src/view/talk_acts.gd").walk(npc, o)


static func _lead(npc: Node3D, q: Dictionary, text: String) -> Dictionary:
	var acts: GDScript = load("res://src/view/talk_acts.gd")
	if npc.id in _me(npc).crew and not W.him(str(q.what)) and W.place(str(q.what)) == "boat":
		return {}
	var r: Dictionary = acts.lead(npc, "", text)
	return r


## What they'd take you to for these words: {pos, name, stop, home} or {} (talk_acts.lead).
static func target(npc: Node3D, text: String) -> Dictionary:
	var q := W.ask(text)
	var what := str(q.what) if not q.is_empty() and q.get("what", "") != "" else W.thing(W._re("^(please |now |just )*(go|walk|run|sail|come|head|get|move|stand|wait|sit|stay)( (over|back|down|up|out|away))?( (to|at|by|near|beside|in front of))? ").sub(W.plain(text), ""))
	if Bargain.says(text, "\\b(your|you) (house|home|place|live|bed|door)\\b|\\bwhere you (live|sleep)\\b"):
		return {"pos": _home(npc), "name": _t("my door"), "home": true}
	var id := "" if W.him(what) else W.place(what)
	if id != "" and _known_name(npc, what).is_empty():
		match id:
			"sleep":
				return _to_let(npc)
			"trader", "eat", "healer":
				return _trader(npc, {"eat": "meal", "healer": "bandage"}.get(id, ""))
			"boat":
				for b: Node3D in npc.get_tree().get_nodes_in_group("boat"):
					if not b.prize and b.global_position.distance_to(npc.global_position) < 1500.0:
						return {"pos": _flat(b.global_position), "name": _t("your boat"), "stop": 12.0}
				return {}
		return place(npc, id)
	var spot := {} if W.him(what) else _named_place(npc, what)
	if not spot.is_empty():
		return {} if spot.get("far", false) else spot
	var role := W.role(what)
	if role == "smith":
		return _trader(npc, "")
	if role != "":
		var a := _trade_words(npc, role, what)
		var n := spoken_of(npc) if a.has("line") else null
		return {"pos": believed(npc, ref(n), knows(npc, ref(n))).pos, "name": n.real_name} if n and n.role == role else {}
	var p := pick(npc, what, text)
	if not p.has("ref"):
		return p
	var level := knows(npc, p.ref)
	if level in ["", "stranger"] or p.ref.node != null and (p.ref.node.dead or p.ref.node.aboard):
		return {"line": _nobody(npc, p.ref.name)}
	var b := believed(npc, p.ref, level)
	told(npc, p.ref, b)
	return {"pos": b.pos, "name": p.ref.name, "stop": 3.0}


## A flag on your map where somebody told you to go: named, the last few of them, gone once you are there.
static func flag(npc: Node, name: String, at: Vector2) -> void:
	npc.set_meta("told_place", {"pos": at, "name": name, "stop": 4.0, "until": float(npc.get_node("/root/World").clock.minutes) + 30.0})  # ("take me there")
	var me := _me(npc)
	var old: Array = me.told_marks
	for k in range(me.marks.size() - 1, -1, -1):
		if me.marks[k].size() == 3 and me.marks[k][2] == name.left(24):
			_unflag(me, k)
	while old.size() >= MARKED:
		for k in range(me.marks.size() - 1, -1, -1):
			if me.marks[k].size() == 3 and me.marks[k][2] == old[0]:
				_unflag(me, k)
				break
		if old.size() >= MARKED:
			old.pop_front()
	var was: int = me.waypoint
	var keep: bool = was >= 0 and was < me.marks.size() and not (me.marks[was].size() == 3 and me.marks[was][2] in old)
	if me.marks.size() >= me.MAX_MARKS:
		return
	me.marks.append([at.x, at.y, name.left(24)])
	old.append(name.left(24))
	if not keep:  # (a course you set yourself stays your course)
		me.waypoint = me.marks.size() - 1


static func _unflag(me: Node, k: int) -> void:
	me.told_marks.erase(me.marks[k][2])
	me.remove_mark(k)


## Once a second: a place somebody told you of, reached, needs no flag any more.
static func tick(me: Node3D) -> void:
	for k in range(me.marks.size() - 1, -1, -1):
		if me.marks[k].size() == 3 and me.marks[k][2] in me.told_marks and Vector2(me.marks[k][0] - me.global_position.x, me.marks[k][1] - me.global_position.z).length() < 9.0:
			_unflag(me, k)


## "Take me there", "yes, show me": no new place in it, the one they just spoke of.
static func points_back(text: String) -> bool:
	var q := W.ask(text)
	if q.is_empty() or str(q.get("what", "")) == "":
		return load("res://src/view/talk_acts.gd").place_in(text) in ["", "sight"]
	return Bargain.says(str(q.what), "^(there|it|that|that one|that place|this place|the place)$")
