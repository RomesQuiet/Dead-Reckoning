extends RefCounted
## Asking someone to do something for you: come along, beat someone up, rob them, kill them (developer, 2026-12-13).
## The rules are src/sim/persuasion.gd; this file gathers the facts from the world, shows the menus, pays, and starts
## the person on the deed (src/view/npcs/character.gd _deed_tick() finishes it). By menu (Say something > Ask them to
## do something) or in your own words to the AI (dialogue_box.say: label "asks_deed").

const Persuasion := preload("res://src/sim/persuasion.gd")
const Traits := preload("res://src/sim/traits.gd")
const Talk := preload("res://src/view/talk.gd")

const NEAR := 45.0  ## who you can name: people they can see from where they stand
const NAMES := {"follow": "Come with me for a day.", "attack": "Beat someone up for me.", "rob": "Rob someone for me.", "kill": "Kill someone for me."}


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
static func ask(npc: Node, deed: String, target: Node, offer: float) -> Dictionary:
	var player := npc.get_tree().get_first_node_in_group("player")
	offer = clampf(offer, 0.0, float(player.coins))
	if deed in Persuasion.TARGETED and target == null:
		return {"ok": false, "line": Talk._t("Who? Show me who you mean."), "note": "The player did not say who; ask them who they mean."}
	var verdict := Persuasion.judge(npc.traits, facts(npc, deed, target, offer))
	var who: String = target.display_name if target else ""
	if verdict.ok:
		player.coins -= offer
		npc.coins += offer
		npc.memory.remember("hired_me", "player", 4.0 + minf(offer / 500.0, 6.0))
		start(npc, deed, target)
		var pay := (" for %d coins" % int(offer)) if offer > 0 else ""
		return {"ok": true, "line": Talk.line(npc, "deed_yes"), "note": "You AGREED to %s%s%s and you are going to do it now." % [_verb(deed), (" " + who) if who != "" else "", pay]}
	if verdict.never:
		return {"ok": false, "line": Talk.line(npc, "deed_never_" + verdict.why if Talk.lines().has("deed_never_" + verdict.why) else "deed_never"),
			"note": "You REFUSED to %s%s: you would never do that, whatever they pay (%s)." % [_verb(deed), (" " + who) if who != "" else "", verdict.why.replace("_", " ")]}
	if verdict.price > offer and verdict.why == "not_enough":
		return {"ok": false, "line": Talk.line(npc, "deed_price").replace("{price}", str(verdict.price)),
			"note": "You did not agree yet; you would do it for %d coins and said so." % verdict.price}
	var pool := "deed_no_fear" if verdict.why == "fear" else "deed_no_conscience"
	var line := Talk.line(npc, pool)
	if verdict.price > 0:
		line += " " + Talk.line(npc, "deed_price").replace("{price}", str(verdict.price))
	return {"ok": false, "line": line, "note": "You REFUSED to %s (%s); for %d coins you might." % [_verb(deed), verdict.why, verdict.price] if verdict.price > 0 else "You REFUSED."}


static func _verb(deed: String) -> String:
	return {"follow": "come along with the player", "attack": "beat up", "rob": "rob", "kill": "kill"}[deed]


## Sets them going. The target sees them coming: the brave fight back, the rest run.
static func start(npc: Node, deed: String, target: Node) -> void:
	var world := npc.get_node("/root/World")
	if deed == "follow":
		npc.following = true
		npc.set_meta("follow_until", float(world.clock.minutes) + 24.0 * 60.0)
		return
	npc.foe = target
	npc.set_meta("deed", deed)
	if Traits.of(target.traits, "bravery") >= 0.5:
		target.foe = npc
	else:
		target.fright = npc


# ---------------------------------------------------------------- menus (Say something to them > Ask them to do something)

static func menu(box: Node, npc: Node) -> void:
	var choices: Array = []
	for deed: String in NAMES:
		choices.append({"text": NAMES[deed], "call": (_offer_menu.bind(box, npc, deed, null) if deed == "follow" else _target_menu.bind(box, npc, deed))})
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
