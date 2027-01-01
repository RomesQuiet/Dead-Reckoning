extends RefCounted
## Gives the line pool (data/lines.json + src/sim/chatter.gd) what it needs from the world, and the things you can
## always ask or say to anyone ("Ask about something." / "Say something to them.").

const Deal := preload("res://src/view/deal.gd")
const Customs := preload("res://src/sim/customs.gd")
const Chatter := preload("res://src/sim/chatter.gd")
const Data := preload("res://src/sim/data.gd")
const Dialogue := preload("res://src/sim/dialogue.gd")
const Living := preload("res://src/sim/living.gd")
const Trade := preload("res://src/sim/trade.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Traits := preload("res://src/sim/traits.gd")

static var _lines: Dictionary = {}


static func lines() -> Dictionary:
	if _lines.is_empty():
		_lines = Data.load_json("res://data/lines.json")
		_lines.merge(Data.load_json("res://data/lines_ways.json"))  # (people and places asked about: asking.gd)
	return _lines


## The lines of one kind, plus any this person brought from their own data.
static func pool(kind: String, extra: Array = []) -> Array:
	return lines().get(kind, []) + extra


static func _node(npc: Node, name: String) -> Node:
	return npc.get_node("/root/" + name)


## Who is talking and what it's like out there: decides which lines fit.
static func context(npc: Node) -> Dictionary:
	var vars := Dialogue.template_vars("", npc.memory, _node(npc, "World").clock.hour(), "")
	var sky := npc.get_tree().get_first_node_in_group("world_gen")
	var node: Node = sky.get_node_or_null("Sky") if sky else null
	return {"role": npc.role, "traits": npc.traits, "temper": preload("res://src/sim/temper.gd").of(npc.traits), "time": vars.time_of_day, "weather": {"drizzle": "rain", "storm": "rain"}.get(node.weather, node.weather) if node else "clear",
		"times": sky.times_of(npc.island) if sky and sky.has_method("times_of") else []}


## What this person has HEARD about you (their island's news only, never your real totals): the pool that fits, or "".
static func standing(npc: Node) -> String:
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	if gen == null or not gen.has_method("known_at"):
		return ""
	var known: Dictionary = gen.known_at(gen.island_of(npc))
	var owed := 0.0
	for v in known.get("bounty", {}).values():
		owed += float(v)
	if owed > 0.0:
		return "rep_wanted"
	var members: Array = known.get("members", [])
	if "navy" in members:
		return "rep_navy"
	if members.any(func(m) -> bool: return str(m).contains("pirate") or str(m).contains("crew")):
		return "rep_pirate"
	var worst := 0.0
	var best := 0.0
	for v in known.get("rep", {}).values():
		worst = minf(worst, float(v))
		best = maxf(best, float(v))
	if worst <= -10.0:
		return "rep_bad"
	return "rep_good" if best >= 10.0 else ""


static func _t(s: String) -> String:
	return str(TranslationServer.translate(s))


## How they say it on their island (src/sim/customs.gd): "" = as anybody would. The Marines come from everywhere.
static func their_way(npc: Node, kind: String) -> String:
	var w := ways(npc)
	return "" if w.is_empty() else _t(Customs.line(w, kind, _node(npc, "World").clock.minutes, randf(), randf()))


static func ways(npc: Node) -> Dictionary:
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	if gen == null or not gen.has_method("ways_of") or npc.role in ["soldier", "officer", "pirate", "captain"]:
		return {}
	return gen.ways_of(npc.home_island if npc.aboard else npc.island)


static func line(npc: Node, kind: String) -> String:
	var theirs := their_way(npc, kind) if kind in ["hello", "again", "friend", "farewell"] else ""
	if theirs != "":
		return theirs
	var out := _t(Chatter.pick(pool(kind), context(npc), randf()))
	var time: String = Dialogue.template_vars("", npc.memory, _node(npc, "World").clock.hour(), "").time_of_day
	return out.replace("{time_of_day}", TranslationServer.translate(time))


## What two people say to each other in passing (you overhear it): their island's news, talk about you if they have heard
## of you and you are close, else the day, the sea, the work. A list of lines, taken in turn.
static func exchange(npc: Node, you_are_close: bool) -> Array:
	var kind := "chat"
	var r := randf()
	if you_are_close and r < 0.35:
		var heard := standing(npc)
		if heard != "" and lines().has("whisper_" + heard.trim_prefix("rep_")):
			kind = "whisper_" + heard.trim_prefix("rep_")
	elif r > 0.72:
		var told := news(npc)
		if told != "":
			return [told] + Array(_t(Chatter.pick(pool("chat_reply"), context(npc), randf())).split("|"))
	if kind == "chat":
		var theirs := their_way(npc, "chat")
		if theirs != "":
			return Array(theirs.split("|"))
	return Array(_t(Chatter.pick(pool(kind), context(npc), randf())).split("|"))


## "{hello}", "{again}", "{friend}", "{cold}", "{farewell}" in a dialogue text become a line that fits.
static func fill_chatter(text: String, npc: Node) -> String:
	for kind: String in ["hello", "again", "friend", "cold", "farewell"]:
		if text.contains("{%s}" % kind):
			var said := line(npc, kind)
			var heard := standing(npc)  # news of you sometimes comes with the greeting (never over a grudge)
			if heard != "" and kind in ["hello", "again"] and randf() < 0.6:
				said = line(npc, heard)
			text = text.replace("{%s}" % kind, said)
	return text


## Something that happened: their own day, their island, or (for traders) word from elsewhere. Only what reached them.
static func news(npc: Node) -> String:
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	return gen.news_for(npc) if gen else Living.news_line(npc, _node(npc, "World").clock.minutes)


# ---------------------------------------------------------------- Ask / say (menus in the talk box)

static func ask_menu(box: Node, npc: Node) -> void:
	var first: Array = []  # whom you are looking for comes first
	var log: Node = _node(npc, "Errands").log
	for id: String in log.seek.sought():
		var n: Node3D = log.seek.body(id)
		if n != null and n != npc and n.island == npc.island and not log.seek.exact(id) and first.size() < 3:
			first.append({"text": _t("Where is %s?") % n.real_name, "call": _asked.bind(box, npc, "Where is %s?" % n.real_name)})
			if first.size() == 1:
				first.append({"text": _t("What does %s look like?") % n.real_name.get_slice(" ", 0), "call": _asked.bind(box, npc, "What does %s look like?" % n.real_name)})
	box.menu("", first + [
		{"text": "Where is...", "call": _wheres.bind(box, npc)},
		{"text": "Who is that over there?", "call": _asked.bind(box, npc, "Who is that over there?")},
		{"text": "What do you do?", "call": _job.bind(box, npc)},
		{"text": "What's this place like?", "call": _town.bind(box, npc)},
		{"text": "What are your ways here?", "call": _customs.bind(box, npc)},
		{"text": "Heard any news?", "call": _news.bind(box, npc)},
		{"text": "Anything worth seeing round here?", "call": _sights.bind(box, npc)},
		{"text": "What happened here lately?", "call": _happened.bind(box, npc)},
		{"text": "Show me the way...", "call": _ways.bind(box, npc)},
		{"text": "Heard any rumours?", "call": _act.bind(box, npc, "asks_rumour", "")},
		{"text": "Teach me to fight.", "call": _act.bind(box, npc, "asks_lesson", "")},
		{"text": "What do they say about me?", "call": _about_me.bind(box, npc)},
		{"text": "Never mind.", "call": box.close}], npc)


static func say_menu(box: Node, npc: Node) -> void:
	var choices: Array = [
		{"text": "Compliment them.", "call": _compliment.bind(box, npc)},
		{"text": "Threaten them.", "call": _threaten.bind(box, npc)}]
	var errands := _node(npc, "Errands")
	var food: String = Trade.any_food(errands.items, npc.get_tree().get_first_node_in_group("player").bag)
	if food != "":
		choices.append({"text": "Give them food.", "call": _gift.bind(box, npc, food), "confirm": _t("Give it"),
			"item": Deal.box(npc, _t("A present"), 0, [[_t("You give"), _t(str(errands.items.items[food].name))], [_t("To"), str(npc.display_name)]], _t("Gifts are not given back."))})
	var w := ways(npc)
	if not w.is_empty() and w.island in npc.get_tree().get_first_node_in_group("player").ways_known:
		choices.push_front({"text": _t("Greet them their way: \"%s.\"") % w.greet, "call": func() -> void: _answer(box, npc, greeted(npc, 1))})
	choices.append({"text": "Tell them a joke.", "call": _joke.bind(box, npc)})
	if npc.get_tree().get_first_node_in_group("player").coins >= 50:
		choices.append({"text": "Give them 50 coins.", "call": _act.bind(box, npc, "gives", "50"), "confirm": _t("Give it"),
			"item": Deal.box(npc, _t("A present"), -50, [[_t("To"), str(npc.display_name)]], _t("Gifts are not given back."))})
	choices.append({"text": "Ask them to do something.", "call": load("res://src/view/deeds.gd").menu.bind(box, npc)})  # (load: deeds.gd preloads this file)
	choices.append({"text": "Never mind.", "call": box.close})
	box.menu("", choices, npc)


static func _act(box: Node, npc: Node, label: String, text: String) -> void:
	_answer(box, npc, str(load("res://src/view/talk_acts.gd").act(npc, label, text).line))


static func _ways(box: Node, npc: Node) -> void:
	var choices: Array = [["The dock.", "dock"], ["The shipyard.", "shipyard"], ["The notice board.", "board"], ["A trader.", "trader"], ["The Marines.", "marines"], ["Somewhere worth seeing.", "sight"]].map(func(w: Array) -> Dictionary:
		return {"text": w[0], "call": _act.bind(box, npc, "asks_way", w[1])})
	choices.append({"text": "Never mind.", "call": box.close})
	box.menu(_t("Where to?"), choices, npc)


## Something asked in so many words: the same answer as when you type it (asking.gd).
static func _asked(box: Node, npc: Node, text: String) -> void:
	var r: Dictionary = load("res://src/view/asking.gd").answer(npc, text)
	_answer(box, npc, str(r.get("line", line(npc, "act_shrug"))))


static func _wheres(box: Node, npc: Node) -> void:
	var choices: Array = [["The dock?", "the dock"], ["A trader?", "a trader"], ["The notice board?", "the notice board"], ["The shipyard?", "the shipyard"], ["A place to sleep?", "a place to sleep"], ["The Marines?", "the Marines"], ["The next town?", "the next town"]].map(func(w: Array) -> Dictionary:
		return {"text": w[0], "call": _asked.bind(box, npc, "Where is %s?" % w[1])})
	choices.append({"text": "Never mind.", "call": box.close})
	box.menu(_t("Where is...? (You can type any name or place too.)"), choices, npc)


static func _joke(box: Node, npc: Node) -> void:
	load("res://src/view/talk_acts.gd").feel(npc, "jokes")
	_answer(box, npc, line(npc, "act_joke" if Traits.of(npc.traits, "humor") >= 0.4 else "act_joke_flat"))


static func _answer(box: Node, npc: Node, text: String) -> void:
	box.close()
	npc.say_line(text, 7.0)
	box.last_line = text


static func _about_me(box: Node, npc: Node) -> void:
	var kind := standing(npc)
	_answer(box, npc, line(npc, kind if kind != "" else "rep_unknown"))


static func _job(box: Node, npc: Node) -> void:
	var kind: String = "job_" + String(npc.role)
	npc.talked()  # they told you
	_answer(box, npc, line(npc, kind if lines().has(kind) else "job_other"))


static func _town(box: Node, npc: Node) -> void:
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	var region: Dictionary = gen.region_of(npc) if gen else {}
	var kind := "town_good"
	var times: Array = gen.times_of(npc.island) if gen else []
	for t: String in ["starving", "ruined", "settled", "relief", "raided", "rich"]:
		if t in times:
			_town_says(box, npc, gen, line(npc, "town_" + t))
			return
	if not region.is_empty() and Ledger.price(region) > Ledger.BASE_PRICE * 1.5:
		kind = "town_food_dear"
	elif not region.is_empty() and float(region.get("wealth", 1000.0)) < 500.0:
		kind = "town_poor"
	_town_says(box, npc, gen, line(npc, kind))


static func _town_says(box: Node, npc: Node, gen: Node, out: String) -> void:
	var town: Dictionary = gen.town_at(npc.global_position) if gen else {}
	if town.get("name", "") != "":
		out = _t("This is %s. %s") % [town.name, out]
	_answer(box, npc, out)


## How they live: from then on you can greet them their way (and it is on the map).
static func _customs(box: Node, npc: Node) -> void:
	var w := ways(npc)
	if w.is_empty():
		_answer(box, npc, _t("Me? I'm not from here. Ask one of the islanders."))
		return
	learn_ways(npc, w)
	_answer(box, npc, _t(Customs.fill(Customs.cfg().lines.tell[0], w, int(_node(npc, "World").clock.minutes / 1440.0))))


static func learn_ways(npc: Node, w: Dictionary) -> void:
	var me := npc.get_tree().get_first_node_in_group("player")
	if not w.island in me.ways_known:
		me.ways_known.append(w.island)
		_node(npc, "SaveGame").say(_t("You know the ways of %s: greet people with \"%s\".") % [w.island, w.greet])


## You greeted them as they do here (1), or as they do elsewhere (-1): once a day it counts.
static func greeted(npc: Node, how: int) -> String:
	var w := ways(npc)
	if how > 0 and _first_today(npc, "greeted_day"):
		npc.memory.remember("greeted_our_way", "player", 3.0)
		if npc._rig and not npc.pastime.seated:
			npc._rig.gesture("wave_1")
	var some: Array = Customs.cfg().lines["greeted" if how > 0 else "greeted_wrong"]
	return _t(Customs.fill(some[randi() % some.size()], w, int(_node(npc, "World").clock.minutes / 1440.0)))


static func _land(npc: Node) -> Node:
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	return gen.get_node_or_null("Land") if gen else null


## A landmark they really know, on your map from then on; or the spot they are fond of.
static func _sights(box: Node, npc: Node) -> void:
	var land := _land(npc)
	var me := npc.get_tree().get_first_node_in_group("player")
	var f: Dictionary = land.tip(npc, me) if land else {}
	if f.is_empty():
		var fond: Dictionary = land.haunt(npc) if land else {}
		_answer(box, npc, land.Land.why(npc.id, fond) if not fond.is_empty() else _t("You've seen it all, then. More than most of us."))
		return
	land.onto_map(me, f)
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	var d := Vector2(f.pos.x - npc.global_position.x, f.pos.z - npc.global_position.z)
	_answer(box, npc, _t("%s. About %d metres %s. I'll mark it on your chart.") % [f.name, int(round(d.length() / 10.0)) * 10, gen.WorldGen.compass(d)])


static func _happened(box: Node, npc: Node) -> void:
	var land := _land(npc)
	var told: Array = land.told_of(npc) if land else []
	_answer(box, npc, land.words(told[-1], "told", npc) if not told.is_empty() else _t("Here? Nothing, thank heaven. Not that I've heard."))


static func _news(box: Node, npc: Node) -> void:
	var out := news(npc)
	_answer(box, npc, out if out != "" else _t("Nothing worth the breath, today."))


static func _upper_first(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


## True the first time today (so kindness can't be farmed).
static func _first_today(npc: Node, key: String) -> bool:
	var day: int = _node(npc, "World").clock.day()
	if int(npc.get_meta(key, -1)) == day:
		return false
	npc.set_meta(key, day)
	return true


static func _compliment(box: Node, npc: Node) -> void:
	if npc.memory.opinion_of("player") <= -10.0:
		_answer(box, npc, line(npc, "compliment_bad"))
	elif not _first_today(npc, "praised_day"):
		_answer(box, npc, line(npc, "compliment_again"))
	else:
		npc.memory.remember("complimented", "player", 5.0 if Traits.of(npc.traits, "pride") >= 0.65 else 3.0)
		_answer(box, npc, line(npc, "compliment_good"))


static func _threaten(box: Node, npc: Node) -> void:
	npc.memory.remember("insulted", "player", -12.0)
	var brave: bool = Traits.of(npc.traits, "bravery") >= 0.5
	_answer(box, npc, line(npc, "threat_brave" if brave else "threat_timid"))


static func _gift(box: Node, npc: Node, food: String) -> void:
	if not _first_today(npc, "gift_day"):
		_answer(box, npc, line(npc, "gift_again"))
		return
	Trade.take(npc.get_tree().get_first_node_in_group("player").bag, food)
	npc.memory.remember("gave_food", "player", 8.0)
	_answer(box, npc, line(npc, "gift_good"))
