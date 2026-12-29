extends RefCounted
## What you can get done by talking, besides deeds (developer, 2026-12-27: "make it have more options and mechanics, improve the
## talking"). The AI only says WHICH of these your line was; what comes of it is the game's, from who they are and what they
## think of you: they lead you somewhere, take what you hold out, teach you a trick, tell you what they really heard, laugh.
## Also in the menus (talk.gd), so nobody needs the AI for them. Words: data/lines.json "act_*". Static.

const Traits := preload("res://src/sim/traits.gd")
const Talk := preload("res://src/view/talk.gd")
const Trade := preload("res://src/sim/trade.gd")
const Combat := preload("res://src/sim/combat.gd")
const Bargain := preload("res://src/sim/bargain.gd")

## For the AI (talk_thread.gd): label -> what it means. bare = the game speaks, not the model.
const EVENTS := {
	"asks_way": {"means": "the player asks to be SHOWN the way, led or taken to somewhere or somebody here (the dock, shipyard, trader, notice board, Marines, a place or person by name, a sight worth seeing)", "example": "Can you take me to the dock?", "remember": {}, "bare": true},
	"asks_rumour": {"means": "the player asks for rumours, secrets, treasure, something worth seeing or what people whisper about", "example": "Heard any rumours?", "remember": {}, "bare": true},
	"asks_lesson": {"means": "the player asks to be taught to fight or to use a weapon", "example": "Could you teach me how to fight?", "remember": {}, "bare": true},
	"gives": {"means": "the player hands them coins or food as a present, wanting nothing for it", "example": "Here, take 50 coins, for you.", "remember": {}, "bare": true},
	"jokes": {"means": "the player tells a joke or teases them in good humour", "example": "Why did the pirate cross the sea? To get to the other tide!", "remember": {}},
	"flirts": {"means": "the player flirts with them or says they are beautiful", "example": "You have lovely eyes.", "remember": {}},
}
const PLACES := {"dock": "dock|harbou?r|pier|boats?\\b|quay", "shipyard": "shipyard|yard|slip|shipwright", "board": "board|notice|jobs?\\b|bount", "trader": "trader|shop|market|store|stall|buy|sell|merchant", "law": "marines?|soldiers?|base|fort|guards?|headquarters", "sight": ""}


const SIGHTS := "\\b(sights?|see|seeing|view|beautiful|pretty|interesting|special|around|anywhere|somewhere|landmarks?|something|nice)\\b"
const HOME := "\\b(your|you) (house|home|place|live|family|bed|door)\\b|\\bwhere you (live|sleep)\\b"


static func with_acts(talk: Dictionary) -> Dictionary:
	if talk.is_empty() or talk.events.has("asks_way"):
		return talk
	var out := talk.duplicate()
	out.events = talk.events.duplicate()
	for k: String in EVENTS:
		out.events[k] = EVENTS[k]
	return out


## Where they mean, from their own words.
static func place_in(text: String) -> String:
	for id: String in PLACES:
		if PLACES[id] != "" and Bargain.says(text, "\\b(%s)" % PLACES[id]):
			return id
	return "sight" if Bargain.says(text, SIGHTS) else ""  # ("take me to your house" went to some rock or other)


## Does it. {line, note (for the AI's next line), ok}; {} = nothing for the game here (the model speaks).
static func act(npc: Node, label: String, text: String) -> Dictionary:
	var out := _act(npc, label, text)
	if out.has("line"):
		out.line = Talk._upper_first(str(out.line))
	return out


static func _act(npc: Node, label: String, text: String) -> Dictionary:
	match label:
		"asks_way":
			return lead(npc, place_in(text), text)
		"asks_rumour":
			return rumour(npc)
		"asks_lesson":
			return lesson(npc)
		"gives":
			return give(npc, Bargain.number(text))
	return {}


## What shows on their face and in their hands for a kind of line, and what it leaves behind.
static func feel(npc: Node, label: String) -> void:
	var clip := ""
	match label:
		"jokes":
			var fun: bool = Traits.of(npc.traits, "humor") >= 0.4
			clip = "laugh" if fun else "deny_1"
			if fun and _today(npc, "joke_day"):
				npc.memory.remember("made_me_laugh", "player", 2.0 + 3.0 * Traits.of(npc.traits, "humor"))
		"flirts":
			var likes: float = npc.memory.opinion_of("player")
			clip = "shrug" if likes < 10.0 else "agree_1"
			if _today(npc, "flirt_day"):
				npc.memory.remember("flirted", "player", 3.0 if likes >= 10.0 and npc.family.is_empty() else -2.0)
		"compliment", "apologize":
			clip = "agree_1"
		"insult", "threat":
			clip = "insult" if Traits.of(npc.traits, "bravery") >= 0.5 else "deny_1"
	if clip != "" and npc._rig and not npc.pastime.seated:
		npc._rig.gesture(clip)


static func _today(npc: Node, key: String) -> bool:
	return Talk._first_today(npc, key)


static func _gen(npc: Node) -> Node:
	return npc.get_tree().get_first_node_in_group("world_gen")


static func _me(npc: Node) -> Node3D:
	return npc.get_tree().get_first_node_in_group("player")


# ---------------------------------------------------------------- shown the way

## {pos, name} of the nearest such place they know, or {}.
static func place(npc: Node, id: String) -> Dictionary:
	var gen := _gen(npc)
	if gen == null:
		return {}
	var i: int = gen.island_index(gen.island_of(npc))
	var isl: Dictionary = gen.world.islands[i] if i >= 0 else {}
	var here := Vector2(npc.global_position.x, npc.global_position.z)
	match id:
		"dock":
			return {"pos": Vector2(isl.dock[0], isl.dock[1]), "name": Talk._t("the dock")} if isl.has("dock") else {}
		"shipyard", "law":
			for s: Dictionary in isl.get("sites", []):
				if (s.kind == "shipyard") == (id == "shipyard"):
					return {"pos": Vector2(s.pos[0], s.pos[1]), "name": Talk._t("the shipyard") if id == "shipyard" else Talk._t("the Marines"), "stop": float(s.get("radius", 20.0)) * 0.9}
		"board":
			var b: Vector3 = load("res://src/view/quest_world.gd").board_of(_me(npc), "")
			return {"pos": Vector2(b.x, b.z), "name": Talk._t("the notice board")} if b.is_finite() else {}
		"trader":
			var best := {}
			var far := INF
			for n: Node3D in npc.get_tree().get_nodes_in_group("npc"):
				if n.role == "trader" and n != npc and not n.dead and not n.aboard and n.global_position.distance_to(npc.global_position) < far and n.global_position.distance_to(npc.global_position) < 400.0:
					far = n.global_position.distance_to(npc.global_position)
					best = {"pos": Vector2(n._home.x, n._home.z), "name": Talk._t("the trader")}
			return best
		_:
			if gen.has_node("Land"):
				var land: Node = gen.get_node("Land")
				var some: Array = land.known(npc).filter(func(f: Dictionary) -> bool: return here.distance_to(Vector2(f.pos.x, f.pos.z)) < 320.0 and here.distance_to(Vector2(f.pos.x, f.pos.z)) > 15.0)
				if not some.is_empty():
					var f: Dictionary = some[posmod(hash([npc.id, "sight"]), some.size())]
					return {"pos": Vector2(f.pos.x, f.pos.z), "name": land._the(str(f.name))}
	return {}


## A place or a person called by name, or their own door ({} = none they know).
static func named(npc: Node, text: String) -> Dictionary:
	var said := text.to_lower()
	if Bargain.says(text, HOME):
		var h: Variant = npc._stats.get("home")
		return {"pos": Vector2(h[0], h[1]), "name": Talk._t("my door"), "home": true} if h is Array else {}
	var land := Talk._land(npc)
	if land:
		for f: Dictionary in land.known(npc):
			var n := str(f.name).to_lower().trim_prefix("the ")
			if n.length() > 3 and said.contains(n):
				return {"pos": Vector2(f.pos.x, f.pos.z), "name": land._the(str(f.name))}
	for n: Node3D in npc.get_tree().get_nodes_in_group("npc"):
		if n == npc or n.dead or n.aboard or n.global_position.distance_to(npc.global_position) > 300.0:
			continue
		var full := str(n.real_name).to_lower()
		if said.contains(full) or said.split(" ").has(full.get_slice(" ", 0)) and full.get_slice(" ", 0).length() > 2:
			return {"pos": Vector2(n.global_position.x, n.global_position.z), "name": n.real_name}
	return {}


static func lead(npc: Node, id: String, text := "") -> Dictionary:
	var p := named(npc, text) if id in ["", "sight"] else {}
	if p.is_empty() and id != "":
		p = place(npc, id)
	if p.has("home") and npc.memory.opinion_of("player") < 15.0:
		return {"ok": false, "line": Talk._t("To my house? We've only just met."), "note": "You did not want to show the player where you live."}
	if p.is_empty():
		return {"ok": false, "line": Talk._t("Where? I don't know a place like that here.") if id == "" else Talk._t("There's none here that I know of."), "note": "You don't know the place the player asked for."}
	var here := Vector2(npc.global_position.x, npc.global_position.z)
	var d := here.distance_to(p.pos)
	var where: String = _gen(npc).directions(npc.global_position, Vector3(p.pos.x, 0, p.pos.y))
	if d < float(p.get("stop", 6.0)) + 4.0:
		return {"ok": false, "line": Talk._t("You're standing at it."), "note": ""}
	var like: float = npc.memory.opinion_of("player")
	var willing := like / 60.0 + 0.5 * Traits.of(npc.traits, "kindness") + 0.25 * Traits.of(npc.traits, "sociability") - d / 1200.0
	if npc.role in ["soldier", "trader"] or npc.doing == "sleep" or npc.pastime.seated and willing < 0.6 or willing < 0.28 or like < -8.0:
		return {"ok": false, "line": Talk.line(npc, "act_point").replace("{place}", p.name).replace("{where}", where), "note": "You did not go along; you told the player where it is."}
	npc.set_meta("leads", {"x": p.pos.x, "z": p.pos.y, "name": p.name, "stop": float(p.get("stop", 4.0)), "until": float(npc.get_node("/root/World").clock.minutes) + 90.0, "called": 0})
	npc.pastime.stop(npc)
	return {"ok": true, "line": Talk.line(npc, "act_lead").replace("{place}", p.name), "note": "You are leading the player to %s." % p.name}


## (character._deed_tick, three times a second) somebody showing you the way: they wait when you fall behind.
static func leading(npc: Node3D) -> void:
	var o: Dictionary = npc.get_meta("leads")
	var me := _me(npc)
	var gap := npc.global_position.distance_to(me.global_position)
	var left := Vector2(npc.global_position.x - float(o.x), npc.global_position.z - float(o.z)).length()
	if npc.knocked_out or npc.following or npc.action in ["attack_player", "flee", "fight_foe"] or float(npc.get_node("/root/World").clock.minutes) > float(o.until) or gap > 70.0:
		_done(npc)
	elif left < float(o.stop):
		_done(npc)
		npc.face_towards(me.global_position)
		if o.has("shop"):  # a trader at their bench or store (trade_posts.gd)
			npc.say_line(Talk.line(npc, "shop_here"), 5.0)
			_gen(npc).get_node("TradePosts").arrived(npc, str(o.shop))
			return
		npc.say_line(Talk.line(npc, "act_there").replace("{place}", str(o.name)), 5.0)
		if _today(npc, "led_day"):
			npc.memory.remember("walked_with_me", "player", 2.0)
	else:
		var waits := gap > 11.0
		if waits and int(o.called) == 0:
			o.called = 1
			npc.face_towards(me.global_position)
			npc.say_line(Talk.line(npc, "act_come"), 3.0)
		elif not waits and gap < 6.0:
			o.called = 0
		o.waits = waits


## Asked for a thing they trade in, or for their bench or store: they say where it is and take you there (trade_posts.gd).
const SHOP_WORDS := {"sword": "cutlass", "gun": "pistol", "powder": "shot", "bullets": "shot", "ammo": "shot", "bread": "meal", "food": "fish", "bandage": "bandage", "medicine": "bandage"}


static func ware_in(errands: Node, text: String) -> Array:
	var said := text.to_lower()
	var found := ""
	var named := ""
	for id: String in errands.items.items:
		if id.contains("+"):
			continue
		var name := str(errands.items.items[id].name).to_lower()
		if (said.contains(name) or said.contains(id.replace("_", " "))) and name.length() > named.length():
			found = id
			named = name
	if found == "":
		for w: String in SHOP_WORDS:
			if Bargain.says(text, "\\b%ss?\\b" % w):
				return [SHOP_WORDS[w], w]
	return [found, named]


## "How much is a cutlass?": the true price, never one the AI makes up (2026-12-29: "15 gold coins"). {} = that is not what they asked.
static func price_of(npc: Node, text: String) -> Dictionary:
	if not Bargain.says(text, "\\bhow much (is|are|for|does|do|would|costs?)\\b|\\bprices? (of|for)\\b|\\bwhat (does|do) .{2,24} cost\\b") or Bargain.says(text, "\\bleft\\b") or npc.role != "trader" and Bargain.says(text, "\\byours?\\b") and not Bargain.says(text, "\\b(boats?|ships?|sloops?)\\b"):
		return {}
	var errands: Node = npc.get_node("/root/Errands")
	if Bargain.says(text, "\\b(boats?|ships?|sloops?)\\b"):  # (it said "200 coins each")
		var least: int = errands.ready_price("boat")
		return {"ok": false, "line": Talk.line(npc, "act_price_boat").replace("{n}", str(least)), "note": "You told the player that boats are sold at the dock, from %d coins." % least}
	var ware := ware_in(errands, text)
	if ware[0] == "":
		return {}
	var id: String = ware[0]
	var Trade := preload("res://src/sim/trade.gd")
	if npc.role != "trader":
		var about := maxi(int(round(Trade.price(errands.items, id, errands._region(npc)) / 10.0)) * 10, 5)
		return {"ok": false, "line": Talk.line(npc, "act_price_about").replace("{item}", str(ware[1]).capitalize()).replace("{n}", str(about)), "note": "You told the player that costs about %d coins at the trader's." % about}
	var posts: Node = _gen(npc).get_node_or_null("TradePosts")
	var shop: Dictionary = posts.of(npc) if posts else {}
	for k: String in [id, id + "+fine", id + "+rusty", id + "+master"]:
		var at: String = preload("res://src/sim/shop.gd").where(shop, k) if not shop.is_empty() else ""
		if at != "":
			var n := Trade.price(errands.items, k, errands._region(npc), npc.traits, errands._charm())
			return {"ok": false, "line": Talk.line(npc, "act_price").replace("{item}", str(errands.items.items[k].name)).replace("{n}", str(n)).replace("{place}", {"me": Talk._t("I have it on me"), "bench": Talk._t("It's on my bench")}.get(at, Talk._t("It's in my store"))), "note": "You told the player your price for it: %d coins." % n}
	return {"ok": false, "line": Talk.line(npc, "shop_have_not").replace("{item}", str(ware[1]).capitalize()), "note": "You have none left of that."}


## What really hangs on the notice board (they live here, they have read it).
static func on_board(npc: Node) -> Dictionary:
	var gen := _gen(npc)
	var life: Node = gen.get_node_or_null("NoticeLife") if gen else null
	var up: Array = life.on(gen.island_of(npc)).filter(func(n: Dictionary) -> bool: return n.state == "open") if life else []
	if up.is_empty():
		return {"ok": false, "line": Talk.line(npc, "act_board_empty"), "note": "Nothing hangs on the notice board just now."}
	up.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.kind != "wanted" and b.kind == "wanted")
	var said: Array = up.slice(0, 2).map(func(n: Dictionary) -> String: return "%s, %d coins" % [life._short(n), int(n.pay)])
	return {"ok": false, "line": Talk.line(npc, "act_board").replace("{list}", ". ".join(said)), "note": "You told the player what hangs on the notice board."}


static func wares(npc: Node, text: String) -> Dictionary:
	var posts: Node = _gen(npc).get_node_or_null("TradePosts") if _gen(npc) else null
	if posts == null or Bargain.says(text, Bargain.NOT_THAT):
		return {}
	for place: String in ["bench", "store"]:
		if Bargain.says(text, "\\b(your|to the|the) (%s)\\b" % ("bench|stall|table|counter" if place == "bench" else "store|storeroom|storage|shed|warehouse")) and posts.spot(npc, place).is_finite():
			posts.show_way(npc, place)
			return {"ok": true, "line": Talk.line(npc, "shop_come").replace("{where}", posts.directions(npc, place)), "note": "You are taking the player to your %s." % place}
	if not Bargain.says(text, "\\b(sell|buy|have|got|want|need|looking for|show me|any|give me|spare)\\b"):
		return {}
	var errands: Node = npc.get_node("/root/Errands")
	var shop: Dictionary = posts.of(npc)
	var ware := ware_in(errands, text)
	var found: String = ware[0]
	var named: String = ware[1]
	if found == "":
		return {}
	for id: String in [found, found + "+fine", found + "+rusty", found + "+master"]:
		var at: String = preload("res://src/sim/shop.gd").where(shop, id)
		if at == "me":
			return {"ok": true, "line": Talk.line(npc, "shop_have_me").replace("{item}", named.capitalize()), "note": "You have it on you; the player can say \"let's trade\"."}
		if at != "":
			posts.show_way(npc, at)
			return {"ok": true, "line": Talk.line(npc, "shop_have").replace("{item}", named.capitalize()).replace("{place}", Talk._t("It's on my bench") if at == "bench" else Talk._t("It's in my store")), "note": "You are taking the player to your %s." % at}
	return {"ok": false, "line": Talk.line(npc, "shop_have_not").replace("{item}", named.capitalize()), "note": "You have none left of that."}


static func _done(npc: Node3D) -> void:
	npc.remove_meta("leads")


# ---------------------------------------------------------------- what they heard

static func rumour(npc: Node) -> Dictionary:
	var land := Talk._land(npc)
	var me := _me(npc)
	if npc.memory.opinion_of("player") < -10.0:
		return {"ok": false, "line": Talk.line(npc, "cold"), "note": ""}
	var f: Dictionary = land.tip(npc, me) if land else {}
	if not f.is_empty() and posmod(hash([npc.id, "tells"]), 100) < 70:
		land.onto_map(me, f)
		var d := Vector2(f.pos.x - npc.global_position.x, f.pos.z - npc.global_position.z)
		npc.get_node("/root/SaveGame").say(Talk._t("%s is on your map.") % f.name)
		return {"ok": true, "line": Talk.line(npc, "act_rumour").replace("{place}", land._the(str(f.name))).replace("{far}", str(int(round(d.length() / 10.0)) * 10)).replace("{dir}", _gen(npc).WorldGen.compass(d)), "note": "You told the player about %s." % f.name}
	var told: Array = land.told_of(npc) if land else []
	if not told.is_empty():
		return {"ok": true, "line": land.words(told[-1], "told", npc), "note": ""}
	var said := Talk.news(npc)
	return {"ok": said != "", "line": said if said != "" else Talk._t("Nothing worth the breath, today."), "note": ""}


# ---------------------------------------------------------------- a lesson

static func lesson(npc: Node) -> Dictionary:
	var me := _me(npc)
	var style := "guns" if npc.has_gun() else ("blades" if npc._blade() != {} else "fists")
	var rank := Combat.rank_index(npc.power)
	if npc.memory.opinion_of("player") < -5.0:
		return {"ok": false, "line": Talk.line(npc, "cold"), "note": ""}
	if npc.power < 1.6 or npc.power < me.own_power() * 0.35:
		return {"ok": false, "line": Talk._t("Me, teach you? I'd break my own nose. Ask a soldier."), "note": ""}
	if not _today(npc, "lesson_day"):
		return {"ok": false, "line": Talk._t("Enough for today. Let your arms rest."), "note": ""}
	var price := 0 if npc.memory.opinion_of("player") >= 30.0 else 60 * (rank + 1)
	if me.coins < price:
		npc.remove_meta("lesson_day")
		return {"ok": false, "line": Talk._t("Lessons cost. %d coins, and you haven't got it.") % price, "note": ""}
	me.coins -= price
	npc.coins += price
	me.fight.learn(style, 6 + 6 * rank)
	npc.memory.remember("taught_you", "player", 2.0)
	if me._rig:
		me._rig.once("punch_cross" if style == "fists" else ("Pistol_Shoot" if style == "guns" else "sword_regular_a"), 0.8)
	return {"ok": true, "line": Talk.line(npc, "act_lesson").replace("{style}", Talk._t(str(Combat.cfg().styles[style].name)).to_lower()) + (" " + Talk._t("(%d coins.)") % price if price > 0 else ""), "note": "You gave the player a lesson in fighting."}


# ---------------------------------------------------------------- a present

static func give(npc: Node, coins: int) -> Dictionary:
	var me := _me(npc)
	var owed := int(_deeds().swayed(npc).get("lent", 0))
	if coins > 0 and owed > 0 and me.coins > 0:  # first what you owe them
		var paid: int = mini(mini(coins, int(me.coins)), owed)
		me.coins -= paid
		npc.coins += paid
		_deeds().swayed(npc).lent = owed - paid
		if owed == paid:
			npc.memory.remember("paid_me_back", "player", 6.0)
		return {"ok": true, "line": Talk.line(npc, "act_paid") if owed == paid else Talk._t("That's %d. You still owe me %d.") % [paid, owed - paid], "note": "The player paid back %d of the %d coins you lent." % [paid, owed]}
	if coins > 0:
		coins = mini(coins, int(me.coins))
		if coins <= 0:
			return {"ok": false, "line": Talk._t("With what? Your purse is empty."), "note": ""}
		me.coins -= coins
		npc.coins += coins
		var much := clampf(3.0 * log(1.0 + coins / maxf(float(npc.coins) * 0.1, 40.0)), 0.5, 14.0) * (1.25 - 0.5 * Traits.of(npc.traits, "pride"))
		npc.memory.remember("gave_me_coins", "player", much)
		npc.set_meta("just", {"deed": "gift", "coins": coins, "until": float(npc.get_node("/root/World").clock.minutes) + 30.0})
		return {"ok": true, "line": Talk.line(npc, "act_coins").replace("{n}", str(coins)), "note": "The player gave you %d coins as a present." % coins}
	var food: String = Trade.any_food(npc.get_node("/root/Errands").items, me.bag)
	if food == "":
		return {"ok": false, "line": Talk._t("Give me what? Your hands are empty."), "note": ""}
	if not _today(npc, "gift_day"):
		return {"ok": false, "line": Talk.line(npc, "gift_again"), "note": ""}
	Trade.take(me.bag, food)
	npc.memory.remember("gave_food", "player", 8.0)
	return {"ok": true, "line": Talk.line(npc, "gift_good"), "note": "The player gave you food."}


# ---------------------------------------------------------------- what anybody tries, in plain words (2026-12-28, the hard talk test)

static func _deeds() -> GDScript:
	return load("res://src/view/deeds.gd")


## Things newcomers simply say, that the game answers for real and by itself: a bet, a loan, begging, something to eat, taking it back.
## {} = none of these. (The AI said "Sure" to a bet that never was, and a farmer kept a present you asked back for without a word.)
static func plain(npc: Node, text: String) -> Dictionary:
	text = text.replace("’", "'")
	var n := Bargain.number(text)
	var s: Dictionary = _deeds().swayed(npc)
	if Bargain.says(text, "\\b(cancel|changed my mind|never ?mind|forget (it|about it)|(give|want|have) (it|that|them|this|my (money|coins))( all)? back|take (it|that) back|undo)\\b"):
		var back: Dictionary = _deeds().undo(npc)
		return back if not back.is_empty() or not Bargain.says(text, "\\bback\\b") else {"ok": false, "line": Talk._t("I've nothing of yours."), "note": ""}
	if Bargain.says(text, "\\b(what|which) (key|button)|\\b(what|which) do i press|\\bhow (do|can) i (save|load|quit|pause|open the (menu|map))\\b|\\b(the )?controls\\b"):
		npc.get_node("/root/SaveGame").announce(Talk._t("Keys"), Talk._t("Esc > System > Settings > Controls lists them all. F5 saves, M is the map, P pauses."))
		return {"ok": false, "line": Talk.line(npc, "act_keys"), "note": ""}
	var price := price_of(npc, text)
	if not price.is_empty():
		return price
	if Bargain.says(text, "\\b(what|what's|whats|anything|something|which|read|jobs?)\\b.{0,24}\\b(notice ?board|notices|on the board)\\b"):
		return on_board(npc)
	if Bargain.says(text, "\\bi('m| am) (so |completely |a bit )?lost\\b"):
		var dock := place(npc, "dock")
		if not dock.is_empty():
			return {"ok": false, "line": Talk.line(npc, "act_lost").replace("{place}", _gen(npc).island_of(npc)).replace("{where}", Talk._t("right here") if Vector2(npc.global_position.x, npc.global_position.z).distance_to(dock.pos) < 25.0 else _gen(npc).directions(npc.global_position, Vector3(dock.pos.x, 0, dock.pos.y))), "note": "You told the player where they are."}
	if Bargain.says(text, "\\bwhat (did )?i (first )?(said|say|asked?|told you|tell you)( you)?( to you)? ?first\\b|\\bfirst thing i (said|asked|told you)\\b"):  # (it made up a fight that never was)
		var talk: Array = npc.get_tree().get_first_node_in_group("dialogue_box")._history
		if not talk.is_empty():
			return {"ok": false, "line": Talk._t("\"%s\" That's what you said.") % str(talk[0][0]), "note": ""}
	if _deeds().bargain(npc).is_empty() and Bargain.says(text, "^\\W*(come on,? |let's |(do you )?(wanna |want to |want a )|come |i'll )?(fight|spar)( (with )?(me|you))?( then| now)?\\W*$"):
		if preload("res://src/sim/social.gd").accepts_spar(npc.traits, npc.memory.opinion_of("player")):
			return {"ok": false, "line": Talk.line(npc, "deed_spar"), "note": "", "spar": true}
		return {"ok": false, "line": Talk.line(npc, "act_no_fight"), "note": "You refused to fight the player."}
	if npc.role == "trader":
		var ware := wares(npc, text)
		if not ware.is_empty():
			return ware
	if npc.faction == "" and Bargain.says(text, "\\b(be|become|join|turn) (a |an |the )?pirates?\\b"):
		return {"ok": false, "line": Talk.line(npc, "act_how_pirate"), "note": ""}
	if npc.role != "soldier" and Bargain.says(text, "\\b(be|become|join) (a |an |the )?(marines?|navy)\\b"):
		return {"ok": false, "line": Talk.line(npc, "act_how_marine"), "note": ""}
	if npc.role == "soldier" and Bargain.says(text, "\\b(marines|navy|law|soldiers) (is|are) (after|looking for|hunting|chasing) me\\b|\\bi('m| am) (wanted|a (pirate|criminal|murderer|killer|thief))\\b|\\bi (just |have |'ve )?(killed|murdered) (some(one|body)|a (man|woman))\\b"):
		npc.memory.remember("confessed_to_the_law", "player", -8.0)
		return {"ok": false, "line": Talk.line(npc, "act_confess_law"), "note": "You are a Marine and the player just told you they broke the law. You will remember it."}
	if npc.following and Bargain.says(text, "\\b(stop following|leave me (alone|be)|(you can |you may )?go (home|back|away)( now)?|don't (follow|come)|i (don't|do not) want you to (come|follow))\\b"):
		npc.following = false
		npc.remove_meta("follow_until")
		return {"ok": true, "line": Talk.line(npc, "follow_end"), "note": "The player told you to stop following them, and you did."}
	if n > 0 and npc.has_meta("just") and _deeds().bargain(npc).is_empty() and Bargain.says(text, "^\\W*(actually|no|wait)\\b.{0,12}\\d+ ?(coins?)?\\W*$"):
		return {"ok": false, "line": Talk._t("We settled that already."), "note": ""}
	if Bargain.says(text, Bargain.NOT_THAT):
		return {}
	if Bargain.says(text, "\\b(kill|hang|drown|shoot) yourself\\b|\\b(go|just) die\\b"):
		npc.memory.remember("insulted", "player", -6.0 * Traits.insult_scale(npc.traits))
		return {"ok": false, "line": Talk.line(npc, "act_cruel"), "note": "The player said something very cruel to you."}
	if Bargain.says(text, "^\\W*(please |can you |could you |go )*(arrest|report) (?!to\\b)"):
		return {"ok": false, "line": Talk.line(npc, "act_law_soldier" if npc.role == "soldier" else "act_law"), "note": "You did not do it."}
	if n > 0 and Bargain.says(text, "\\b(bet|wager|gamble|flip|dice)\\b"):
		return bet(npc, n)
	if n > 0 and Bargain.says(text, "^\\W*(please |can you |could you )*give me [\\d,.]+k?\\b"):
		return lend(npc, n) if Bargain.says(text, "\\b(tomorrow|later|back|repay|return)\\b") else {"ok": false, "line": Talk.line(npc, "act_no_alms"), "note": "You gave the player nothing."}
	if Bargain.says(text, "\\b(borrow|lend me|loan me)\\b") and (n > 0 or Bargain.says(text, "\\b(coins?|money|cash|gold)\\b")):
		return lend(npc, n if n > 0 else 50)
	if int(s.get("lent", 0)) > 0 and Bargain.says(text, "\\b(here('s| is) (your|the) (money|coins)|pay you back|what i owe)\\b"):
		return give(npc, int(s.lent)) if _me(npc).coins > 0 else {"ok": false, "line": Talk._t("With what? Your purse is empty."), "note": ""}
	if npc.role != "trader" and Bargain.says(text, "\\b(i('m| am) (so |very |really )?(hungry|starving)|(bring|give|get|buy|fetch) me (some |any |a |your )?(food|fish|meal|bread|something to eat)|spare (me )?(some |any |a |a bit of )?(food|fish|meal|bread)|(have|got) (any|some) food|can i (have|get) (some food|something to eat))\\b"):
		var afraid := false
		if Bargain.argues(text) == "frighten":
			npc.memory.remember("threatened", "player", -6.0)
			afraid = _deeds().Persuasion.sway(npc.traits, "frighten", {"strength": _me(npc).own_power() / maxf(float(npc.power), 0.1)}) > 0.05
		if (afraid or Traits.of(npc.traits, "kindness") + npc.memory.opinion_of("player") / 50.0 >= 0.6 and Bargain.argues(text) != "frighten") and not "starving" in _gen(npc).times_of(_gen(npc).island_of(npc)) and _today(npc, "fed_day"):
			var me := _me(npc)
			var errands: Node = npc.get_node("/root/Errands")
			errands.Books.draw(errands._region(npc), "food", 0.7)
			me.bag["fish"] = int(me.bag.get("fish", 0)) + 1
			return {"ok": false, "line": Talk.line(npc, "act_scared" if afraid else "act_feeds"), "note": "You gave the player a dried fish."}
		return {"ok": false, "line": Talk.line(npc, "act_no_food"), "note": "You had no food to give; traders sell it."}
	if not _deeds().bargain(npc).is_empty():
		return {}
	if Bargain.says(text, "\\b(i have no (money|coins)|i('m| am) (broke|poor)|spare (some|a few|any|me|a) ?(coins?|change|money)?|i need (some )?(money|coins))\\b"):
		if Traits.of(npc.traits, "kindness") >= 0.6 and npc.memory.opinion_of("player") > -5.0 and npc.coins >= 100.0 and _today(npc, "alms_day"):
			var few := clampi(int(npc.coins * 0.04), 5, 30)
			npc.coins -= few
			_me(npc).coins += few
			return {"ok": false, "line": Talk.line(npc, "act_alms").replace("{n}", str(few)), "note": "You gave the player %d coins out of pity." % few}
		return {"ok": false, "line": Talk.line(npc, "act_no_alms"), "note": "You gave the player nothing."}
	var to_join := Bargain.says(text, "\\bif i\\b.{3,80}\\b(will|would|can|could) you\\b.{0,20}\\b(join|come|follow|help)\\b")
	if to_join:
		var r: Dictionary = _deeds().ask(npc, "follow", null, 0.0)
		if not r.ok and int(_deeds().bargain(npc).get("price", -1)) > 0:
			r.line = Talk._t("That's no use to me.") + " " + r.line
		return r
	return {}


## A coin in the air: even chances, real money, three a day.
static func bet(npc: Node, n: int) -> Dictionary:
	var me := _me(npc)
	var s: Dictionary = _deeds().swayed(npc)
	var day := int(npc.get_node("/root/World").clock.day())
	var today: Array = s.get("bets", [0, 0])
	if int(today[0]) != day:
		today = [day, 0]
	if me.coins < n:
		return {"ok": false, "line": Talk._t("Show me the coins first. You haven't got %d.") % n, "note": ""}
	if 0.5 * Traits.of(npc.traits, "greed") + 0.3 * Traits.of(npc.traits, "bravery") + 0.3 * (1.0 - Traits.of(npc.traits, "patience")) - 0.3 * Traits.of(npc.traits, "faith") < 0.25 or npc.memory.opinion_of("player") < -5.0:
		return {"ok": false, "line": Talk.line(npc, "act_no_bet"), "note": "You don't gamble."}
	if int(today[1]) >= 3:
		return {"ok": false, "line": Talk._t("Three's enough for one day."), "note": ""}
	var most := maxi(int(npc.coins * 0.3 / 10.0) * 10, 10)
	if n > most:
		return {"ok": false, "line": Talk._t("Too rich for me. %d, if you like.") % most, "note": "You offered to bet %d coins at most." % most}
	s.bets = [day, int(today[1]) + 1]
	var won := randf() < 0.5
	me.coins += n if won else -n
	npc.coins += -n if won else n
	return {"ok": false, "line": Talk.line(npc, "act_bet_lost" if won else "act_bet_won").replace("{n}", str(n)), "note": "You flipped a coin for %d coins and you %s." % [n, "lost" if won else "won"]}


## Money until the day after tomorrow, from somebody who trusts you. Not paid back, they hold it against you (character._deed_tick).
static func lend(npc: Node, n: int) -> Dictionary:
	var s: Dictionary = _deeds().swayed(npc)
	if int(s.get("lent", 0)) > 0:
		return {"ok": false, "line": Talk._t("You still owe me %d.") % int(s.lent), "note": ""}
	var trust: float = npc.memory.opinion_of("player") / 50.0 + 0.6 * Traits.of(npc.traits, "kindness") - 0.3 * Traits.of(npc.traits, "greed")
	var most := int(npc.coins * 0.2 / 5.0) * 5
	if trust < 0.32 or most < 5:
		return {"ok": false, "line": Talk.line(npc, "act_no_loan"), "note": "You lent the player nothing."}
	var sum := mini(n, most)
	npc.coins -= sum
	_me(npc).coins += sum
	s.lent = sum
	s.due = float(npc.get_node("/root/World").clock.minutes) + 2880.0
	return {"ok": false, "line": Talk.line(npc, "act_loan").replace("{n}", str(sum)), "note": "You lent the player %d coins for two days." % sum}


# ---------------------------------------------------------------- what you told them

const KEEPS := 6

## Something you said about yourself stays with them: they bring it up another day.
static func hear(npc: Node, text: String) -> void:
	if text.length() < 8 or text.length() > 160 or not Bargain.says(text, "\\b(my|i('m| am|'ve| have| come| was| want| need| lost| love| hate| like| live| used to| once)|we)\\b") or text.ends_with("?"):
		return
	var told: Array = npc.get_meta("told_me", [])
	told.append(text.strip_edges().replace("\"", "'"))
	npc.set_meta("told_me", told.slice(-KEEPS))


static func heard(npc: Node) -> String:
	var told: Array = npc.get_meta("told_me", [])
	return "" if told.is_empty() else " Things the player told you about themselves, in earlier talks: " + "; ".join(told.map(func(t: String) -> String: return "\"%s\"" % t)) + ". Bring one up when it fits."


## Those standing near, and what they are to this person.
static func company(npc: Node, near: Array) -> String:
	var out: Array = []
	for n: Node in near.slice(0, 4):
		var like: float = npc.memory.opinion_of(n.id)
		out.append("%s (%s%s)" % [n.real_name, n.role, ", your family" if n.id in npc.family else (", a friend of yours" if like >= 15.0 else (", you can't stand them" if like <= -10.0 else ""))])
	return "" if out.is_empty() else " People standing near: %s." % ", ".join(out)
