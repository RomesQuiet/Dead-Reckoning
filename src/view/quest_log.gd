extends Node
## Everything you have on hand, as one list (ADR-023, developer, 2026-12-31: "activating and deactivating quests is a mess, and everything
## shows on the left: only the activated quest"). Child "Log" of Errands: every quest, story, favour, job, letter and map as {id, kind, title,
## text (the whole matter), goal (the one next step), pay, left, marks, can_drop, tracked, share}. ONE is followed (player.tracked, saved):
## only that one is on the HUD, the compass and in the world. Something new is followed by itself only if nothing else is; when the
## followed one ends nothing else jumps in, except the next step of the same thing.
## ids: "guide", "quest:<id>", "story:<key>", "ask:<key in player.asks>", "job", "map:<key>", "ship:<boat>".

const Seek := preload("res://src/view/seek.gd")
const Asking := preload("res://src/view/asking.gd")
const Hand := preload("res://src/view/hand_over.gd")
const GUIDE_LETTER := "ask:chain_"

signal changed

var seek := Seek.new()
var _known: Array = []  ## the ids of a second ago
var _titles := {}  ## what they were called
var _fresh := true  ## (a world just begun or loaded: what is there is not news)
var _pinned := {}
var _all: Array = []
var _frame := -1


func _init() -> void:
	name = "Log"
	seek.log = self


func _p() -> Node3D:
	return get_parent()._player()


func _gen() -> Node:
	return get_parent()._gen()


func _now() -> float:
	return get_node("/root/World").clock.minutes


# ---------------------------------------------------------------- the list

## Asked once a frame at most, however many ask.
func all() -> Array:
	if _frame == Engine.get_process_frames():
		return _all
	_frame = Engine.get_process_frames()
	_all = []
	var p := _p()
	if p != null:
		for id: String in ids():
			var q := entry(id)
			if not q.is_empty():
				_all.append(q)
	return _all


## Something was taken on, dropped or done: the list is made anew when next asked for.
func stale() -> void:
	_frame = -1
	Quests._marks_frame = -1


func ids() -> Array:
	var p := _p()
	var out: Array = []
	if p == null:
		return out
	var err := get_parent()
	if not err.guide.now().is_empty():
		out.append("guide")
	for key: String in p.stories:
		if not p.stories[key].get("scene", {}).is_empty():
			out.append("story:" + key)
	for q: Dictionary in Quests.quests:
		if Quests.state.get(q.id) == "active":
			out.append("quest:" + q.id)
	if not p.job.is_empty() and is_instance_valid(p.job.get("boss")):
		out.append("job")
	for key: String in p.asks:
		out.append("ask:" + key)
	for m: Dictionary in p.maps:
		out.append("map:" + str(m.key))
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if b.prize and b.gift:
			out.append("ship:" + str(b.name))
	return out


func entry(id: String) -> Dictionary:
	var p := _p()
	var kind := id.get_slice(":", 0)
	var key := id.substr(kind.length() + 1)
	var q := {}
	match kind:
		"guide":
			var g: Dictionary = get_parent().guide.now()
			q = {} if g.is_empty() else {"kind": "guide", "title": g.title, "text": tr("Your first day ashore: one thing after the other, until you can fight, trade and sail. You may leave it at any time."), "goal": g.text, "share": float(g.get("share", -1.0)), "can_drop": true}
		"story":
			q = get_parent().stories.entry(key)
		"quest":
			var d: Dictionary = Quests.by_id(key)
			if Quests.state.get(key) == "active":
				q = {"kind": "quest", "title": tr(d.title), "text": Quests.text_of(d), "goal": Quests.text_of(d), "pay": int(d.get("coins", 0)), "can_drop": true}
		"job":
			if not p.job.is_empty() and is_instance_valid(p.job.get("boss")):
				var j: Dictionary = p.job
				q = {"kind": "job", "title": tr("Work for %s") % j.boss.display_name, "text": tr(str(j.get("task", ""))), "pay": int(j.pay), "can_drop": true,
					"goal": (tr("Bring the %s to %s (%d left).") if j.carrying else tr("Pick up a %s for %s (%d left).")) % [tr(j.thing), j.boss.display_name, j.left]}
		"ask":
			q = _ask(key)
		"map":
			for m: Dictionary in p.maps:
				if m.key == key:
					q = {"kind": "map", "title": tr("Treasure off %s") % m.island if m.get("wreck", false) else tr("Treasure on %s") % m.island, "text": m.clue, "goal": m.clue, "can_drop": true}
		"ship":
			for b: Node3D in get_tree().get_nodes_in_group("boat"):
				if b.prize and b.gift and str(b.name) == key:
					q = {"kind": "job", "title": tr("Your new ship"), "text": tr("She lies at %s, and she is yours. Step aboard; at any shipyard or boat seller you can make her your own ship.") % _gen().island_near(b.global_position), "goal": tr("Go and see her."), "can_drop": false}
	if q.is_empty():
		return {}
	var full := {"id": id, "pay": 0, "left": "", "marks": marks_of(id), "tracked": p.tracked == id, "share": -1.0, "goal": "", "text": ""}
	full.merge(q, true)
	return full


## "14 h", "2 days", "20 min" until a game minute.
func left(until: float) -> String:
	var m := until - _now()
	if m <= 0.0:
		return tr("no time")
	return tr("%d days") % int(round(m / 1440.0)) if m >= 2880.0 else (tr("%d h") % int(m / 60.0) if m >= 60.0 else tr("%d min") % int(ceil(m)))


func _ask(key: String) -> Dictionary:
	var p := _p()
	var a: Dictionary = p.asks.get(key, {})
	if a.is_empty():
		return {}
	var err := get_parent()
	var open: bool = a.get("state", "open") == "open"
	var out := {"kind": "ask", "pay": int(a.get("pay", 0)), "can_drop": true, "left": left(float(a.deadline)) if open and a.has("deadline") and int(a.get("held", 0)) == 0 else "", "text": str(a.get("text", ""))}
	var who: String = str(a.get("target_name", ""))
	var giver: String = str(a.get("giver_name", "?"))
	var board: String = str(a.get("board", ""))
	var tail := ""
	if a.get("no_kill", false):
		tail += " " + tr("Nobody dies.")
	if a.get("unseen", false):
		tail += " " + tr("Nobody may see you.")
	match str(a.kind):
		"parcel":
			out.merge({"kind": "letter", "title": tr("A parcel for %s") % who, "goal": Hand.goal(p, key)}, true)
		"mail":
			out.merge({"kind": "letter", "title": tr("Mail for %s") % a.island, "goal": Hand.goal(p, key)}, true)
		"letter":
			out.merge({"kind": "letter", "title": tr(str(a.title)), "goal": Hand.goal(p, key), "pay": _reward(a)}, true)
		"lost":
			var held := int(a.get("held", 0)) > 0
			out.merge({"kind": "letter", "title": tr("The purse of %s") % who, "pay": int(a.get("sum", 0)) / 4, "goal": Hand.goal(p, key) if held else tr("Look for a purse %s.") % str(a.text).get_slice(". ", 0).trim_prefix("LOST: a purse, ")}, true)
		"passage":
			out.merge({"kind": "job", "title": tr("%s wants to go to %s") % [who, a.island]}, true)
			var n: Node3D = seek.body(str(a.target))
			if a.get("aboard", false) or n and n.aboard:
				out.goal = tr("%s is aboard. Sail to %s and tie up there.") % [who, a.island]
			elif a.get("fetched", false):
				out.goal = tr("%s comes with you. Go aboard your boat and sail to %s.") % [who, a.island]
			else:
				out.goal = seek.goal(str(a.target)) + " " + tr("Then tell them: \"Get your things.\"")
		"wanted":
			out.merge({"kind": "job", "title": tr("Wanted: %s") % who, "goal": tr("Find and beat the crew of %s.") % who if open else tr("Claim the reward at the notice board of %s.") % board}, true)
		"bully":
			out.merge({"kind": "job" if board != "" else "ask", "title": tr("Teach %s a lesson") % who, "goal": (seek.goal(str(a.target)) + " " + tr("Beat them until they give up.") + tail) if open else (tr("Claim the reward at the notice board of %s.") % board if board != "" else tr("Tell %s it's done.") % giver)}, true)
		"supply":
			out.merge({"kind": "job", "title": tr("Needed: %s") % who, "goal": tr("Bring %s by ship to the notice board of %s.") % [who, board]}, true)
		"debt":
			out.merge({"title": tr("%s's money") % giver, "goal": (seek.goal(str(a.target)) + " " + tr("Get %d coins back for %s.") % [int(a.amount), giver] + tail) if open else tr("Take the money to %s.") % giver}, true)
		"food":
			out.merge({"title": tr("Food for %s") % giver, "goal": tr("Bring something to eat to %s.") % giver}, true)
		"grudge":
			out.merge({"title": tr("%s's quarrel") % giver, "goal": (seek.goal(str(a.target)) + " " + (tr("%s wants them dead.") if a.wish == "kill" else tr("%s wants them beaten.")) % giver + tail) if open else tr("Tell %s it's done.") % giver}, true)
		"delivery":
			var good: String = tr(str(err.goods.get(a.good, {}).get("name", a.good))).to_lower()
			out.merge({"kind": "job", "title": tr("%s for %s") % [good.capitalize(), a.to], "text": tr("Carry %d %s to the trader of %s, for %s.") % [int(a.units), good, a.to, giver], "goal": tr("Load %d %s, sail to %s and hand them to its trader.") % [int(a.units), good, a.to]}, true)
		"visit", "crew", "return", "place":
			out.merge({"kind": "letter" if a.has("chain") and str(p.chains.get(a.chain, {}).get("motive", "")) == "letter" else "ask", "title": tr(str(a.get("title", ""))), "goal": tr(str(a.text)), "pay": _reward(a)}, true)
		_:
			out.merge({"title": who if who != "" else giver, "goal": out.text}, true)
	if out.kind == "ask" and str(a.get("giver_where", "")) != "" and not a.kind in ["food"]:
		out.text += "\n" + tr("Asked by %s, who lives %s.") % [giver, a.giver_where]
	for id: String in people_of("ask:" + key):
		if seek.know(id) != "":
			out.text += "\n" + seek.know(id)
	out.text = str(out.text).strip_edges()
	return out


func _reward(a: Dictionary) -> int:
	return int(_p().chains.get(a.get("chain", ""), {}).get("reward", 0))


# ---------------------------------------------------------------- marks, and who is looked for

## [{name, pos: Vector3, radius}] of one entry; radius > 0 = somewhere in there.
func marks_of(id: String) -> Array:
	var p := _p()
	var kind := id.get_slice(":", 0)
	var key := id.substr(kind.length() + 1)
	var out: Array = []
	match kind:
		"guide":
			out = get_parent().guide.markers()
		"story":
			out = get_parent().stories.markers(key)
		"quest":
			out = Quests.marks_for(key)
		"job":
			if not p.job.is_empty() and is_instance_valid(p.job.get("boss")):
				if p.job.carrying:
					out.append({"name": p.job.boss.display_name, "pos": p.job.boss.global_position})
				else:
					for t: Variant in p.job.things.slice(0, 1):
						if is_instance_valid(t):
							out.append({"name": tr(str(p.job.thing)).capitalize(), "pos": t.global_position})
		"ask":
			out = get_parent().QuestWorld.marks_of(p, key)
		"map":
			for m: Dictionary in p.maps:
				if m.key == key:  # (the paper has an X on it: that is as good as it was drawn)
					out.append({"name": "X", "pos": Vector3(m.x, float(m.get("y", 0.0)), m.z), "radius": 0.0})
		"ship":
			for b: Node3D in get_tree().get_nodes_in_group("boat"):
				if b.prize and b.gift and str(b.name) == key:
					out.append({"name": tr("Your new ship"), "pos": b.global_position})
	for m: Dictionary in out:
		if not m.has("radius"):
			m.radius = 0.0
	return out


## Whom this entry makes you look for (person ids).
func people_of(id: String) -> Array:
	var p := _p()
	if id.begins_with("story:"):
		return get_parent().stories.sought(id.substr(6))
	if id == "guide":
		for key: String in p.asks:
			if p.asks[key].get("kind") == "parcel":
				return people_of("ask:" + key)
		return []
	var a: Dictionary = p.asks.get(id.trim_prefix("ask:"), {}) if id.begins_with("ask:") else {}
	if a.is_empty():
		return []
	var open: bool = a.get("state", "open") == "open"
	match str(a.kind):
		"parcel", "mail", "letter":
			return [str(a.target)] if a.has("target") else []
		"lost":
			return [str(a.target)] if int(a.get("held", 0)) > 0 else []
		"passage":
			return [] if a.get("aboard", false) or a.get("fetched", false) else [str(a.target)]
		"debt", "bully", "grudge":
			return [str(a.target)] if open else ([] if a.has("board") else [_giver(id.trim_prefix("ask:"), a)])
		"food", "return":
			return [_giver(id.trim_prefix("ask:"), a)]
	return []


static func _giver(key: String, a: Dictionary) -> String:
	return str(a.get("giver_id", key))


## {person id: name} of everybody any open entry makes you look for.
func all_people() -> Dictionary:
	var p := _p()
	var out := {}
	for id: String in p.asks.keys().map(func(k: String) -> String: return "ask:" + k) + p.stories.keys().map(func(k: String) -> String: return "story:" + k):
		for who: String in people_of(id):
			var n: Node3D = seek.body(who)
			if n != null:
				out[who] = n.real_name
	return out


# ---------------------------------------------------------------- the one you follow

func tracked() -> Dictionary:
	var p := _p()
	if p == null or p.tracked == "":
		return {}
	return entry(p.tracked)


func track(id: String) -> void:
	var p := _p()
	if p == null or id != "" and not id in ids():
		return
	p.tracked = id
	stale()
	changed.emit()


## The one you follow next: for a key or the order wheel.
func track_next() -> void:
	var list := ids()
	if not list.is_empty():
		track(list[(list.find(_p().tracked) + 1) % list.size()])
		var q := tracked()
		if not q.is_empty():
			get_node("/root/SaveGame").hint(tr("You follow: %s") % q.title, str(q.goal).get_slice("\n", 0))


## You take no more part in it, with what comes of that. Returns what happened, in a sentence.
func give_up(id: String) -> String:
	var p := _p()
	if not id in ids():
		return ""
	var kind := id.get_slice(":", 0)
	var key := id.substr(kind.length() + 1)
	var said := ""
	match kind:
		"guide":
			p.guide.off = true
			p.guide.over = true  # (stories, notices and people's own plans wait for the first day to end)
			p.guide.erase("lesson")
			var m: Node = get_parent().guide.teacher()
			if m:
				m.remove_meta("drill")
				if m.sparring:
					m.end_spar("drill")
			said = tr("From here on you find your own way.")
		"story":
			said = get_parent().stories.leave(key)
		"quest":
			said = Quests.give_up(key)
		"job":
			said = tr("You put the work down. No pay for that.")
			get_parent().drop_job(said)
		"ask":
			said = Hand.give_up(get_parent(), key)
		"map":
			for m: Dictionary in p.maps.duplicate():
				if m.key == key:
					if int(m.get("coins", 0)) > 0 and _gen().order:
						_gen().order.Sink(float(m.coins))  # (it stays where it lies)
					p.maps.erase(m)
			said = tr("You let the wind have the map.")
		"ship":
			return tr("She is yours. She waits for you.")
	stale()
	_look()  # (its end is no news: you did it)
	return said


# ---------------------------------------------------------------- once a second

func tick() -> void:
	var p := _p()
	if p == null or _gen() == null:
		return
	seek.tick()
	_pin()
	_news(p)
	Asking.tick(p)
	Hand.tick(get_parent(), p)


## The world was loaded or begun: what is on hand now is no news.
func reset() -> void:
	_fresh = true
	seek._now_seen.clear()
	stale()


func _look() -> void:
	_known = ids()
	for id: String in _known:
		if not _titles.has(id) or id == "guide" or id.begins_with("ask:chain"):
			_titles[id] = str(entry(id).get("title", ""))


func _news(p: Node3D) -> void:
	var list := ids()
	var says: Node = get_node("/root/SaveGame")
	if _fresh:
		_fresh = false
		if p.tracked != "" and not p.tracked in list or p.tracked == "" and list == ["guide"]:
			p.tracked = "guide" if "guide" in list else ""
		_look()
		stale()
		return
	var new: Array = list.filter(func(id: String) -> bool: return not id in _known)
	var was: String = p.tracked
	if was != "" and not was in list:  # it is over
		p.tracked = ""
		if was == "guide":  # the letter is the last step of the first day
			for id: String in list:
				if id.begins_with(GUIDE_LETTER):
					p.tracked = id
		if p.tracked == "" and new.is_empty() and list.size() > 0:
			says.hint(tr("Over: %s") % str(_titles.get(was, "")), tr("You follow nothing now. Open Quests to follow something else (%d waiting).") % list.size())
	for id: String in new:
		var title: String = str(entry(id).get("title", ""))
		if p.tracked == "" and not (id.begins_with("map:") and not id.begins_with("map:map_board")) and not id.begins_with("ship:"):
			p.tracked = id  # nothing else on hand: this is it
		elif id != p.tracked and title != "":
			says.hint(tr("New: %s") % title, tr("Open Quests to follow it."))
	if not new.is_empty() or was != p.tracked or list.size() != _known.size():
		stale()
		changed.emit()
	_look()


## Those your quests are about stay in the world, on their island, and are not forgotten (world_gen.gd pin).
func _pin() -> void:
	var p := _p()
	var gen := _gen()
	var want := all_people()
	for a: Dictionary in p.asks.values():
		for k: String in ["target", "giver_id"]:
			if a.has(k):
				want[str(a[k])] = true
	for key: String in p.asks:
		if not p.asks[key].has("board"):
			want[key.trim_prefix("chain_").trim_prefix("cargo_")] = true
	for s: Dictionary in p.stories.values():
		for c: Dictionary in s.cast.values():
			if str(c.get("id", "")) != "":
				want[str(c.id)] = true
	if not p.job.is_empty() and is_instance_valid(p.job.get("boss")):
		want[str(p.job.boss.id)] = true
	for id: String in _pinned.keys():
		if not want.has(id):
			gen.pin(id, false)
			_pinned.erase(id)
	for id: String in want:
		if not _pinned.has(id) or not gen.pinned(id):
			gen.pin(id, true)
			_pinned[id] = true
