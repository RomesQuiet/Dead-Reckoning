extends RefCounted
## The story generator (2026-12-30, developer: "like the building generator, there should be a quest generator... long, dynamic,
## created just because something happened in the world"). Pure; words in data/stories.json; src/view/stories.gd plays it.
##
## A story grows out of one real event (the spark). begin() casts it with people who really live there and decides the TRUTH: who
## did it (a neighbour, the giver, a captain with an old score, the missing one, you) and why (their purse, their nerve, whom they
## envy). The clues are read off the one who did it, and each must be wrong of somebody else you could suspect: so it can be worked
## out, and you can be wrong. next() tells it scene by scene: which one comes depends on what you did (flags), who is still alive,
## and what was told already. Same world, same event, same choices = the same story.
##
## facts = {giver: person, folk: [person], abroad: [island, [person]], crew: {id, name, captain} or {}, kin?: person, words: {..}}
## person = {id, name, role, island, woman, traits, coins, street, likes (of the giver), owes, keep (must not be sent away)}

const Data := preload("res://src/sim/data.gd")
const FEW := 6  ## fewer neighbours than this: everybody would know
const FAR := 2  ## voyages asked of you before the end
const CLUES := 4
const PAYER := ["payer_first", "night_note", "wild_find", "bolt", "sunk_box", "lamp", "landing", "cache", "abroad_contact", "ambush_paid", "empty_house", "free_witness", "walk_home", "any_clue", "confront_payer"]  ## what the story behind the stories is told with

static var _book := {}


static func book() -> Dictionary:
	if _book.is_empty():
		_book = Data.load_json("res://data/stories.json")
	return _book


static func roll(seed: int, what: Variant, n: int) -> int:
	return posmod(hash([seed, what]), maxi(n, 1))


static func pick(seed: int, what: Variant, list: Array) -> Variant:
	return list[roll(seed, what, list.size())]


## Weighted: [[thing, weight], ...] -> thing.
static func draw(seed: int, what: Variant, list: Array) -> Variant:
	var sum := 0.0
	for e: Array in list:
		sum += float(e[1])
	var at := float(roll(seed, what, 100000)) / 100000.0 * sum
	for e: Array in list:
		at -= float(e[1])
		if at < 0.0:
			return e[0]
	return list[-1][0] if not list.is_empty() else null


# ---------------------------------------------------------------- casting

static func begin(spark: String, facts: Dictionary, seed: int) -> Dictionary:
	var b := book()
	var sp: Dictionary = b.sparks[spark]
	var giver: Dictionary = facts.giver
	var free: Array = facts.folk.filter(func(p: Dictionary) -> bool: return p.id != giver.id)
	if free.size() < FEW:
		return {}
	var crew: Dictionary = facts.get("crew", {})
	var truths: Array = []
	for t: String in sp.truths:
		if t in ["captain", "payer"] and crew.is_empty() or t == "kin" and not facts.has("kin"):
			continue
		var w := float(sp.truths[t])
		if t == "giver":
			w *= 0.6 if _t(giver, "honesty") > 0.6 else 1.6
		truths.append([t, w])
	if truths.is_empty():
		return {}
	var truth: String = draw(seed, "truth", truths)
	var may: Array = free.filter(func(p: Dictionary) -> bool: return not p.get("keep", false) and p.id != facts.get("debtor", {}).get("id", ""))
	if may.size() < 3:
		return {}
	var cast := {"giver": giver}
	var motive := truth
	if truth == "hand":
		var able: Array = []
		for p: Dictionary in may:
			var why := motives_of(p, spark, not crew.is_empty())
			var best := 0.0
			for m: Array in why:
				best = maxf(best, m[1])
			if best > 0.0:
				able.append([p, best])
		if able.is_empty():
			return {}
		cast.culprit = draw(seed, "culprit", able)
		motive = draw(seed, "motive", motives_of(cast.culprit, spark, not crew.is_empty()))
	elif truth in ["captain", "payer"]:
		cast.culprit = {"id": "crew:%d" % int(crew.id), "name": str(crew.captain), "role": "captain", "island": ""}
	elif truth == "kin":
		cast.culprit = facts.kin
	elif truth == "giver":
		cast.culprit = giver
	var taken: Array = [giver.id, cast.get("culprit", {}).get("id", ""), facts.get("debtor", {}).get("id", "")]
	for role: String in ["herring", "other", "third"] if truth != "hand" else ["herring", "other"]:
		var p := _somebody(may, taken, seed, role, cast)
		if p.is_empty():
			return {}
		cast[role] = p
		taken.append(p.id)
	var suspects: Array = [cast.herring.id, cast.other.id, cast.third.id if cast.has("third") else cast.culprit.id]
	suspects.sort_custom(func(x: String, y: String) -> bool: return hash([seed, x]) < hash([seed, y]))
	for role: String in ["witness", "ally", "stranger"]:
		var p := _somebody(free, taken, seed, role, cast)
		if p.is_empty():
			p = cast.witness if cast.has("witness") else cast.herring
		cast[role] = p
		taken.append(p.id)
	var guard: Array = free.filter(func(p: Dictionary) -> bool: return p.role == "soldier" and not p.id in taken)
	if not guard.is_empty():
		cast.law = guard[roll(seed, "law", guard.size())]
	if facts.has("debtor"):
		cast.debtor = facts.debtor
	if facts.has("kin"):
		cast.kin = facts.kin
	var there: Array = facts.abroad[1].filter(func(p: Dictionary) -> bool: return p.id != cast.get("kin", {}).get("id", ""))
	if there.is_empty():
		return {}
	cast.contact = draw(seed, "contact", there.map(func(p: Dictionary) -> Array: return [p, 8.0 if p.get("knew", "") != "" else 1.0]))  # (somebody you know from before, if there is one)
	var s := {"seed": seed, "spark": spark, "truth": truth, "motive": motive, "cast": cast, "suspects": suspects, "crew": crew, "flags": [], "used": [], "log": [], "known": [], "got": 0,
		"act": 1, "n": 0, "far": 0, "then": "", "scene": {}, "over": false, "middle": 5 + roll(seed, "length", 3),
		"v": {"home": str(giver.island), "abroad": str(facts.abroad[0])}}
	s.v.merge(facts.get("words", {}), true)
	s.v.theirs = str(s.v.get("thing", "")).replace("my ", "their ")
	if not crew.is_empty():
		s.v.merge({"crew": str(crew.name), "captain": str(crew.captain)}, true)
	if s.v.has("good"):
		s.v.Good = str(s.v.good).capitalize()
	for role: String in cast:
		s.v[role] = str(cast[role].name)
	var full: Array = []  # (first names once somebody has been named: nobody talks in full names)
	for role: String in cast:
		if str(cast[role].name).contains(" ") and not cast[role].name in full:
			full.append(str(cast[role].name))
	s.v._people = full.filter(func(a: String) -> bool: return full.filter(func(o: String) -> bool: return o.get_slice(" ", 0) == a.get_slice(" ", 0)).size() == 1)
	for k: String in ["event", "did", "doing", "loss"]:
		if sp.has(k):
			s.v[k] = _put(str(sp[k]), s.v)
	var why: Dictionary = b.motives[motive]
	s.v.why = _put(str(why.why), s.v)
	s.v.plea = fill(str(pick(seed, "plea", why.plea)), s.v)
	s.clues = clues_for(s)
	if s.clues.size() < 3:
		return {}
	s.title = fill(str(pick(seed, "title", sp.title)), s.v)
	s.hail = fill(str(pick(seed, "hail", sp.hail)), s.v)
	s.open = fill(str(pick(seed, "open", sp.open)), s.v)
	s.met = {}  # role -> how you know them from an earlier story
	for role: String in ["witness", "ally", "stranger", "contact", "herring"]:
		if cast[role].get("knew", "") != "":
			s.met[role] = cast[role].knew
	s.v.guards = ("the men of %s" % s.v.crew) if not crew.is_empty() else "hired fists"
	s.v.from = _put(str(b["from"]["start"]), s.v)
	s.reward = 6000 if spark == "payer" else 2400 if not crew.is_empty() else 1700
	return s


static func _t(p: Dictionary, trait_: String) -> float:
	return float(p.get("traits", {}).get(trait_, 0.5))


## Somebody not yet in it: suspects are people the giver might really think of, allies are kind, witnesses are up late.
static func _somebody(folk: Array, taken: Array, seed: int, role: String, cast: Dictionary) -> Dictionary:
	var list: Array = []
	for p: Dictionary in folk:
		if p.id in taken:
			continue
		var w := 1.0
		match role:
			"herring":
				w += maxf(-float(p.get("likes", 0.0)), 0.0) * 0.2 + _t(p, "aggression") * 2.0 + (1.0 - _t(p, "honesty")) * 2.0
			"other":
				w += _t(p, "greed") + (1.5 if p.role != cast.herring.role else 0.0)
			"ally":
				w += _t(p, "kindness") * 3.0 + maxf(float(p.get("likes", 0.0)), 0.0) * 0.1
			"stranger":
				w += (1.0 - _t(p, "bravery")) * 2.0
		if p.get("knew", "") != "":
			w *= 4.0  # (you meet people again)
		list.append([p, w])
	return draw(seed, role, list) if not list.is_empty() else {}


## Why this person could have done such a thing: [[motive, weight]], out of who they are and what they own.
static func motives_of(p: Dictionary, spark: String, crew: bool) -> Array:
	var out: Array = []
	for m: String in book().motives:
		var d: Dictionary = book().motives[m]
		if not d.has("fits") or not spark in d.fits or d.get("crew", false) and not crew:
			continue
		var w := 0.0
		match m:
			"cut":
				w = 6.0 if p.role == "soldier" else 0.0
			"debt", "borrow":
				w = 4.0 if float(p.get("owes", 0.0)) >= 1.0 else (1.5 if float(p.get("coins", 500.0)) < 250.0 else 0.3)
			"hunger":
				w = 3.0 if float(p.get("coins", 500.0)) < 120.0 else 0.0
			"fear":
				w = maxf(0.6 - _t(p, "bravery"), 0.0) * 8.0
			"itch":
				w = maxf(0.8 - _t(p, "honesty"), 0.0) * 4.0
			"believed":
				w = maxf(_t(p, "kindness") - 0.3, 0.0) * 4.0 + maxf(_t(p, "loyalty") - 0.5, 0.0) * 2.0
			"envy":
				w = maxf(-float(p.get("likes", 0.0)), 0.0) * 0.25 + maxf(_t(p, "pride") - 0.5, 0.0) * 4.0
			"love":
				w = maxf(_t(p, "loyalty") - 0.5, 0.0) * 3.0
			"greed":
				w = maxf(_t(p, "greed") - 0.45, 0.0) * 7.0
			"pity", "peace":
				w = maxf(_t(p, "kindness") - 0.4, 0.0) * 6.0
			"quarrel":
				w = maxf(_t(p, "aggression") - 0.35, 0.0) * 6.0
			"accident", "lonely", "mistaken":
				w = 1.0
			"laughed":
				w = maxf(_t(p, "pride") - 0.3, 0.0) * 3.0 + _t(p, "aggression")
			"silence":
				w = 0.4 + maxf(_t(p, "pride") - 0.5, 0.0) * 2.0
			"knew":
				w = maxf(0.75 - _t(p, "honesty"), 0.0) * 4.0
		if p.role == "soldier" and m != "cut":
			w *= 0.3
		if w > 0.0:
			out.append([m, w])
	return out


# ---------------------------------------------------------------- clues

## What can be read off a person: [[clue id, word for {x}]].
static func marks(p: Dictionary) -> Array:
	var out: Array = [["woman" if p.get("woman", false) else "man", ""]]
	if book().clues.has("role_" + str(p.role)):
		out.append(["role_" + str(p.role), ""])
	for t: Array in [["bravery", "brave", "timid"], ["greed", "greedy", "generous"], ["aggression", "hot", "mild"]]:
		if _t(p, t[0]) > 0.62:
			out.append([t[1], ""])
		elif _t(p, t[0]) < 0.33:
			out.append([t[2], ""])
	if _t(p, "pride") > 0.65:
		out.append(["proud", ""])
	if str(p.get("street", "")) != "":
		out.append(["street", str(p.street)])
	out.append(["initial", str(p.name).left(1)])
	return out


## Up to four clues to the one who did it, the weakest first. Together they leave nobody else you could suspect.
static func clues_for(s: Dictionary) -> Array:
	if s.truth in ["captain", "you", "payer"]:
		return [[s.truth + "1", ""], [s.truth + "2", ""], [s.truth + "3", ""]]
	var who: Dictionary = s.cast.culprit
	var others: Array = []
	for role: String in ["herring", "other", "third"]:
		if s.cast.has(role):
			others.append(marks(s.cast[role]))
	if s.truth == "kin":
		others.append(marks(s.cast.giver))
	var left: Array = range(others.size())
	var rest: Array = marks(who)
	var out: Array = []
	while out.size() < CLUES and not rest.is_empty():
		var best: Array = []
		var most := -1.0
		for m: Array in rest:
			var cuts := 0.0
			for i: int in left:
				if not m in others[i]:
					cuts += 1.0
			for i in others.size():
				if not m in others[i]:
					cuts += 0.2
			cuts += float(roll(s.seed, m[0], 100)) / 1000.0 - (0.35 if m[0] == "initial" else 0.0)
			if cuts > most:
				most = cuts
				best = m
		if most < 0.2:
			break
		out.append(best)
		rest.erase(best)
		left = left.filter(func(i: int) -> bool: return best in others[i])
	if not left.is_empty():
		return []  # (twins: nobody could tell them apart)
	out.reverse()
	return out


static func clue_text(s: Dictionary, i: int, told: bool) -> String:
	if s.clues.is_empty():
		return ""
	var c: Array = s.clues[mini(i, s.clues.size() - 1)]
	return fill(str(pick(s.seed, ["clue", i, told], book().clues[c[0]]["told" if told else "seen"])).replace("{x}", str(c[1])), s.v)


## The same, as you'd note it down.
static func clue_short(s: Dictionary, i: int) -> String:
	return fill(str(book().clues[s.clues[i][0]].short).replace("{x}", str(s.clues[i][1])), s.v)


# ---------------------------------------------------------------- telling

static func has(s: Dictionary, flag: String) -> bool:
	return flag in s.flags


static func _holds(s: Dictionary, wants: Array) -> bool:
	return wants.all(func(f: String) -> bool: return not has(s, f.substr(1)) if f.begins_with("!") else has(s, f))


## Could this scene be told now? gone = roles that are dead or out of reach ("crew" too).
static func fits(s: Dictionary, id: String, gone: Array) -> bool:
	var d: Dictionary = book().scenes[id]
	if id in s.used and not d.get("again", false) or s.spark == "payer" and not id in PAYER:
		return false
	if d.has("spark") and not s.spark in d.spark or s.spark in d.get("not_spark", []) or d.has("truth") and not s.truth in d.truth or s.truth in d.get("not_truth", []):
		return false
	if d.has("motive") and not s.motive in d.motive:
		return false
	if d.get("need_crew", false) and (s.crew.is_empty() or "crew" in gone):
		return false
	if d.has("need_role") and not s.cast.has(d.need_role):
		return false
	if d.has("who") and (not s.cast.has(d.who) or d.who in gone):
		return false
	if d.has("not_culprit") and s.cast.get(d.not_culprit, {}).get("id", "") == s.cast.get("culprit", {}).get("id", "?"):
		return false
	if d.get("far", false) and int(d.act) == 2 and int(s.far) >= FAR:
		return false
	return _holds(s, d.get("if", []))


## The next scene, filled in, or {} when it is over (s.over). It is kept in s.scene.
static func next(s: Dictionary, gone: Array = []) -> Dictionary:
	var chained: bool = not s.then in ["", "more"]  # (the last scene led here by itself)
	var id := _choose_scene(s, gone)
	s.then = ""
	if id == "END":
		s.over = true
		s.scene = {}
		return {}
	var d: Dictionary = book().scenes[id]
	s.n = int(s.n) + 1
	s.act = int(d.act)
	if not id in s.used:
		s.used.append(id)
	if d.get("far", false):
		s.far = int(s.far) + 1
	var told: bool = d.do in ["talk", "fight", "walk"]
	var v: Dictionary = s.v.duplicate()
	v.clue = clue_text(s, int(s.got), told)
	v.hint = _put(str(book().clues[s.clues[mini(int(s.got), s.clues.size() - 1)][0]].hint).replace("{x}", str(s.clues[mini(int(s.got), s.clues.size() - 1)][1])), s.v)
	v.known = ". ".join(s.known)
	v.last_clue = "%s It fits one name only: %s." % [clue_text(s, s.clues.size() - 1, false), s.v.get("culprit", "")]
	var sc := {"id": id, "do": d.do, "who": d.get("who", ""), "at": d.get("at", ""), "to": d.get("to", ""), "night": d.get("night", false), "unseen": d.get("unseen", false), "hours": d.get("hours", 0),
		"clue": d.get("clue", false), "special": d.get("special", ""), "raw_goal": pick(s.seed, [id, s.n, "goal"], d.goal), "words": v}
	sc.goal = fill(sc.raw_goal, v)
	sc.say = fill(str(pick(s.seed, [id, s.n, "say"], d.dry if d.has("dry") and int(s.got) >= s.clues.size() else d.say)), v)
	for k: String in ["seen", "fled", "killed"]:
		if d.has(k):
			sc[k] = fill(str(pick(s.seed, [id, k], d[k])), v)
	if d.has("lead"):
		sc.lead = fill(str(d.lead), v)
	sc.note = fill(str(d.get("note", "")), v)
	if s.get("met", {}).has(sc.who) and sc.do in ["talk", "walk"]:  # (you have met before)
		sc.say = str(pick(s.seed, [id, "again"], book().again[s.met[sc.who]])) + " " + sc.say
		s.met.erase(sc.who)
	sc.flame = d.get("flame", false)
	sc.soon = d.get("soon", false)
	for k: String in ["lost", "nobody"]:
		if d.has(k):
			sc[k] = fill(str(pick(s.seed, [id, k], d[k])), v)
	sc.why = fill("%s: %s." % [s.v.get("from", s.v.giver), d.why] if not chained else "%s." % d.why, v) if d.has("why") else ""
	if sc.why != "":
		s.log.append(sc.why)  # (the journal: how one thing led to the next)
	s.scene = sc
	return sc


static func _choose_scene(s: Dictionary, gone: Array) -> String:
	var scenes: Dictionary = book().scenes
	if s.then != "" and s.then != "more":
		var to: String = s.then
		if to == "confront":
			to = {"hand": "confront", "captain": "confront_captain", "giver": "confront_giver", "kin": "confront_kin", "payer": "confront_payer"}.get(s.truth, "tell")
		if to == "END":
			return to
		if to == "ASK":
			to = _end_game(s, gone)
		if to == "END":
			return to
		var d: Dictionary = scenes[to]
		if int(d.act) == 2:  # (the next link of a chain; broken = something else turns up)
			if not (d.get("need_crew", false) and "crew" in gone) and not (d.has("who") and d.who in gone):
				return to
			s.then = ""
			return _choose_scene(s, gone)
		if to == "confront" and not "corner" in s.used and roll(s.seed, "runs", 2) == 0 and not "culprit" in gone:
			return "corner"
		if d.get("need_crew", false) or to == "confront_captain":
			if "crew" in gone or s.crew.is_empty():
				to = "tell"
		elif d.has("who") and d.who in gone:
			to = "tell" if d.who != "giver" else "END"
		if to == "tell" and "giver" in gone:
			return "END"
		return to
	var told := 0  # scenes of the middle part so far
	for u: String in s.used:
		if int(scenes[u].act) == 2:
			told += 1
	var act := 1 if int(s.n) < 2 else 2
	var more: bool = s.then == "more"
	if act == 2 and not more:
		var last: bool = told >= int(s.middle)
		if last and int(s.got) >= 3 or told >= 11:
			return _end_game(s, gone)
	var short: bool = 3 - int(s.got) >= int(s.middle) - told  # (clues still missing: no more asides)
	var mid: bool = told == int(s.middle) / 2
	var was: String = scenes[s.used[-1]].do if not s.used.is_empty() else ""
	if act == 1 and not scenes.keys().any(func(id: String) -> bool: return int(scenes[id].act) == 1 and float(scenes[id].w) > 0.0 and fits(s, id, gone) and (str(scenes[id].get("first", false)) == "any" or bool(scenes[id].get("first", false)) == (int(s.n) == 0))):
		act = 2
	var can: Array = []
	for id: String in scenes:
		var d: Dictionary = scenes[id]
		if int(d.act) != act or float(d.w) <= 0.0 or not fits(s, id, gone):
			continue
		if act == 1 and str(d.get("first", false)) != "any" and bool(d.get("first", false)) != (int(s.n) == 0):
			continue
		if d.get("late", false) and int(s.got) < 2 or d.get("early", false) and int(s.got) > 2 or act == 2 and short and not d.get("clue", false) and not d.get("arc", false):
			continue
		if d.get("clue", false) and int(s.got) >= s.clues.size() or more and not d.get("clue", false) and not d.get("arc", false) or more and d.get("arc", false) and d.get("late", false):
			continue  # (nothing left to find out; or you were sent off to find out more)
		var w := float(d.w)
		if d.get("mid", false):
			w *= 6.0 if mid else 0.15
		if d.do == was:
			w *= 0.1
		if act == 2 and d.do == "talk" and not d.get("arc", false):
			w *= 0.35  # (you did not come here to talk only)
		if d.has("spark") or d.has("if"):
			w *= 1.6  # (what only this story can have, before what any could)
		can.append([id, w])
	if can.is_empty():
		var talk := "any_yours" if s.truth == "you" else "any_clue"
		return talk if more and fits(s, talk, gone) else _end_game(s, gone)
	return draw(s.seed, ["scene", s.n, s.flags.size()], can)


static func _end_game(s: Dictionary, gone: Array) -> String:
	if "giver" in gone:
		return "END"
	return ask(s)


## The scene in which it has to be said who it was.
static func ask(s: Dictionary) -> String:
	return "accuse_yours" if s.truth == "you" else "confront_payer" if s.truth == "payer" else "accuse"


## What you can answer in the scene that is on: [{t, say, note, need, i, ...}], filled in. The "special" scenes make theirs from the cast.
static func choices(s: Dictionary) -> Array:
	var sc: Dictionary = s.scene
	var b := book()
	var raw: Array = []
	match str(sc.get("special", "")):
		"accuse":
			raw = _names(s, "%s.", "name")
			raw.append({"t": "I know who. I want to face them first.", "ask": "face"})
			raw.append({"t": "I can't say yet.", "say": "Then why are you standing in my kitchen? Go. Go and look. ...Please.", "note": "You had no name for {giver} yet.", "then": "more"})
		"verdict":
			raw = b.verdicts.duplicate(true)
		"tell":
			raw = b.tells.duplicate(true)
		"accuse_yours":
			raw = b.yours_answers.duplicate(true)
		_:
			raw = b.scenes[sc.id].get("choices", []).duplicate(true)
	var out: Array = []
	for c: Dictionary in raw:
		if c.has("truth") and not s.truth in c.truth or c.get("crew", false) and s.crew.is_empty() or not _holds(s, c.get("if", [])):
			continue
		if c.get("need", []).any(func(n: String) -> bool: return n.begins_with("flag:") and not has(s, n.substr(5))):
			continue
		for k: String in ["t", "say", "note"]:
			if c.has(k):
				c[k] = fill(str(c[k]), sc.words)
		out.append(c)
	return out


## Everybody you could name, as choices. how = "name" (to the giver) or "face" (to them).
static func _names(s: Dictionary, form: String, how: String) -> Array:
	var out: Array = []
	for id: String in s.suspects:
		for role: String in s.cast:
			if s.cast[role].id == id and role != "culprit" or s.cast[role].id == id and s.truth == "hand":
				if not out.any(func(c: Dictionary) -> bool: return c.id == id):
					out.append({"t": form % s.cast[role].name, "id": id, how: true})
	if not s.crew.is_empty():
		out.append({"t": form % ("%s, and nobody from here" % s.v.captain), "id": "crew:%d" % int(s.crew.id), how: true})
	if s.cast.has("kin"):
		out.append({"t": form % s.cast.kin.name, "id": s.cast.kin.id, how: true})
	if how == "name":
		out.append({"t": "You. It was you.", "id": s.cast.giver.id, how: true})
	return out


static func faces(s: Dictionary) -> Array:
	return _names(s, "%s.", "face")


## You name somebody (or go to face them). Returns the choice's answer: {say, note, set, then}. The story turns on it.
static func accuse(s: Dictionary, c: Dictionary) -> Dictionary:
	var right: bool = c.id == s.cast.culprit.id
	var name: String = str(c.t).trim_suffix(".").trim_suffix(", and nobody from here")
	var v: Dictionary = s.v
	if right:
		if c.get("face", false):
			return {"say": "", "note": fill("You kept the name to yourself, and went to see %s." % name, v), "set": ["quiet"], "then": "confront"}
		if s.truth == "giver":
			return {"say": "", "note": fill("You looked at {giver} and said: you.", v), "set": ["told_already"], "then": "confront"}
		return {"say": fill("%s. ...Yes. I think I knew. I think I hired you so it wouldn't be me who knew. Go and hear it from them. I want to know WHY." % name, v), "note": fill("You named %s, and you were right." % name, v), "set": ["told_already"], "then": "confront"}
	if c.id == s.cast.giver.id or c.id == s.cast.get("kin", {}).get("id", "") or c.id.begins_with("crew:"):
		var words: String = "ME? I pay you, I feed you, and you... Out. Come back when you've slept, and bring your brain." if c.id == s.cast.giver.id else "%s? No. I've turned that over myself, a hundred nights. It doesn't fit. Somebody helped. Look again." % name
		return {"say": words if c.get("name", false) else "", "note": fill("You thought it was %s. It didn't hold." % name, v), "set": ["misled"], "then": "more", "like": -6.0}
	v.blamed = name
	s.cast.blamed = {}
	for role: String in s.cast:
		if s.cast[role].get("id", "") == c.id:
			s.cast.blamed = s.cast[role]
			break
	if c.get("face", false):
		return {"say": "", "note": "You went to %s with a name on your tongue. It was the wrong one: they had been elsewhere, and could show it. They won't forget that you thought so." % name, "set": ["misled", "cleared_" + _role_of(s, c.id)], "then": "more", "hurt": -12.0}
	return {"say": fill("%s. ...%s! And I lent them my ladder. No, don't tell me more. The others will want to hear this. ALL the others." % [name, name], v), "note": "You named %s to {giver}.".replace("{giver}", v.giver) % name, "set": ["wrong"], "then": "wrong_day"}


static func _role_of(s: Dictionary, id: String) -> String:
	for role: String in ["herring", "other", "third"]:
		if s.cast.get(role, {}).get("id", "") == id:
			return role
	return "nobody"


## A scene is done: c = the choice made ({} = none), how = "" / "seen" / "fled" / "killed". Writes the journal, sets the flags.
## Returns the effects to carry out: [[what, ...]].
static func done(s: Dictionary, c: Dictionary = {}, how := "") -> Array:
	var sc: Dictionary = s.scene
	var d: Dictionary = book().scenes[sc.id]
	var fx: Array = d.get("fx", []).duplicate(true) + c.get("fx", []).duplicate(true)
	if (sc.clue or c.get("clue", false)) and int(s.got) < s.clues.size():
		s.known.append(clue_short(s, int(s.got)))
		s.got = int(s.got) + 1
	for f: String in d.get("set", []) + c.get("set", []) + ([how] if how != "" else []):
		if f == "sprung" and how == "fled":
			continue
		if not f in s.flags:
			s.flags.append(f)
	if d.has("clears") and not "cleared_" + str(d.clears) in s.flags:
		s.flags.append("cleared_" + str(d.clears))
	for line: String in [str(sc.note), fill(str(c.get("note", "")), sc.words)]:
		if line != "":
			s.log.append(line)
	var from: String = book()["from"].get(sc.do, "")
	if how == "lost":
		from = "What was dropped says"
	elif sc.do == "talk" and c.get("fx", []).any(func(f: Array) -> bool: return f[0] == "like" and f[1] == sc.who and float(f[2]) < 0.0):
		from = "People say"  # (that one tells you nothing more)
	if from != "":
		s.v.from = _put(from.replace("{who}", str(s.v.get(sc.who, s.v.giver))), s.v)
	var to: String = str(c.get("then", d.get("then", "")))
	if to == "" and int(d.act) == 3:
		to = {"confront_giver": "END", "confront_payer": "END", "tell": "END", "trap": "last_sea" if how != "fled" and roll(s.seed, "last", 2) == 0 else "tell"}.get(sc.id, "tell") if not sc.id.begins_with("accuse") else "accuse"
	if to == "tell" and sc.id in ["confront", "runaway", "to_law", "to_away", "blood"] and not s.crew.is_empty() and not "last_sea" in s.used and not has(s, "beat") and roll(s.seed, "last", 3) != 0 and s.truth == "hand":
		to = "last_sea"  # (one of them is dealt with; those who paid still sail)
	s.then = to
	if to == "" and has(s, "asked_twice"):  # (you were sent off to find out more: back with it to whoever asked)
		s.flags.erase("asked_twice")
		s.then = ask(s)
	if to == "more":
		s.flags.append("asked_twice")
	return fx


## Somebody in it died, or a crew is no more: the story takes note and goes on another way. Returns the line for you.
static func turn(s: Dictionary, role: String) -> String:
	var flag := role + "_dead"
	if flag in s.flags:
		return ""
	s.flags.append(flag)
	var line := fill(str(pick(s.seed, ["turn", role], book().turns.get(role, book().turns.slow))), s.v)
	s.log.append(line)
	if role == "culprit" and s.truth == "hand":
		s.then = "tell"
	elif role == "giver":
		s.then = "END"
	return line


static func turn_line(s: Dictionary, what: String) -> String:
	var line := fill(str(pick(s.seed, ["turn", what], book().turns[what])), s.v)
	s.log.append(line)
	return line


## How it ended: {id, title, text, fx}.
static func ending(s: Dictionary) -> Dictionary:
	for e: Dictionary in book().endings:
		if e.has("truth") and not s.truth in e.truth or e.has("spark") and not s.spark in e.spark or not _holds(s, e.get("if", [])):
			continue
		return {"id": e.id, "title": fill(str(e.title), s.v), "text": fill(str(pick(s.seed, "end", e.text)), s.v), "fx": e.get("fx", [])}
	return {}


## Puts the words in, as they are.
static func _put(text: String, v: Dictionary) -> String:
	for round_ in 2:  # (words may hold words: {did} names {crew})
		if not text.contains("{"):
			break
		for k: String in v:
			if k != "_people":
				text = text.replace("{%s}" % k, str(v[k]))
	return text


## ...and makes a sentence of it: capitals, and first names after the first time.
static func fill(text: String, v: Dictionary) -> String:
	text = _put(text, v)
	for who: String in v.get("_people", []):
		var first := text.find(who)
		if first >= 0:
			var cut := first + who.length()
			text = text.left(cut) + text.substr(cut).replace(who, who.get_slice(" ", 0))
	var out := text.left(1).to_upper() + text.substr(1)
	for mark: String in [". ", "? ", "! ", "\"", ": \""]:  # ("the Bone Pirates" at the head of a sentence)
		out = out.replace(mark + "the ", mark + "The ").replace(mark + "my ", mark + "My ")
	return out
