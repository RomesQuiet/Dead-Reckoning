extends RefCounted
## Asking someone to do something for you: come along, beat someone up, rob them, kill them (developer, 2026-12-13).
## The rules are src/sim/persuasion.gd; this file gathers the facts from the world, shows the menus, pays, and starts
## the person on the deed (src/view/npcs/character.gd _deed_tick() finishes it). By menu (Say something > Ask them to
## do something) or in your own words to the AI (dialogue_box.say: label "asks_deed").

const Deal := preload("res://src/view/deal.gd")
const Persuasion := preload("res://src/sim/persuasion.gd")
const Traits := preload("res://src/sim/traits.gd")
const Talk := preload("res://src/view/talk.gd")
const Market := preload("res://src/sim/market.gd")
const Bargain := preload("res://src/sim/bargain.gd")

const NEAR := 45.0  ## who you can name: people they can see from where they stand
const NAMES := {"crew": "Sail with me: join my crew.", "follow": "Come with me for a day.", "attack": "Beat someone up for me.", "rob": "Rob someone for me.", "kill": "Kill someone for me.",
	"steal": "Steal something for me.", "threaten": "Frighten someone for me.", "apologise": "Tell someone I'm sorry.", "sail": "Sail my cargo and sell it.",
	"praise": "Speak well of me to someone.", "fetch": "Bring someone to me.", "betray": "Leave the side you serve.",
	"wait": "Wait here.", "go": "Go somewhere.", "show": "Dance, sing, kneel...", "give": "Give me half your money.", "forgive": "Forget what I did to you.", "reconcile": "Make peace with someone.",
	"shun": "Have nothing more to do with someone.", "distract": "Keep someone busy talking.", "look_away": "Look the other way for an hour.", "tell": "Take a message to someone.", "carry": "Take this to someone for me.", "trail": "Follow someone and tell me where they go."}
## The menu's pages (one list of twenty is no list).
const PAGES := [["Come with me, or go...", ["follow", "crew", "wait", "go", "betray"]], ["About somebody here...", ["fetch", "carry", "praise", "apologise", "distract", "trail", "reconcile", "shun"]],
	["Something rough...", ["attack", "threaten", "steal", "rob", "kill"]], ["For me...", ["give", "sail", "forgive", "look_away", "show"]]]
const SHOWS := {"dance": ["dance_simple", "dance_1"], "sing": ["singing"], "kneel": ["kneel"], "pray": ["pray"], "clap": ["clapping"], "laugh": ["laugh"], "salute": ["salute"], "sit": ["sit_ground_idle"], "jump": [], "turn": []}
const WAY_NAMES := {"reason": "Give them a good reason.", "flatter": "Tell them nobody else could do it.", "friend": "Ask it as a friend.", "pity": "Plead with them.", "frighten": "Frighten them.", "lie": "Tell them a lie."}
const BLAME := {"attack": 10.0, "rob": 15.0, "steal": 8.0, "threaten": 5.0, "kill": 30.0}  ## reputation lost with the law if they name you
const ERRANDS := ["steal", "threaten", "apologise", "praise", "fetch", "distract", "tell", "carry"]  ## walked over to, no fight
## Something they really have: off a trader's bench, else the weapon at their side, else their dinner out of the island's food ("" = nothing).
static func _lift(target: Node) -> String:
	var errands: Node = target.get_node("/root/Errands")
	var gen: Node = errands._gen()
	if target.role == "trader" and gen and gen.has_node("TradePosts"):
		return gen.get_node("TradePosts").steal(str(target.id), int(target.get_node("/root/World").clock.minutes))
	if target.weapon != "" and errands.items.items.has(target.weapon):
		var w: String = target.weapon
		target.weapon = ""
		return w
	return "fish" if errands.Books.draw_all(errands._region(target), "food", 0.7) else ""
const HOLD_RANGE := 120.0  ## your boat must be this near to hand over its cargo
const SEA_SPEED := 14.0  ## m per game minute (as the map's travel times)


## People this person could be sent after: awake, not you, not them, within NEAR. Nearest first.
static func people_near(npc: Node) -> Array:
	var out: Array = []
	for n: Node in npc.get_tree().get_nodes_in_group("npc"):
		if n != npc and not n.knocked_out and n.is_inside_tree() and n.global_position.distance_to(npc.global_position) < NEAR:
			out.append(n)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(npc.global_position) < b.global_position.distance_to(npc.global_position))
	return out.slice(0, 6)


## What persuasion.gd needs to know, from the world as it is now.
static func facts(npc: Node, deed: String, target: Node, offer: float) -> Dictionary:
	var world := npc.get_node("/root/World")
	var hour: float = world.clock.hour()
	var ask := {"deed": deed, "offer": offer, "purse": float(npc.coins), "like": npc.memory.opinion_of("player"),
		"moved": moved(npc, deed, target), "night": hour < 5.5 or hour >= 20.5, "storm": float(world.storm) > 0.4}
	if target != null:
		ask.target_like = npc.memory.opinion_of(target.id)
		ask.family = target.id in npc.family
		ask.strength = float(target.power) / maxf(float(npc.power), 0.1)
	return ask


## What they are to tell somebody, out of "tell that guy he's an idiot".
static func _words(text: String, name := "") -> String:
	var said := text
	if name != "":  # ("tell Kai Hook that ...": both names are his)
		said = RegEx.create_from_string("(?i)\\b%s\\b" % name).sub(said, name.get_slice(" ", 0))
	said = RegEx.create_from_string("(?i)^.*?\\blet ([a-z'-]+)(?: [a-z'-]+)? know ").sub(said, "tell $1 ")
	var m := RegEx.create_from_string("(?i)\\btell (?:(?:that|this|the) )?\\w+(?: and \\w+)*(?: (?:next to you|beside you|over there))? ?(?:that )?(.+)$").search(said)
	return m.get_string(1).strip_edges().replace("\"", "'").left(120) if m else ""


## Which of your errands is something for them: the key in player.asks ("" = none).
static func _yours_for(npc: Node, target: Node) -> String:
	var mine: Array = load("res://src/view/hand_over.gd").for_them(npc.get_tree().get_first_node_in_group("player"), target)
	return "" if mine.is_empty() else str(mine[0])


## You take it back, right after a deal or a present: {} = there was nothing. What is still to be done is not done, and your coins come back.
static func undo(npc: Node) -> Dictionary:
	var j: Dictionary = npc.get_meta("just", {})
	if j.is_empty() or float(j.until) < float(npc.get_node("/root/World").clock.minutes):
		return {}
	npc.remove_meta("just")
	var player := npc.get_tree().get_first_node_in_group("player")
	var back := mini(int(j.coins), int(npc.coins))
	if j.deed == "gift":
		if 0.5 * Traits.of(npc.traits, "honesty") + 0.5 * Traits.of(npc.traits, "kindness") + npc.memory.opinion_of("player") / 100.0 < 0.5:
			return {"ok": false, "line": Talk.line(npc, "act_keeps"), "note": "The player wanted their present back; you kept it."}
	elif j.deed == "follow":
		npc.following = false
		npc.remove_meta("follow_until")
	elif j.deed in ["wait", "go"]:
		npc.remove_meta("outing")
		npc._update_routine()
	elif j.deed == "trail":
		npc.remove_meta("trails")
		npc.remove_meta("outing")
		npc._update_routine()
	elif j.deed == "look_away":
		npc.remove_meta("blind_until")
	elif npc.has_meta("deed"):
		if is_instance_valid(npc.foe) and npc.foe.foe == npc:
			npc.foe.foe = null
		npc.foe = null
		for key: String in ["deed", "errand", "words"]:
			npc.remove_meta(key)
	else:
		return {"ok": false, "line": Talk._t("What's done is done."), "note": "It was too late to call it off."}
	npc.coins -= back
	player.coins += back
	var event := "gave_me_coins" if j.deed == "gift" else "hired_me"
	for k in range(npc.memory.entries.size() - 1, -1, -1):
		if npc.memory.entries[k].event == event and npc.memory.entries[k].about == "player":
			npc.memory.entries.remove_at(k)
			break
	return {"ok": false, "line": Talk.line(npc, "act_undone") if back > 0 else Talk.line(npc, "deed_dropped"), "note": "The player called it off and you gave back %d coins." % back}


## Who you mean, from your own words: somebody by name (whole words only: "also" is no Al), near first, else anybody of this island they
## know, who is then gone to; "him", "that man" = whoever you last spoke of, look at, or who stands nearest.
static func whom(npc: Node, text: String) -> Node:
	var near := people_near(npc)
	var W := preload("res://src/sim/whereabouts.gd")
	var hits := W.names_in(text, near.map(func(n: Node) -> String: return str(n.real_name)))
	if not hits.is_empty():
		return near[hits[0]]
	var far := _by_name(npc, text)
	if far.size() == 1:
		return far[0]
	if not far.is_empty():
		return null
	if Bargain.says(text, "\\b(next to you|beside you|over there|that|the one|those|him|her|them|nearest|closest)\\b"):
		var spoken_of: Node = load("res://src/view/asking.gd").spoken_of(npc) if Bargain.says(text, "\\b(him|her|them)\\b") else null
		if spoken_of != null and spoken_of != npc and not spoken_of.dead:
			return spoken_of
		var cam := npc.get_viewport().get_camera_3d()
		for n: Node3D in near:
			if cam and (-cam.global_basis.z).dot(cam.global_position.direction_to(n.global_position + Vector3.UP * 1.1)) > 0.985:
				return n
		return near[0] if not near.is_empty() else null
	if Bargain.says(text, "\\b(everyone|everybody|them all)\\b") and not near.is_empty():
		return near[0]
	return null


## People of this island they could go to by name, near or far: those they know.
static func _by_name(npc: Node, text: String) -> Array:
	var A: GDScript = load("res://src/view/asking.gd")
	return A.refs(npc, text).filter(func(r: Dictionary) -> bool: return r.node != null and not r.node.dead and not r.node.aboard and A.knows(npc, r) != "").map(func(r: Dictionary) -> Node: return r.node)


## Several at once: "tell Anna and Kai that ..." (peaceful errands: one after the other).
static func others(npc: Node, text: String, first: Node) -> Array:
	var W := preload("res://src/sim/whereabouts.gd")
	var near := people_near(npc)
	var out: Array = W.names_in(text, near.map(func(n: Node) -> String: return str(n.real_name))).map(func(i: int) -> Node: return near[i])
	for n: Node in _by_name(npc, text):
		if not n in out:
			out.append(n)
	return out.filter(func(n: Node) -> bool: return n != first and text.to_lower().contains(str(n.real_name).to_lower().get_slice(" ", 0))).slice(0, 3)


## Nobody found for a name: what they say to that.
static func _who_line(npc: Node, text: String) -> String:
	var A: GDScript = load("res://src/view/asking.gd")
	var all: Array = A.refs(npc, text)
	var some := all.filter(func(r: Dictionary) -> bool: return A.knows(npc, r) != "")
	if some.size() > 1:
		return Talk.line(npc, "ask_go_which").replace("{name}", str(some[0].name).get_slice(" ", 0)).replace("{list}", Talk._t(", or ").join(some.slice(0, 3).map(func(r: Dictionary) -> String: return "%s (%s)" % [r.name, r.role])))
	if all.size() >= 1:
		return Talk.line(npc, "ask_go_unknown").replace("{name}", str(all[0].name))
	return Talk._t("Who? Tell me the name, or show me who you mean.")


## The game's whole answer: judges, and on a yes takes the coins and starts the deed. Returns {ok, line, note}:
## `line` = what they say, `note` = what the game decided, in words for the AI's reply.
## A price once named stands for a day (npc meta "bargain"): asked again, it is the same or better, and a plain yes takes it (answer()).
## with = {text: your own words (an argument in them counts), where: {pos, name}, show: what to perform}.
static func ask(npc: Node, deed: String, target: Node, offer: float, with := {}) -> Dictionary:
	if npc.aboard and not deed in ["give", "forgive", "reconcile", "shun", "betray", "other"]:
		return {"ok": false, "line": Talk._t("Out here? Ask me again when we're ashore."), "note": "You are at sea; that has to wait for land."}
	if deed == "other":
		return _other(npc, str(with.get("text", "")))
	var player := npc.get_tree().get_first_node_in_group("player")
	offer = clampf(offer, 0.0, float(player.coins))
	if not bargain(npc).is_empty() and bargain(npc).deed != deed:
		npc.remove_meta("bargain")  # (that is off the table: the next "yes" is about this)
	if deed in Persuasion.TARGETED and target == null:
		return {"ok": false, "line": _who_line(npc, str(with.get("text", ""))), "note": "The player did not say who; ask them who they mean."}
	if deed == "betray" and npc.faction == "":
		return {"ok": false, "line": Talk._t("I serve nobody. There's no one to leave."), "note": "You serve no faction, so there is nothing to leave."}
	if deed == "follow" and npc.following:
		return {"ok": false, "line": Talk._t("I'm with you already."), "note": "You are already going with the player."}
	if deed == "carry" and _yours_for(npc, target) == "":
		return {"ok": false, "line": Talk._t("Bring them what? You have nothing for %s that I can see.") % target.display_name, "note": "The player has nothing to give you for that person."}
	if deed == "tell" and _words(str(with.get("text", "")), str(target.real_name)) == "":
		return {"ok": false, "line": Talk._t("And what do I say?"), "note": ""}
	if deed == "go" and with.get("where", {}).is_empty():
		var acts: GDScript = load("res://src/view/talk_acts.gd")
		var said := str(with.get("text", "your home"))
		var to: Dictionary = acts.named(npc, said)
		if to.is_empty():
			to = acts.place(npc, acts.place_in(said)) if acts.place_in(said) != "" else {}
		if to.is_empty():
			to = acts.named(npc, "your home")  # ("go away" = home)
		if to.is_empty():
			to = {"pos": Vector2(npc._home.x, npc._home.z), "name": Talk._t("my door")}
		with = with.merged({"where": to}, true)
	if deed == "show" and not with.has("show"):
		with = with.merged({"show": _shown_in(str(with.get("text", "")))}, true)
	if deed == "give" and (npc.memory.has_about("gave_you_money", "player") or npc.coins < 20.0):
		return {"ok": false, "line": Talk._t("You've had all you'll get from me.") if npc.coins >= 20.0 else Talk._t("Half of nothing? Look at me."), "note": "You have no more money for the player."}
	if deed == "forgive" and npc.memory.opinion_of("player") >= 0.0 and not _wronged(npc):
		return {"ok": false, "line": Talk._t("Forget what? You've done nothing to me."), "note": "You hold nothing against the player."}
	if deed == "crew":
		var no := _no_room(npc, player)
		if no != "":
			return {"ok": false, "line": Talk._t(no), "note": "You can't join the player's crew: " + no}
	var way := Bargain.argues(str(with.get("text", "")))
	if way != "" and _day(npc) != int(swayed(npc).used.get(way, -99)):
		_sway(npc, way, deed, target)  # (the reason you gave with it counts)
	var was := bargain(npc)
	var same: bool = not was.is_empty() and was.deed == deed and was.target == target
	var about := facts(npc, deed, target, offer)
	var verdict := Persuasion.judge(npc.traits, about)
	if deed == "crew" and npc.faction != "" and verdict.ok:  # sworn to serve: they leave that side for you, or they don't come
		about.deed = "betray"
		verdict = Persuasion.judge(npc.traits, about)
	if deed == "crew" and npc.navigation > 0.0 and not verdict.never:  # (a navigator knows what the trade pays)
		var price: int = npc.get_node("/root/Errands")._box().navigator_price(npc)
		verdict = {"ok": offer >= price or float(about.moved) >= 0.9, "never": false, "price": price, "why": "not_enough"}
	if deed == "show" and with.get("show", "") in ["jump", "turn", "laugh", "clap", "sit", "salute"] and float(about.like) > -5.0:
		verdict = {"ok": true, "never": false, "price": 0, "why": ""}  # (nobody sells a jump)
	if deed == "go" and Bargain.says(str(with.get("text", "")), "\\b(go away|get (lost|out)|leave)\\b") and float(about.like) > -20.0:
		verdict = {"ok": true, "never": false, "price": 0, "why": ""}  # (sent off: that costs you nothing but their liking)
		npc.memory.remember("sent_me_away", "player", -1.0)
		npc.remove_meta("bargain")
		start(npc, deed, target, with)
		return {"ok": true, "line": Talk.line(npc, "act_sent_off"), "note": "The player sent you away."}
	if same and not verdict.never and int(was.price) > 0:
		if offer >= int(was.price):
			if Traits.of(npc.traits, "honesty") >= 0.45:
				offer = float(was.price)  # (an honest one takes what they asked, no more)
			verdict.ok = true
		elif not verdict.ok:
			verdict.price = mini(int(was.price), int(verdict.price)) if int(verdict.price) > 0 else int(was.price)
			verdict.why = "not_enough"
	var line_far := ""
	var who: String = target.real_name if target and not target.is_queued_for_deletion() and (target.display_name != "Stranger" or target.global_position.distance_to(npc.global_position) > NEAR) else (target.display_name if target else "")
	if verdict.ok and deed == "sail" and boat_with_cargo(player) == null:
		return {"ok": false, "line": Talk._t("Bring your boat here with something in the hold, then we'll talk."), "note": "You would do it, but the player's boat with cargo is not here."}
	if verdict.ok and offer > 0.0 and not same and Traits.of(npc.traits, "honesty") >= 0.45:  # (you offered far too much: an honest one says what it is worth)
		var fair := int(Persuasion.judge(npc.traits, facts(npc, deed, target, 0.0)).price)
		if fair > 0:
			offer = minf(offer, fair)
	if verdict.ok:
		player.coins -= offer
		npc.coins += offer
		npc.remove_meta("bargain")
		swayed(npc).moved.erase(_key(deed, target))
		if deed == "crew" and npc.faction != "":
			start(npc, "betray", null)
		if offer <= 0.0 and Persuasion.DEEDS[deed].get("small", false):  # (a small thing for nothing is a small thing)
			npc.memory.remember("hired_me", "player", 0.5)
			start(npc, deed, target, with)
			if npc.has_meta("go_find"):
				line_far = " " + Talk.line(npc, "ask_go_find").replace("{name}", who)
			npc.set_meta("just", {"deed": deed, "coins": 0, "until": float(npc.get_node("/root/World").clock.minutes) + 30.0})
			return {"ok": true, "line": (Talk.line(npc, "act_sure") + line_far), "note": "You agreed to %s, for nothing." % _verb(deed)}
		npc.memory.remember("hired_me", "player", 4.0 + minf(offer / 500.0, 6.0))
		start(npc, deed, target, with)
		if npc.has_meta("go_find"):
			line_far = " " + Talk.line(npc, "ask_go_find").replace("{name}", who)
		npc.set_meta("just", {"deed": deed, "coins": int(offer), "until": float(npc.get_node("/root/World").clock.minutes) + 30.0})
		var pay := (" for %d coins" % int(offer)) if offer > 0 else ""
		return {"ok": true, "line": Talk.line(npc, "deed_crew" if deed == "crew" else "deed_yes") + line_far, "note": "You AGREED to %s%s%s and you are going to do it now." % [_verb(deed), (" " + who) if who != "" else "", pay]}
	if verdict.never:
		_table(npc, deed, target, -1, was if same else {}, with)
		return {"ok": false, "line": Talk.line(npc, "deed_never_" + verdict.why if Talk.lines().has("deed_never_" + verdict.why) else "deed_never"),
			"note": "You REFUSED to %s%s: no coins would make you do that, only very good words might (%s)." % [_verb(deed), (" " + who) if who != "" else "", verdict.why.replace("_", " ")]}
	if verdict.price > 0:
		_table(npc, deed, target, int(verdict.price), was if same else {}, with)
	if verdict.price > offer and verdict.why == "not_enough":
		return {"ok": false, "line": Talk.line(npc, "deed_price").replace("{price}", str(verdict.price)),
			"note": "You did not agree yet; you would do it for %d coins and said so." % verdict.price}
	var pool := "deed_no_fear" if verdict.why == "fear" else "deed_no_conscience"
	var line := Talk.line(npc, pool)
	if verdict.price > 0:
		line += " " + Talk.line(npc, "deed_price").replace("{price}", str(verdict.price))
	return {"ok": false, "line": line, "note": "You REFUSED to %s (%s); for %d coins you might." % [_verb(deed), verdict.why, verdict.price] if verdict.price > 0 else "You REFUSED."}


const NEW_DEED := "\\b(rob|steal|kill|murder|beat (up|him|her|them)|attack|hurt|punch|threaten|scare|sail (it|my|this)|sell my|apologi[sz]e|tell (him|her|them)|bring (him|her|me)|teach|show me|take me|present|gift|keep it|give you .* for (your|a|the))\\b"


## What you are haggling over with this person, or {}.
static func bargain(npc: Node) -> Dictionary:
	var b: Dictionary = npc.get_meta("bargain", {})
	if b.is_empty() or float(b.until) < float(npc.get_node("/root/World").clock.minutes) or (b.target != null and not is_instance_valid(b.target)):
		return {}
	return b


## Your line in the middle of a bargain (src/sim/bargain.gd reads it): a yes pays and it happens, a sum is an offer, big words
## are weighed, a no ends it. {} = it had nothing to do with it.
static func answer(npc: Node, text: String) -> Dictionary:
	var b := bargain(npc)
	if b.is_empty():
		return {}
	var said := Bargain.read(text)
	var player := npc.get_tree().get_first_node_in_group("player")
	if Bargain.says(text, "\\b(how much|how many coins|what('s| is| was) (the|your) price|what do you want for it)\\b") and said.number == 0:
		return {"ok": false, "line": Talk.line(npc, "deed_price").replace("{price}", str(b.price)) if int(b.price) > 0 else Talk.line(npc, "deed_never"), "note": ""}
	var way := Bargain.argues(text)
	if way != "" and said.number == 0 and not said.drop and not said.yes:
		return sway(npc, way)
	if int(b.price) <= 0 and (said.yes or said.wont_pay or said.proof):
		return {} if said.yes else sway(npc, "reason")  # (there is no price to talk about, only their mind)
	if said.drop:
		npc.remove_meta("bargain")
		return {"ok": false, "line": Talk.line(npc, "deed_dropped"), "note": ""}
	if Bargain.says(text, NEW_DEED) and not (said.yes and said.number == 0):
		return {}  # (they are asking for something else now)
	if said.number > 0 and Bargain.says(text, "\\b(to|if you|for you to|and you) (?!(come|join|follow|do (it|that|this)|help)\\b)[a-z]{2,}"):
		return {}  # (coins for something ELSE: "500 to say sorry to him" was taken for what lay on the table)
	if said.number > 0 and not said.wont_pay:
		if said.number > player.coins:
			return _short(npc, player, mini(int(b.price), int(said.number)) if int(b.price) > 0 else int(said.number))
		return ask(npc, b.deed, b.target, float(said.number), b.with)
	if b.proof and (said.yes or said.proof) and not Bargain.says(text, "\\bpay\\b"):
		return {"ok": false, "line": Talk.line(npc, "deed_spar"), "note": "", "spar": true}
	if said.yes:
		return _short(npc, player, int(b.price)) if player.coins < int(b.price) else ask(npc, b.deed, b.target, float(b.price), b.with)
	if said.wont_pay or said.proof:
		return _big_words(npc, player, b)
	return {}


static func _short(npc: Node, player: Node, price: int) -> Dictionary:
	return {"ok": false, "line": Talk.line(npc, "deed_short").replace("{price}", str(price)).replace("{have}", str(int(player.coins))), "note": ""}


## You won't pay, or you say you are worth more than coins: what they have heard of you may do, or a friendly fight for half; else the price stands.
static func _big_words(npc: Node, player: Node, b: Dictionary) -> Dictionary:
	var Social := preload("res://src/sim/social.gd")
	var like: float = npc.memory.opinion_of("player")
	if not b.tried:
		b.tried = true
		var level: int = preload("res://src/sim/progression.gd").level_for(player.xp)
		if Bargain.impressed(npc.traits, level, int(player.stats.charisma), like, Talk.standing(npc) in ["rep_good", "rep_navy"]) >= 0.5:
			b.price = maxi(int(b.price * 0.06) * 10, 10)
			npc.set_meta("bargain", b)
			return {"ok": false, "line": Talk.line(npc, "deed_moved").replace("{price}", str(b.price)), "note": ""}
		if Social.accepts_spar(npc._stats.traits, like):
			b.proof = true
			npc.set_meta("bargain", b)
			return {"ok": false, "line": Talk.line(npc, "deed_prove").replace("{price}", str(int(b.price) / 2)), "note": ""}
	npc.set_meta("bargain", b)
	return {"ok": false, "line": Talk.line(npc, "deed_unmoved").replace("{price}", str(b.price)), "note": ""}


## The friendly fight is over (character.end_spar): you won = half the price, as they said.
static func proved(npc: Node) -> void:
	var b := bargain(npc)
	if b.is_empty() or not b.proof:
		return
	b.proof = false
	b.price = maxi(int(b.price * 0.05) * 10, 10)
	npc.set_meta("bargain", b)
	npc.say_line(Talk.line(npc, "deed_proved").replace("{price}", str(b.price)), 7.0)


## Why somebody can't sign on, or "".
static func _no_room(npc: Node, player: Node) -> String:
	if npc.id in player.crew:
		return "I'm in your crew already, captain."
	if player.crew.size() >= int(npc.get_node("/root/Errands").crew_size):
		return "Your boat's full, captain. No room for me."
	return ""


static func _verb(deed: String) -> String:
	return {"follow": "come along with the player", "crew": "join the player's crew", "attack": "beat up", "rob": "rob", "kill": "kill", "steal": "steal from",
		"threaten": "frighten", "apologise": "take the player's apology to", "sail": "sail the player's cargo off and sell it",
		"praise": "speak well of the player to", "fetch": "bring to the player", "betray": "leave the side you serve", "wait": "wait here", "go": "go where the player says", "show": "do as the player asks", "give": "give the player half your money", "forgive": "forget what the player did to you",
		"reconcile": "make peace with", "shun": "turn your back on", "distract": "keep talking", "look_away": "look the other way", "tell": "take the player's words to", "carry": "bring the player's parcel to", "trail": "follow and watch"}[deed]


## Sets them going. The target sees them coming: the brave fight back, the rest run.
## Somebody on their knees who agrees to something gets up for it (and doesn't run from you).
static func _up(npc: Node) -> void:
	if npc.given_up:
		npc._gave_to = null
		npc.Mortal.stand(npc)


static func start(npc: Node, deed: String, target: Node, with := {}) -> void:
	var world := npc.get_node("/root/World")
	var now: float = world.clock.minutes
	npc.remove_meta("go_find")
	_up(npc)
	if deed in Persuasion.TARGETED and not deed in ["reconcile", "shun"] and with.get("found", false) != true:
		var more := others(npc, str(with.get("text", "")), target) if deed in ["tell", "apologise", "praise", "fetch"] and str(with.get("text", "")) != "" else []
		if not more.is_empty():
			npc.set_meta("next_errands", more.map(func(n: Node) -> Array: return [deed, str(n.id), str(with.get("text", ""))]))
		if deed == "carry":  # out of your bag, under their arm
			var key := _yours_for(npc, target)
			var p := npc.get_tree().get_first_node_in_group("player")
			load("res://src/view/hand_over.gd").out_of_bag(p, p.asks[key].kind)
			npc.set_meta("carries_for", key)
			var gen_ := npc.get_tree().get_first_node_in_group("world_gen")
			if gen_ and gen_.has_node("NoticeLife"):
				gen_.get_node("NoticeLife")._carry(npc)
		if target.global_position.distance_to(npc.global_position) > NEAR or not npc.sees(target.global_position) and target.global_position.distance_to(npc.global_position) > 14.0:
			seek_out(npc, deed, target, with)
			return
	match deed:
		"wait":
			npc.following = false
			_outing(npc, npc.global_position, 180.0)
			return
		"go":
			npc.following = false
			_outing(npc, Vector3(with.where.pos.x, npc.global_position.y, with.where.pos.y), 180.0)
			return
		"show":
			if with.get("show") == "jump":
				npc.velocity.y = 4.6
				return
			if with.get("show") == "turn":
				npc.pastime.start(npc, "show", {"clips": ["idle_foldarms"], "held": "", "weight": 1, "secs": [6, 8]}, null, 7.0)
				npc.pastime.yaw = npc.rotation.y + PI
				return
			npc.pastime.start(npc, "show", {"clips": SHOWS[with.get("show", "dance")], "held": "", "weight": 1, "secs": [18, 24]}, null, 24.0)
			return
		"give":
			var half := floorf(npc.coins * 0.5)
			npc.coins -= half
			npc.get_tree().get_first_node_in_group("player").coins += int(half)
			npc.memory.remember("gave_you_money", "player", -3.0)
			npc.get_node("/root/SaveGame").say(Talk._t("%s gave you %d coins.") % [npc.display_name, int(half)])
			return
		"forgive":
			npc.memory.entries.assign(npc.memory.entries.filter(func(e: Dictionary) -> bool: return e.about != "player" or e.weight >= 0.0))
			return
		"reconcile":
			npc.memory.entries.assign(npc.memory.entries.filter(func(e: Dictionary) -> bool: return e.about != target.id or e.weight >= 0.0))
			npc.memory.remember("made_peace", target.id, 10.0)
			target.memory.remember("made_peace", npc.id, 8.0)
			for pair: Array in [[npc, target], [target, npc]]:
				if pair[0].foe == pair[1]:
					pair[0].foe = null
				if pair[0].fright == pair[1]:
					pair[0].fright = null
			return
		"shun":
			npc.memory.remember("turned_against", target.id, -35.0)
			return
		"look_away":
			npc.set_meta("blind_until", now + 60.0)
			return
	if deed == "crew":
		npc.get_node("/root/Errands").sign_on(npc)
		return
	if deed == "follow":
		npc.following = true
		npc.set_meta("follow_until", float(world.clock.minutes) + 24.0 * 60.0)
		return
	if deed == "sail":
		_set_sail(npc)
		return
	if deed == "betray":  # Q7: they walk out on their side; their old comrades hold it against them
		var was: String = npc.faction
		npc.faction = ""
		npc._stats.faction = ""
		npc._stats.erase("faction_label")
		if npc.has_meta("soldier_of") or npc.has_meta("pirate_of"):  # off the muster roll too, and out of the squad
			npc.Mortal.quit_service(npc)
			var ships: Node = npc.get_tree().get_first_node_in_group("world_gen").get_node_or_null("OrderShips")
			for key: String in ships._squads if ships else {}:
				ships._squads[key].erase(npc)
			for key: String in ships.raids.parties if ships else {}:
				ships.raids.parties[key].bodies.erase(npc)
		elif npc.role in ["soldier", "pirate"]:
			npc.role = "sailor"
			npc._stats.role = "sailor"
		for n: Node in npc.get_tree().get_nodes_in_group("npc"):
			if n != npc and n.faction == was and was != "":
				n.memory.remember("deserted", npc.id, -20.0)
		npc.say_line(Talk.line(npc, "deed_betray"), 5.0)
		return
	if deed == "trail":
		npc.following = false
		npc.set_meta("trails", {"who": target, "until": now + 60.0, "saw": [], "from": target.global_position})
		return
	if deed == "tell":
		npc.set_meta("words", _words(str(with.get("text", "")), str(target.real_name)))
	if deed in ERRANDS:
		npc.set_meta("deed", deed)
		npc.set_meta("errand", target)
		return
	npc.foe = target
	npc.set_meta("deed", deed)
	if Traits.of(target.traits, "bravery") >= 0.5:
		target.foe = npc
	else:
		target.fright = npc


# ---------------------------------------------------------------- to somebody who is not here

static var _runners: Array = []  ## people on their way to somebody (they may be out of your sight, and go by the clock)

## They go to where they believe that person is (asking.gd), look about there, try the next place, and then do it.
static func seek_out(npc: Node, deed: String, target: Node, with: Dictionary) -> void:
	var A: GDScript = load("res://src/view/asking.gd")
	var now: float = npc.get_node("/root/World").clock.minutes
	var r: Dictionary = A.ref(target)
	var first: Dictionary = A.believed(npc, r, A.knows(npc, r))
	var tries: Array = [first.pos]
	for at: Vector2 in [r.work, r.home]:
		if tries.all(func(t: Vector2) -> bool: return t.distance_to(at) > 12.0):
			tries.append(at)
	npc.following = false
	npc.remove_meta("offers")
	npc.set_meta("go_find", {"who": target, "id": str(target.id), "deed": deed, "with": with, "tries": tries, "k": 0, "since": now, "until": now + 600.0, "there": -1.0, "from": Vector2(npc.global_position.x, npc.global_position.z)})
	target.set_meta("wanted_by", str(npc.id))
	_go_to(npc, tries[0])
	if not npc in _runners:
		_runners.append(npc)


static func _go_to(npc: Node, at: Vector2) -> void:
	_outing(npc, Vector3(at.x, npc.global_position.y, at.y), 600.0)


## (character._deed_tick, three times a second) looking for them.
static func finding(npc: Node3D) -> void:
	var g: Dictionary = npc.get_meta("go_find")
	var who: Variant = g.who
	var now: float = npc.get_node("/root/World").clock.minutes
	if not is_instance_valid(who) or who.dead or who.aboard or now > float(g.until):
		_not_found(npc)
		return
	if who.global_position.distance_to(npc.global_position) < 16.0 and not who.is_physics_processing():  # (they are there: awake, now somebody comes for them)
		npc.get_tree().get_first_node_in_group("world_gen")._set_active(who, true)
	if npc.global_position.distance_to(who.global_position) < 18.0 and npc.sees(who.global_position):
		_found(npc, who, g)
		return
	var at: Vector2 = g.tries[g.k]
	if Vector2(npc.global_position.x, npc.global_position.z).distance_to(at) < 5.0:
		if float(g.there) < 0.0:
			g.there = now
		elif now - float(g.there) > 12.0:  # not here: the next place
			g.there = -1.0
			g.k = int(g.k) + 1
			if int(g.k) >= g.tries.size():
				_not_found(npc)
			else:
				_go_to(npc, g.tries[g.k])


static func _found(npc: Node3D, who: Node3D, g: Dictionary) -> void:
	npc.remove_meta("go_find")
	npc.remove_meta("outing")
	who.remove_meta("wanted_by")
	_runners.erase(npc)
	npc._update_routine()
	start(npc, g.deed, who, g.with.merged({"found": true}, true))


static func _not_found(npc: Node3D) -> void:
	var g: Dictionary = npc.get_meta("go_find")
	var who: Variant = g.who
	var name := ""
	if is_instance_valid(who):
		who.remove_meta("wanted_by")
		name = str(who.real_name)
	npc.remove_meta("go_find")
	npc.remove_meta("outing")
	npc.remove_meta("next_errands")
	_runners.erase(npc)
	npc.following = true  # (they come and tell you)
	npc.set_meta("follow_until", float(npc.get_node("/root/World").clock.minutes) + 60.0)
	npc.set_meta("news_for_you", Talk.line(npc, "ask_go_lost").replace("{name}", name))
	_give_back(npc)


## What they carried for you and could not hand over.
static func _give_back(npc: Node3D) -> void:
	if not npc.has_meta("carries_for"):
		return
	var p := npc.get_tree().get_first_node_in_group("player")
	var a: Dictionary = p.asks.get(str(npc.get_meta("carries_for")), {})
	npc.remove_meta("carries_for")
	_empty_hands(npc)
	if not a.is_empty():
		load("res://src/view/hand_over.gd").into_bag(p, a.kind)


## They died with something of yours on them: it lies beside them (what they stole or found for you is in their bag).
static func fell(npc: Node3D) -> void:
	if not npc.has_meta("carries_for"):
		return
	var p := npc.get_tree().get_first_node_in_group("player")
	var a: Dictionary = p.asks.get(str(npc.get_meta("carries_for")), {}) if p else {}
	npc.remove_meta("carries_for")
	_empty_hands(npc)
	if not a.is_empty():
		preload("res://src/view/drops.gd").left(p, load("res://src/view/hand_over.gd").ITEM[a.kind], 1, npc.global_position + npc.global_basis.x * 0.6, "player")


static func _empty_hands(npc: Node3D) -> void:
	var it: Node = npc._model.get_node_or_null("Parcel") if npc.get("_model") else null
	if it:
		it.queue_free()
	npc.remove_meta("carries")


## (Errands, once a second) Those you can't see go by the clock: there once they had the time to walk it, back as long after.
static func far_tick(player: Node3D) -> void:
	for n: Variant in _runners.duplicate():
		if not is_instance_valid(n) or not n.has_meta("go_find"):
			_runners.erase(n)
			continue
		if n.is_physics_processing():
			continue
		var g: Dictionary = n.get_meta("go_find")
		var who: Variant = g.who
		var now: float = n.get_node("/root/World").clock.minutes
		if not is_instance_valid(who) or who.dead or who.aboard:
			_not_found(n)
			continue
		var way := Vector2(who.global_position.x, who.global_position.z).distance_to(g.from)
		var pace: float = maxf(float(n._stats.move_speed) * 0.5, 0.8)  # (a game minute is a second of theirs)
		if now - float(g.since) < way / pace or who.global_position.distance_to(player.global_position) < 60.0:
			continue
		n.global_position = who.global_position + Vector3(1.6, 0.2, 0.0)
		if g.deed in ERRANDS:
			n.remove_meta("go_find")
			n.remove_meta("outing")
			who.remove_meta("wanted_by")
			_runners.erase(n)
			if g.deed == "tell":
				n.set_meta("words", _words(str(g.with.get("text", "")), str(who.real_name)))
			arrive(n, g.deed, who)
			if g.deed == "fetch":  # both come: seen again where a road is out of your sight
				_bring_back(player, [n, who], way / pace)
		else:
			_found(n, who, g)


static var _coming: Array = []  ## [people, the game minute they are back]


static func _bring_back(player: Node3D, who: Array, minutes: float) -> void:
	_coming.append([who, float(player.get_node("/root/World").clock.minutes) + minutes])


static func come_tick(player: Node3D) -> void:
	var QW: GDScript = load("res://src/view/quest_world.gd")
	var gen := player.get_tree().get_first_node_in_group("world_gen")
	for c: Array in _coming.duplicate():
		if float(player.get_node("/root/World").clock.minutes) < float(c[1]) or player.get("_boat") != null:
			continue
		for k in 8:
			var at := Vector2(player.global_position.x, player.global_position.z) + Vector2.from_angle(randf() * TAU) * randf_range(35.0, 60.0)
			if gen.terrain.terrain.height(at.x, at.y) > 0.5 and gen.ground_ready(at.x, at.y) and QW.unseen(player, at):
				var i := 0
				for n: Variant in c[0]:
					if is_instance_valid(n) and not n.dead and not n.is_physics_processing():
						n.global_position = Vector3(at.x + i * 1.2, gen.terrain.terrain.height(at.x, at.y) + 0.3, at.y)
						n.set_meta("frozen_at", player.get_node("/root/World").clock.minutes)
					i += 1
				_coming.erase(c)
				break


## They reached the one you named (character.gd _deed_tick).
static func arrive(npc: Node, deed: String, target: Node) -> void:
	var world := npc.get_node("/root/World")
	var hour: float = world.clock.hour()
	_and_next(npc)
	if deed == "carry":  # your parcel, into their hands; the pay that was tied to it comes back to you
		var key := str(npc.get_meta("carries_for", ""))
		npc.remove_meta("carries_for")
		_empty_hands(npc)
		var p := npc.get_tree().get_first_node_in_group("player")
		if p.asks.has(key):
			var Hand: GDScript = load("res://src/view/hand_over.gd")
			Hand.into_bag(p, p.asks[key].kind)  # (for the time of one hand to the other)
			var had: int = p.coins
			npc.say_line(Talk._t("This is for you, from a friend of mine."), 4.0, false)
			Hand.deliver(p.get_node("/root/Errands"), key, target)
			var got: int = p.coins - had
			if got > 0:  # (they have it on them until they stand before you)
				p.coins -= got
				npc.coins += float(got)
				npc.set_meta("loot", got)
		return
	if deed == "tell":  # your very words, and what they think of them
		var words: String = npc.get_meta("words", "")
		npc.remove_meta("words")
		npc.say_line(Talk._t("I'm to tell you: \"%s\"") % words, 6.0)
		if Bargain.says(words, "\\b(idiot|fool|stupid|ugly|coward|hate|liar|pig|rat|smell|stink|dumb|moron|loser)"):
			target.memory.remember("insulted", "player", -6.0 * Traits.insult_scale(target.traits))
			target.say_line(Talk._t("They say WHAT?"), 4.0, false)
		return
	npc.say_line(Talk.line(npc, "deed_" + deed), 5.0)
	match deed:
		"distract":
			npc.set_meta("distracts", {"who": target, "until": float(world.clock.minutes) + 2.0, "next": 0.0})
			_outing(target, target.global_position, 2.5)  # (they stay for the chat)
			_outing(npc, npc.global_position, 2.5)
		"apologise":
			if target.memory.opinion_of("player") < 0.0 and not target.memory.has("apologised_for"):
				target.memory.remember("apologised_for", "player", 8.0)
		"praise":  # Q7: a good word from someone they trust counts more
			if not target.memory.has_about("heard_good_word", "player"):
				target.memory.remember("heard_good_word", "player", 3.0 + maxf(target.memory.opinion_of(npc.id), 0.0) / 10.0)
		"fetch":  # Q7: they come and find you, for an hour
			target.following = true
			target.set_meta("follow_until", float(world.clock.minutes) + 60.0)
		"threaten":
			target.memory.remember("threatened", "player", -10.0)
			if Traits.of(target.traits, "bravery") >= 0.5:
				target.foe = npc
			else:
				target.fright = npc
			caught(npc, deed, target, true)
		"steal":
			var item := _lift(target)
			if item == "":
				npc.say_line(Talk.line(npc, "deed_nothing"), 5.0)
				return
			npc.Bag.add(npc, item)  # (on them until it is in your hand)
			npc.set_meta("loot_item", item)
			var felt := Persuasion.noticed(npc.traits, target.traits, hour < 5.5 or hour >= 20.5)
			if felt:
				target.say_line(Talk.line(target, "deed_thief"), 4.0)
				target.foe = npc
			caught(npc, deed, target, felt)


## The next one on their list ("tell Anna and Kai ...").
static func _and_next(npc: Node) -> void:
	var list: Array = npc.get_meta("next_errands", [])
	if list.is_empty():
		return
	var one: Array = list.pop_front()
	if list.is_empty():
		npc.remove_meta("next_errands")
	var n: Node3D = load("res://src/view/asking.gd")._node(npc, str(one[1]))
	if n != null and not n.dead:
		npc.get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
			if is_instance_valid(npc) and is_instance_valid(n) and not npc.dead:
				start(npc, str(one[0]), n, {"text": "tell %s %s" % [str(n.real_name).get_slice(" ", 0), _words(str(one[2]))]}))


## Was it seen? Then they're questioned, and may give your name (information rule: only witnesses learn it).
## `target_knows`: the one it was done to can point them out too.
static func caught(npc: Node, deed: String, target: Node, target_knows := false) -> void:
	var seen: Array = []
	for n: Node in npc.get_tree().get_nodes_in_group("npc"):
		if n != npc and n != target and not n.knocked_out and n.is_physics_processing() and n.sees(npc.global_position):
			seen.append(n)
	if target_knows and not target.dead:
		seen.append(target)
	if seen.is_empty():
		return
	if not Persuasion.talks(npc.traits, npc.memory.opinion_of("player")):
		for w: Node in seen:
			w.memory.remember("saw_crime", npc.id, -30.0)
		return
	for w: Node in seen:
		w.memory.remember("hired_against", "player", -25.0)
	npc.say_line(Talk.line(npc, "deed_talked"), 5.0)
	var player := npc.get_tree().get_first_node_in_group("player")
	var law: String = npc.get_node("/root/Errands").law_of(npc.island)
	if law != "":
		player.change_reputation(law, -float(BLAME[deed]))


# ---------------------------------------------------------------- your cargo, sailed away and sold

static func boat_with_cargo(player: Node3D) -> Node3D:
	for b: Node3D in player.get_tree().get_nodes_in_group("boat"):
		if not b.cargo.is_empty() and b.global_position.distance_to(player.global_position) < HOLD_RANGE:
			return b
	return null


## They take the hold to the nearest other island, sell it as stolen goods go (0.6 of the price there) and keep a
## cut (a fifth, more for the dishonest). The voyage is saved on the player; they're out of the world meanwhile.
static func _set_sail(npc: Node) -> void:
	var player := npc.get_tree().get_first_node_in_group("player")
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	var boat := boat_with_cargo(player)
	var here := Vector2(npc.global_position.x, npc.global_position.z)
	var best: Dictionary = {}
	var far := INF
	var port := 0
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		var d := here.distance_to(Vector2(isl.pos[0], isl.pos[1]))
		if isl.name != gen.island_of(npc) and d < far:
			far = d
			best = isl
			port = i
	if best.is_empty():
		return
	var now: float = npc.get_node("/root/World").clock.minutes
	player.voyages.append({"who": String(npc.name), "name": String(npc.display_name), "region": String(best.get("id", "gen_%d" % port)),
		"port": String(best.name), "due": now + 60.0 + 2.0 * far / SEA_SPEED, "cargo": boat.cargo.duplicate(),
		"cut": 0.2 + 0.3 * (1.0 - Traits.of(npc.traits, "honesty"))})
	boat.cargo = {}
	boat.bought = {}  # (or stolen goods loaded later would pass for paid ones)
	# (they walk down to the dock and sail off in one of the island's boats: src/view/ferries.gd)
	var errands := npc.get_node("/root/Errands")
	errands.ferries.send_off(npc, _dock_of(npc), gen.island_index(gen.island_near(npc.global_position)))


static func _dock_of(npc: Node3D) -> Node3D:
	return load("res://src/view/ship_gifts.gd").dock_by(npc, npc.global_position, 7.0)


## Anyone back from a voyage pays up (called from Errands' tick).
static func voyages_tick(player: Node) -> void:
	if player.voyages.is_empty():
		return
	var now: float = player.get_node("/root/World").clock.minutes
	var gen := player.get_tree().get_first_node_in_group("world_gen")
	for v: Dictionary in player.voyages.duplicate():
		if v.has("share"):  # sold: they are on their way home, or home with your money
			_hand_over(player, v)
			continue
		if now < float(v.due) or gen == null:
			continue
		var region: Dictionary = gen.ledger.get(v.region, {})
		var total := 0.0
		for g: String in (v.cargo if not region.is_empty() else {}):
			total += float(v.cargo[g]) * Market.price(region, g) * 0.6
			Market.take(region, g, -float(v.cargo[g]))
		var share: int = player.get_node("/root/Errands").Books.take(region, total * (1.0 - float(v.cut)))  # (the island pays what it can)
		v.share = share
		v.cargo = {}
		var who := _voyager(player, v)
		if who == null:  # (nobody by that name in the world any more: the money went down with them)
			player.voyages.erase(v)
			gen.Books.give(region, float(share))
			continue
		who.coins += float(share)
		if who.aboard:
			player.get_node("/root/Errands").ferries.come_home(who, _home_dock(who, gen), gen.island_index(who.home_island))
		player.get_node("/root/SaveGame").say(Talk._t("%s is back from %s with %d coins for you.") % [v.name, v.port, share])


static func _voyager(player: Node, v: Dictionary) -> Node3D:
	for n: Node3D in player.get_tree().get_nodes_in_group("npc"):
		if String(n.name) == v.who and not n.dead:
			return n
	return null


static func _home_dock(who: Node3D, gen: Node) -> Node3D:
	var i: int = gen.island_index(who.home_island)
	if i < 0 or not gen.world.islands[i].has("dock"):
		return null
	return load("res://src/view/ship_gifts.gd").dock_by(who, Vector3(gen.world.islands[i].dock[0], 0.0, gen.world.islands[i].dock[1]), 7.0)


## The money goes from hand to hand: they come to you once you are about, on their own legs.
static func _hand_over(player: Node, v: Dictionary) -> void:
	var who := _voyager(player, v)
	if who == null or who.coins < float(v.share):  # (dead, or robbed of it)
		player.voyages.erase(v)
		return
	if who.aboard or who.has_meta("on_ship") or player._boat != null or who.has_meta("loot") or who.knocked_out:
		return
	if load("res://src/view/transit.gd").shown() and who.global_position.distance_to(player.global_position) > 90.0:
		return
	player.voyages.erase(v)
	if not load("res://src/view/transit.gd").shown():
		who.coins -= float(v.share)
		player.coins += int(v.share)
	elif int(v.share) > 0:
		who.set_meta("loot", int(v.share))  # (character.gd _deed_tick: up to you, and the purse into your hand)


# ---------------------------------------------------------------- menus (Say something to them > Ask them to do something)

static func menu(box: Node, npc: Node) -> void:
	var choices: Array = []
	for page: Array in PAGES:
		choices.append({"text": page[0], "call": _page.bind(box, npc, page[1])})
	choices.append({"text": "Never mind.", "call": box.close})
	box.menu("", choices, npc)


static func _page(box: Node, npc: Node, deeds: Array) -> void:
	var choices: Array = []
	for deed: String in deeds:
		if deed == "betray" and npc.faction == "" or deed == "crew" and npc.id in npc.get_tree().get_first_node_in_group("player").crew:
			continue
		var next: Callable = _offer_menu.bind(box, npc, deed, null)
		if deed in Persuasion.TARGETED:
			next = _target_menu.bind(box, npc, deed)
		elif deed == "go":
			next = _list.bind(box, npc, deed, [["Home.", {"text": "your home"}], ["To the dock.", {"text": "the dock"}], ["To the shipyard.", {"text": "the shipyard"}], ["To the notice board.", {"text": "the notice board"}], ["To the trader.", {"text": "the trader"}]])
		elif deed == "show":
			next = _list.bind(box, npc, deed, SHOWS.keys().filter(func(s: String) -> bool: return s != "turn").map(func(s: String) -> Array: return [s.capitalize() + ".", {"show": s}]))
		elif deed in ["give", "forgive", "wait"]:
			next = _decide.bind(box, npc, deed, null, 0.0, {})
		choices.append({"text": NAMES[deed], "call": next})
	choices.append({"text": "Back", "call": menu.bind(box, npc)})
	box.menu("", choices, npc)


static func _list(box: Node, npc: Node, deed: String, what: Array) -> void:
	var choices: Array = what.map(func(w: Array) -> Dictionary: return {"text": w[0], "call": _decide.bind(box, npc, deed, null, 0.0, w[1])})
	choices.append({"text": "Back", "call": menu.bind(box, npc)})
	box.menu("", choices, npc)


static func _target_menu(box: Node, npc: Node, deed: String) -> void:
	var choices: Array = []
	for n: Node3D in people_near(npc):
		var where: String = "%d m" % int(n.global_position.distance_to(npc.global_position))
		choices.append({"text": "%s (%s)" % [n.display_name, where], "call": _offer_menu.bind(box, npc, deed, n)})
	if choices.is_empty():
		Talk._answer(box, npc, Talk._t("There's nobody about."))
		return
	choices.append({"text": "Never mind.", "call": box.close})
	box.menu(Talk._t("Who?"), choices, npc)


static func _offer_menu(box: Node, npc: Node, deed: String, target: Node) -> void:
	var player := npc.get_tree().get_first_node_in_group("player")
	var have := int(player.coins)
	var what := [[Talk._t("Asked of"), str(npc.display_name)], [Talk._t("To do"), str(NAMES[deed])]]
	if target != null:
		what.append([Talk._t("About"), str(target.display_name)])
	var choices: Array = [{"text": "Nothing. Do it for me.", "call": _decide.bind(box, npc, deed, target, 0.0, {})}]
	for amount: int in [100, 1000, 10000, 100000]:
		if amount < have:
			choices.append({"text": "%d coins." % amount, "call": _decide.bind(box, npc, deed, target, float(amount), {}), "confirm": Talk._t("Offer it"),
				"item": Deal.box(npc, Talk._t("Your offer"), -amount, what, Talk._t("Paid only if they agree."))})
	if have > 0:
		choices.append({"text": "Everything I have (%d coins)." % have, "call": _decide.bind(box, npc, deed, target, float(have), {}), "confirm": Talk._t("Offer it"),
			"item": Deal.box(npc, Talk._t("Your offer"), -have, what, Talk._t("Paid only if they agree."))})
	box.menu(Talk._t("What's in it for me?"), choices, npc)


static func _decide(box: Node, npc: Node, deed: String, target: Node, offer: float, with: Dictionary) -> void:
	_told(box, npc, ask(npc, deed, target, offer, with))


## Not yet: here is how near they are, and what you can still try.
static func _told(box: Node, npc: Node, r: Dictionary) -> void:
	var b := bargain(npc)
	if r.ok or b.is_empty():
		Talk._answer(box, npc, r.line)
		return
	var player := npc.get_tree().get_first_node_in_group("player")
	var choices: Array = []
	if int(b.price) > 0 and player.coins >= int(b.price):
		choices.append({"text": Talk._t("Pay %d coins.") % int(b.price), "call": _decide.bind(box, npc, b.deed, b.target, float(b.price), b.with), "confirm": Talk._t("Pay"),
			"item": Deal.box(npc, Talk._t("Their price"), -int(b.price), [[Talk._t("Asked of"), str(npc.display_name)], [Talk._t("To do"), str(NAMES.get(b.deed, b.deed))]])})
	for way: String in Persuasion.WAYS:
		if int(swayed(npc).used.get(way, -99)) != _day(npc):
			choices.append({"text": WAY_NAMES[way], "call": func() -> void: _told(box, npc, sway(npc, way))})
	choices.append({"text": "Never mind.", "call": box.close})
	var near := clampi(int(round(5.0 + 2.0 * float(b.score))), 0, 4)
	var words := Talk._t("How near they are: %s") % ("●".repeat(near) + "○".repeat(5 - near))
	if choices.size() == 1 or choices.size() == 2 and int(b.price) > 0:
		words += "\n" + Talk._t("You have said all you can today. What you won stays: come back tomorrow.")
	box.menu(str(r.line) + "\n" + words, choices, npc)


# ---------------------------------------------------------------- talking them round (2026-12-28)

## What your words have done to this person so far: {used: {way: day}, moved: {deed:target -> [how far, day]}}. Saved with them.
static func swayed(npc: Node) -> Dictionary:
	if not npc.has_meta("swayed"):
		npc.set_meta("swayed", {"used": {}, "moved": {}})
	return npc.get_meta("swayed")


static func _key(deed: String, target: Node) -> String:
	return deed + (":" + str(target.id) if target else "")


static func _day(npc: Node) -> int:
	return int(npc.get_node("/root/World").clock.day())


## How far you have brought them for this deed (forgotten after ten days without another word about it).
static func moved(npc: Node, deed: String, target: Node) -> float:
	var m: Array = swayed(npc).moved.get(_key(deed, target), [0.0, 0])
	return float(m[0]) if _day(npc) - int(m[1]) <= 10 else 0.0


## One way of talking, on what you are bargaining about. Returns {ok, line, note} like ask().
static func sway(npc: Node, way: String) -> Dictionary:
	var b := bargain(npc)
	if b.is_empty():
		return {}
	if int(swayed(npc).used.get(way, -99)) == _day(npc):
		return {"ok": false, "line": Talk.line(npc, "sway_again"), "note": "The player repeated themselves; you are no nearer to it."}
	var by := _sway(npc, way, b.deed, b.target)
	var r := ask(npc, b.deed, b.target, 0.0, b.with.merged({"text": ""}, true))
	if r.ok:
		return r
	var said := Talk.line(npc, "sway_%s_%s" % [way, "good" if by > 0.05 else "bad"])
	var price := int(bargain(npc).get("price", -1))
	if price > 0:
		said += " " + Talk.line(npc, "deed_price").replace("{price}", str(price))
	return {"ok": false, "line": said, "note": "The player's words brought you %s." % ("nearer to it, but not there yet" if by > 0.05 else "no nearer to it")}


static func _sway(npc: Node, way: String, deed: String, target: Node) -> float:
	var player := npc.get_tree().get_first_node_in_group("player")
	var by := Persuasion.sway(npc.traits, way, {"like": npc.memory.opinion_of("player"), "charisma": int(player.stats.charisma),
		"level": preload("res://src/sim/progression.gd").level_for(player.xp), "strength": player.own_power() / maxf(float(npc.power), 0.1)})
	var s := swayed(npc)
	s.used[way] = _day(npc)
	s.moved[_key(deed, target)] = [moved(npc, deed, target) + by, _day(npc)]
	if way == "frighten":  # it works, or it doesn't, and either way they remember it
		npc.memory.remember("threatened", "player", -6.0)
	elif way == "lie" and by <= 0.05:
		npc.memory.remember("lied_to_me", "player", -8.0)
	return by


## What lies on the table between you: it stands for a day.
static func _table(npc: Node, deed: String, target: Node, price: int, was: Dictionary, with: Dictionary) -> void:
	npc.set_meta("bargain", {"deed": deed, "target": target, "price": price, "until": float(npc.get_node("/root/World").clock.minutes) + 1440.0, "tried": was.get("tried", false), "proof": false,
		"with": with, "score": Persuasion.judge(npc.traits, facts(npc, deed, target, 0.0)).score})


static func _shown_in(text: String) -> String:
	for s: String in SHOWS:
		if Bargain.says(text, "\\b%s" % s):
			return s
	return "kneel" if Bargain.says(text, "\\b(bow|knees?)\\b") else "dance"


static func _wronged(npc: Node) -> bool:
	return npc.memory.entries.any(func(e: Dictionary) -> bool: return e.about == "player" and e.weight < 0.0)


static func _outing(npc: Node, at: Vector3, minutes: float) -> void:
	npc.set_meta("outing", {"id": "told", "kind": "", "name": "", "x": at.x, "z": at.z, "look": at, "until": float(npc.get_node("/root/World").clock.minutes) + minutes, "there": true, "told": true})
	npc.pastime.stop(npc)
	npc._update_routine()


## Something the game has no way to do: said honestly, never played as if it happened. Your words are written down for the next version.
const WISHES := "user://asked_for.txt"

static func _other(npc: Node, text: String) -> Dictionary:
	if text != "" and not (OS.has_feature("editor") and DisplayServer.get_name() == "headless"):
		var f := FileAccess.open(WISHES, FileAccess.READ_WRITE if FileAccess.file_exists(WISHES) else FileAccess.WRITE)
		if f and f.get_length() < 200000:
			f.seek_end()
			f.store_line(text.left(300))
	npc.get_node("/root/SaveGame").say(Talk._t("Nobody in this world can do that yet."))
	return {"ok": false, "line": Talk.line(npc, "deed_other"), "note": "You don't know how to do what the player asked, and said so."}


## (character._deed_tick) on somebody's heels, some way behind; after an hour they come and tell you what they saw: only that (information rule).
static func trailing(npc: Node3D) -> void:
	var t: Dictionary = npc.get_meta("trails")
	var who: Variant = t.who
	var now: float = npc.get_node("/root/World").clock.minutes
	var me := npc.get_tree().get_first_node_in_group("player") as Node3D
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	if is_instance_valid(who) and not t.has("done"):
		var gap: float = npc.global_position.distance_to(who.global_position)
		if gap > 9.0:
			_outing(npc, who.global_position, 5.0)
		elif npc.has_meta("outing") and gap < 7.0:
			npc.remove_meta("outing")
			npc._update_routine()
			_outing(npc, npc.global_position, 5.0)
		npc.creeps(gap < 14.0 and (-who.global_basis.z).dot((npc.global_position - who.global_position).normalized()) > 0.2)  # (the one they follow looks this way: down low)
		for o: Node3D in people_near(who):
			if o != npc and o.global_position.distance_to(who.global_position) < 2.5 and o._bubble.visible and not o.display_name in t.saw:
				t.saw.append(o.display_name)
	if not t.has("done") and (now > float(t.until) or not is_instance_valid(who) or who.knocked_out):
		t.done = true
		npc.creeps(false)
		npc.remove_meta("outing")
		npc.following = true
	if t.has("done") and me and me.global_position.distance_to(npc.global_position) < 4.0:
		npc.remove_meta("trails")
		npc.following = false
		if not is_instance_valid(who) or who.dead:
			npc.say_line(Talk._t("I lost them. Gone, just like that."), 7.0)
			return
		var out := Talk._t("%s went %d metres in all that time") % [who.display_name, int(who.global_position.distance_to(t.from))] if who.global_position.distance_to(t.from) > 8.0 else Talk._t("%s hardly moved") % who.display_name
		var where: String = gen.street_at(who.global_position) if gen and gen.has_method("street_at") else ""
		out += (Talk._t(", and is on %s now") % where) if where != "" else ""
		out += ". " + (Talk._t("Stood talking with %s.") % ", ".join(t.saw.slice(0, 2)) if not t.saw.is_empty() else Talk._t("Spoke to nobody."))
		npc.say_line(out, 9.0)
		npc.get_node("/root/SaveGame").say(out)


## (character._deed_tick) keeping somebody busy: they look at whoever talks to them, not at you.
static func distracting(npc: Node3D) -> void:
	var d: Dictionary = npc.get_meta("distracts")
	var who: Variant = d.who
	var now: float = npc.get_node("/root/World").clock.minutes
	if not is_instance_valid(who) or who.knocked_out or now > float(d.until) or not who.action in ["idle", "watch", "approach", "seek_talk"] or who.global_position.distance_to(npc.global_position) > 5.0:
		npc.remove_meta("distracts")
		return
	npc.face_towards(who.global_position)
	who.face_towards(npc.global_position)
	who.attention.look(npc, 1.0)
	if now > float(d.next):
		d.next = now + 0.12
		var speaker: Node3D = npc if int(now * 8.0) % 2 else who
		speaker.say_line(Talk.line(speaker, "deed_distract"), 4.0, false)
