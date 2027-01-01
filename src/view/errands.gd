extends Node
## Autoload "Errands" (Phase 1.6 "Something to do"): the things you DO in the world, glued to what's there.
##   D1 jobs: "Got any work for me?" -> things to carry (E picks one up, walking up to the boss hands it over)
##   D2 shop + bag: traders sell (prices: src/sim/trade.gd), I opens your bag (eat, see your weapon)
##   D3 favours: "Anything I can help with?" -> a real problem of theirs (src/sim/asks.gd)
##   D4 crew: friends join you, step aboard and ashore with you, fight beside you, leave if you turn on them
##   D5 bounty: posters on town boards show what the island's ruler pays for you; pay it off to a soldier
##   D6 homes: buy the empty house (its sign, E), sleep in your bed (to morning + save), your chest (stash)
## Menus open in the dialogue box (dialogue_box.gd menu()). Rules live in src/sim; this only wires them up.

const Data := preload("res://src/sim/data.gd")
const Trade := preload("res://src/sim/trade.gd")
const Deal := preload("res://src/view/deal.gd")
const Asks := preload("res://src/sim/asks.gd")
const Living := preload("res://src/sim/living.gd")
const Social := preload("res://src/sim/social.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Market := preload("res://src/sim/market.gd")
const Traits := preload("res://src/sim/traits.gd")
const Save := preload("res://src/sim/save.gd")
const Quarrels := preload("res://src/view/quarrels.gd")
const Factions := preload("res://src/sim/factions.gd")
const NpcTalk := preload("res://src/sim/npc_talk.gd")
const QuestWorld := preload("res://src/view/quest_world.gd")
const ShipGifts := preload("res://src/view/ship_gifts.gd")
const Guide := preload("res://src/view/guide.gd")
var stories := preload("res://src/view/stories.gd").new()  ## the stories people live through with you
var known := preload("res://src/view/known.gd").new()  ## what you have been in and whom you have met (laws 4, 9, 10)
var guide := Guide.new()  ## the guided start: what a newcomer should do next, the sailing lesson
const REACH := 2.4  ## metres: what E can reach
const DELIVER := 3.0  ## metres from the boss to hand a thing over
const CREW_BOARD := 40.0  ## crew this close to the boat step aboard with you
const JOB_REP := 5.0  ## reputation with the boss's faction for a job done (another way in besides fighting their enemies)
const FAVOUR_REP := 8.0  ## ... and for a favour done
const RENT_WEEK := 7.0 * 1440.0  ## game minutes a week's rent lasts
const WANTED_FACE := "Stranger in a green cloak"  ## the player has no name yet: posters describe you

var jobs: Dictionary = Data.load_json("res://data/jobs.json")
const Arsenal := preload("res://src/sim/arsenal.gd")
var items: Dictionary = Arsenal.expand(Data.load_json("res://data/items.json"))
var goods: Dictionary = Data.load_json("res://data/goods.json").get("goods", {})  ## trade goods (cargo menu)
## How many can sail with you: your ship decides (2026-12-28: a frigate had room for four, like your first boat). Not a real ship's hundreds: these
## are people with names who follow you ashore.
var log := preload("res://src/view/quest_log.gd").new()  ## everything you have on hand, and the one you follow (ADR-023)
const Hand := preload("res://src/view/hand_over.gd")
const ROOM := {"dinghy": 2, "boat": 4, "sloop": 6, "cutter": 6, "brig": 8, "frigate": 12}
var crew_size: int:
	get:
		var p := _player()
		return int(ROOM.get(p.ship_class, 4)) if p else 4
var _tick := 0.0
var _lit_home := ""


## Your Charisma's share off shop prices (ADR-004 R1).
func _charm() -> float:
	var p := _player()
	return preload("res://src/sim/progression.gd").price_discount(p.stats) if p else 0.0


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player")


func _box() -> Node:
	return get_tree().get_first_node_in_group("dialogue_box")


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


func _region(npc: Node) -> Dictionary:
	var gen := _gen()
	return gen.region_of(npc) if gen else {}


func _region_named(island: String) -> Dictionary:
	var gen := _gen()
	if gen:
		for r: Dictionary in gen.ledger.values():
			if r.name == island:
				return r
	return {}


## Where `who` lives, in words that stay true wherever you read them: "on Hill Road, Tanners' Row, in Oess", or the side and distance from
## the nearest town. `teller` = who says it (another island: they don't know); from = where it is read (its own town isn't named there).
func _where_lives(who: Node, teller: Node, from := Vector3.INF) -> String:
	var gen := _gen()
	if gen == null or who == null or not who._stats.has("home") or who.island != teller.island:
		return ""
	var h: Vector2 = preload("res://src/view/asking.gd")._home(who)
	var home := Vector3(h.x, float(who._stats.get("home_y", 0.0)), h.y)
	var town: Dictionary = gen.town_at(home)
	var here: Dictionary = gen.town_at(from if from.is_finite() else teller.global_position)
	var street: String = gen.street_at(home)
	var name := str(town.get("name", ""))
	if street != "":
		return tr("on %s") % street + ((" " + tr("in %s") % name) if name != "" and name != here.get("name", "") else "")
	if name != "":
		return tr("in %s") % name
	var best := {}
	var i: int = gen.island_index(who.island)
	for t: Dictionary in gen.world.islands[i].get("towns", []) if i >= 0 else []:
		if best.is_empty() or Vector2(t.pos[0], t.pos[1]).distance_to(h) < Vector2(best.pos[0], best.pos[1]).distance_to(h):
			best = t
	if best.is_empty():
		return tr("on %s") % who.island
	var d := h - Vector2(best.pos[0], best.pos[1])
	return tr("about %d metres %s of %s") % [int(round(d.length() / 10.0)) * 10, gen.WorldGen.compass(d), best.get("name", tr("the town"))]


func _npc_by_id(id: String) -> Node:
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.id == id:
			return npc
	return null


func _say(npc: Node, line: String, seconds: float = 5.0) -> void:
	_box().close()
	npc.say_line(tr(line), seconds)


## Extra hit damage from the weapon in your hand (a gun is no club: 0).
func weapon_bonus() -> int:
	var p := _player()
	var it: Dictionary = p.held() if p else {}
	return int(it.damage) if it.get("kind") == "weapon" else 0


# ---------------------------------------------------------------- conversation choices

## Extra things to say to `npc` (dialogue_box.gd adds them after the story choices).
func choices_for(npc: Node) -> Array:
	var p := _player()
	var out: Array = Quarrels.choices(npc)  # (somebody who has something against you wants an answer to that first)
	out.append_array(stories.choices(npc))
	out.append_array(Hand.choices(self, npc))
	if npc.has_meta("offers"):
		out.append({"text": tr("Take me there."), "call": func() -> void:
			var r: Dictionary = preload("res://src/view/asking.gd").go(npc)
			_box().close()
			npc.say_line(str(r.get("line", "")), 5.0)})
	var gen := _gen()
	if gen and gen.has_node("Land"):
		out.append_array(gen.get_node("Land").thefts.choices(npc))
	if jobs.roles.has(npc.role):
		out.append({"text": "Got any work for me?", "generic": true, "work": true, "call": _offer_job.bind(npc)})
	if npc.role == "trader":
		out.append({"text": "Let's trade.", "call": open_shop.bind(npc)})
		out.append_array(_deliveries(npc))
		out.append_array(mates.provisions(npc))
		if Social.is_friend(npc.memory.opinion_of("player")) and not p.ships_given.has("island:" + str(npc.island)):
			out.append({"text": "Could you spare me a ship?", "generic": true, "history": true, "call": _ask_ship.bind(npc)})
		if not p.asks.has("cargo_" + npc.id):
			out.append({"text": "Any cargo to carry?", "call": _contract_offer.bind(npc)})
		var hold := _boat_near(p)
		if hold:
			out.append({"text": "Trade cargo.", "call": _cargo_menu.bind(npc, hold, "")})
			if _stolen(hold) > 0:
				out.append({"text": "Buy what's in my boat's hold.", "call": _fence.bind(npc, hold), "confirm": tr("Sell it all"),
					"item": Deal.box(self, tr("Sell what you took"), _fence_price(npc, hold), [[tr("Units"), str(_stolen(hold))]], tr("Stolen goods go for less than the market pays. No returns."))})
	var step: Dictionary = p.asks.get("chain_" + npc.id, {})
	if step.get("kind") == "return":  # a quest chain's last step: tell them
		out.append({"text": tr("%s: %s.") % [tr(step.title), step.text], "call": QuestWorld.chain_done.bind(self, npc), "confirm": tr("Tell them"),
			"item": Deal.box(self, tr(step.title), int(p.chains.get(npc.id, {}).get("reward", 0)), [[tr("For"), str(npc.display_name)]])})
	for g: String in p.asks:  # somebody who wants to be taken across (a notice)
		var a: Dictionary = p.asks[g]
		if a.kind == "passage" and a.target == npc.id and not a.get("aboard", false) and not a.get("fetched", false):
			out.append({"text": tr("Get your things: we sail for %s.") % a.island, "call": QuestWorld.board_passenger.bind(self, npc, g), "confirm": tr("Take them aboard"),
				"item": Deal.box(self, tr("A passenger"), 0, Deal.person(npc) + [[tr("To"), str(a.island)], [tr("Pays on landing"), tr("%d coins") % int(a.pay)]])})
	var mine: Dictionary = p.asks.get(npc.id, {})
	if mine.is_empty() and step.is_empty():
		out.append({"text": "Anything I can help with?", "generic": true, "work": true, "call": _ask.bind(npc)})
	elif mine.get("kind") == "food" and Trade.any_food(items, p.bag) != "":
		var give := tr(items.items[Trade.any_food(items, p.bag)].name)
		out.append({"text": tr("Here, have this: %s.") % give, "call": _finish.bind(npc), "confirm": tr("Give it"),
			"item": Deal.box(self, tr("Give food"), int(mine.get("pay", 0)), [[tr("You give"), give], [tr("To"), str(npc.display_name)]])})
	elif mine.get("state") in ["collected", "done"]:
		out.append({"text": "It's done.", "call": _finish.bind(npc), "confirm": tr("Hand it in"),
			"item": Deal.box(self, tr("Job done"), int(mine.get("pay", 0)), [[tr("For"), str(npc.display_name)]])})
	for giver: String in p.asks:
		var a: Dictionary = p.asks[giver]
		if a.kind == "debt" and a.target == npc.id and a.state == "open":
			out.append({"text": tr("You owe %s %d coins. Pay up.") % [a.giver_name, a.amount], "call": _collect.bind(npc, a), "confirm": tr("Demand it"),
				"item": Deal.box(self, tr("Collect a debt"), 0, [[tr("Debtor"), str(npc.display_name)], [tr("Owed to"), str(a.giver_name)], [tr("Sum"), tr("%d coins") % int(a.amount)]], tr("The money is for whoever asked you; your pay comes when you hand it in."))})
	out.append_array(mates.choices(npc))
	if npc.id in p.crew:
		out.append({"text": "Leave my crew.", "call": _dismiss.bind(npc), "confirm": tr("Send them ashore"),
			"item": Deal.box(self, tr("Dismiss a hand"), 0, Deal.person(npc), tr("Wages still owed stay unpaid."))})
	elif not npc.aboard and npc.navigation <= 0.0 and Social.is_friend(npc.memory.opinion_of("player")):
		out.append({"text": "Join my crew.", "generic": true, "history": true, "call": _invite.bind(npc), "confirm": tr("Ask them"),
			"item": Deal.box(self, tr("Recruit a hand"), 0, Deal.person(npc) + [[tr("Your crew"), "%d / %d" % [p.crew.size(), crew_size]], [tr("To sign on"), tr("nothing")]], tr("A friend. They eat from your stores and take wages."))})
	var f: String = npc.faction
	if f != "" and _known_bounty(npc) >= 1.0:
		out.append({"text": tr("I want to pay off my bounty (%d coins).") % _bounty_price(npc), "call": _pay_bounty.bind(npc), "confirm": tr("Pay it"),
			"item": Deal.box(self, tr("Pay off your bounty"), -_bounty_price(npc), [[tr("On your head here"), tr("%d coins") % int(_known_bounty(npc))]], tr("Only what they have heard of is cleared."))})
	return out


# ---------------------------------------------------------------- D1 jobs

func _offer_job(npc: Node) -> void:
	var p := _player()
	if not p.job.is_empty():
		_say(npc, jobs.busy)
		return
	var now: float = World.clock.minutes
	if npc.has_meta("job_minutes") and now - float(npc.get_meta("job_minutes")) < float(jobs.again_minutes):
		_say(npc, jobs.again)
		return
	var j := Trade.job(jobs, npc.role, _region(npc), npc.traits, npc.coins)
	if j.is_empty():
		_say(npc, jobs.no_work)
		return
	var m: Array = MATTER.get(String(j.thing), [])  # the things are the island's own goods, on their way
	if not m.is_empty() and not Books.draw_all(_region(npc), m[0], m[1] * int(j.count)):
		_say(npc, jobs.no_work)
		return
	npc.set_meta("job_minutes", now)
	j.boss = npc
	j.left = int(j.count)
	j.carrying = false
	j.things = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([World.world_seed, npc.id, int(now)])
	for k in int(j.count):
		var spot := Vector3.INF
		for tries in 12:  # not on a roof or in a well: open ground
			var at: Vector3 = npc.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / float(j.count) + rng.randf_range(-0.6, 0.6)) * rng.randf_range(jobs.spot_distance[0], jobs.spot_distance[1])
			spot = _ground(at)
			if spot != Vector3.INF:
				break
		j.things.append(_thing(p.get_parent(), spot if spot != Vector3.INF else npc.global_position + Vector3(1.5, 0, 0), String(j.thing)))
	p.job = j
	_say(npc, j.task, 8.0)
	SaveGame.say(tr("Job for %s: %s (+%d coins)") % [npc.display_name, tr(j.task), j.pay])


## The ground under `at` (a ray from high above), or INF if what's there is a building, not ground.
func _ground(at: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 60.0, at + Vector3.DOWN * 60.0, 1)
	var hit := _player().get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return Vector3.INF
	var c: Node = hit.collider
	if c.is_in_group("building") or (c.get_parent() and c.get_parent().is_in_group("building")):
		return Vector3.INF
	return hit.position


## A thing to carry, on the ground at `at`.
func _thing(parent: Node, at: Vector3, what: String) -> Node3D:
	var thing := Node3D.new()
	thing.name = "JobThing"
	parent.add_child(thing)
	thing.global_position = at
	thing.add_child(preload("res://src/view/props.gd").goods(what))
	thing.add_to_group("interactable")
	thing.set_meta("kind", "thing")
	return thing


func _pick(thing: Node3D) -> void:
	var p := _player()
	if p.job.is_empty() or not thing in p.job.things:
		return
	if p.job.carrying:
		SaveGame.say(tr("Your hands are full: bring it to %s first.") % p.job.boss.display_name)
		return
	p.job.carrying = true
	p.job.things.erase(thing)
	thing.remove_from_group("interactable")
	p.load_ = thing  # (in your arms, for all to see: src/view/load.gd)
	Load.take(p, thing)
	SaveGame.say(tr("You pick up the %s. Bring it to %s.") % [tr(p.job.thing), p.job.boss.display_name])


const Load := preload("res://src/view/load.gd")
var _left_things: Array = []  ## what you set down somewhere for somebody: it lies there until nobody looks


## You let go of it (the water, a blow, or because you want your hands free): it lies there, to be picked up again.
func load_dropped() -> void:
	var p := _player()
	var thing: Variant = p.load_
	p.load_ = null
	if not is_instance_valid(thing):
		return
	var at: Vector3 = p.global_position - p._model.global_basis.z * 0.8
	var g := _ground(at)
	Load.put(p, thing, p.get_parent(), g if g != Vector3.INF and absf(g.y - p.global_position.y) < 2.0 else p.global_position)
	if not p.job.is_empty() and p.job.carrying:
		p.job.carrying = false
		p.job.things.append(thing)
		thing.add_to_group("interactable")
	else:
		_left_things.append(thing)


## What was set down is the other one's business now: it is carried in when you aren't looking.
func _tidy_things() -> void:
	var p := _player()
	for t: Variant in _left_things.duplicate():
		if not is_instance_valid(t):
			_left_things.erase(t)
		elif t.global_position.distance_to(p.global_position) > 30.0 and (_gen() == null or _gen()._out_of_sight(Vector2(t.global_position.x, t.global_position.z), get_viewport().get_camera_3d())):
			_left_things.erase(t)
			t.queue_free()


func _job_tick() -> void:
	var p := _player()
	var j: Dictionary = p.job
	if j.is_empty():
		return
	var boss: Node = j.boss
	if not is_instance_valid(boss) or boss.knocked_out or boss.aboard:
		drop_job(tr("The job's off: %s can't pay you now.") % (boss.display_name if is_instance_valid(boss) else "?"))
		return
	var to: Vector3 = _posts().front(boss, "store") if j.get("to_store", false) and _posts().spot(boss, "store").is_finite() else boss.global_position
	if j.carrying and p.global_position.distance_to(to) < DELIVER:
		j.carrying = false
		if is_instance_valid(p.load_):  # set down where the others stand
			var side: Vector3 = (p.global_position - to) * Vector3(1, 0, 1)
			var pile: Vector3 = j.get_or_add("pile", to + (side.normalized() if side.length() > 0.2 else Vector3.RIGHT) * 1.3)
			var spot := _ground(pile)
			var lies: Node3D = p.load_
			p.load_ = null
			Load.put(p, lies, p.get_parent(), Load.slot(spot if spot != Vector3.INF else pile, int(j.count) - int(j.left)))
			_left_things.append(lies)
		j.left -= 1
		if j.left > 0:
			SaveGame.say(tr("%d more to go.") % j.left)
			return
		if j.get("notice", "") != "":
			j.pay = QuestWorld._paid(self, str(j.notice), {"pay": j.pay, "kind": "haul", "board": boss.island})
		else:
			j.pay = Books.pay(boss, _region(boss), int(j.pay))  # it's their money (what they haven't got, their island adds)
			_put_back(j, int(j.count), boss)
		p.coins += int(j.pay)
		boss.memory.remember("worked_for_me", "player", 6.0)
		if boss.faction != "":
			p.change_reputation(boss.faction, JOB_REP)  # you did their people a service: it gets around
		Living.write(boss, World.clock.minutes, "hired the newcomer for a job, and they did it well")
		boss.say_line(tr(j.done), 5.0)
		SaveGame.auto.ask("quest")
		SaveGame.say(tr("Job done: +%d coins.") % int(j.pay))
		_player().gain_xp("job")
		p.job = {}


## The job for the save file: the boss by node name (ids repeat), the things still lying around.
func job_state() -> Dictionary:
	var j: Dictionary = _player().job
	if j.is_empty() or not is_instance_valid(j.boss):
		return {}
	var out := {}
	for k: String in ["task", "thing", "color", "count", "pay", "done", "left", "carrying"]:
		out[k] = j[k]
	for k: String in ["notice", "good", "to_store"]:
		if j.has(k):
			out[k] = j[k]
	out.boss = String(j.boss.name)
	out.things = j.things.filter(func(t: Variant) -> bool: return is_instance_valid(t)).map(func(t: Node3D) -> Array: return Save.vec_to(t.global_position))
	return out


## Back from a save (checked: it's a file players can edit). Anything wrong = no job.
func load_job(d: Variant) -> void:
	var p := _player()
	for t: Variant in p.job.get("things", []) + [p.load_] + _left_things:
		if is_instance_valid(t):
			t.queue_free()
	_left_things = []
	p.load_ = null
	p.remove_meta("carries")
	p.job = {}
	if not d is Dictionary or not d.get("boss") is String or not d.get("things") is Array:
		return
	var boss: Node = null
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.name == d.boss:
			boss = npc
	if boss == null or not d.get("thing") is String or not d.get("task") is String:
		return
	var j := {"boss": boss, "task": d.task, "thing": d.thing, "color": str(d.get("color", "#8b5a2b")), "done": str(d.get("done", "")),
		"count": int(Save.number(d.get("count"), 1)), "pay": maxi(int(Save.number(d.get("pay"), 0)), 0),
		"left": clampi(int(Save.number(d.get("left"), 1)), 1, 20), "carrying": d.get("carrying") == true, "things": []}
	if d.get("notice") is String and d.get("good") is String:
		j.merge({"notice": d.notice, "good": d.good, "to_store": true})
	for at: Variant in d.things.slice(0, 20):
		j.things.append(_thing(p.get_parent(), Save.vec_from(at, boss.global_position), String(j.thing)))
	p.job = j
	if j.carrying:  # (you had it in your arms)
		var mine := _thing(p.get_parent(), p.global_position, String(j.thing))
		mine.remove_from_group("interactable")
		p.load_ = mine
		Load.take(p, mine)


## What a job's things are made of: a load is so many units of the island's goods.
const MATTER := {"basket": ["food", 5.0], "sack": ["food", 5.0], "barrel": ["food", 5.0], "crate": ["iron", 0.5], "log": ["timber", 5.0], "cloth bolt": ["cloth", 2.0]}


func _put_back(j: Dictionary, n: int, boss: Variant) -> void:
	var m: Array = MATTER.get(String(j.thing), [])
	if not m.is_empty() and is_instance_valid(boss):
		Books.store(_region(boss), m[0], m[1] * n)


func drop_job(why: String) -> void:
	var p := _player()
	if p.job.get("notice", "") != "":  # the loads lie on the quay again, and the notice hangs there again
		var life: Node = _gen().get_node_or_null("NoticeLife")
		var n: Dictionary = life.find(str(p.job.notice)) if life else {}
		if not n.is_empty():
			var l: Dictionary = life._load_of(n)
			if not l.is_empty():
				l.loads = int(l.loads) + int(p.job.left)
			life.yours_no_more(str(p.job.notice))
	elif not p.job.is_empty():
		_put_back(p.job, int(p.job.count), p.job.boss)
	for t: Variant in p.job.get("things", []):  # (they lie there; whoever owns them fetches them)
		if is_instance_valid(t):
			t.remove_from_group("interactable")
			_left_things.append(t)
	p.job = {}
	if p.load_ != null:
		load_dropped()
	SaveGame.say(why)


# ---------------------------------------------------------------- D2 shop + bag

## A trader's counter (2026-12-29): tabs on top, the things as lines to click, and beside them a box with what the
## chosen one is like and its buttons. `place` = what they carry ("me"), their bench or their store ("" = wherever you
## stand with them). What lies somewhere else can be looked up, but to buy it they take you there (trade_posts.gd).
func open_shop(npc: Node, note: String = "", place := "") -> void:
	var p := _player()
	var region := _region(npc)
	var posts := _posts()
	var shop: Dictionary = posts.of(npc)
	if place == "":
		place = posts.here(npc)
	var there: bool = posts.at(npc, place)
	npc.learn(Traits.deal_fact(npc.traits))  # their prices tell you: greedy, or generous
	var text: String = "%s:  %s\n" % [npc.display_name, _shop_words(npc, place, there)] + tr("You have %d coins.") % p.coins
	if not region.is_empty() and Ledger.price(region) > Ledger.BASE_PRICE * 1.5:
		text += "\n" + tr("(Food is dear here: the island is short of it.)")
	if note != "":
		text += "\n" + tr(note)
	var choices := _tabs(npc, place)
	if not there:
		choices.append(_way_row(npc, place))
	for id: String in items.items:
		var n := int(shop[place].get(id, 0))
		if n <= 0:
			continue
		var price := Trade.price(items, id, region, npc.traits, _charm())
		var row := _thing_row(id, price, int(p.bag.get(id, 0)))
		row.item.specs.append([tr(PLACE_NAMES[place]), str(n)])
		if there:
			row.call = _buy.bind(npc, id, place)
			row.acts = [{"text": tr("Buy (%d coins)") % price, "call": row.call}]
			if place == "store" and n >= Shop.BULK and Shop.SMALL.has(id):  # a whole sack or crate of it
				row.acts.append({"text": tr("Buy %d (%d coins)") % [Shop.BULK, price * Shop.BULK], "call": _buy.bind(npc, id, place, Shop.BULK)})
		else:
			row.call = _go_there.bind(npc, place)
			row.acts = [{"text": tr("Take me there"), "call": row.call}]
		choices.append(row)
	if shop[place].is_empty():
		text += "\n" + tr("(Nothing left. The island has to make more.)")
	choices.append({"text": "Leave", "call": _box().close})
	_box().menu(text, choices, npc)


const Shop := preload("res://src/sim/shop.gd")
const Books := preload("res://src/sim/books.gd")
const PLACE_NAMES := {"me": "On them", "bench": "On the bench", "store": "In the store"}


func _posts() -> Node:
	return _gen().get_node("TradePosts")


func _shop_words(npc: Node, place: String, there: bool) -> String:
	var line: String = preload("res://src/view/talk.gd").line(npc, "shop_" + place + ("" if there else "_far"))
	return line.replace("{bench}", _posts().directions(npc, "bench")).replace("{store}", _posts().directions(npc, "store"))


func _way_row(npc: Node, place: String) -> Dictionary:
	return {"text": tr("Take me to your bench.") if place == "bench" else tr("Take me to your store."), "id": "way", "call": _go_there.bind(npc, place)}


## "Come with me": they walk to their bench or store and you follow; there you trade.
func _go_there(npc: Node, place: String) -> void:
	_box().close()
	npc.say_line(preload("res://src/view/talk.gd").line(npc, "shop_come").replace("{where}", _posts().directions(npc, place)), 4.0)
	_posts().show_way(npc, place)


## E at a bench or a store: its trader, if they are by; else nobody serves you (they come if they can).
func counter(at: Node3D) -> void:
	var npc: Node3D = _posts().keeper(str(at.get_meta("trader")))
	var place := str(at.get_meta("kind"))
	if npc == null:
		SaveGame.say(tr("Nobody minds this any more."))
	elif npc.knocked_out or npc.doing == "sleep" or not npc.is_physics_processing():
		SaveGame.say(tr("%s's. Nobody is here to sell.") % npc.real_name)
	elif _posts().at(npc, place):
		open_shop(npc, "", place)
	elif npc.can_talk():
		npc.say_line(preload("res://src/view/talk.gd").line(npc, "shop_wait"), 3.0)
		_posts().show_way(npc, place)


func _tabs(npc: Node, on: String) -> Array:
	var out := [["me", "On me", open_shop.bind(npc, "", "me")]]
	for place: String in ["bench", "store"]:
		if _posts().spot(npc, place).is_finite() or not _posts().of(npc)[place].is_empty():
			out.append([place, "Bench" if place == "bench" else "Store", open_shop.bind(npc, "", place)])
	if not _player().bag.is_empty():
		out.append(["sell", "Sell", _sell_menu.bind(npc)])
	var boat := _boat_near(_player())
	if boat and boat.get("cargo") != null:
		out.append(["cargo", "Cargo", _cargo_menu.bind(npc, boat, "")])
	out.append(["returns", "Returns", _returns_menu.bind(npc)])
	return out.map(func(t: Array) -> Dictionary: return {"text": t[1], "call": t[2], "tab": true, "on": t[0] == on, "id": "tab_" + t[0]})


## A line for one thing and what its box says.
func _thing_row(id: String, price: int, have: int) -> Dictionary:
	var it: Dictionary = items.items[id]
	var name := tr(str(it.name))
	name = name.substr(0, 1).to_upper() + name.substr(1)
	var specs: Array = Trade.specs(items, id).map(func(r: Array) -> Array: return [tr(r[0]), tr(r[1])])
	specs.append([tr("Price"), tr("%d coins") % price])
	specs.append([tr("You have"), str(have)])
	return {"text": "%s  —  %s" % [name, tr("%d coins") % price], "id": id,
		"item": {"title": name, "specs": specs, "about": tr(Trade.refund_policy(items.refunds))}}


## A weapon in a line: what it does and what it is like.
func about(it: Dictionary) -> String:
	match str(it.kind):
		"gun":
			return tr("%s damage to %d m, %.1f s to load") % [("%d x %d" % [int(it.pellets), int(it.damage)]) if it.has("pellets") else str(int(it.damage)), int(it.range), float(it.reload)] + (tr(", two shots") if int(it.get("barrels", 1)) > 1 else "")
		"thrown":
			return tr("%d damage, thrown") % int(it.damage) + (tr(", to all within %d m") % int(it.blast) if it.has("blast") else "")
	return tr("+%d damage; %s") % [int(it.damage), tr(str(preload("res://src/sim/combat.gd").family(it).text))]


## Buys `n` of it off that very place ("" = wherever they have it): the thing changes hands, and so do the coins.
func _buy(npc: Node, id: String, place := "", n := 1) -> void:
	var p := _player()
	var shop: Dictionary = _posts().of(npc)
	if place == "":
		place = Shop.where(shop, id)
	if place == "" or int(shop[place].get(id, 0)) < n:
		open_shop(npc, "That's gone.", place)
		return
	var cost := Trade.price(items, id, _region(npc), npc.traits, _charm()) * n
	if cost > p.coins:
		open_shop(npc, "You can't afford that.", place)
		return
	Shop.take(shop, place, id, n)
	var pack := int(items.items[id].get("pack", 1)) * n
	p.bag[id] = int(p.bag.get(id, 0)) + pack
	var now: float = World.clock.minutes
	p.receipts = p.receipts.filter(func(r: Dictionary) -> bool: return Trade.refund(items.refunds, 1000, r.at, now) > 0)
	if not p.receipts.any(func(r: Dictionary) -> bool: return r.back and r.from == npc.id and r.id == id):
		p.gain_xp("trade")  # (buy, return, buy again must not teach you anything twice)
	p.receipts.append({"id": id, "n": pack, "paid": cost, "at": now, "from": npc.id, "back": false})
	npc.coins += float(cost)
	p.coins -= cost
	if items.items[id].kind in ["weapon", "gun", "thrown"]:
		p.select_weapon(id)  # what you've just bought is in your hand
	open_shop(npc, tr("Bought: %s.") % tr(items.items[id].name) if n == 1 else tr("Bought: %d x %s.") % [n, tr(items.items[id].name)], place)


## Coins this receipt still gets back from this trader (0 = not here, too late, or the thing is no longer whole in your bag).
func refund_of(npc: Node, r: Dictionary) -> int:
	if r.back or r.from != npc.id or not items.items.has(r.id) or int(_player().bag.get(r.id, 0)) < int(r.n):
		return 0
	return Trade.refund(items.refunds, int(r.paid), r.at, World.clock.minutes)


func _returns_menu(npc: Node, note: String = "") -> void:
	var p := _player()
	var text := tr("%s:  Bring it back unused.") % npc.display_name + "\n" + tr(Trade.refund_policy(items.refunds))
	if note != "":
		text += "\n" + note
	var choices := _tabs(npc, "returns")
	var shown := 0
	for i in p.receipts.size():
		var r: Dictionary = p.receipts[i]
		var back := refund_of(npc, r)
		if back <= 0:
			continue
		var row := _thing_row(r.id, int(r.paid), int(p.bag.get(r.id, 0)))
		row.id = "receipt_%d" % i
		row.text = tr("%s  —  %d coins back") % [row.item.title, back]
		var hours := int((World.clock.minutes - float(r.at)) / 60.0)
		row.item.specs.append([tr("Bought"), tr("%d hours ago") % hours])
		row.item.specs.append([tr("You get back"), tr("%d coins") % back])
		row.call = _return.bind(npc, r)
		row.acts = [{"text": tr("Return it (%d coins back)") % back, "call": row.call}]
		choices.append(row)
		shown += 1
	if shown == 0:
		text += "\n" + tr("(Nothing of mine you can return.)")
	choices.append({"text": "Back", "call": open_shop.bind(npc)})
	_box().menu(text, choices, npc)


func _return(npc: Node, r: Dictionary) -> void:
	var p := _player()
	var back := refund_of(npc, r)
	if back <= 0:
		_returns_menu(npc)
		return
	if Books.purse(_region(npc)) * Books.SHARE + npc.coins < back:
		_returns_menu(npc, tr("(They've spent it. Come back when they have coins.)"))
		return
	for i in int(r.n):
		Trade.take(p.bag, r.id)
	Shop.put(_posts().of(npc), items, r.id, maxi(int(r.n) / int(items.items[r.id].get("pack", 1)), 1))
	p.coins += Books.pay(npc, _region(npc), back)
	r.back = true
	_returns_menu(npc, tr("Returned: %s, %d coins back.") % [tr(items.items[r.id].name), back])


func _sell_menu(npc: Node, note := "") -> void:
	var p := _player()
	var region := _region(npc)
	var choices := _tabs(npc, "sell")
	for id: String in p.bag:
		if items.items.has(id) and items.items[id].kind != "parcel":  # (what was given into your care is not yours to sell)
			var each := Trade.sell_price(items, id, region, npc.traits)
			var row := _thing_row(id, each, int(p.bag[id]))
			row.text = tr("%s x%d  —  %d coins each") % [row.item.title, p.bag[id], each]
			var to: String = "store" if Shop.size(items, id) == "huge" else "bench"
			if Shop.size(items, id) == "small" or _posts().at(npc, to):
				row.call = _sell.bind(npc, id)
				row.acts = [{"text": tr("Sell one (%d coins)") % each, "call": row.call}]
			else:  # (a big thing goes where they keep such things)
				row.call = _go_there.bind(npc, to)
				row.acts = [{"text": tr("Take it to the bench") if to == "bench" else tr("Take it to the store"), "call": row.call}]
				row.item.specs.append([tr("They buy it"), tr("at their bench") if to == "bench" else tr("at their store")])
			choices.append(row)
	choices.append({"text": "Back", "call": open_shop.bind(npc)})
	_box().menu(tr("%s:  Show me what you've got.") % npc.display_name + "\n" + note, choices, npc)


func _sell(npc: Node, id: String) -> void:
	var p := _player()
	var region := _region(npc)
	var got := Trade.sell_price(items, id, region, npc.traits)
	if int(p.bag.get(id, 0)) <= 0:
		return
	if npc.coins + Books.purse(region) * Books.SHARE < got:
		_sell_menu(npc, tr("(They haven't that many coins, and neither has the island.)"))
		return
	Trade.take(p.bag, id)
	_posts().of(npc).loose = _loose(npc, id)
	p.gain_xp("trade")
	p.coins += Books.pay(npc, region, got)
	if p.bag.is_empty():
		open_shop(npc)
	else:
		_sell_menu(npc)


## One piece came in: things sold by the bundle go on the counter once a bundle is full. Returns the loose pieces.
func _loose(npc: Node, id: String) -> Dictionary:
	var shop: Dictionary = _posts().of(npc)
	var loose: Dictionary = shop.get("loose", {})
	var pack := int(items.items[id].get("pack", 1))
	loose[id] = int(loose.get(id, 0)) + 1
	if loose[id] >= pack:
		Shop.put(shop, items, id, loose[id] / pack)
		loose[id] %= pack
	if loose[id] == 0:
		loose.erase(id)
	return loose


func open_bag(note: String = "") -> void:
	var p := _player()
	var text := tr("Your bag  (%d coins)") % p.coins + ("\n" + tr(note) if note != "" else "")
	if p.bag.is_empty():
		text += "\n" + tr("Empty. Traders sell food, bandages and weapons.")
	var choices: Array = []
	for id: String in p.bag:
		var it: Dictionary = items.items.get(id, {})
		if it.get("kind") in ["food", "medicine"]:
			choices.append({"text": tr("Use %s x%d  (+%d HP)") % [tr(it.name), p.bag[id], int(it.heal)], "call": _use.bind(id)})
		elif it.get("kind") in ["weapon", "gun", "thrown"]:
			choices.append({"text": tr("Hold the %s  (damage %d)") % [tr(it.name), int(it.damage)], "call": func() -> void:
				p.select_weapon(id)
				open_bag()})
		elif it.get("kind") == "ammo":
			choices.append({"text": "%s x%d" % [tr(it.name), p.bag[id]], "call": open_bag})
	var tricks: RefCounted = p.stealth.tricks
	if tricks.uniform:
		choices.append({"text": tr("Take off the Marine uniform") if tricks.disguise != "" else tr("Put on the Marine uniform"), "call": func() -> void:
			tricks.drop_disguise() if tricks.disguise != "" else tricks.wear_uniform()
			_box().close()})
	choices.append({"text": "Close", "call": _box().close})
	_box().menu(text, choices)


## Eat or bandage: takes one from the bag and heals (the game menu's Bag page and the bag talk menu both call this).
func use_item(id: String) -> void:
	var p := _player()
	var it: Dictionary = items.items[id]
	p.guide.ate = true  # (the guide: you know your bag)
	if int(p.bag.get(id, 0)) <= 0:
		return
	if p.health.current >= p.health.maximum:  # (it was eaten for nothing until 2026-12-30)
		SaveGame.say(tr("You are in full health. Keep it for later."))
		return
	Trade.take(p.bag, id)
	p.health.current = mini(p.health.current + int(it.heal), p.health.maximum)


func _use(id: String) -> void:
	var full: bool = _player().health.current >= _player().health.maximum
	use_item(id)
	open_bag(tr("You are in full health. Keep it for later.") if full else tr("You use the %s.") % tr(items.items[id].name))


# ---------------------------------------------------------------- D3 favours

## Everyone on an island (by name) who is loaded and alive.
func _folk_on(island: String) -> Array:
	return get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.island == island and n.island != "" and not n.dead)


func _folk(npc: Node) -> Array:
	return get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.island == npc.island and n.island != "" and not n.dead)


func _ask(npc: Node) -> void:
	var problem := Asks.problem(npc, _folk(npc), _region(npc), World.clock.day())
	var story := stories.offer(npc)  # (what happened to them weighs more than a debt)
	if not story.is_empty():
		stories._open(story, npc)
		return
	if problem.is_empty():
		_say(npc, "Help? No, I'm fine. Kind of you to ask, though.")
		return
	problem.giver_name = npc.real_name
	problem.giver_where = _where_lives(npc, npc)  # they tell you where to find them again: their street
	if problem.has("target"):
		problem.target_name = _npc_by_id(problem.target).real_name
		problem.target_where = _where_lives(_npc_by_id(problem.target), npc)
	problem.merge(Asks.default_terms(problem, npc.traits), true)
	var line: String = tr(problem.text)
	if Llm.is_ready():  # Q1: the person makes the quest (terms + words); the game keeps the motive and the pay
		_box().menu("%s:  ..." % npc.display_name, [], npc)
		var made := NpcTalk.parse_quest(await Llm.chat(NpcTalk.quest_request(npc.real_name, npc.role, problem.text, Asks.allowed(problem)), 0))  # (slot 0: the talk's own slot keeps its place)
		if not made.is_empty():
			problem.merge(Asks.clean_terms(problem, made), true)
			var said := NpcTalk.clean(made.line, npc.real_name)
			if said.length() > 8 and not NpcTalk.bad_reply(said, "Anything I can help with?", []):
				line = said
	problem.pay = int(Asks.reward(problem, npc.coins).coins)
	var where := (" " + tr("(%s lives %s.)") % [problem.target_name, problem.target_where]) if problem.get("target_where", "") != "" else ""
	_box().menu("%s:  %s\n%s\n%s" % [npc.display_name, line, terms_text(problem), where.strip_edges()], [
		{"text": "I'll do it.", "call": _accept.bind(npc, problem), "confirm": tr("Take the job"),
			"item": Deal.box(self, tr("A job for %s") % npc.display_name, 0, (QuestWorld.about_them(self, problem.merged({"kind": "bully"}, true)) if problem.has("target") else []) + [[tr("Pay when done"), tr("%d coins") % int(problem.pay)], [tr("Terms"), terms_text(problem.merged({"pay": 0}, true))]])},
		{"text": "Not now.", "call": _box().close}], npc)


## The giver's conditions, as the box and the log show them.
func terms_text(a: Dictionary) -> String:
	var t := tr("Within %d hours.") % int(a.get("hours", 48))
	if a.get("no_kill", false):
		t += " " + tr("Nobody dies.")
	if a.get("unseen", false):
		t += " " + tr("Nobody may see you.")
	if int(a.get("pay", 0)) > 0:
		t += " " + tr("Pay: %d coins.") % int(a.pay)
	return t


func _accept(npc: Node, problem: Dictionary) -> void:
	if not problem.has("hours"):
		problem.merge(Asks.default_terms(problem, npc.traits))
	problem.deadline = World.clock.minutes + float(problem.hours) * 60.0
	problem.state = "open"
	problem.giver_id = npc.id
	_player().asks[npc.id] = problem
	log.stale()
	_say(npc, "Thank you. Really.")
	SaveGame.say(tr("New favour for %s.") % npc.real_name)


func _collect(debtor: Node, a: Dictionary) -> void:
	if not Traits.pays_debts(debtor.traits):  # a liar won't pay, money or not: only a beating settles it
		debtor.learn("a liar")
		_say(debtor, tr("Owe %s? I paid that back ages ago. Ask anyone.") % a.giver_name)
	elif debtor.coins >= float(a.amount):
		debtor.coins -= float(a.amount)
		debtor.debts.erase(a.giver)
		a.held = int(a.amount)
		a.state = "collected"
		debtor.memory.remember("shook_me_down", "player", -6.0)
		_say(debtor, "Fine! Take it, and tell them we're square.")
	else:
		_say(debtor, "I don't have it! Leave me alone.")


## Somebody has given in to you (mortal.gd): bullies are taught their lesson, debtors pay up.
## The bully on your first beach: whoever put him down, it counts (guide.gd _settled).
func _brute_down(npc: Node) -> void:
	if npc.name == "StartBrute":
		_player().guide.brute = true


func on_beaten(npc: Node) -> void:
	var p := _player()
	_brute_down(npc)
	var seen := _seen_doing(npc)
	for giver: String in p.asks.keys():
		var a: Dictionary = p.asks[giver]
		if a.get("target") != npc.id or a.state != "open":
			continue
		if Asks.broken(a, World.clock.minutes, false, seen) != "":
			_fail(giver, "seen")
		elif a.kind == "bully" or a.get("wish") == "beat":
			a.state = "done"
			if a.has("board"):
				SaveGame.announce(tr("Job done"), tr("%s has given in. Claim the reward at the notices of %s.") % [a.target_name, a.board])
		elif a.kind == "debt":
			var take := mini(int(npc.coins), int(a.amount))
			npc.coins -= float(take)
			npc.debts.erase(giver)
			a.held = take
			a.state = "collected"
	_boss_beaten(npc)


func _boss_beaten(npc: Node) -> void:
	var p := _player()
	if not p.job.is_empty() and p.job.boss == npc:
		drop_job(tr("Your own boss is dead. The job's off.") if npc.dead else tr("You beat up your own boss. The job's off."))


## Someone besides `npc` (lying there or not) saw you just now (Deeds.caught's rule: awake, active, a clear sight).
func _seen_doing(npc: Node) -> bool:
	for n: Node in get_tree().get_nodes_in_group("npc"):
		if n != npc and not n.knocked_out and n.sees_you():
			return true
	return false


## Somebody is dead, by anybody or anything (mortal.gd): a killing wanted is done; one forbidden fails the ask; a job that only wanted
## them beaten, and said nothing about it, is done too, if it was you. And what the dead one had asked of you is off.
func on_killed(npc: Node, by: String) -> void:
	var p := _player()
	if p == null:
		return
	var seen := by == "player" and _seen_doing(npc)
	_boss_beaten(npc)
	_brute_down(npc)
	var gen := _gen()
	if gen and gen.has_node("Land"):
		gen.get_node("Land").thefts.died(npc.id)
	if gen and gen.has_node("NoticeLife"):
		gen.get_node("NoticeLife").died(npc.id)
	for giver: String in p.asks.keys():
		var a: Dictionary = p.asks[giver]
		if (giver == npc.id or a.get("giver_id", "") == npc.id) and not a.has("board"):
			_fail(giver, "gone")  # (nobody left to do it for, and nobody to pay for it)
			continue
		if a.get("target") != npc.id or a.state != "open":
			continue
		if Hand.ITEM.has(a.kind) or a.kind == "passage":
			Hand.gone(self, giver, npc)
			continue
		var why := Asks.broken(a, World.clock.minutes, true, seen)
		if why == "killed" and by != "player" and not by in p.crew:  # (not your doing: nobody blames you)
			_fail(giver, "gone")
		elif why != "":
			_fail(giver, why)
		elif by == "player" and (a.kind == "bully" or a.has("wish")):
			a.state = "done"
			if a.has("board"):
				SaveGame.announce(tr("Job done"), tr("%s is dead. Claim the reward at the notices of %s.") % [a.target_name, a.board])
		elif by == "player" and a.kind == "debt" and npc.coins >= 1.0:
			var take := mini(int(npc.coins), int(a.amount))
			npc.coins -= float(take)
			a.held = take
			a.state = "collected"
		elif a.has("wish") or a.kind in ["bully", "debt", "parcel", "passage"]:
			_fail(giver, "gone")


## Out of time, or a term broken: the giver remembers you let them down (and it spreads like any memory).
func _fail(giver: String, why: String) -> void:
	var p := _player()
	var a: Dictionary = p.asks.get(giver, {})
	if a.is_empty():
		return
	p.asks.erase(giver)
	if a.kind == "debt" and int(a.get("held", 0)) > 0:  # (what you collected for them is their family's now)
		var them: Node3D = log.seek.body(giver)
		Hand.inherit(self, them.family if them else [], _region(them) if them else _region_named(_gen().island_near(p.global_position)), float(a.held))
		SaveGame.say(tr("The money you collected goes to their family."))
	if a.kind == "letter" and Hand.out_of_bag(p, "letter"):  # (paper and wax for the stores here)
		Hand._stuff(self, a, _gen().island_near(p.global_position))
	if a.has("board"):
		var life: Node = _gen().get_node_or_null("NoticeLife") if _gen() else null
		if a.kind == "passage":  # a passenger you never brought there: they leave you at the next shore, or go home
			var who: Node3D = life.person(str(a.target)) if life else null
			if who and who.aboard:
				who.set_meta("leaves", true)
			elif who and who.following:
				who.following = false
				who._update_routine()
		if a.kind in ["parcel", "mail"] and Hand.out_of_bag(p, a.kind) and life:  # (too late: whoever sent it comes for it)
			SaveGame.say(tr("Somebody comes to fetch %s back.") % tr(Hand.WORDS[a.kind]))
		if life and why == "gone":  # nobody's fault: what was laid aside goes back to whoever laid it
			var n: Dictionary = life.find(giver)
			if not n.is_empty() and n.state == "taken":
				life.withdraw(n, life._now())
		elif life and int(a.get("held", 0)) == 0:
			life.yours_no_more(giver)
		elif life and why == "gone" and not life.find(giver).is_empty():
			life.withdraw(life.find(giver), World.clock.minutes)  # (what was laid aside for it goes back)
	if a.has("chain"):  # a quest chain's step failed: the chain is over
		p.chains.erase(a.chain)
	if why != "gone":
		known.remember(str(a.get("giver_id", giver)), "let_me_down", -10.0 if why != "gave_up" else -5.0)  # (a trader's contract is keyed "cargo_<id>"; whoever has no body near you hears of it too)
	if why == "gave_up":  # (you know it: you said so)
		return
	var reason: String = {"too_late": "too late", "killed": "someone died", "seen": "you were seen", "gone": "somebody else got there first, or they are dead"}.get(why, why)
	SaveGame.announce(tr("Favour failed"), tr("%s: %s.") % [a.get("giver_name", "?"), tr(reason)])


func _asks_tick() -> void:
	var p := _player()
	for giver: String in p.asks.keys():
		if quay.brings(giver):
			continue  # (they are carrying it up right now)
		if int(p.asks[giver].get("held", 0)) == 0 and Asks.broken(p.asks[giver], World.clock.minutes, false, false) == "too_late":
			_fail(giver, "too_late")


func _finish(npc: Node) -> void:
	var p := _player()
	var a: Dictionary = p.asks[npc.id]
	var r := Asks.reward(a, npc.coins)
	var coins := mini(int(r.coins), int(a.get("held", npc.coins)))
	var now: float = World.clock.minutes
	match a.kind:
		"food":
			var food := Trade.any_food(items, p.bag)
			Trade.take(p.bag, food)
			npc.ate_day = World.clock.day()
			Living.write(npc, now, "was given food by the newcomer when I was hungry")
		"debt":
			npc.coins += float(int(a.get("held", 0)) - coins)
			Living.write(npc, now, "got my money back from %s, thanks to the newcomer" % a.target_name)
		"bully":
			Living.write(npc, now, "saw the newcomer teach %s a lesson" % a.target_name)
		"grudge":
			Living.write(npc, now, ("had the newcomer settle things with %s for good" if a.wish == "kill" else "had the newcomer give %s a beating") % a.target_name)
	if a.kind != "debt":
		npc.coins = maxf(npc.coins - float(coins), 0.0)
	p.coins += coins
	npc.memory.remember("helped_me", "player", float(r.opinion))  # strong enough to spread as a rumor
	if npc.faction != "":
		p.change_reputation(npc.faction, FAVOUR_REP)
	p.asks.erase(npc.id)
	_say(npc, "You did it! I won't forget this.")
	_player().gain_xp("favour")
	QuestWorld.success(self, tr("Favour done"), tr("Favour done for %s.") % npc.real_name + (tr("  +%d coins") % coins if coins > 0 else ""))


# ---------------------------------------------------------------- D4 crew

func _invite(npc: Node) -> void:
	var p := _player()
	if npc.faction != "":
		load("res://src/view/deeds.gd")._decide(_box(), npc, "crew", null, 0.0, {})  # (sworn to serve: you have to talk them out of it)
	elif p.crew.size() >= crew_size:
		_say(npc, "Your boat's full, captain. No room for me.")
	else:
		sign_on(npc)
		_say(npc, "Aye, captain! Where are we going?")


## They are of your crew from now on (asked as a friend, or for coins: deeds.gd).
func sign_on(npc: Node) -> void:
	var p := _player()
	if p.crew.is_empty() and p.larder() != null:
		p.stores += Books.draw(_region(npc), "food", float(mates.rules.bundle), 0.1)  # (the first brings a bundle of food from home)
	load("res://src/view/deeds.gd")._up(npc)
	p.crew.append(npc.id)
	mates.book(npc.id)
	SaveGame.announce(tr("Signed on"), tr("%s is of your crew. (%d aboard of %d)") % [npc.real_name, p.crew.size(), crew_size])
	npc.following = true
	npc.memory.remember("joined_crew", "player", 5.0)
	crew_changed()
	Living.write(npc, World.clock.minutes, "joined the newcomer's crew, because %s" % _why(npc, true))
	SaveGame.announce(tr("%s joined your crew") % npc.real_name, tr("They follow you ashore and come aboard with you. A crew trims the sails and mans the guns.") + " " + tr("They want %d coins a day, and food at sea.") % mates.wage(npc))


func _dismiss(npc: Node) -> void:
	_leave_crew(npc, "Suit yourself. I'll find my own way home.", "was let go from the newcomer's crew")


## What they remember best about you (good or bad) as words for their diary.
func _why(npc: Node, good: bool) -> String:
	var best: Dictionary = {}
	for e: Dictionary in npc.memory.entries:
		if e.about == "player" and e.event != "joined_crew" and (e.weight > 0.0) == good and (best.is_empty() or absf(e.weight) > absf(best.weight)):
			best = e
	return "of the time they %s" % best.event.replace("_", " ") if not best.is_empty() else ("they seemed decent" if good else "of how they treat people")


func _leave_crew(npc: Node, line: String, diary: String) -> void:
	var p := _player()
	p.crew.erase(npc.id)
	p.crew_book.erase(npc.id)
	command._drop(npc)
	command.plans.erase(npc.id)
	crew_changed()
	if npc.aboard:
		npc.set_meta("leaves", true)  # (at sea: they stay aboard until the next land, crew_ashore lets them go there)
	else:
		npc.following = false
		preload("res://src/view/voyages.gd").leave_you(_gen(), npc)  # (by the next ship, if home isn't here: law 3)
	Living.write(npc, World.clock.minutes, diary)
	npc.say_line(tr(line), 6.0)
	_box().close()


func crew_aboard(p: Node3D) -> void:
	for id: String in p.crew:
		var npc := _npc_by_id(id)
		if npc and not npc.aboard and not npc.out_of_it() and npc.following and npc.global_position.distance_to(p.global_position) < CREW_BOARD:
			_come_aboard(p, npc)
	crew_changed()
	var left: Array = crew_mates().filter(func(n: Node) -> bool: return not n.aboard and not gangway.is_coming(n)).map(func(n: Node) -> String: return n.real_name)
	if not left.is_empty():
		SaveGame.say(tr("Not aboard: %s.") % ", ".join(left))
	for npc: Node in get_tree().get_nodes_in_group("npc"):  # whoever goes with you for a while comes aboard too (2026-12-27)
		if npc.following and not npc.aboard and not npc.id in p.crew and not npc.out_of_it() and npc.global_position.distance_to(p.global_position) < CREW_BOARD:
			_come_aboard(p, npc)


const Transit := preload("res://src/view/transit.gd")


## They walk to where she lies and come over the rail after you (src/view/gangway.gd).
func _come_aboard(p: Node3D, npc: CharacterBody3D) -> void:
	if p._boat == null:
		npc.join_crew()
		return
	gangway.aboard(npc, p._boat, crew_changed, func() -> void:
		if is_instance_valid(npc) and not npc.knocked_out:
			npc.following = npc.id in p.crew
			SaveGame.say(tr("%s was left behind.") % npc.real_name))


## Your crew, those of them who are in the world.
func crew_mates() -> Array:
	var p := _player()
	return p.crew.map(_npc_by_id).filter(func(n: Variant) -> bool: return n != null and not n.dead)


## Somebody joined, left, came aboard or died: the best navigator who is still with you reads the charts (2026-12-28: the skill of one who had left, or was
## dead, stayed with you for ever).
func crew_changed() -> void:
	var p := _player()
	p.navigator_skill = 0.0
	for n: Node in crew_mates():
		if not n.out_of_it() and (n.aboard or n.following):
			p.navigator_skill = maxf(p.navigator_skill, n.navigation)
	p.hands_at = -1


## After a fight on a deck: whoever of yours had given in gets up and comes back with you, with the wounds they have. The dead are dead
## (their bodies: naval.gd _dead_on_my_deck).
func crew_carried(mates: Array) -> void:
	var names: Array = []
	for n: Variant in mates:
		if is_instance_valid(n) and not n.dead and n.out_of_it():
			if n.bound:
				Downed.Mortal.loosen(n, _player())
			Downed.Mortal.stand(n)
			if preload("res://src/view/transit.gd").shown():
				n.following = true  # (they come aboard with the others, on their own legs)
			else:
				n.join_crew()
			names.append(n.real_name)
	if not names.is_empty():
		SaveGame.say(tr("Your people help %s back aboard.") % ", ".join(names))
	crew_changed()


## Everybody who sails with you goes ashore with you: from where they stand on her deck, over the rail, one after the other.
func crew_ashore(p: Node3D) -> void:
	var k := 0
	var ship: Node3D = mates.ship()
	var away: Array = p.voyages.map(func(v: Dictionary) -> String: return str(v.who))
	for npc: Node3D in get_tree().get_nodes_in_group("npc"):
		if not npc.aboard or npc.dead or str(npc.name) in away or npc.has_meta("sails"):
			continue
		k += 1
		if Transit.shown() and ship != null and npc.global_position.distance_to(ship.global_position) < ship.reach() + 6.0:
			gangway.ashore(npc, ship, k)
		else:
			npc._set_aboard(false)
			npc.global_position = _beside(p, k)
		npc.following = true
		if npc.id in p.crew:
			npc.island = ""  # they live with you now, not on an island's Living sim
		elif npc.has_meta("leaves"):  # (you let them go at sea: here they go their own way)
			npc.remove_meta("leaves")
			preload("res://src/view/voyages.gd").leave_you(_gen(), npc)
	mates.stood_down()


## Open ground next to the player for the k-th crewmate (not in the water, not inside the boat or a house).
func _beside(p: Node3D, k: int) -> Vector3:
	for a in 8:
		var at := p.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * (a + k) / 8.0) * 1.6
		var g := _ground(at)
		if g != Vector3.INF and absf(g.y - p.global_position.y) < 1.0 and not _player_boat_at(g):
			return g + Vector3.UP * 0.3
	return p.global_position + Vector3.UP * 1.5  # on top of you: they slide off


func _player_boat_at(point: Vector3) -> bool:
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if b.global_position.distance_to(point) < 3.5:
			return true
	return false


## Crewmates who've come to dislike you walk off (only on land: nobody jumps ship mid-sea).
func _crew_tick() -> void:
	var p := _player()
	for id: String in p.crew.duplicate():
		var npc := _npc_by_id(id)
		if npc and not npc.aboard and npc.memory.opinion_of("player") < Traits.crew_limit(npc.traits):  # loyal ones forgive more
			_leave_crew(npc, "I'm done sailing with you. Find yourself another crew.", "left the newcomer's crew, because %s" % _why(npc, false))
			npc.memory.remember("left_crew", "player", -5.0)
			SaveGame.say(tr("%s left your crew.") % npc.real_name)


# ---------------------------------------------------------------- D5 bounty

func _pay_bounty(npc: Node) -> void:
	var p := _player()
	var f: String = npc.faction
	var cost := _bounty_price(npc)
	if p.coins < cost:
		_say(npc, tr("%d coins, and you've got %d. Come back with the money, or don't come back.") % [cost, p.coins])
		return
	p.coins -= cost
	_gen().order.Bank(float(cost))
	var cleared := _known_bounty(npc)  # only what they know of: a crime whose news hasn't arrived yet comes back later
	p.bounty[f] = maxf(p.bounty.get(f, 0.0) - cleared, 0.0)
	if p.bounty[f] < 1.0:
		p.bounty.erase(f)
	var known_rep: float = _gen().known_at(_gen().island_of(npc)).rep.get(f, 0.0)
	var slate := maxf(-known_rep, 0.0)  # a clean slate, not a friend
	p.reputation[f] = p.reputation.get(f, 0.0) + slate
	p.add_deed(f, slate, -cleared, "")  # paid here; the news travels like everything else
	_say(npc, "Paid in full. Your poster comes down. Don't make me put it back up.")


## What clearing your bounty costs with this soldier: a greedy one takes a "fee" (70%) and looks the other way.
func _bounty_price(npc: Node) -> int:
	var full := int(_known_bounty(npc))
	return int(full * 0.7) if Traits.of(npc.traits, "greed") >= Traits.GREEDY else full


## The bounty this soldier's people know about (word travels: their island's knowledge, not your total).
func _known_bounty(npc: Node) -> float:
	var gen := _gen()
	return gen.known_at(gen.island_of(npc)).bounty.get(npc.faction, 0.0) if gen else 0.0


## Who pays for your head on `island`: its ruler's soldiers (the navy for the government). "" = nobody.
func law_of(island: String) -> String:
	var gen := _gen()
	var r := _region_named(island)
	if gen == null or r.is_empty() or not gen.politics.factions.has(r.control):
		return ""
	return "navy" if gen.politics.factions[r.control].kind == "government" else r.control


const POSTER_SIGHT := 300.0  ## further than this nobody can read a board, so it isn't repainted


func _posters() -> void:
	var at: Vector3 = _player().global_position
	for board: Node3D in get_tree().get_nodes_in_group("poster"):
		if board.global_position.distance_squared_to(at) < POSTER_SIGHT * POSTER_SIGHT:
			_paint_poster(board)


func _paint_poster(board: Node3D) -> void:
	var gen := _gen()
	var f := law_of(board.get_meta("island", ""))
	var amount := int(gen.known_at(board.get_meta("island", "")).bounty.get(f, 0.0))  # what's known on THIS island
	var label: Label3D = board.get_node("Poster")
	if gen.has_node("NoticeLife"):
		gen.get_node("NoticeLife").pin(board)
	var top: Array = gen.board_posters(board.get_meta("island", ""))  # the board's own sheet: redrawn only after news
	if amount > 0:
		label.text = "%s\n%s\n%d %s\n- %s -" % [tr("WANTED"), tr(WANTED_FACE), amount, tr("coins"), gen.politics.factions[f].name.capitalize()]
		label.modulate = Color(0.75, 0.1, 0.05)
	elif not top.is_empty():  # ADR-005: the most wanted pirate this island knows of
		label.text = "%s\n%s\n%s %s\n(E)" % [tr("WANTED"), top[0].title, _money(float(top[0].bounty)), tr("coins")]
		label.modulate = Color(0.55, 0.12, 0.05)
	else:
		label.text = tr("NOTICES") + "\n" + tr("Nothing posted.")
		label.modulate = Color(0.2, 0.15, 0.1)


# ---------------------------------------------------------------- ADR-005: notice boards, shipyards, hailing ships

## The pirates an island's notice board shows (by the information rule: Order.KnownAt), most wanted first.
func wanted_at(island_name: String, count: int) -> Array:
	var gen := _gen()
	if gen == null or gen.order == null:
		return []
	var i: int = gen.island_index(island_name)
	if i < 0:
		return []
	return gen.order.KnownAt(i, World.clock.minutes, count).filter(func(c: Dictionary) -> bool: return not c.corsair)  # corsairs aren't wanted


static func _money(x: float) -> String:
	var s := str(int(x))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


## E at a notice board, on three pages: the jobs (one line each, the rest in the box beside), who is wanted, what is new.
func notices(island_name: String, page := "jobs") -> void:
	_player().guide.board = true  # (the guide: you know the board now)
	var gen := _gen()
	var lines: Array = []
	var choices: Array = QuestWorld.board_choices(self, island_name)  # (fills an empty board first)
	match page:
		"jobs":
			choices = choices.filter(func(c: Dictionary) -> bool: return c.get("kind", "") != "wanted")
			var life: Node = gen.get_node_or_null("NoticeLife")
			if life:
				lines.append_array(life.status(island_name).slice(-3))
			if not choices.any(func(c: Dictionary) -> bool: return c.has("kind") and c.kind != "map"):
				lines.append(tr("Every job is taken. New ones go up all the time."))
		"wanted":
			choices = choices.filter(func(c: Dictionary) -> bool: return c.get("kind", "") == "wanted")
			var f := law_of(island_name)
			var mine := int(gen.known_at(island_name).bounty.get(f, 0.0)) if f != "" else 0
			if mine > 0:
				var face := tr(WANTED_FACE)
				if "nickname" in gen.known_at(island_name).members:  # ADR-007: only once word of the name got here
					face = "%s, %s" % [_player().title(), face]
				lines.append("%s: %s — %s %s" % [tr("WANTED"), face, _money(mine), tr("coins")])
			for c: Dictionary in gen.board_posters(island_name).slice(0, 6):
				lines.append("%s — %s %s (%s): %s %s" % [c.title, tr("captain of"), String(c.name).capitalize(), tr(String(c.tier)), _money(float(c.bounty)), tr("coins")])
			if lines.is_empty():
				lines.append(tr("Nobody is wanted here."))
		"news":
			choices = []
			for n: Dictionary in _region_named(island_name).get("news", []).slice(-6):
				lines.append("• " + str(n.text))
			if lines.is_empty():
				lines.append(tr("Nothing new."))
	var tabs: Array = [["jobs", "Jobs"], ["wanted", "Wanted"], ["news", "News"]].map(func(t: Array) -> Dictionary: return {"text": t[1], "call": notices.bind(island_name, t[0]), "tab": true, "on": t[0] == page, "id": "tab_" + t[0]})
	_box().menu("\n".join(lines), tabs + choices + [{"text": "Close", "call": _box().close}], null, tr("Notices of %s") % island_name)


## E at a shipyard's sign: what it is building and for whom, what it is short of, your boat, a new ship to order.
## A ship in the same box as any other thing for sale.
func _ship_row(id: String, price: int, act: String, call: Callable, extra: Array = []) -> Dictionary:
	var c: Dictionary = preload("res://src/sim/order.gd").ship(id)
	var name := tr(str(c.label))
	var specs := [[tr("Length"), "%d m" % int(c.length)], [tr("Hull"), str(int(c.hull))], [tr("Guns"), str(int(c.guns))],
		[tr("Crew"), str(int(c.crew))], [tr("Speed"), "x%.2f" % float(c.speed)], [tr("Price"), tr("%s coins") % _money(float(price))]]
	specs.append_array(extra)
	return {"text": "%s  —  %s" % [name, tr("%s coins") % _money(float(price))], "id": "ship_" + id, "call": call,
		"item": {"title": name, "specs": specs, "about": tr("Ships are not taken back.")}, "acts": [{"text": act, "call": call}]}


func shipyard(yard_name: String) -> void:
	var p := _player()
	var gen := _gen()
	var Order := preload("res://src/sim/order.gd")
	var node: Node = gen.find_child(yard_name, true, false)
	var island: int = node.island if node else -1
	if p.ship_order.get("yard") == yard_name and not p.ship_order.has("island") and gen.order.OrderForPlayer(island, String(p.ship_order.ship)):
		p.ship_order.island = island  # (ordered in an older version: she is on the slip now)
	var y: Dictionary = gen.yard(yard_name, island)
	var mine: Dictionary = Order.with_upgrades(p.ship_class, p.upgrades, 40)
	var text := ""
	if y.ship == "":
		text = tr("\"Nothing on the slip. Nobody has ordered.\"")
	elif y.short == "hands":
		text = tr("\"There's nobody left to build ships.\"")
	elif y.short != "":
		text = tr("\"The %s for %s has to wait. There's no %s left on this island.\"") % [tr(String(y.label)).to_lower(), y.owner, y.short]
	else:
		text = tr("\"On the slip: a %s for %s, %d%% done.\"") % [tr(String(y.label)).to_lower(), y.owner, int(float(y.share) * 100.0)]
	if int(y.queue) > 0:
		text += "\n" + tr("%d more orders are waiting.") % int(y.queue)
	text += "\n" + tr("Your boat: %s — hull %d, speed x%.2f, %d guns, hold %d. You have %s coins.") % [tr(Order.ship(p.ship_class).label), int(mine.hull), float(mine.speed), int(mine.guns), int(mine.hold), _money(p.coins)]
	var choices: Array = []
	if not p.ship_order.is_empty() and p.ship_order.get("yard") == yard_name:
		if y["for"] == "player" and float(y.share) >= 1.0:
			choices.append({"text": tr("Take my new %s.") % tr(Order.ship(p.ship_order.ship).label), "call": _with("yard", node, _take_ship.bind(yard_name))})
		elif y["for"] == "player":
			text += "\n" + tr("Your %s: %d more days of work.") % [tr(Order.ship(p.ship_order.ship).label), ceili(float(y.days))]
	elif p.ship_order.is_empty() and y.short != "hands":
		for id: String in Order.player_ships():
			if id == p.ship_class and _boat_of(p) != null:
				continue
			var c := Order.ship(id)
			choices.append(_ship_row(id, int(c.price), tr("Order her"), _with("yard", node, _order_ship.bind(yard_name, id)),
				[[tr("Days to build"), str(int(c.build_days))], [tr("Timber needed"), str(int(gen.order.Need(id, "timber")))]]))
	if _boat_of(p) != null:
		choices.push_front({"text": tr("Paint her, name her, fit her out."), "call": _with("yard", node, ship_screen)})
	choices.append_array(_other_ships(node))
	choices = (_mend_row(node) + _shot_row(node) if node else []) + choices
	choices.append({"text": "Close", "call": _box().close})
	_box().menu(text, choices, node)


## A dock's boat seller (every dock in the world): a ready boat today, for more than a shipyard asks to build one.
const READY_PRICE := 1.2


func ready_boats(dock_name: String) -> Array:
	return ["boat", "sloop", "cutter", "brig"] if dock_name.begins_with("GenDock") else ["boat", "sloop", "cutter"]  # (a town's dock has the bigger one)


func ready_price(id: String) -> int:
	return int(float(preload("res://src/sim/order.gd").ship(id).price) * READY_PRICE)


## What it takes to put your boat right here: {boat, points, timber, masts, price, short (true = the island has too little timber)}, {} = nothing to do.
func mending(at: Node3D) -> Dictionary:
	var p := _player()
	var b := _boat_of(p)
	if b == null or b.sinking >= 0.0 or b.global_position.distance_to(at.global_position) > 160.0:
		return {}
	var lost: int = b.get_meta("wounds", {}).get("lost", []).size()
	var points: float = float(b.stats.hull) - b.hull
	if points < 1.0 and lost == 0 and not b.get_meta("wounds", {}).get("torn", false):
		return {}
	var timber := int(ceil(points * b.timber_a_point() + lost * maxf(b.timber_a_point() * float(b.stats.hull) * 0.2, 2.0)))
	var gen := _gen()
	var r: Dictionary = _region_named(gen.island_near(at.global_position))
	var wood: float = preload("res://src/sim/market.gd").price(r, "timber") * 1.12
	return {"boat": b, "points": points, "timber": timber, "masts": lost, "price": int(ceil(timber * wood * 1.4)), "short": Books.stock(r, "timber") < timber, "region": r}


func _mend_row(at: Node3D) -> Array:
	var m := mending(at)
	if m.is_empty():
		return []
	var rows: Array = [[tr("Hull"), "%d%%  →  100%%" % int(100.0 * m.boat.hull / m.boat.stats.hull)], [tr("Timber"), str(m.timber)]]
	if m.masts > 0:
		rows.append([tr("New masts"), str(m.masts)])
	var about := tr("There is not enough timber left on this island.") if m.short else tr("Or bring timber yourself: in her hold, tied up at a dock, your own hands mend her.")
	return [{"text": tr("Mend my ship."), "confirm": tr("Mend her"), "item": Deal.box(self, tr("Mend my ship"), -int(m.price), rows, about), "call": _with("yard" if at.is_in_group("shipyard") else "dock", at, _mend_her.bind(at))}]


## Shot and powder for your guns, cast out of this island's iron: {boat, balls, iron, price, region}, {} = the locker is full, or no boat of yours here.
func shot_deal(at: Node3D) -> Dictionary:
	var b := _boat_of(_player())
	if b == null or b.sinking >= 0.0 or b.global_position.distance_to(at.global_position) > 160.0:
		return {}
	var r := _region_named(_gen().island_near(at.global_position))
	var balls := mini(b.shot_room() - b.shot, int(Books.stock(r, "iron") * 0.5 * b.BALLS))
	if b.shot_room() - b.shot < 1:
		return {}
	return {"boat": b, "balls": balls, "iron": balls / b.BALLS, "price": int(ceil(balls / b.BALLS * preload("res://src/sim/market.gd").price(r, "iron") * 1.12 * 1.4)), "region": r}


func _shot_row(at: Node3D) -> Array:
	var d := shot_deal(at)
	if d.is_empty():
		return []
	if d.balls < 1:
		return [{"text": tr("Shot for my guns. (no iron left on this island)"), "call": func() -> void: pass}]
	return [{"text": tr("Shot for my guns."), "confirm": tr("Fill the locker"), "item": Deal.box(self, tr("Shot and powder"), -int(d.price), [[tr("Shot"), str(d.balls)], [tr("Aboard after that"), "%d / %d" % [d.boat.shot + d.balls, d.boat.shot_room()]], [tr("Iron"), "%.1f" % d.iron]], tr("Cast from this island's iron.")), "call": buy_shot.bind(at)}]


func buy_shot(at: Node3D) -> void:
	var d := shot_deal(at)
	var p := _player()
	_box().close()
	if d.is_empty() or d.balls < 1:
		return
	if p.coins < d.price:
		SaveGame.say(tr("You can't pay for that."))
		return
	p.coins -= d.price
	Books.give(d.region, float(d.price))
	d.boat.lay_in_shot(d.region, d.balls)
	SaveGame.say(tr("Her shot locker holds %d now.") % d.boat.shot)


func _mend_her(at: Node3D) -> void:
	var m := mending(at)
	var p := _player()
	_box().close()
	if m.is_empty():
		return
	if m.short:
		SaveGame.say(tr("There is not enough timber left on this island."))
		return
	if p.coins < m.price:
		SaveGame.say(tr("You can't pay for that."))
		return
	p.coins -= m.price
	Books.give(m.region, float(m.price))
	Books.draw(m.region, "timber", float(m.timber))
	m.boat.hull = float(m.boat.stats.hull)
	m.boat.ShipWounds.refit(m.boat)
	preload("res://src/view/sfx.gd").play(at, "hammer_wood", 2.0)
	SaveGame.say(tr("Her planks are sound again."))


func boatshop(sign: Node3D) -> void:
	var p := _player()
	var Order := preload("res://src/sim/order.gd")
	var mine := ShipGifts.Fleet.own(get_tree())
	var text := "\"Ready to sail today, if you have the coin.\"\nYour boat: %s. You have %s coins." % [Order.ship(p.ship_class).label if mine else "none", _money(p.coins)]
	var choices: Array = []
	var h: Dictionary = _haven_at(sign)
	for id: String in ready_boats(str(sign.get_meta("dock"))):
		if (id != p.ship_class or mine == null) and float(h.get("fishers" if id in SMALL_BOATS else "traders", 0.0)) >= 2.0:  # (one of the island's own: ADR-020)
			choices.append(_ship_row(id, ready_price(id), tr("Buy her now"), _with("dock", sign, buy_ready.bind(sign, id))))
	choices = _mend_row(sign) + _shot_row(sign) + _loan_choices(sign) + _other_ships(sign) + choices
	choices.append({"text": "Close", "call": _box().close})
	_box().menu(text, choices, sign)


## Nobody is ever stuck on an island (ADR-023): whoever has no ship is lent a small one of the island's own boats, and pays when they can.
func _loan_choices(sign: Node3D) -> Array:
	var p := _player()
	var out: Array = []
	var price := ready_price("boat")
	if ShipGifts.Fleet.yours(get_tree()).is_empty() and ShipGifts.Fleet.lender(p, sign.global_position) >= 0:
		out.append({"text": "I have no boat, and no money for one.", "call": borrow_boat.bind(sign), "confirm": tr("Borrow a boat"),
			"item": Deal.box(self, tr("A boat on loan"), 0, [[tr("Boat"), tr(preload("res://src/sim/order.gd").ship("boat").label)], [tr("To pay later"), tr("%s coins") % _money(price)], [tr("Where"), tr("at any dock")]], tr("One of the island's own fishing boats. She is yours when you have paid for her."))})
	for b: Node3D in ShipGifts.Fleet.yours(get_tree()):
		if b.lent != "":
			out.append({"text": tr("Here is the money for the boat I borrowed. (%s coins)") % _money(price), "call": _with("dock", sign, _pay_loan.bind(sign, b)), "confirm": tr("Pay for her"),
				"item": Deal.box(self, tr("The boat I borrowed"), -price, [[tr("Whose"), str(b.lent)]], tr("She is yours after that."))})
	return out


func borrow_boat(sign: Node3D) -> void:
	_box().close()
	var p := _player()
	var i := ShipGifts.Fleet.lender(p, sign.global_position)
	if i < 0 or not ShipGifts.Fleet.yours(get_tree()).is_empty():
		return
	var isle: String = _gen().world.islands[i].name
	var boat := ShipGifts.lay(p, "boat", sign.get_parent(), "boat_player", isle)
	if boat == null:
		return
	_gen().order.BoatLost(i, true)
	boat.gift = false
	boat.lent = isle
	ShipGifts.Fleet.make_own(p, boat)
	SaveGame.announce(tr("A boat on loan"), tr("The people of %s lend you one of their boats. Pay for her at any dock when you can.") % isle if boat.moored else tr("The people of %s lend you one of their boats. Somebody is bringing her in.") % isle)


func _pay_loan(sign: Node3D, b: Node3D) -> void:
	var p := _player()
	var price := ready_price("boat")
	if p.coins < price:
		SaveGame.say(tr("You can't pay for that."))
		boatshop(sign)
		return
	p.coins -= price
	Books.give(_region_named(b.lent), float(price))
	b.lent = ""
	SaveGame.say(tr("Paid. She is yours now."))
	_box().close()


const SMALL_BOATS := ["boat", "dinghy"]


func _haven_at(at: Node3D) -> Dictionary:
	var gen := _gen()
	return gen.order.Haven(gen.island_index(gen.island_near(at.global_position))) if gen and gen.order else {}


func buy_ready(sign: Node3D, id: String) -> void:
	var p := _player()
	var price := ready_price(id)
	if p.coins < price:
		SaveGame.say(tr("You can't pay for that."))
		boatshop(sign)
		return
	p.coins -= price
	var i: int = _gen().island_index(_gen().island_near(sign.global_position))
	if i >= 0:  # she was one of the island's boats (your old one stays yours, where she lies: ADR-023)
		_gen().order.BoatLost(i, id in SMALL_BOATS)
		Books.give(_region_named(_gen().world.islands[i].name), float(price))
	var boat := ShipGifts.lay(p, id, sign.get_parent(), "", str(_gen().world.islands[i].name) if i >= 0 else "")
	if boat:
		ShipGifts.Fleet.make_own(p, boat)
		SaveGame.say((tr("The %s is yours, moored at this dock.") if boat.moored else tr("The %s is yours. They are bringing her in to this dock.")) % tr(preload("res://src/sim/order.gd").ship(id).label))
	_box().close()


func _ask_ship(npc: Node) -> void:
	var r := ShipGifts.ask(_player(), npc)
	_box().close()
	npc.say_line(tr(str(r.line)), 7.0)


## Ships of yours lying here that are not your own ship yet, for the seller's and the yard's list.
func _other_ships(at: Node3D) -> Array:
	return ShipGifts.here(_player(), at.global_position).map(func(b: Node3D) -> Dictionary:
		var named := str(b.kept.get("look", {}).get("name", ""))
		return {"text": tr("Make the %s lying here my own ship.") % (tr(String(ShipGifts.Order.ship(b.ship_class).label)) + (" \"%s\"" % named if named != "" else "")), "call": _make_mine.bind(b)})


func _make_mine(b: Node3D) -> void:
	_box().close()
	if is_instance_valid(b) and ShipGifts.make_mine(_player(), b):
		SaveGame.say(tr("The %s is your own ship now. Your old one stays here for you.") % tr(String(ShipGifts.Order.ship(_player().ship_class).label)))
		SaveGame.auto.ask("ship")
	else:
		SaveGame.say(tr("Not now."))


func _boat_of(p: Node3D) -> Node3D:
	if p._boat:
		return p._boat
	var best: Node3D = null
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if not b.prize and not b.is_queued_for_deletion() and (best == null or b.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position)):
			best = b
	return best


func _order_ship(yard_name: String, id: String) -> void:
	var p := _player()
	var gen := _gen()
	var c: Dictionary = preload("res://src/sim/order.gd").ship(id)
	if p.coins < int(c.price):
		SaveGame.say(tr("You can't pay for that."))
		shipyard(yard_name)
		return
	var node: Node = gen.find_child(yard_name, true, false)
	if node == null or not gen.order.OrderForPlayer(node.island, id):
		SaveGame.say(tr("Nobody here can build her."))
		shipyard(yard_name)
		return
	p.coins -= int(c.price)
	Books.give(_region_named(gen.world.islands[node.island].name), float(c.price))
	p.ship_order = {"yard": yard_name, "ship": id, "island": node.island}
	SaveGame.say(tr("The keel of your %s is laid. She takes the island's own timber, iron and cloth: %d days, if it lasts.") % [tr(c.label), int(c.build_days)])
	shipyard(yard_name)


func _take_ship(yard_name: String) -> void:
	var p := _player()
	var gen := _gen()
	var node: Node = gen.find_child(yard_name, true, false)
	if node == null or not gen.order.TakePlayerShip(node.island):
		_box().close()
		return
	var cls := String(p.ship_order.ship)
	p.ship_order = {}
	var length := float(preload("res://src/sim/order.gd").ship(cls).length)
	var dock := ShipGifts.dock_by(p, node.global_position, length)
	var isle: String = gen.world.islands[node.island].name
	var boat: Node3D = null
	if Transit.shown() and dock and ShipGifts.Fleet.Sight.watched(p, node.global_position, 6.0, 400.0):  # you see her go down the slip; the yard's people sail her round to the dock
		boat = ShipGifts.Fleet.make(get_tree(), cls, "", "New")
		boat.lay_in_shot(_region_named(isle), boat.shot_room(), 0.1)
		node.launch_her(boat, func() -> void:
			if is_instance_valid(boat):
				boat.put_at_helm(ShipGifts.Fleet.sailor(get_tree(), isle, boat.global_position), dock))
	else:
		boat = ShipGifts.lay(p, cls, dock, "", isle)
	if boat:
		boat.gift = true  # (marked until you have been aboard)
		var mark: bool = boat.gift
		ShipGifts.Fleet.make_own(p, boat)
		boat.gift = mark
	SaveGame.say(tr("Your %s is yours. She will lie at the dock. Fair winds!") % tr(preload("res://src/sim/order.gd").ship(cls).label))
	_box().close()


## Your ship on the yard's screen (src/view/menu/ship_screen.gd): paint, sails, figurehead, name, fittings. The world waits.
func ship_screen() -> void:
	var p := _player()
	_box().close()
	var layer := CanvasLayer.new()
	layer.name = "ShipScreen"
	layer.layer = 60
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.005, 0.0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var screen: Control = load("res://src/view/menu/ship_screen.gd").new()
	screen.name = "Screen"
	screen.theme = get_tree().root.theme
	layer.add_child(screen)
	var gen := _gen()
	screen.start(p, gen.flag_texture(p.flag_key()) if gen and p.flag_up else null)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var close := func() -> void:
		layer.queue_free()
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	screen.fitted.connect(p.refit_boat)
	screen.cancelled.connect(close)
	screen.done.connect(func(look: Dictionary) -> void:
		p.coins -= screen.cost()
		Books.give(_region_named(_gen().island_near(p.global_position)), float(screen.cost()))
		p.ship_look = look
		p.refit_boat()
		p.gain_xp("trade")
		close.call())


var _hailed: Node3D  ## the ship you are talking to: its replies float over it


func _speaker_ship() -> Node3D:
	return _hailed if is_instance_valid(_hailed) else null


## Alongside a ship that isn't after you (ADR-005): talk to its captain. Pirates: ask to join (their nature and your
## power decide), or leave their crew. The Marines: ask to join (like asking any Marine).
func hail(ship: Node3D) -> void:
	var p := _player()
	p.guide.hail = true  # (the guide: you know how to call over)
	var e: Dictionary = ship.entry
	var choices: Array = []
	var text := ""
	_hailed = ship
	if e.kind == "pirate":
		var who: Dictionary = e.captain
		choices.append_array(_sea_terms(ship))
		text = tr("\"What do you want?\"") + "\n" + tr("%s, captain of %s (%s, %s).") % [who.title, String(e.name).capitalize(), tr(String(e.tier_label)), tr(String(e.nature_label))]
		text += "\n" + tr("%d aboard, %s.") % [int(e.members), str(e.get("doing_text", ""))]
		var officers: Array = _gen().order.CrewInfo(int(e.id)).get("officers", [])
		if not officers.is_empty():
			text += "\n" + tr("With them: %s.") % ", ".join(officers.map(func(o: Dictionary) -> String: return "%s %s" % [tr(String(o.post)), o.name]))
		if int(p.pirate_crew) == int(e.id):
			choices.append({"text": tr("I'm leaving the crew."), "call": _quit_pirate_crew})
		elif "navy" in p.member_of:
			choices.append({"text": tr("Pay me and I saw nothing. (%d coins)") % (preload("res://src/sim/order.gd").bribe(float(e.power)) / 2), "call": _take_bribe.bind(ship), "confirm": tr("Take the money"),
				"item": Deal.box(self, tr("A pirate's bribe"), preload("res://src/sim/order.gd").bribe(float(e.power)) / 2, [], tr("The Marines call it corruption."))})
		else:
			choices.append({"text": tr("Take me into your crew."), "call": _join_crew.bind(ship), "confirm": tr("Join them"),
				"item": Deal.box(self, tr("Join a pirate crew"), 0, [[tr("Crew"), str(e.name).capitalize()], [tr("Aboard"), str(int(e.members))]], tr("Your own flag comes down."))})
	else:
		choices.append_array(_sea_terms(ship))
		text = tr("\"State your business.\"") + "\n" + tr("A Marine officer, %s %s.") % [tr(String(e.label)), e.officer.get("name", "")]
		if ship.hostile():
			var price: int = preload("res://src/sim/order.gd").bribe(float(e.power))
			if p.coins >= price:
				choices.append({"text": tr("Look the other way. (%d coins)") % price, "call": _bribe.bind(ship), "confirm": tr("Offer it"),
					"item": Deal.box(self, tr("Bribe an officer"), -price, [], tr("An honest one puts it on your poster."))})
		elif not "navy" in p.member_of:
			choices.append({"text": tr("I want to join the Marines."), "call": _join_marines, "confirm": tr("Enlist"),
				"item": Deal.box(self, tr("Join the Marines"), 0, [[tr("Costs"), tr("nothing")]], tr("Your own flag comes down. Pay comes with your post."))})
			if p.flag_up and not p.corsair and e.post != "lieutenant":
				choices.append({"text": tr("Give me a letter of marque."), "call": _ask_letter})
	choices = stories.hail_choices(ship) + choices
	choices.append({"text": tr("Nothing. Fair winds."), "call": _box().close})
	_box().menu(text, choices, ship)


## What would settle it with a ship that is after you (src/sim/quarrel.gd "terms").
func _sea_terms(ship: Node3D) -> Array:
	var p := _player()
	var out: Array = []
	if not ship.waiting():
		return out
	for t: Array in ship.quarrel.terms:
		match str(t[0]):
			"cargo":
				out.append({"text": tr("Take half the cargo."), "confirm": tr("Hand it over"),
					"item": Deal.box(self, tr("Give up cargo"), 0, p._boat.cargo.keys().map(func(g: String) -> Array: return [tr(goods[g].name), str(int(ceil(int(p._boat.cargo[g]) / 2.0)))]), tr("Half of everything in your hold.")), "call": func() -> void:
					for g: String in p._boat.cargo.keys():
						var n := int(ceil(int(p._boat.cargo[g]) / 2.0))
						p._boat.cargo[g] = int(p._boat.cargo[g]) - n
						if p._boat.cargo[g] <= 0:
							p._boat.cargo.erase(g)
						if ship.entry.kind == "pirate" and _gen():
							_gen().order.GivePurse(int(ship.entry.id), 0.0, g, float(n))
					_sea_settled(ship, tr("\"A pleasure, captain. Mind the reefs.\""))})
			"toll":
				if p.coins >= int(t[1]):
					out.append({"text": tr("Here is your toll. (%d coins)") % int(t[1]), "confirm": tr("Pay the toll"), "item": Deal.box(self, tr("Toll"), -int(t[1])), "call": func() -> void:
						p.coins -= int(t[1])
						if _gen():
							_gen().order.GivePurse(int(ship.entry.id), float(t[1]), "", 0.0)
						_sea_settled(ship, tr("\"Paid. You may pass.\""))})
			"strike":
				out.append({"text": tr("I'll strike my flag."), "call": func() -> void:
					p.strike_flag()
					_sea_settled(ship, tr("\"Better. Remember who let you live.\""))})
			"turn":
				out.append({"text": tr("I'm turning about."), "call": func() -> void: _sea_settled(ship, tr("\"See that you do.\""), 60.0)})
			"fine":
				if p.coins >= int(t[1]):
					out.append({"text": tr("I'll pay what is on my head. (%d coins)") % int(t[1]), "confirm": tr("Pay it"), "item": Deal.box(self, tr("Pay your bounty"), -int(t[1])), "call": func() -> void:
						p.coins -= int(t[1])
						_gen().order.Bank(float(t[1]))
						p.bounty["navy"] = maxf(float(p.bounty.get("navy", 0.0)) - float(t[1]), 0.0)
						p.add_deed("navy", 0.0, -float(t[1]), "")
						_sea_settled(ship, tr("\"Paid in full. Carry on, captain.\""))})
	return out


func _sea_settled(ship: Node3D, said: String, minutes := 1440.0) -> void:
	_player().bribed[ship.key] = World.clock.minutes + minutes
	ship.stand_down()
	_box().menu(said, [{"text": "Close", "call": _box().close}], ship)


func _join_crew(ship: Node3D, flag_ok := false) -> void:
	var p := _player()
	var gen := _gen()
	var Order := preload("res://src/sim/order.gd")
	var e: Dictionary = ship.entry
	var why := Order.join_refusal(e, p.power(), 0.0, float(p.bounty.get("navy", 0.0)))
	if why == "" and "navy" in p.member_of:
		why = "A Marine? Get off my ship before I throw you off!"
	if why != "":
		_box().menu("\"%s\"" % tr(why), [{"text": "Close", "call": _box().close}], _speaker_ship())
		return
	if p.join_block("") != "":
		_box().menu(p.join_block(""), [{"text": "Close", "call": _box().close}])
		return
	if p.flag_up and not flag_ok:
		_warn_flag(String(e.name).capitalize(), _join_crew.bind(ship, true))
		return
	p.strike_flag()
	p.pirate_crew = int(e.id)
	p.pirate_crew_name = String(e.name)
	p.crew_standing = 0.0
	var fame: float = float(e.bounty) * 0.02  # the Marines price a new face of a known crew
	if e.tier != "small" and fame > 0.0:
		p.bounty["navy"] = p.bounty.get("navy", 0.0) + fame
		p.add_deed("navy", 0.0, fame, "")
	SaveGame.say(tr("You joined %s as %s.") % [String(e.name).capitalize(), tr(Order.pirate_post(0.0))])
	_box().close()


## ADR-005: offer a Marine officer money. Only a corrupt one takes it (you find out which by trying).
func _bribe(ship: Node3D) -> void:
	var p := _player()
	var price: int = preload("res://src/sim/order.gd").bribe(float(ship.entry.power))
	if ship.entry.get("corrupt", false) and p.coins >= price:
		p.coins -= price
		Books.give(_region_named(_gen().island_near(ship.global_position)), float(price))  # (the officer spends it ashore)
		ship.stand_down()
		p.bribed[ship.key] = World.clock.minutes + 1440.0
		_box().menu(tr("\"I saw nothing today.\""), [{"text": "Close", "call": _box().close}], ship)
		return
	p.change_reputation("navy", -5.0)
	_box().menu(tr("\"A bribe? That goes on your poster.\""), [{"text": "Close", "call": _box().close}], ship)


## ADR-005: you are the Marine, and the pirate pays to be let go (the cruel and the conquerors pay nobody).
func _take_bribe(ship: Node3D) -> void:
	var p := _player()
	if ship.entry.nature in ["cruel", "conqueror"]:
		_box().menu(tr("\"Pay you? Come and take it.\""), [{"text": "Close", "call": _box().close}], ship)
		return
	if float(p.bribed.get(ship.key, 0.0)) <= World.clock.minutes:  # once a day
		var give := mini(preload("res://src/sim/order.gd").bribe(float(ship.entry.power)) / 2, int(maxf(float(_gen().order.CrewInfo(int(ship.entry.id)).get("coins", 0.0)), 0.0)))
		_gen().order.GivePurse(int(ship.entry.id), -float(give), "", 0.0)
		p.coins += give
		p.bribes += 1
		p.bribed[ship.key] = World.clock.minutes + 1440.0
		ship.stand_down()
	_box().menu(tr("\"Then we never met.\""), [{"text": "Close", "call": _box().close}], ship)


func _ask_letter() -> void:
	var p := _player()
	var need := float(preload("res://src/sim/order.gd").cfg().corsairs.join_power)
	if p.power() < need:
		_box().menu(tr("\"Letters go to captains with a name (power %d, you have %d).\"") % [int(need), int(p.power())], [{"text": "Close", "call": _box().close}], _speaker_ship())
		return
	p.take_letter()
	_box().close()


func _quit_pirate_crew() -> void:
	var p := _player()
	SaveGame.say(tr("You left %s.") % String(p.pirate_crew_name).capitalize())
	p.pirate_crew = -1
	p.pirate_crew_name = ""
	p.crew_standing = 0.0
	_box().close()


## ADR-007: joining anyone takes your own flag down: asked first.
func _warn_flag(who: String, join: Callable) -> void:
	_box().menu(tr("Joining %s takes your own flag down.") % who, [
		{"text": tr("Take it down and join."), "call": join},
		{"text": tr("Keep my flag."), "call": _box().close}])


func _join_marines(flag_ok := false) -> void:
	var p := _player()
	var gen := _gen()
	var why := Factions.join_refusal(gen.faction_config, gen.politics, "navy", p.reputation.get("navy", 0.0), p.member_of)
	if why != "":
		_box().menu("\"%s\"" % tr(why), [{"text": "Close", "call": _box().close}], _speaker_ship())
		return
	if p.join_block("navy") != "":
		_box().menu(p.join_block("navy"), [{"text": "Close", "call": _box().close}])
		return
	if p.flag_up and not flag_ok:
		_warn_flag("the Marines", _join_marines.bind(true))
		return
	p.join_faction("navy")
	SaveGame.say(tr("You joined the Marines as %s.") % tr(preload("res://src/sim/order.gd").marine_rank(p.reputation.get("navy", 0.0), p.marine_post)))
	_box().close()


# ---------------------------------------------------------------- Piracy (ADR-001: robbing cargo ships)

const BOARD_RANGE := 25.0  ## metres from your boat to a merchant ship you can board
const FENCE_SHARE := 0.6  ## stolen goods sell for this share of the market price
const ROB_REP := -20.0  ## with the law of the ship's home island
const CREW_REP := 10.0  ## with a pirate crew you sail for


## (ADR-002: boarding is now a fight on deck, src/view/naval.gd. These stay for the HUD and the player's E.)
func ship_alongside(p: Node3D) -> Node3D:
	return Naval.ship_alongside(p)


func board_ship(p: Node3D) -> bool:
	return Naval.board(p)


## The ship of yours whose hold you can trade from: your own if she lies near, else the nearest you took (never somebody's ferry).
func _boat_near(p: Node3D) -> Node3D:
	var near: Array = ShipGifts.Fleet.yours(get_tree()).filter(func(b: Node3D) -> bool: return b.global_position.distance_to(p.global_position) < 120.0)
	var best: Node3D = null
	for b: Node3D in near:
		if not b.prize:
			return b
		if best == null or b.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
			best = b
	return best


## The ship of yours somebody here can walk to and board: the one you are on or came with, or the nearest that lies at this island.
func boat_here(npc: Node3D) -> Node3D:
	var p := _player()
	if p._boat:
		return p._boat
	var best: Node3D = null
	for b: Node3D in ShipGifts.Fleet.yours(get_tree()):
		if b.global_position.distance_to(npc.global_position) < 900.0 and (best == null or b.global_position.distance_to(npc.global_position) < best.global_position.distance_to(npc.global_position)):
			best = b
	return best if best != null or Transit.shown() else ShipGifts.Fleet.own(get_tree())


## Units in the hold you didn't pay for (taken from ships): only a fence takes them.
func _stolen(boat: Node3D) -> int:
	var n := 0
	for g: String in boat.cargo:
		n += int(boat.cargo[g]) - mini(int(boat.bought.get(g, 0)), int(boat.cargo[g]))
	return n


## (2026-12-16, developer: "enhance the trading system") Goods by the load: buy where they're cheap, sail, sell where
## they're scarce. Prices are this island's market (stock vs use) with the trader's cut; you remember what you saw here
## (player.prices_seen) and the menu names the best price you know elsewhere (information rule: only your own eyes).
func _cargo_menu(npc: Node, boat: Node3D, note: String) -> void:
	if not _posts().at(npc, "store"):  # (whole loads lie in the store, not in a trader's pockets)
		_box().menu("%s:  %s" % [npc.display_name, _shop_words(npc, "store", false)], _tabs(npc, "cargo") + [_way_row(npc, "store"), {"text": "Leave", "call": _box().close}], npc)
		return
	var p := _player()
	var region := _region(npc)
	var here: String = _gen().island_of(npc) if _gen() else ""
	var day := int(World.clock.minutes / 1440.0)
	var text := tr("%s:  Goods by the load, %d at a time.") % [npc.display_name, Trade.CARGO_LOT]
	var room: int = boat.hold_free() - quay.coming(boat)
	text += "\n" + tr("You have %d coins; room in your hold for %d.") % [p.coins, room] + ("\n" + tr("Being carried: %s.") % quay.words() if not quay.loads.is_empty() else "") + ("\n" + tr(note) if note != "" else "")
	var seen := {}
	var choices := _tabs(npc, "cargo")
	for g: String in goods:
		var mp := Market.price(region, g)
		var buy := Trade.cargo_price(mp, true, npc.traits)
		var sell := Trade.cargo_price(mp, false, npc.traits)
		seen[g] = sell
		var clean := mini(int(boat.bought.get(g, 0)), int(boat.cargo.get(g, 0))) - quay.spoken_for(boat, g)
		var have := int(boat.cargo.get(g, 0))
		var name := tr(goods[g].name)
		var specs := [[tr("Buy, each"), tr("%d coins") % buy], [tr("Sell, each"), tr("%d coins") % sell], [tr("In your hold"), str(have)], [tr("Paid for by you"), str(clean)]]
		var best := Trade.best_seen(p.prices_seen, g, here)
		if not best.is_empty():
			specs.append([tr("Best you've seen"), tr("%d at %s, %d days ago") % [best.price, best.island, maxi(day - int(best.day), 0)]])
		var acts: Array = []
		if room > 0 and p.coins >= buy:
			acts.append({"text": tr("Buy %d  (%d coins)") % [mini(Trade.CARGO_LOT, room), buy * mini(Trade.CARGO_LOT, room)], "call": _cargo_trade.bind(npc, boat, g, true)})
		if clean > 0:
			acts.append({"text": tr("Sell %d  (%d coins)") % [mini(Trade.CARGO_LOT, clean), sell * mini(Trade.CARGO_LOT, clean)], "call": _cargo_trade.bind(npc, boat, g, false)})
		var row := {"text": tr("%s: buy %d, sell %d. In your hold: %d.") % [name, buy, sell, have], "id": "good_" + g,
			"item": {"title": name, "specs": specs, "about": tr("Cargo is bought %d at a time and is not taken back.") % Trade.CARGO_LOT}, "acts": acts}
		row.call = acts[0].call if not acts.is_empty() else (func() -> void: pass)
		choices.append(row)
	var heard := _short_elsewhere(npc)  # (2026-12-16) what the ships tell this trader
	if not heard.is_empty():
		text += "\n" + tr("Word from the ships, %d days old: %s pays %d for %s.") % [int(heard.days), heard.island, int(heard.there), tr(goods[heard.good].name).to_lower()]
	if here != "":
		p.prices_seen[here] = {"day": day, "goods": seen}
	choices.append({"text": "Back", "call": open_shop.bind(npc)})
	_box().menu(text, choices, npc)


func _cargo_trade(npc: Node, boat: Node3D, g: String, buying: bool) -> void:
	var p := _player()
	var region := _region(npc)
	var each := Trade.cargo_price(Market.price(region, g), buying, npc.traits)
	var have: int = mini(int(boat.bought.get(g, 0)), int(boat.cargo.get(g, 0))) - quay.spoken_for(boat, g)
	var n := mini(mini(Trade.CARGO_LOT, boat.hold_free() - quay.coming(boat)), mini(p.coins / each, int(Books.stock(region, g)))) if buying else mini(Trade.CARGO_LOT, have)
	if not buying:
		n = mini(n, int((npc.coins + Books.purse(region) * Books.SHARE) / each))
	if n <= 0:
		_cargo_menu(npc, boat, "You can't: no coins for it on one side, or no goods or room.")
		return
	if buying:  # a run on the market: buying raises the price here, selling lowers it
		p.coins -= n * each
		npc.coins += float(n * each)
		Books.draw(region, g, float(n))
		quay.to_ship(npc, boat, g, n, each)
	else:
		quay.to_shore(npc, boat, g, n, each, true)
	p.gain_xp("trade")
	_cargo_menu(npc, boat, tr("%s %d %s for %d coins.") % [tr("Bought") if buying else tr("Sold"), n, tr(goods[g].name), n * each] + ("" if quay.loads.is_empty() else " " + (tr("They carry it down to your ship.") if buying else tr("You are paid as it comes in."))))


## (2026-12-16) What a trader hears from the ships: the good that sells dearest, against here, on one of the islands its
## ships sail to (the 2 nearest, like the trade lanes, src/sim/traffic.gd). {good, island, here, there, km} or {}.
## any = whatever pays best, even if they are not short of it (there is always something to carry).
## The price there is the one the last ship told (src/sim/price_news.gd): `days` old.
func _short_elsewhere(npc: Node, any := false) -> Dictionary:
	var gen := _gen()
	if gen == null:
		return {}
	var region := _region(npc)
	var at := _island_at(npc.island)
	var best := {}
	for isl: Dictionary in _near_islands(npc, 2):
		var there: Dictionary = gen.heard_prices(npc.island, isl.name)
		if there.is_empty():
			continue
		for g: String in goods:
			var ph := Market.price(region, g)
			var pt := float(there.prices.get(g, 0.0))
			if (any or pt > ph * 1.25) and (best.is_empty() or pt / ph > float(best.there) / float(best.here)):
				best = {"good": g, "island": isl.name, "here": ph, "there": pt, "days": int(there.days), "km": at.distance_to(Vector2(isl.pos[0], isl.pos[1])) / 1000.0}
	return best


func _island_at(island: String) -> Vector2:
	for isl: Dictionary in _gen().world.islands:
		if isl.name == island:
			return Vector2(isl.pos[0], isl.pos[1])
	return Vector2.ZERO


## The `n` islands nearest this person's (their ships' calls; quest chains send you there).
func _near_islands(npc: Node, n: int) -> Array:
	var gen := _gen()
	if gen == null:
		return []
	var at := _island_at(npc.island)
	var near: Array = gen.world.islands.filter(func(i: Dictionary) -> bool: return i.name != npc.island)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return at.distance_to(Vector2(a.pos[0], a.pos[1])) < at.distance_to(Vector2(b.pos[0], b.pos[1])))
	return near.slice(0, n)


## A trader's contract (Q-trade): carry CONTRACT_UNITS of a good to an island short of it; its trader pays the price
## there plus a fee. Lives in player.asks (key "cargo_<trader id>": terms, time limit, failing, the log, the map mark).
const CONTRACT_UNITS := 10
const CONTRACT_FEE := 0.35  ## of the goods' value there, on top of it


func _contract_offer(npc: Node) -> void:
	var p := _player()
	var s := _short_elsewhere(npc)
	var short := not s.is_empty()
	if not short:  # (2026-12-27, developer: "no one wanted! they said, all, come back in a few days!")
		s = _short_elsewhere(npc, true)
	if s.is_empty():
		_box().menu(tr("%s:  I know of no island to send anything to.") % npc.display_name, [{"text": "Back", "call": open_shop.bind(npc)}], npc)
		return
	var loss := Trade.cargo_price(float(s.here), true, npc.traits) - Trade.cargo_price(float(s.there), false, npc.traits)
	var fee := int(maxf(CONTRACT_UNITS * float(s.there) * CONTRACT_FEE, CONTRACT_UNITS * maxf(float(loss), 0.0) + 300.0 + 30.0 * float(s.km)))  # (never at your cost)
	var days := 2 + int(ceil(float(s.km) / 10.0))  # shortcut: 2 days + 1 per 10 km, not the real sailing time
	var ask := {"kind": "delivery", "giver_id": npc.id, "giver_name": npc.display_name, "good": s.good, "units": CONTRACT_UNITS,
		"to": s.island, "pay": fee, "deadline": World.clock.minutes + days * 1440.0, "state": "open"}
	var name := tr(goods[s.good].name).to_lower()
	var text := tr("%s:  A trader on %s has asked for %s: they pay %d there, %d here. Take %d over within %d days and there's %d coins in it for you, on top.") % [
		npc.display_name, s.island, name, int(s.there), int(s.here), CONTRACT_UNITS, days, fee] if not short else tr("%s:  %s is short on %s: a ship says they pay %d there, %d here. Bring their trader %d within %d days and they add %d coins.") % [
		npc.display_name, s.island, name, int(s.there), int(s.here), CONTRACT_UNITS, days, fee]
	_box().menu(text, [{"text": "I'll do it.", "confirm": tr("Sign the contract"),
		"item": Deal.box(self, tr("Cargo contract"), 0, [[tr("Carry"), "%d %s" % [CONTRACT_UNITS, name]], [tr("To"), s.island], [tr("Within"), tr("%d days") % days], [tr("Fee, on top"), tr("%d coins") % fee], [tr("Price there, each"), tr("%d coins, %d days ago") % [int(s.there), int(s.days)]], [tr("Price here, each"), tr("%d coins") % int(s.here)]], tr("You buy the goods yourself.")), "call": func() -> void:
			p.asks["cargo_" + npc.id] = ask
			SaveGame.announce(tr("Contract taken"), tr("Carry %d %s to %s within %d days.") % [CONTRACT_UNITS, name, s.island, days])
			if _boat_near(p):
				_cargo_menu(npc, _boat_near(p), "")
			else:
				open_shop(npc)},
		{"text": "Not now.", "call": open_shop.bind(npc)}], npc)


## Contracts you can hand in to this trader (they're for its island, your boat is close with the goods).
func _deliveries(npc: Node) -> Array:
	var p := _player()
	var boat := _boat_near(p)
	var out: Array = []
	for key: String in p.asks:
		var a: Dictionary = p.asks[key]
		if a.kind == "delivery" and a.state == "open" and a.to == npc.island and not quay.brings(key) and boat and int(boat.cargo.get(a.good, 0)) - quay.spoken_for(boat, a.good) >= int(a.units):
			out.append({"text": tr("Deliver %d %s (%s's contract).") % [a.units, tr(goods[a.good].name).to_lower(), a.giver_name], "call": _deliver.bind(npc, boat, key)})
	return out


func _deliver(npc: Node, boat: Node3D, key: String) -> void:
	var p := _player()
	var a: Dictionary = p.asks[key]
	var g: String = a.good
	var n := int(a.units)
	# (up from her hold, crate by crate: src/view/quay.gd; then cargo_is_in)
	quay.to_shore(npc, boat, g, n, Trade.cargo_price(Market.price(_region(npc), g), false, npc.traits), true, "deliver", key)
	if p.asks.has(key):
		SaveGame.say(tr("They are bringing it up from your ship."))
	open_shop(npc)


## The last crate of it is in: what was promised for it (src/view/quay.gd).
func cargo_is_in(l: Dictionary) -> void:
	var p := _player()
	var a: Dictionary = p.asks.get(l.key, {})
	if a.is_empty():
		return
	if l.then == "supply":
		QuestWorld.handed_over(self, l.key)
		return
	var npc := _npc_by_id(str(l.who))
	p.coins += Books.pay(npc, _region_named(l.isle), int(a.pay)) if npc else Books.take(_region_named(l.isle), float(a.pay))
	p.asks.erase(l.key)
	p.gain_xp("trade")
	p.gain_xp("trade")
	QuestWorld.success(self, tr("Contract done"), tr("%d %s delivered to %s, paid by the piece: and %d coins for the contract.") % [int(a.units), tr(goods[a.good].name).to_lower(), l.isle, int(a.pay)])


## A trader buys your hold, no questions asked: stolen goods go for FENCE_SHARE of this island's price (into its market).
func _fence_price(npc: Node, boat: Node3D) -> int:
	var total := 0
	for g: String in boat.cargo:
		total += int((int(boat.cargo[g]) - mini(int(boat.bought.get(g, 0)), int(boat.cargo[g]))) * Market.price(_region(npc), g) * FENCE_SHARE)
	return total


func _fence(npc: Node, boat: Node3D) -> void:
	var region := _region(npc)
	var before: int = _player().coins
	var total := 0
	for g: String in boat.cargo.keys():
		var clean := mini(int(boat.bought.get(g, 0)), int(boat.cargo[g]))  # what you paid for stays (Trade cargo sells it)
		var units: int = int(boat.cargo[g]) - clean - _stolen_going(boat, g)
		if units <= 0:
			continue
		var each := int(Market.price(region, g) * FENCE_SHARE)
		total += units * each
		quay.to_shore(npc, boat, g, units, each, false)  # it's on this island's market once it is in: prices here drop
	if total <= 0:
		_say(npc, "It's on its way already. Patience.")
	elif quay.loads.is_empty():
		total = _player().coins - before
		_say(npc, tr("I won't ask where it came from. %d coins.") % total)
		SaveGame.say(tr("Sold your hold for %d coins.") % total)
	else:
		_say(npc, tr("I won't ask where it came from. %d coins, paid as it comes in.") % total)


## Stolen units already promised to somebody here.
func _stolen_going(boat: Node3D, g: String) -> int:
	return quay.loads.reduce(func(n: int, l: Dictionary) -> int: return n + (int(l.wait) if not l.out and not l.clean and l.boat == str(boat.name) and l.good == g else 0), 0)


# ---------------------------------------------------------------- D6 homes

const Clerk := preload("res://src/view/clerk.gd")


## A deal that somebody of the place has to make with you (src/view/clerk.gd).
func _with(kind: String, at: Node3D, call: Callable) -> Callable:
	return Clerk.deal.bind(self, kind, at.global_position if at else Vector3(INF, INF, INF), call)


func _sign(sign: Node3D) -> void:
	var p := _player()
	var house: String = sign.get_meta("house")
	if p.home == house and p.rent_until < 0.0:
		SaveGame.say(tr("Your house."))
		return
	var region := _region_named(sign.get_meta("island", ""))
	var price := Trade.house_price(jobs, region)
	var rent := Trade.rent_price(jobs, region)
	var text := tr("For sale: this house, %d coins, or %d coins a week to rent. You have %d.") % [price, rent, p.coins]
	if p.home == house:
		text = tr("You rent this house until day %d. Buy it for %d coins, or pay another week (%d)? You have %d.") % [int(p.rent_until / 1440.0) + 1, price, rent, p.coins]
	_box().menu(text, [
		{"text": tr("Buy it (%d coins).") % price, "call": _with("house", sign, _buy_house.bind(sign, price)), "confirm": tr("Buy the house"),
			"item": Deal.box(self, tr("Buy this house"), -price, [[tr("Yours"), tr("for good")], [tr("Comes with"), tr("a bed and a chest")]], tr("No returns on houses."))},
		{"text": tr("Rent it for a week (%d coins).") % rent if p.home != house else tr("Pay another week (%d coins).") % rent, "call": _with("house", sign, _rent_house.bind(sign, rent)), "confirm": tr("Pay the rent"),
			"item": Deal.box(self, tr("Rent this house"), -rent, [[tr("For"), tr("7 days")]], tr("Rent is not given back."))},
		{"text": "Leave", "call": _box().close}])


func _rent_house(sign: Node3D, rent: int) -> void:
	var p := _player()
	_box().close()
	if p.coins < rent:
		SaveGame.say(tr("You need %d coins for a week's rent.") % rent)
		return
	p.coins -= rent
	Books.give(_region_named(sign.get_meta("island", "")), float(rent))
	var house: String = sign.get_meta("house")
	var now: float = World.clock.minutes
	p.rent_until = (maxf(p.rent_until, now) if p.home == house else now) + RENT_WEEK
	p.home = house
	Chests.moved_in(p, house)
	SaveGame.say(tr("Rented until day %d. Pay again at the sign before then.") % (int(p.rent_until / 1440.0) + 1))
	_light_home()


## A week's rent ran out: the house goes back on the market (your things wait a week in its chest).
func _rent_tick() -> void:
	var p := _player()
	if p.rent_until >= 0.0 and World.clock.minutes > p.rent_until:
		var house: Node = _gen().get_node_or_null(p.home) if _gen() else null
		if house and house.has_node("HomeLight"):
			house.get_node("HomeLight").queue_free()
		var left: bool = Chests.rent_over(p, p.home, World.clock.minutes)
		p.home = ""
		p.rent_until = -1.0
		SaveGame.say(tr("Your rent ran out. Your things wait in its chest for a week.") if left else tr("Your rent ran out: the house isn't yours any more."))
	if not p.stash_until.is_empty():
		Chests.tick(p, World.clock.minutes)


func _buy_house(sign: Node3D, price: int) -> void:
	var p := _player()
	_box().close()
	if p.coins < price:
		SaveGame.say(tr("You need %d coins for this house.") % price)
		return
	p.coins -= price
	Books.give(_region_named(sign.get_meta("island", "")), float(price))
	p.home = sign.get_meta("house")
	Chests.moved_in(p, p.home)
	p.rent_until = -1.0
	SaveGame.say(tr("You bought the house! Your bed (E) sleeps you to morning and saves; your chest keeps your things."))
	_light_home()


func _sleep(bed: Node3D) -> void:
	var p := _player()
	if bed.get_meta("house") != p.home:
		SaveGame.say(tr("That's not your bed."))
		return
	var m: float = World.clock.minutes
	var morning: float = floor(m / 1440.0) * 1440.0 + 420.0  # 07:00
	if morning <= m + 60.0:
		morning += 1440.0
	if Transit.shown() and DisplayServer.get_name() != "headless":
		Sleep.go(p, bed, morning)
		return
	_slept(morning)


const Sleep := preload("res://src/view/sleep.gd")


## It is morning: for you, and for everybody else, who are where their day has brought them.
func _slept(morning: float) -> void:
	World.clock.minutes = morning
	var gen := _gen()
	if gen and gen.has_method("morning_has_come"):
		gen.morning_has_come()
	_player().health.heal_full()
	SaveGame.say(tr("You slept until morning."))
	SaveGame.autosave.call_deferred()


const Chests := preload("res://src/view/chests.gd")
var _chest_at := ""  ## the house whose chest is open


func open_chest(note: String = "", house := "") -> void:
	var p := _player()
	_chest_at = house if house != "" else p.home
	var stash: Dictionary = Chests.of(p, _chest_at)
	var choices: Array = []
	for id: String in p.bag if _chest_at == p.home else {}:  # (out of a house that is no longer yours you only take)
		choices.append({"text": tr("Put in: %s x%d") % [tr(items.items.get(id, {}).get("name", id)), p.bag[id]], "call": _move.bind(p.bag, stash, id)})
		if int(p.bag[id]) > 1:
			choices.append({"text": tr("   all %d of them") % p.bag[id], "call": _move.bind(p.bag, stash, id, int(p.bag[id]))})
	for id: String in stash:
		choices.append({"text": tr("Take out: %s x%d") % [tr(items.items.get(id, {}).get("name", id)), stash[id]], "call": _move.bind(stash, p.bag, id)})
		if int(stash[id]) > 1:
			choices.append({"text": tr("   all %d of them") % stash[id], "call": _move.bind(stash, p.bag, id, int(stash[id]))})
	choices.append({"text": "Close", "call": _box().close})
	_box().menu(tr("Your chest") + ("\n" + tr(note) if note != "" else ""), choices)


func _move(from: Dictionary, to: Dictionary, id: String, n := 1) -> void:
	n = mini(n, int(from.get(id, 0)))
	for k in n:
		Trade.take(from, id)
	if n > 0:
		to[id] = int(to.get(id, 0)) + n
	open_chest("", _chest_at)


func _light_home() -> void:
	var p := _player()
	if p.home == "":
		_lit_home = ""
		return
	var place: Dictionary = known.home_place()  # (out of the world's plan: the house itself stands only while you are near)
	if place.is_empty() or place.pos.distance_to(p.global_position) > 600.0:
		return
	var house: Node = _gen().get_node_or_null(p.home) if _gen() else null
	if house == null:
		return
	_lit_home = p.home
	if house.has_node("HomeLight"):
		return
	var light := OmniLight3D.new()
	light.name = "HomeLight"
	light.position = Vector3(0, 2.6, 0)
	light.omni_range = 7.0
	light.light_color = Color(1.0, 0.8, 0.55)
	house.add_child(light)


## The hollow house `pos` is inside, or null (houses carry meta "half": their half size, island_builder.gd).
func house_at(pos: Vector3) -> Node3D:
	var many := get_tree().get_node_count_in_group("building")
	if many != _houses_n or Time.get_ticks_msec() - _houses_ms > 3000:  # (houses don't move: listed by 10 m square, looked up in nine of them; it went through every building of the town, for everybody)
		_houses_n = many
		_houses_ms = Time.get_ticks_msec()
		_houses = {}
		for h: Node3D in get_tree().get_nodes_in_group("building"):
			if h.has_meta("half") and h.is_inside_tree():
				var cell := Vector2i(floori(h.global_position.x / 10.0), floori(h.global_position.z / 10.0))
				if _houses.has(cell):
					_houses[cell].append(h)
				else:
					_houses[cell] = [h]
	var at := Vector2i(floori(pos.x / 10.0), floori(pos.z / 10.0))
	for x in range(-1, 2):
		for z in range(-1, 2):
			for h: Variant in _houses.get(at + Vector2i(x, z), []):
				if not is_instance_valid(h) or not h.is_inside_tree() or h.global_position.distance_squared_to(pos) >= 100.0:
					continue
				var half: Vector3 = h.get_meta("half")
				var l: Vector3 = h.to_local(pos)
				if absf(l.x) < half.x and absf(l.z) < half.z and l.y > -0.5 and l.y < half.y * 2.0:
					return h
	return null


var _houses := {}  ## 10 m square -> [houses]
var _houses_n := -1
var _houses_ms := 0


# ---------------------------------------------------------------- E and the quest log

## E: the nearest crate, bed, chest or sign within reach. False if nothing is (then E is the boat key).
const Downed := preload("res://src/view/downed.gd")  ## the dead, the bound, and those who have given in, at your feet


## The nearest of them, unless something else you could use is nearer (a body must not lock a door or a chest away).
func _downed_near(p: Node3D) -> Node3D:
	var n: Node3D = Downed.near(p)
	var other := _nearest_interactable(p) if n else null
	if other and other.get_meta("kind") != "grave" and other.global_position.distance_to(p.global_position) + 0.25 < n.global_position.distance_to(p.global_position):
		return null
	return n


const Flotsam := preload("res://src/view/flotsam.gd")


func interact(p: Node3D) -> bool:
	if p._boat == null and p.swimming and Flotsam.haul(p):
		return true
	if Hand.use(self, p):  # a parcel, a letter: into their hands
		return true
	if p._boat == null and _doors() and _doors().locked_before(p):  # (crouched at a locked door: the lock comes before the lamp beside it)
		return _doors().use(p)
	if p._boat == null and p.stealth.use():  # a purse, a counter, somebody over your shoulder
		return true
	var down: Node3D = _downed_near(p)
	if down:
		Downed.menu(p, down)
		return true
	var best := _nearest_interactable(p)
	if best == null and p._boat == null and (_pieces() and _pieces().pick(p) or _doors() and _doors().use(p)):
		return true
	if best == null:
		if p.load_ != null:
			load_dropped()  # (down with it)
			return true
		var place := _place_at(p)
		if place.is_empty():
			return false
		get_tree().get_first_node_in_group("world_gen").get_node("Places").look(place)
		return true
	match best.get_meta("kind"):
		"bench", "store":
			counter(best)
		"dropped":
			preload("res://src/view/drops.gd").pick(p, best)
		"grave":
			SaveGame.say(bodies.reads(best))
		"clue", "captive", "stack":
			stories.look(best)
		"purse":
			QuestWorld.pick_purse(self, best)
		"chart":
			QuestWorld.take_chart(self, best)
		"thing":
			_pick(best)
		"bed":
			_sleep(best)
		"chest":
			if Chests.yours(p, best.get_meta("house")):
				open_chest("", best.get_meta("house"))
			else:
				p.stealth.chest(best)
		"sign":
			_sign(best)
		"notice":
			notices(best.get_meta("island", ""))
		"cannon":
			p.land_gun.man(best)
		"shipyard":
			shipyard(best.get_meta("yard", ""))
		"boatshop":
			boatshop(best)
		"fort_chest", "stores":
			QuestWorld.use_fort(self, best)
		"treasure":
			get_tree().get_first_node_in_group("world_gen").get_node("OrderShips/Raids").take(best)
	return true


## The landmark you are at (src/view/places_view.gd), unless your boat is as near.
func _place_at(p: Node3D) -> Dictionary:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var view: Node = gen.get_node_or_null("Places") if gen else null
	if view == null or p.swimming or get_tree().get_nodes_in_group("boat").any(func(b: Node3D) -> bool: return p.global_position.distance_to(b.global_position) < 6.0):
		return {}
	return view.near(p.global_position)


const Reach := preload("res://src/view/reach.gd")


## The doors near you (src/view/door_swing.gd), or null.
func _doors() -> Node:
	var gen := _gen()
	return gen.get_node_or_null("Doors") if gen else null


## What broke and lies there (src/view/breakage.gd), or null.
func _pieces() -> Node:
	return get_tree().get_first_node_in_group("breakage")


func _nearest_interactable(p: Node3D) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	var cam := get_viewport().get_camera_3d()
	var look := Vector2(-cam.global_basis.z.x, -cam.global_basis.z.z).normalized() if cam else Vector2.ZERO
	for n: Node3D in interactables_near(p.global_position, REACH):
		var flat := Vector2(n.global_position.x - p.global_position.x, n.global_position.z - p.global_position.z)
		var d := flat.length()
		# (2026-12-16) what you face wins over what is a step closer: bed vs chest, a sign behind you
		var score := d * (1.5 - 0.5 * look.dot(flat.normalized())) if d > 0.01 else 0.0
		if d < REACH and score < best_d and absf(n.global_position.y - p.global_position.y) < 2.0 and Reach.thing(p, p.global_position, n):
			best = n
			best_d = score
	return best


## Everything you could use (beds, chests, signs, things, notice boards) within about `radius` metres of `pos` (flat
## distance; callers check the exact distance). The world has thousands of them, so they're kept in a grid of
## GRID-metre cells, rebuilt when the set changes (count) or after GRID_REFRESH seconds; never stale for long.
const GRID := 16.0
const GRID_REFRESH := 1.0
var _grid := {}
var _grid_count := -1
var _grid_time := -INF


func interactables_near(pos: Vector3, radius: float) -> Array:
	var now := Time.get_ticks_msec() / 1000.0
	var count := get_tree().get_node_count_in_group("interactable")
	if count != _grid_count or now - _grid_time > GRID_REFRESH:
		_grid = {}
		_grid_count = count
		_grid_time = now
		for n: Node3D in get_tree().get_nodes_in_group("interactable"):
			var key := Vector2i(floori(n.global_position.x / GRID), floori(n.global_position.z / GRID))
			if _grid.has(key):
				_grid[key].append(n)
			else:
				_grid[key] = [n]
	var out: Array = []
	var r := int(ceil(radius / GRID))
	var c := Vector2i(floori(pos.x / GRID), floori(pos.z / GRID))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for n: Variant in _grid.get(c + Vector2i(dx, dz), []):
				if is_instance_valid(n) and (n as Node3D).is_inside_tree():
					out.append(n)
	return out


## What the interact key would do right now, for the on-screen prompt ("" = nothing in reach). Mirrors player.gd's E.
func prompt(p: Node3D) -> String:
	if p._boat:
		var lies: Node3D = _downed_near(p)
		if lies:
			return Downed.how(lies)
		var crate := Flotsam.prompt(p)
		if crate != "":
			return crate
		var does: String = p.deck_prompt()
		return "" if does == "Leave the boat" and Naval.ship_alongside(p) != null else does  # a ship alongside has its own lines in the HUD
	var hand := Hand.prompt(p)
	if hand != "":
		return hand
	var adrift := Flotsam.prompt(p)
	if adrift != "":
		return adrift
	if _doors() and _doors().locked_before(p):
		return _doors().prompt(p)
	var sly: String = p.stealth.prompt()
	if sly != "":
		return sly
	var down := _downed_near(p)
	if down:
		return Downed.how(down)
	var n := _nearest_interactable(p)
	if n != null:
		match n.get_meta("kind"):
			"bench":
				return "Look over the bench"
			"store":
				return "Look into the store"
			"dropped":
				return tr("Pick up: %s") % tr(str(n.get_meta("title")))
			"grave":
				return "Read the name"
			"clue":
				return "Look closer"
			"captive":
				return "Cut the ropes"
			"stack":
				return "Set it alight"
			"purse":
				return "Pick up the purse"
			"chart":
				return "Take the captain's chart"
			"boatshop":
				return "Boats for sale"
			"cannon":
				return "" if p.land_gun.post else "Man the cannon"
			"fort_chest":
				return "Take the Marines' pay chest"
			"stores":
				return "Burn the stores"
			"treasure":
				return "Open the chest"
			"thing":
				return tr("Pick up the %s") % tr(p.job.thing) if not p.job.is_empty() and n in p.job.things else ""
			"bed":
				return tr("Sleep until morning") if n.get_meta("house") == p.home else tr("Not your bed")
			"chest":
				return tr("Open your chest") if Chests.yours(p, n.get_meta("house")) else tr("Open the chest (not yours)")
			"sign":
				return tr("Read the sign")
			"notice":
				return "Read the notice board"
			"shipyard":
				return "Shipyard: buy or upgrade a ship"
	elif _pieces():
		var bit: RigidBody3D = _pieces().near_piece(p.global_position)
		if bit:
			return tr("Pick up: %s") % tr(str(items.items[_pieces().ITEM_OF[bit.good]].name))
		var door: String = _doors().prompt(p) if _doors() else ""
		if door != "":
			return door
	if p.load_ != null:
		return tr("Put it down")
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if p.global_position.distance_to(b.global_position) < 6.0 or p._off_her_side(b) < 3.5:
			return tr("Climb aboard") if b.ferry != "" else (tr("Board your boat") if not b.prize else tr("Board the ship"))
	var place := _place_at(p)
	return "" if place.is_empty() else tr("Look: %s") % place.name


static func _where_note(where: String) -> String:
	return " (%s)" % where if where != "" else ""


## For the HUD: your job and favours, in a line each.
func log_text() -> String:
	var p := _player()
	if p == null:
		return ""
	var t := ""
	if not p.job.is_empty() and is_instance_valid(p.job.boss):
		t += "\n• " + (tr("Bring the %s to %s (%d left)") if p.job.carrying else tr("Pick up a %s for %s (%d left)")) % [tr(p.job.thing), p.job.boss.display_name, p.job.left]
	for giver: String in p.asks:
		var a: Dictionary = p.asks[giver]
		var what := ""
		match a.kind:
			"food":
				what = tr("Bring food to %s") % a.giver_name + _where_note(a.get("giver_where", ""))
			"debt":
				what = (tr("Collect %d coins from %s for %s") % [a.amount, a.target_name, a.giver_name] + _where_note(a.get("target_where", ""))) if a.state == "open" else tr("Take the money to %s") % a.giver_name + _where_note(a.get("giver_where", ""))
			"bully":
				what = (tr("Make %s give in, for %s") % [a.target_name, a.giver_name] + _where_note(a.get("target_where", ""))) if a.state == "open" else tr("Tell %s it's done") % a.giver_name + _where_note(a.get("giver_where", ""))
			"wanted":
				what = (tr("Beat the crew of %s (notices of %s)") % [a.target_name, a.board]) if a.state == "open" else tr("Claim the reward at the notices of %s") % a.board
			"mail":
				what = tr("Sail the mail to %s, before it is late") % a.island
			"supply":
				what = tr("Bring %s to the notices of %s") % [a.target_name, a.board]
			"lost":
				what = (tr("Bring the purse to %s") if int(a.get("held", 0)) > 0 else tr("Find the purse of %s")) % a.target_name + (" (%s)" % a.text.get_slice(". ", 0).trim_prefix("LOST: a purse, ") if int(a.get("held", 0)) == 0 else _where_note(a.get("target_where", "")))
			"passage":
				what = tr("Take %s to %s") % [a.target_name, a.island] + ("" if a.get("aboard", false) else _where_note(a.get("target_where", "")))
			"parcel":
				what = tr("Bring the parcel to %s") % a.target_name + _where_note(a.get("target_where", ""))
			"visit", "crew", "return", "place", "letter":  # quest chain steps: their own words
				what = "%s: %s" % [tr(a.title), a.text]
			"delivery":
				what = tr("Carry %d %s to %s's trader, for %s") % [a.units, tr(goods.get(a.good, {}).get("name", a.good)).to_lower(), a.to, a.giver_name]
			"grudge":
				what = (tr("Kill %s, for %s") if a.wish == "kill" else tr("Beat %s till they give in, for %s")) % [a.target_name, a.giver_name] + _where_note(a.get("target_where", "")) if a.state == "open" else tr("Tell %s it's done") % a.giver_name + _where_note(a.get("giver_where", ""))
		if a.state == "open" and a.has("deadline"):  # Q1: the giver's terms and the time left
			what += "  [%dh%s%s]" % [maxi(0, ceili((float(a.deadline) - World.clock.minutes) / 60.0)), ", " + tr("nobody dies") if a.get("no_kill", false) else "", ", " + tr("unseen") if a.get("unseen", false) else ""]
		if int(a.get("pay", 0)) > 0:  # (2026-12-16) what it's worth, like any quest log
			what += "  " + tr("(%d coins)") % int(a.pay)
		t += "\n• " + what
	for m: Dictionary in p.maps:  # Q4
		t += "\n• " + tr("Treasure map: %s") % m.clue
	if not quay.loads.is_empty():
		t += "\n• " + quay.words()
	return t


var quay := preload("res://src/view/quay.gd").new()  ## what is being carried between your ship and the shore
var mates := preload("res://src/view/crew.gd").new()  ## your crew aboard: posts, food, wages, mutiny
var command := preload("res://src/view/command.gd").new()  ## orders to the crew: the key, the wheel, your own words
var bodies := preload("res://src/view/bodies.gd").new()  ## the dead and the bound: who finds them, who carries them, their graves
var gangway := preload("res://src/view/gangway.gd").new()  ## going aboard and ashore on their own legs
var ferries := preload("res://src/view/ferries.gd").new()  ## other people's boats that go somewhere because of you
var hurry := preload("res://src/view/hurry.gd").new()  ## quick pause, and faster time at the helm


func _ready() -> void:
	add_child(log)
	add_child(mates)
	bodies.name = "Bodies"
	add_child(bodies)
	add_child(hurry)
	add_child(command)
	add_child(gangway)
	add_child(quay)
	add_child(ferries)
	stories.name = "Stories"
	add_child(stories)
	guide.name = "Guide"
	add_child(guide)
	add_child(known)


func _process(delta: float) -> void:
	if _player() == null or get_tree().paused:
		return
	_job_tick()
	_tick -= delta / maxf(Engine.time_scale, 1.0)
	if _tick > 0.0:
		return
	_tick = 1.0
	_crew_tick()
	_tidy_things()
	_asks_tick()
	preload("res://src/view/happenings.gd").watch(_player())  # rain, night, you running past
	stories.tick()
	preload("res://src/view/drops.gd").tick(_player())
	log.tick()
	QuestWorld.tick(self, _player())  # boards, treasure maps, bounty hunters, Marine posts
	_posters()
	_rent_tick()
	Quarrels.tick(_player(), 1.0)
	load("res://src/view/deeds.gd").voyages_tick(_player())
	load("res://src/view/deeds.gd").far_tick(_player())
	load("res://src/view/deeds.gd").come_tick(_player())
	if _lit_home != _player().home or _lit_home != "" and (_gen() == null or not _gen().has_node(NodePath(_lit_home + "/HomeLight"))):  # (the house was taken away behind you and built again)
		_light_home()


## A pirate crew beaten by you (sunk, boarded, all down): wanted jobs, a captain's chart (src/view/quest_world.gd).
func on_crew_beaten(crew: int) -> void:
	stories.on_crew_beaten(crew)  # (before the wrong is struck off the books)
	QuestWorld.on_crew_beaten(self, crew)
