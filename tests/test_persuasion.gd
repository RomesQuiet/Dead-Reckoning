extends "res://tests/test_base.gd"
## Talking someone into a deed (developer, 2026-12-13): personality decides, a big prize can tip it, some asks are never
## taken; a yes is carried out for real (they go after the target, finish them, bring you the loot).

const Persuasion := preload("res://src/sim/persuasion.gd")
const Traits := preload("res://src/sim/traits.gd")
const NpcTalk := preload("res://src/sim/npc_talk.gd")


func run() -> void:
	# --- the rules (pure) ---
	var timid := {"bravery": 0.1, "aggression": 0.1, "kindness": 0.5, "honesty": 0.5, "greed": 0.6, "loyalty": 0.5, "faith": 0.4, "cunning": 0.2}
	var neighbour := {"deed": "kill", "offer": 0.0, "purse": 500.0, "like": 10.0, "target_like": 5.0, "strength": 1.0}
	var r := Persuasion.judge(timid, neighbour)
	check(not r.ok and not r.never and r.price > 0, "a timid man won't kill his neighbour for nothing, but names a price (%d coins)" % r.price)
	var paid := neighbour.duplicate()
	paid.offer = float(r.price)
	check(Persuasion.judge(timid, paid).ok, "offer the great prize (%d coins) and there it is" % r.price)
	paid.offer = float(r.price) * 0.5
	check(not Persuasion.judge(timid, paid).ok, "half of it is not enough")
	var saint := timid.duplicate()
	saint.kindness = 0.95
	check(Persuasion.judge(saint, paid).never, "a very kind soul never kills, whatever you pay")
	var fam := neighbour.duplicate()
	fam.family = true
	fam.offer = 1e9
	check(Persuasion.judge({"greed": 1.0, "kindness": 0.0, "aggression": 1.0, "bravery": 1.0}, fam).never, "nobody harms their own family for any sum")
	var brute := {"bravery": 0.9, "aggression": 0.9, "kindness": 0.1, "honesty": 0.3, "greed": 0.5, "loyalty": 0.5, "faith": 0.1}
	var beat := {"deed": "attack", "offer": 0.0, "purse": 500.0, "like": 35.0, "target_like": -30.0, "strength": 1.0}
	check(Persuasion.judge(brute, beat).ok, "a hot-headed friend beats up someone he dislikes for free")
	var sly := brute.duplicate()
	sly.cunning = 1.0
	var plain := brute.duplicate()
	plain.cunning = 0.0
	var dear := {"deed": "kill", "offer": 0.0, "purse": 500.0, "like": 0.0, "target_like": 0.0, "strength": 1.0}
	check(Persuasion.judge(sly, dear).price > Persuasion.judge(plain, dear).price, "the sly ask more (%d vs %d)" % [Persuasion.judge(sly, dear).price, Persuasion.judge(plain, dear).price])
	var spooked := timid.duplicate()
	spooked.superstition = 1.0
	spooked.bravery = 0.6
	var rob := {"deed": "rob", "offer": 300.0, "purse": 500.0, "like": 20.0, "target_like": -10.0, "strength": 1.0}
	var by_night := rob.duplicate()
	by_night.night = true
	check(Persuasion.judge(spooked, by_night).score < Persuasion.judge(spooked, rob).score, "the superstitious balk at dark deeds at night")
	check(Persuasion.judge(brute, {"deed": "follow", "offer": 0.0, "purse": 500.0, "like": -45.0}).never, "someone who hates you does nothing for you")

	# --- the newer deeds, and being traced (pure) ---
	check(not Persuasion.judge(brute, {"deed": "steal", "offer": 1e9, "family": true}).ok, "nobody steals from their own family")
	check(Persuasion.judge(timid, {"deed": "apologise", "offer": 100.0, "purse": 500.0, "like": 20.0}).ok, "anyone friendly will carry an apology for a coin")
	check(Persuasion.talks({"loyalty": 0.1, "bravery": 0.1, "honesty": 0.9, "cunning": 0.1}, 0.0), "a timid honest hand gives your name when caught")
	check(not Persuasion.talks({"loyalty": 0.9, "bravery": 0.9, "honesty": 0.2, "cunning": 0.6}, 30.0), "a loyal brave friend holds their tongue")
	check(Persuasion.noticed({"cunning": 0.0}, {"cunning": 1.0, "energy": 1.0}, false) and not Persuasion.noticed({"cunning": 0.9}, {"cunning": 0.2, "energy": 0.2}, true), "a clumsy thief is felt, a sly one at night isn't")

	# --- the extra traits: the same every time, from the name and job ---
	var a := Traits.complete({}, "Ana Hook", "hermit")
	var b := Traits.complete({}, "Ana Hook", "hermit")
	check(a == b and a.size() == Traits.EXTRA.size() and a.sociability <= 0.3, "extra traits come from the name and job (a hermit is solitary: %.2f)" % a.sociability)
	var mira: Node = main.get_node("Mira")
	check(mira.traits.has("faith") and mira.traits.has("energy"), "every character has the extra traits")

	# --- the AI only extracts what was asked ---
	var names := ["Rook", "Tess"]
	check(NpcTalk.parse_deed("{\"deed\": \"kill\", \"target\": \"Tess\", \"offer\": 300}", names) == {"deed": "kill", "target": 1, "offer": 300.0}, "the AI's answer is read safely")
	check(NpcTalk.parse_deed("{\"deed\": \"burn the town\", \"target\": \"Tess\", \"offer\": 3}", names).is_empty(), "an unknown deed is ignored")
	check(NpcTalk.with_deeds({"events": {}}).events.has("asks_deed"), "anyone can be asked for a deed in your own words")

	# --- a yes is carried out ---
	var rook: Node = main.get_node("Rook")
	var tess: Node = main.get_node("Tess")
	await remove_npcs(["Rook", "Tess"])
	rook.traits.merge({"bravery": 0.95, "aggression": 0.9, "kindness": 0.05, "faith": 0.0, "greed": 0.9, "superstition": 0.0}, true)
	tess.traits.merge({"bravery": 0.1}, true)
	tess.coins = 400.0
	rook.power = 4.0
	var at: Vector3 = rook.global_position
	tess.global_position = at + Vector3(2.5, 0.5, 0)
	tess._home = tess.global_position
	player.global_position = at + Vector3(0, 0.5, 8)
	player.coins = 5000
	var Deeds: GDScript = load("res://src/view/deeds.gd")
	var res: Dictionary = Deeds.ask(rook, "rob", tess, 2000.0)
	check(res.ok and rook.foe == tess and tess.fright == rook and player.coins == 3000, "paid 2000, Rook goes after Tess (she is timid: she runs)")
	var t := 0
	while not tess.knocked_out and t < 60 * 40:
		await wait(30)
		t += 30
	check(tess.knocked_out, "he catches her and knocks her out (%.1f s)" % (t / 60.0))
	await wait(120)
	check(not rook.has_meta("deed") and rook.has_meta("loot") and tess.coins < 400.0, "he takes her purse")
	var before: int = player.coins
	player.global_position = rook.global_position + Vector3(1.0, 0.3, 0)
	await wait(180)
	check(player.coins > before and not rook.has_meta("loot"), "and hands you the loot when you're near (+%d)" % (player.coins - before))

	# --- quiet errands: walk over, do it, come back ---
	await wait(30)
	tess._get_up(tess.global_position)
	tess.fright = null
	tess.foe = null
	rook.foe = null
	rook.traits.merge({"cunning": 1.0}, true)
	tess.traits.merge({"cunning": 0.0, "energy": 0.0}, true)
	tess.global_position = rook.global_position + Vector3(4.0, 0.3, 0)
	player.global_position = rook.global_position + Vector3(0, 0.3, 9)
	Deeds.start(rook, "steal", tess)
	t = 0
	while not rook.has_meta("loot_item") and t < 60 * 20:
		await wait(30)
		t += 30
	check(rook.has_meta("loot_item") and tess.foe != rook, "he lifts something off her without being felt")
	var had: int = player.bag.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	player.global_position = rook.global_position + Vector3(1.0, 0.3, 0)
	await wait(180)
	check(player.bag.values().reduce(func(a: int, b: int) -> int: return a + b, 0) == had + 1, "and you get it")

	# --- your cargo sailed off and sold ---
	var boat: Node3D = main.get_tree().get_first_node_in_group("boat")
	boat.cargo = {}
	check(Deeds.boat_with_cargo(player) == null, "an empty hold is nothing to sail with")
	player.voyages = [{"who": String(rook.name), "name": "Rook", "port": "Nowhere", "region": "none", "due": 0.0, "cargo": {"iron": 5}, "cut": 0.2}]
	rook.join_crew()
	var saved: Dictionary = player.save_state()
	check(saved.voyages.size() == 1, "a voyage is saved")
	Deeds.voyages_tick(player)
	check(player.voyages.is_empty() or main.get_tree().get_first_node_in_group("world_gen") == null, "when due they come back (in a generated world)")
