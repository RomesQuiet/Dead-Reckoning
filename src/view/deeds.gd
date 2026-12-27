extends RefCounted
## Asking someone to do something for you: come along, beat someone up, rob them, kill them (developer, 2026-12-13).
## The rules are src/sim/persuasion.gd; this file gathers the facts from the world, shows the menus, pays, and starts
## the person on the deed (src/view/npcs/character.gd _deed_tick() finishes it). By menu (Say something > Ask them to
## do something) or in your own words to the AI (dialogue_box.say: label "asks_deed").

const Persuasion := preload("res://src/sim/persuasion.gd")
const Traits := preload("res://src/sim/traits.gd")
const Talk := preload("res://src/view/talk.gd")
const Market := preload("res://src/sim/market.gd")
const Bargain := preload("res://src/sim/bargain.gd")

const NEAR := 45.0  ## who you can name: people they can see from where they stand
const NAMES := {"crew": "Sail with me: join my crew.", "follow": "Come with me for a day.", "attack": "Beat someone up for me.", "rob": "Rob someone for me.", "kill": "Kill someone for me.",
	"steal": "Steal something for me.", "threaten": "Frighten someone for me.", "apologise": "Tell someone I'm sorry.", "sail": "Sail my cargo and sell it.",
	"praise": "Speak well of me to someone.", "fetch": "Bring someone to me.", "betray": "Leave the side you serve."}
const BLAME := {"attack": 10.0, "rob": 15.0, "steal": 8.0, "threaten": 5.0, "kill": 30.0}  ## reputation lost with the law if they name you
const ERRANDS := ["steal", "threaten", "apologise", "praise", "fetch"]  ## walked over to, no fight
const LOOT := ["fish", "bandage", "knife", "club", "shot"]  ## what there is to lift off someone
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
		"night": hour < 5.5 or hour >= 20.5, "storm": float(world.storm) > 0.4}
	if target != null:
		ask.target_like = npc.memory.opinion_of(target.id)
		ask.family = target.id in npc.family
		ask.strength = float(target.power) / maxf(float(npc.power), 0.1)
	return ask


## The game's whole answer: judges, and on a yes takes the coins and starts the deed. Returns {ok, line, note}:
## `line` = what they say, `note` = what the game decided, in words for the AI's reply.
## A price once named stands for a day (npc meta "bargain"): asked again, it is the same or better, and a plain yes takes it (answer()).
static func ask(npc: Node, deed: String, target: Node, offer: float) -> Dictionary:
	var player := npc.get_tree().get_first_node_in_group("player")
	offer = clampf(offer, 0.0, float(player.coins))
	if not bargain(npc).is_empty() and bargain(npc).deed != deed:
		npc.remove_meta("bargain")  # (that is off the table: the next "yes" is about this)
	if deed in Persuasion.TARGETED and target == null:
		return {"ok": false, "line": Talk._t("Who? Show me who you mean."), "note": "The player did not say who; ask them who they mean."}
	if deed == "betray" and npc.faction == "":
		return {"ok": false, "line": Talk._t("I serve nobody. There's no one to leave."), "note": "You serve no faction, so there is nothing to leave."}
	if deed == "crew":
		var no := _no_room(npc, player)
		if no != "":
			return {"ok": false, "line": Talk._t(no), "note": "You can't join the player's crew: " + no}
	var was := bargain(npc)
	var same: bool = not was.is_empty() and was.deed == deed and was.target == target
	var verdict := Persuasion.judge(npc.traits, facts(npc, deed, target, offer))
	if deed == "crew" and npc.navigation > 0.0 and not verdict.never:  # (a navigator knows what the trade pays)
		var price: int = npc.get_node("/root/Errands")._box().navigator_price(npc)
		verdict = {"ok": offer >= price, "never": false, "price": price, "why": "not_enough"}
	if same and not verdict.never:
		if offer >= int(was.price):
			verdict.ok = true
		elif not verdict.ok:
			verdict.price = int(was.price)
			verdict.why = "not_enough"
	var who: String = target.display_name if target else ""
	if verdict.ok and deed == "sail" and boat_with_cargo(player) == null:
		return {"ok": false, "line": Talk._t("Bring your boat here with something in the hold, then we'll talk."), "note": "You would do it, but the player's boat with cargo is not here."}
	if verdict.ok:
		player.coins -= offer
		npc.coins += offer
		npc.remove_meta("bargain")
		npc.memory.remember("hired_me", "player", 4.0 + minf(offer / 500.0, 6.0))
		start(npc, deed, target)
		var pay := (" for %d coins" % int(offer)) if offer > 0 else ""
		return {"ok": true, "line": Talk.line(npc, "deed_crew" if deed == "crew" else "deed_yes"), "note": "You AGREED to %s%s%s and you are going to do it now." % [_verb(deed), (" " + who) if who != "" else "", pay]}
	if verdict.never:
		npc.remove_meta("bargain")
		return {"ok": false, "line": Talk.line(npc, "deed_never_" + verdict.why if Talk.lines().has("deed_never_" + verdict.why) else "deed_never"),
			"note": "You REFUSED to %s%s: you would never do that, whatever they pay (%s)." % [_verb(deed), (" " + who) if who != "" else "", verdict.why.replace("_", " ")]}
	if verdict.price > 0:
		npc.set_meta("bargain", {"deed": deed, "target": target, "price": int(verdict.price), "until": float(npc.get_node("/root/World").clock.minutes) + 1440.0, "tried": same and was.get("tried", false), "proof": false})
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
	if said.drop:
		npc.remove_meta("bargain")
		return {"ok": false, "line": Talk.line(npc, "deed_dropped"), "note": ""}
	if Bargain.says(text, NEW_DEED) and not (said.yes and said.number == 0):
		return {}  # (they are asking for something else now)
	if said.number > 0 and not said.wont_pay:
		if said.number > player.coins:
			return _short(npc, player, mini(int(b.price), int(said.number)))
		return ask(npc, b.deed, b.target, float(said.number))
	if b.proof and (said.yes or said.proof) and not Bargain.says(text, "\\bpay\\b"):
		return {"ok": false, "line": Talk.line(npc, "deed_spar"), "note": "", "spar": true}
	if said.yes:
		return _short(npc, player, int(b.price)) if player.coins < int(b.price) else ask(npc, b.deed, b.target, float(b.price))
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
	if npc.faction != "":
		return "I've sworn to serve where I am. I can't just sail off."
	if player.crew.size() >= int(npc.get_node("/root/Errands").crew_size):
		return "Your boat's full, captain. No room for me."
	return ""


static func _verb(deed: String) -> String:
	return {"follow": "come along with the player", "crew": "join the player's crew", "attack": "beat up", "rob": "rob", "kill": "kill", "steal": "steal from",
		"threaten": "frighten", "apologise": "take the player's apology to", "sail": "sail the player's cargo off and sell it",
		"praise": "speak well of the player to", "fetch": "bring to the player", "betray": "leave the side you serve"}[deed]


## Sets them going. The target sees them coming: the brave fight back, the rest run.
static func start(npc: Node, deed: String, target: Node) -> void:
	var world := npc.get_node("/root/World")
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
		for n: Node in npc.get_tree().get_nodes_in_group("npc"):
			if n != npc and n.faction == was and was != "":
				n.memory.remember("deserted", npc.id, -20.0)
		npc.say_line(Talk.line(npc, "deed_betray"), 5.0)
		return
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


## They reached the one you named (character.gd _deed_tick).
static func arrive(npc: Node, deed: String, target: Node) -> void:
	var world := npc.get_node("/root/World")
	var hour: float = world.clock.hour()
	npc.say_line(Talk.line(npc, "deed_" + deed), 5.0)
	match deed:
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
			var item: String = LOOT[absi(hash([String(target.display_name), world.clock.day()])) % LOOT.size()]
			npc.set_meta("loot_item", item)
			var felt := Persuasion.noticed(npc.traits, target.traits, hour < 5.5 or hour >= 20.5)
			if felt:
				target.say_line(Talk.line(target, "deed_thief"), 4.0)
				target.foe = npc
			caught(npc, deed, target, felt)


## Was it seen? Then they're questioned, and may give your name (information rule: only witnesses learn it).
## `target_knows`: the one it was done to can point them out too.
static func caught(npc: Node, deed: String, target: Node, target_knows := false) -> void:
	var seen: Array = []
	for n: Node in npc.get_tree().get_nodes_in_group("npc"):
		if n != npc and n != target and not n.knocked_out and n.is_physics_processing() and n.sees(npc.global_position):
			seen.append(n)
	if target_knows and not target.knocked_out:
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
	npc.join_crew()  # gone to sea: hidden until they're back


## Anyone back from a voyage pays up (called from Errands' tick).
static func voyages_tick(player: Node) -> void:
	if player.voyages.is_empty():
		return
	var now: float = player.get_node("/root/World").clock.minutes
	var gen := player.get_tree().get_first_node_in_group("world_gen")
	for v: Dictionary in player.voyages.duplicate():
		if now < float(v.due) or gen == null:
			continue
		player.voyages.erase(v)
		var region: Dictionary = gen.ledger.get(v.region, {})
		var total := 0.0
		for g: String in (v.cargo if not region.is_empty() else {}):
			total += float(v.cargo[g]) * Market.price(region, g) * 0.6
			Market.take(region, g, -float(v.cargo[g]))
		var share := int(total * (1.0 - float(v.cut)))
		player.coins += share
		for n: Node in player.get_tree().get_nodes_in_group("npc"):
			if String(n.name) == v.who and n.aboard:
				n._set_aboard(false)
		player.get_node("/root/SaveGame").say(Talk._t("%s is back from %s: your share is %d coins.") % [v.name, v.port, share])


# ---------------------------------------------------------------- menus (Say something to them > Ask them to do something)

static func menu(box: Node, npc: Node) -> void:
	var choices: Array = []
	for deed: String in NAMES:
		choices.append({"text": NAMES[deed], "call": (_target_menu.bind(box, npc, deed) if deed in Persuasion.TARGETED else _offer_menu.bind(box, npc, deed, null))})
	choices.append({"text": "Never mind.", "call": box.close})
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
	var choices: Array = [{"text": "Nothing. Do it for me.", "call": _decide.bind(box, npc, deed, target, 0.0)}]
	for amount: int in [100, 1000, 10000, 100000]:
		if amount < have:
			choices.append({"text": "%d coins." % amount, "call": _decide.bind(box, npc, deed, target, float(amount))})
	if have > 0:
		choices.append({"text": "Everything I have (%d coins)." % have, "call": _decide.bind(box, npc, deed, target, float(have))})
	box.menu(Talk._t("What's in it for me?"), choices, npc)


static func _decide(box: Node, npc: Node, deed: String, target: Node, offer: float) -> void:
	var r := ask(npc, deed, target, offer)
	Talk._answer(box, npc, r.line)
