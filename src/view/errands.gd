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


## Where `who` lives, as `teller` would say it ("on Hill Road, Tanners' Row"): neighbours know each other's
## streets (same island = word gets round). "" if there's no street to name.
func _where_lives(who: Node, teller: Node) -> String:
	var gen := _gen()
	if gen == null or who == null or not who._stats.has("home") or who.island != teller.island:
		return ""
	var home := Vector3(who._stats.home[0], float(who._stats.get("home_y", 0.0)), who._stats.home[1])
	return gen.directions(teller.global_position, home) if gen.street_at(home) != "" else ""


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
	var j := Trade.job(jobs, npc.role, _region(npc), npc.traits)
	if j.is_empty():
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
	thing.queue_free()
	SaveGame.say(tr("You pick up the %s. Bring it to %s.") % [tr(p.job.thing), p.job.boss.display_name])


func _job_tick() -> void:
	var p := _player()
	var j: Dictionary = p.job
	if j.is_empty():
		return
	var boss: Node = j.boss
	if not is_instance_valid(boss) or boss.knocked_out or boss.aboard:
		drop_job(tr("The job's off: %s can't pay you now.") % (boss.display_name if is_instance_valid(boss) else "?"))
		return
	if j.carrying and p.global_position.distance_to(boss.global_position) < DELIVER:
		j.carrying = false
		j.left -= 1
		if j.left > 0:
			SaveGame.say(tr("%d more to go.") % j.left)
			return
		p.coins += int(j.pay)
		boss.coins = maxf(boss.coins - float(j.pay), 0.0)  # it's their money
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
	out.boss = String(j.boss.name)
	out.things = j.things.filter(func(t: Variant) -> bool: return is_instance_valid(t)).map(func(t: Node3D) -> Array: return Save.vec_to(t.global_position))
	return out


## Back from a save (checked: it's a file players can edit). Anything wrong = no job.
func load_job(d: Variant) -> void:
	var p := _player()
	for t: Variant in p.job.get("things", []):
		if is_instance_valid(t):
			t.queue_free()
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
	for at: Variant in d.things.slice(0, 20):
		j.things.append(_thing(p.get_parent(), Save.vec_from(at, boss.global_position), String(j.thing)))
	p.job = j


func drop_job(why: String) -> void:
	var p := _player()
	for t: Variant in p.job.get("things", []):
		if is_instance_valid(t):
			t.queue_free()
	p.job = {}
	SaveGame.say(why)


# ---------------------------------------------------------------- D2 shop + bag

## A trader's counter (2026-12-29): tabs on top, the things as lines to click, and beside them a box with what the
## chosen one is like and its buttons. `arms` = the weapons tab.
func open_shop(npc: Node, note: String = "", arms := false) -> void:
	var p := _player()
	var region := _region(npc)
	var text := tr("%s:  What'll it be? You have %d coins.") % [npc.display_name, p.coins]
	npc.learn(Traits.deal_fact(npc.traits))  # their prices tell you: greedy, or generous
	if not region.is_empty() and Ledger.price(region) > Ledger.BASE_PRICE * 1.5:
		text += "\n" + tr("(Food is dear here: the island is short of it.)")
	if note != "":
		text += "\n" + tr(note)
	var choices := _tabs(npc, "arms" if arms else "goods")
	var table: Array = Arsenal.on_offer(items, str(npc.id), World.clock.day(), float(region.get("wealth", 2000.0))) if arms else []
	for id: String in items.items:
		var it: Dictionary = items.items[id]
		if (it.kind in ["weapon", "gun", "ammo", "thrown"]) != arms or arms and not id in table:
			continue
		var price := Trade.price(items, id, region, npc.traits, _charm())
		var row := _thing_row(id, price, int(p.bag.get(id, 0)))
		row.call = _buy.bind(npc, id)
		row.acts = [{"text": tr("Buy (%d coins)") % price, "call": row.call}]
		choices.append(row)
	choices.append({"text": "Leave", "call": _box().close})
	_box().menu(text, choices, npc)


func _tabs(npc: Node, on: String) -> Array:
	var out := [["goods", "Food & medicine", open_shop.bind(npc)], ["arms", "Weapons", open_shop.bind(npc, "", true)]]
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


func _buy(npc: Node, id: String) -> void:
	var p := _player()
	var left := Trade.buy(items, id, _region(npc), p.coins, p.bag, npc.traits, _charm())
	var arms: bool = items.items[id].kind in ["weapon", "gun", "ammo", "thrown"]
	if left < 0:
		open_shop(npc, "You can't afford that.", arms)
		return
	var now: float = World.clock.minutes
	p.receipts = p.receipts.filter(func(r: Dictionary) -> bool: return Trade.refund(items.refunds, 1000, r.at, now) > 0)
	if not p.receipts.any(func(r: Dictionary) -> bool: return r.back and r.from == npc.id and r.id == id):
		p.gain_xp("trade")  # (buy, return, buy again must not teach you anything twice)
	p.receipts.append({"id": id, "n": int(items.items[id].get("pack", 1)), "paid": p.coins - left, "at": now, "from": npc.id, "back": false})
	npc.coins += float(p.coins - left)
	p.coins = left
	if items.items[id].kind in ["weapon", "gun", "thrown"]:
		p.select_weapon(id)  # what you've just bought is in your hand
	open_shop(npc, tr("Bought: %s.") % tr(items.items[id].name), arms)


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
	for i in int(r.n):
		Trade.take(p.bag, r.id)
	if items.items[r.id].has("good"):
		Market.take(_region(npc), items.items[r.id].good, -float(items.items[r.id].units))
	p.coins += back
	npc.coins = maxf(npc.coins - float(back), 0.0)
	r.back = true
	_returns_menu(npc, tr("Returned: %s, %d coins back.") % [tr(items.items[r.id].name), back])


func _sell_menu(npc: Node) -> void:
	var p := _player()
	var region := _region(npc)
	var choices := _tabs(npc, "sell")
	for id: String in p.bag:
		if items.items.has(id):
			var each := Trade.sell_price(items, id, region, npc.traits)
			var row := _thing_row(id, each, int(p.bag[id]))
			row.text = tr("%s x%d  —  %d coins each") % [row.item.title, p.bag[id], each]
			row.call = _sell.bind(npc, id)
			row.acts = [{"text": tr("Sell one (%d coins)") % each, "call": row.call}]
			choices.append(row)
	choices.append({"text": "Back", "call": open_shop.bind(npc)})
	_box().menu(tr("%s:  Show me what you've got.") % npc.display_name, choices, npc)


func _sell(npc: Node, id: String) -> void:
	var p := _player()
	var got := Trade.sell(items, id, _region(npc), p.bag, npc.traits)
	if got > 0:
		p.gain_xp("trade")
	p.coins += got
	npc.coins = maxf(npc.coins - float(got), 0.0)
	if p.bag.is_empty():
		open_shop(npc)
	else:
		_sell_menu(npc)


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
	Trade.take(p.bag, id)
	p.guide.ate = true  # (the guide: you know your bag)
	p.health.current = mini(p.health.current + int(it.heal), p.health.maximum)


func _use(id: String) -> void:
	use_item(id)
	open_bag(tr("You use the %s.") % tr(items.items[id].name))


# ---------------------------------------------------------------- D3 favours

## Everyone on an island (by name) who is loaded and alive.
func _folk_on(island: String) -> Array:
	return get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.island == island and n.island != "" and not n.dead)


func _folk(npc: Node) -> Array:
	return get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.island == npc.island and n.island != "" and not n.dead)


func _ask(npc: Node) -> void:
	var problem := Asks.problem(npc, _folk(npc), _region(npc), World.clock.day())
	if _gen() and not preload("res://src/view/wrongs.gd").of(_gen(), npc).is_empty():  # (what was done to them weighs more than a debt)
		if not QuestWorld.chain_for(self, npc).is_empty():
			problem = {}
	if problem.is_empty():
		var chain := QuestWorld.chain_for(self, npc)  # (2026-12-16) no small problem today: maybe a longer story
		if not chain.is_empty():
			QuestWorld.offer_chain(self, npc, chain)
			return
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
			"item": Deal.box(self, tr("A job for %s") % npc.display_name, 0, [[tr("Pay when done"), tr("%d coins") % int(problem.pay)], [tr("Terms"), terms_text(problem.merged({"pay": 0}, true))]])},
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
	_player().asks[npc.id] = problem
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


## Called by character.gd when you knock someone out: bullies are taught their lesson, debtors pay up.
func on_beaten(npc: Node) -> void:
	var p := _player()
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
				SaveGame.announce(tr("Job done"), tr("%s is down. Claim the reward at the notices of %s.") % [a.target_name, a.board])
		elif a.kind == "debt":
			var take := mini(int(npc.coins), int(a.amount))
			npc.coins -= float(take)
			npc.debts.erase(giver)
			a.held = take
			a.state = "collected"
	if not p.job.is_empty() and p.job.boss == npc:
		drop_job(tr("You beat up your own boss. The job's off."))


## Someone besides `npc` (out cold or not) saw you just now (Deeds.caught's rule: awake, active, a clear sight).
func _seen_doing(npc: Node) -> bool:
	for n: Node in get_tree().get_nodes_in_group("npc"):
		if n != npc and not n.knocked_out and n.sees_you():
			return true
	return false


## Called by character.kill: a killing wanted is done; one forbidden fails the ask.
func on_killed(npc: Node, by: String) -> void:
	var p := _player()
	if p == null:
		return
	var seen := by == "player" and _seen_doing(npc)
	for giver: String in p.asks.keys():
		var a: Dictionary = p.asks[giver]
		if a.get("target") != npc.id or a.state != "open":
			continue
		var why := Asks.broken(a, World.clock.minutes, true, seen)
		if why != "":
			_fail(giver, why)
		elif a.get("wish") == "kill" and by == "player":
			a.state = "done"
		elif a.get("wish") == "kill":
			_fail(giver, "gone")


## Out of time, or a term broken: the giver remembers you let them down (and it spreads like any memory).
func _fail(giver: String, why: String) -> void:
	var p := _player()
	var a: Dictionary = p.asks.get(giver, {})
	if a.is_empty():
		return
	p.asks.erase(giver)
	if a.has("chain"):  # a quest chain's step failed: the chain is over
		p.chains.erase(a.chain)
	var npc := _npc_by_id(a.get("giver_id", giver))  # (a trader's contract is keyed "cargo_<id>")
	if npc and why != "gone":
		npc.memory.remember("let_me_down", "player", -10.0)
	var reason: String = {"too_late": "too late", "killed": "someone died", "seen": "you were seen", "gone": "somebody else got there first"}.get(why, why)
	SaveGame.announce(tr("Favour failed"), tr("%s: %s.") % [a.get("giver_name", "?"), tr(reason)])


func _asks_tick() -> void:
	var p := _player()
	for giver: String in p.asks.keys():
		if Asks.broken(p.asks[giver], World.clock.minutes, false, false) == "too_late":
			_fail(giver, "too_late")


func _finish(npc: Node) -> void:
	var p := _player()
	var a: Dictionary = p.asks[npc.id]
	var r := Asks.reward(a, npc.coins)
	var now: float = World.clock.minutes
	match a.kind:
		"food":
			var food := Trade.any_food(items, p.bag)
			Trade.take(p.bag, food)
			npc.ate_day = World.clock.day()
			Living.write(npc, now, "was given food by the newcomer when I was hungry")
		"debt":
			npc.coins += float(int(a.get("held", 0)) - int(r.coins))
			Living.write(npc, now, "got my money back from %s, thanks to the newcomer" % a.target_name)
		"bully":
			Living.write(npc, now, "saw the newcomer teach %s a lesson" % a.target_name)
		"grudge":
			Living.write(npc, now, ("had the newcomer settle things with %s for good" if a.wish == "kill" else "had the newcomer give %s a beating") % a.target_name)
	var coins := mini(int(r.coins), int(a.get("held", npc.coins)))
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
	if p.crew.is_empty():
		p.stores = maxf(p.stores, float(mates.rules.bundle))  # (the first brings a bundle of their own food)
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
		npc._set_aboard(false)
		npc.global_position = p.global_position + Vector3(2, 0.5, 0)
	npc.following = false
	npc.island = npc.home_island
	Living.write(npc, World.clock.minutes, diary)
	npc.say_line(tr(line), 6.0)
	_box().close()


func crew_aboard(p: Node3D) -> void:
	for id: String in p.crew:
		var npc := _npc_by_id(id)
		if npc and not npc.aboard and not npc.knocked_out and npc.following and npc.global_position.distance_to(p.global_position) < CREW_BOARD:
			npc.join_crew()
	crew_changed()
	var left: Array = crew_mates().filter(func(n: Node) -> bool: return not n.aboard).map(func(n: Node) -> String: return n.real_name)
	if not left.is_empty():
		SaveGame.say(tr("Not aboard: %s.") % ", ".join(left))
	for npc: Node in get_tree().get_nodes_in_group("npc"):  # whoever goes with you for a while comes aboard too (2026-12-27)
		if npc.following and not npc.aboard and not npc.id in p.crew and not npc.knocked_out and npc.global_position.distance_to(p.global_position) < CREW_BOARD:
			npc.join_crew()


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
		if not n.knocked_out and (n.aboard or n.following):
			p.navigator_skill = maxf(p.navigator_skill, n.navigation)
	p.hands_at = -1


## After a fight on another ship: whoever of yours was struck down there is carried back (2026-12-28: they lay on her deck and were gone with her).
func crew_carried(mates: Array) -> void:
	var names: Array = []
	for n: Variant in mates:
		if is_instance_valid(n) and n.knocked_out and not n.dead:
			n._get_up(n.global_position)
			n.health.current = maxi(int(n.health.maximum * 0.3), 1)
			n.join_crew()
			names.append(n.real_name)
	if not names.is_empty():
		SaveGame.say(tr("Your people carry %s back aboard.") % ", ".join(names))
	crew_changed()


func crew_ashore(p: Node3D) -> void:
	var k := 0
	for id: String in p.crew:
		var npc := _npc_by_id(id)
		if npc and npc.aboard:
			npc._set_aboard(false)
			npc.island = ""  # they live with you now, not on an island's Living sim
			k += 1
			npc.global_position = _beside(p, k)
			npc.following = true
	var away: Array = p.voyages.map(func(v: Dictionary) -> String: return str(v.who))
	for npc: Node in get_tree().get_nodes_in_group("npc"):  # ...and your guests go ashore with you
		if npc.aboard and not npc.id in p.crew and not str(npc.name) in away:
			npc._set_aboard(false)
			npc.following = true
			k += 1
			npc.global_position = _beside(p, k)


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


## E at a notice board: every wanted poster this island knows (you too, if they know your bounty) and the news.
func notices(island_name: String) -> void:
	_player().guide.board = true  # (the guide: you know the board now)
	var gen := _gen()
	var lines: Array = []
	var f := law_of(island_name)
	var mine := int(gen.known_at(island_name).bounty.get(f, 0.0)) if f != "" else 0
	if mine > 0:
		var face := tr(WANTED_FACE)
		if "nickname" in gen.known_at(island_name).members:  # ADR-007: only once word of the name got here
			face = "%s, %s" % [_player().title(), face]
		lines.append("%s: %s — %s %s" % [tr("WANTED"), face, _money(mine), tr("coins")])
	for c: Dictionary in gen.board_posters(island_name):
		lines.append("%s — %s, %s (%s): %s %s" % [c.title, tr("captain of"), String(c.name).capitalize(), tr(String(c.tier)), _money(float(c.bounty)), tr("coins")])
	var r := _region_named(island_name)
	var news: Array = []
	for n: Dictionary in r.get("news", []):
		if n.get("kind", "") in ["battle", "order", "war"]:
			news.append(n.text)
	if not news.is_empty():
		lines.append("")
		lines.append(tr("News:"))
		for t: String in news.slice(maxi(news.size() - 4, 0)):
			lines.append("• " + t)
	if lines.is_empty():
		lines.append(tr("Nothing posted."))
	_box().menu(tr("Notices of %s") % island_name + "\n" + "\n".join(lines), QuestWorld.board_choices(self, island_name) + [{"text": "Close", "call": _box().close}])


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
			choices.append({"text": tr("Take my new %s.") % tr(Order.ship(p.ship_order.ship).label), "call": _take_ship.bind(yard_name)})
		elif y["for"] == "player":
			text += "\n" + tr("Your %s: %d more days of work.") % [tr(Order.ship(p.ship_order.ship).label), ceili(float(y.days))]
	elif p.ship_order.is_empty() and y.short != "hands":
		for id: String in Order.player_ships():
			if id == p.ship_class:
				continue
			var c := Order.ship(id)
			choices.append(_ship_row(id, int(c.price), tr("Order her"), _order_ship.bind(yard_name, id),
				[[tr("Days to build"), str(int(c.build_days))], [tr("Timber needed"), str(int(gen.order.Need(id, "timber")))]]))
	choices.push_front({"text": tr("Paint her, name her, fit her out."), "call": ship_screen})
	choices.append_array(_other_ships(node))
	choices.append({"text": "Close", "call": _box().close})
	_box().menu(text, choices, node)


## A dock's boat seller (every dock in the world): a ready boat today, for more than a shipyard asks to build one.
const READY_PRICE := 1.2


func ready_boats(dock_name: String) -> Array:
	return ["boat", "sloop", "cutter", "brig"] if dock_name.begins_with("GenDock") else ["boat", "sloop", "cutter"]  # (a town's dock has the bigger one)


func ready_price(id: String) -> int:
	return int(float(preload("res://src/sim/order.gd").ship(id).price) * READY_PRICE)


func boatshop(sign: Node3D) -> void:
	var p := _player()
	var Order := preload("res://src/sim/order.gd")
	var text := "\"Ready to sail today, if you have the coin.\"\nYour boat: %s. You have %s coins." % [Order.ship(p.ship_class).label, _money(p.coins)]
	var choices: Array = []
	for id: String in ready_boats(str(sign.get_meta("dock"))):
		if id != p.ship_class:
			choices.append(_ship_row(id, ready_price(id), tr("Buy her now"), buy_ready.bind(sign, id)))
	choices = _other_ships(sign) + choices
	choices.append({"text": "Close", "call": _box().close})
	_box().menu(text, choices, sign)


func buy_ready(sign: Node3D, id: String) -> void:
	var p := _player()
	var price := ready_price(id)
	if p.coins < price:
		SaveGame.say(tr("You can't pay for that."))
		boatshop(sign)
		return
	p.coins -= price
	p.ship_class = id
	p.upgrades = {}
	var boat := _boat_of(p)
	var dock: Node3D = sign.get_parent()
	if boat and boat.has_method("apply_class"):
		boat.apply_class(id, p.upgrades, p.ship_style())
		boat.global_position = Vector3(dock.get_meta("to").x, boat.global_position.y, dock.get_meta("to").z)
		p.moor_at_dock(boat, dock)  # (it waits for you here)
	SaveGame.say("The %s is yours, moored at this dock." % preload("res://src/sim/order.gd").ship(id).label)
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
		if not b.prize and (best == null or b.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position)):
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
	p.ship_class = p.ship_order.ship
	p.upgrades = {}
	p.ship_order = {}
	var boat := _boat_of(p)
	if boat and boat.has_method("apply_class"):
		boat.apply_class(p.ship_class, p.upgrades, p.ship_style())
	SaveGame.say(tr("Your %s is yours. Fair winds!") % tr(preload("res://src/sim/order.gd").ship(p.ship_class).label))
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
		p.coins += preload("res://src/sim/order.gd").bribe(float(ship.entry.power)) / 2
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


## Your boat, if it's close (moored at this island's dock): its hold can be sold here.
func _boat_near(p: Node3D) -> Node3D:
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if b.global_position.distance_to(p.global_position) < 120.0:
			return b
	return null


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
	var p := _player()
	var region := _region(npc)
	var here: String = _gen().island_of(npc) if _gen() else ""
	var day := int(World.clock.minutes / 1440.0)
	var text := tr("%s:  Goods by the load, %d at a time.") % [npc.display_name, Trade.CARGO_LOT]
	text += "\n" + tr("You have %d coins; room in your hold for %d.") % [p.coins, boat.hold_free()] + ("\n" + tr(note) if note != "" else "")
	var seen := {}
	var choices := _tabs(npc, "cargo")
	for g: String in goods:
		var mp := Market.price(region, g)
		var buy := Trade.cargo_price(mp, true, npc.traits)
		var sell := Trade.cargo_price(mp, false, npc.traits)
		seen[g] = sell
		var clean := mini(int(boat.bought.get(g, 0)), int(boat.cargo.get(g, 0)))
		var have := int(boat.cargo.get(g, 0))
		var name := tr(goods[g].name)
		var specs := [[tr("Buy, each"), tr("%d coins") % buy], [tr("Sell, each"), tr("%d coins") % sell], [tr("In your hold"), str(have)], [tr("Paid for by you"), str(clean)]]
		var best := Trade.best_seen(p.prices_seen, g, here)
		if not best.is_empty():
			specs.append([tr("Best you've seen"), tr("%d at %s, %d days ago") % [best.price, best.island, maxi(day - int(best.day), 0)]])
		var acts: Array = []
		if boat.hold_free() > 0 and p.coins >= buy:
			acts.append({"text": tr("Buy %d  (%d coins)") % [mini(Trade.CARGO_LOT, boat.hold_free()), buy * mini(Trade.CARGO_LOT, boat.hold_free())], "call": _cargo_trade.bind(npc, boat, g, true)})
		if clean > 0:
			acts.append({"text": tr("Sell %d  (%d coins)") % [mini(Trade.CARGO_LOT, clean), sell * mini(Trade.CARGO_LOT, clean)], "call": _cargo_trade.bind(npc, boat, g, false)})
		var row := {"text": tr("%s: buy %d, sell %d. In your hold: %d.") % [name, buy, sell, have], "id": "good_" + g,
			"item": {"title": name, "specs": specs, "about": tr("Cargo is bought %d at a time and is not taken back.") % Trade.CARGO_LOT}, "acts": acts}
		row.call = acts[0].call if not acts.is_empty() else (func() -> void: pass)
		choices.append(row)
	var heard := _short_elsewhere(npc)  # (2026-12-16) what the ships tell this trader
	if not heard.is_empty():
		text += "\n" + tr("Word from the ships: %s pays %d for %s.") % [heard.island, int(heard.there), tr(goods[heard.good].name).to_lower()]
	if here != "":
		p.prices_seen[here] = {"day": day, "goods": seen}
	choices.append({"text": "Back", "call": open_shop.bind(npc)})
	_box().menu(text, choices, npc)


func _cargo_trade(npc: Node, boat: Node3D, g: String, buying: bool) -> void:
	var p := _player()
	var region := _region(npc)
	var each := Trade.cargo_price(Market.price(region, g), buying, npc.traits)
	var have := mini(int(boat.bought.get(g, 0)), int(boat.cargo.get(g, 0)))
	var n := mini(mini(Trade.CARGO_LOT, boat.hold_free()), p.coins / each) if buying else mini(Trade.CARGO_LOT, have)
	if n <= 0:
		_cargo_menu(npc, boat, "You can't afford it, or your hold is full.")
		return
	var dir := 1 if buying else -1
	p.coins -= dir * n * each
	npc.coins = maxf(npc.coins + dir * float(n * each), 0.0)
	boat.cargo[g] = int(boat.cargo.get(g, 0)) + dir * n
	boat.bought[g] = (have if not buying else int(boat.bought.get(g, 0))) + dir * n
	for d: Dictionary in [boat.cargo, boat.bought]:
		if int(d.get(g, 0)) <= 0:
			d.erase(g)
	Market.take(region, g, float(dir * n))  # a run on the market: buying raises the price here, selling lowers it
	p.gain_xp("trade")
	_cargo_menu(npc, boat, tr("%s %d %s for %d coins.") % [tr("Loaded") if buying else tr("Sold"), n, tr(goods[g].name), n * each])


## (2026-12-16) What a trader hears from the ships: the good that sells dearest, against here, on one of the islands its
## ships sail to (the 2 nearest, like the trade lanes, src/sim/traffic.gd). {good, island, here, there, km} or {}.
## any = whatever pays best, even if they are not short of it (there is always something to carry).
## shortcut: the price there is today's, not the one the last ship carried (prices drift slowly); store news if it shows.
func _short_elsewhere(npc: Node, any := false) -> Dictionary:
	var gen := _gen()
	if gen == null:
		return {}
	var region := _region(npc)
	var at := _island_at(npc.island)
	var best := {}
	for isl: Dictionary in _near_islands(npc, 2):
		var there := _region_named(isl.name)
		if there.is_empty():
			continue
		for g: String in goods:
			var ph := Market.price(region, g)
			var pt := Market.price(there, g)
			if (any or pt > ph * 1.25) and (best.is_empty() or pt / ph > float(best.there) / float(best.here)):
				best = {"good": g, "island": isl.name, "here": ph, "there": pt, "km": at.distance_to(Vector2(isl.pos[0], isl.pos[1])) / 1000.0}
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
		"item": Deal.box(self, tr("Cargo contract"), 0, [[tr("Carry"), "%d %s" % [CONTRACT_UNITS, name]], [tr("To"), s.island], [tr("Within"), tr("%d days") % days], [tr("Fee, on top"), tr("%d coins") % fee], [tr("Price there, each"), tr("%d coins") % int(s.there)], [tr("Price here, each"), tr("%d coins") % int(s.here)]], tr("You buy the goods yourself.")), "call": func() -> void:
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
		if a.kind == "delivery" and a.state == "open" and a.to == npc.island and boat and int(boat.cargo.get(a.good, 0)) >= int(a.units):
			out.append({"text": tr("Deliver %d %s (%s's contract).") % [a.units, tr(goods[a.good].name).to_lower(), a.giver_name], "call": _deliver.bind(npc, boat, key)})
	return out


func _deliver(npc: Node, boat: Node3D, key: String) -> void:
	var p := _player()
	var a: Dictionary = p.asks[key]
	var g: String = a.good
	var n := int(a.units)
	var price := Trade.cargo_price(Market.price(_region(npc), g), false, npc.traits) * n
	boat.cargo[g] = int(boat.cargo[g]) - n
	boat.bought[g] = mini(int(boat.bought.get(g, 0)), int(boat.cargo[g]))
	for d: Dictionary in [boat.cargo, boat.bought]:
		if int(d.get(g, 0)) <= 0:
			d.erase(g)
	Market.take(_region(npc), g, -float(n))
	p.coins += price + int(a.pay)
	p.asks.erase(key)
	p.gain_xp("trade")
	p.gain_xp("trade")
	QuestWorld.success(self, tr("Contract done"), tr("%d %s delivered to %s: %d coins + %d for the contract.") % [n, tr(goods[g].name).to_lower(), npc.island, price, int(a.pay)])
	open_shop(npc)


## A trader buys your hold, no questions asked: stolen goods go for FENCE_SHARE of this island's price (into its market).
func _fence_price(npc: Node, boat: Node3D) -> int:
	var total := 0
	for g: String in boat.cargo:
		total += int((int(boat.cargo[g]) - mini(int(boat.bought.get(g, 0)), int(boat.cargo[g]))) * Market.price(_region(npc), g) * FENCE_SHARE)
	return total


func _fence(npc: Node, boat: Node3D) -> void:
	var p := _player()
	var region := _region(npc)
	var total := 0
	for g: String in boat.cargo.keys():
		var clean := mini(int(boat.bought.get(g, 0)), int(boat.cargo[g]))  # what you paid for stays (Trade cargo sells it)
		var units: int = int(boat.cargo[g]) - clean
		total += int(units * Market.price(region, g) * FENCE_SHARE)
		Market.take(region, g, -float(units))  # it's on this island's market now: prices here drop
		if clean > 0:
			boat.cargo[g] = clean
		else:
			boat.cargo.erase(g)
	p.coins += total
	npc.coins = maxf(npc.coins - float(total), 0.0)
	_say(npc, tr("I won't ask where it came from. %d coins.") % total)
	SaveGame.say(tr("Sold your hold for %d coins.") % total)


# ---------------------------------------------------------------- D6 homes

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
		{"text": tr("Buy it (%d coins).") % price, "call": _buy_house.bind(sign, price), "confirm": tr("Buy the house"),
			"item": Deal.box(self, tr("Buy this house"), -price, [[tr("Yours"), tr("for good")], [tr("Comes with"), tr("a bed and a chest")]], tr("No returns on houses."))},
		{"text": tr("Rent it for a week (%d coins).") % rent if p.home != house else tr("Pay another week (%d coins).") % rent, "call": _rent_house.bind(sign, rent), "confirm": tr("Pay the rent"),
			"item": Deal.box(self, tr("Rent this house"), -rent, [[tr("For"), tr("7 days")]], tr("Rent is not given back."))},
		{"text": "Leave", "call": _box().close}])


func _rent_house(sign: Node3D, rent: int) -> void:
	var p := _player()
	_box().close()
	if p.coins < rent:
		SaveGame.say(tr("You need %d coins for a week's rent.") % rent)
		return
	p.coins -= rent
	var house: String = sign.get_meta("house")
	var now: float = World.clock.minutes
	p.rent_until = (maxf(p.rent_until, now) if p.home == house else now) + RENT_WEEK
	p.home = house
	SaveGame.say(tr("Rented until day %d. Pay again at the sign before then.") % (int(p.rent_until / 1440.0) + 1))
	_light_home()


## A week's rent ran out: the house goes back on the market (your chest's things wait for your next home).
func _rent_tick() -> void:
	var p := _player()
	if p.rent_until >= 0.0 and World.clock.minutes > p.rent_until:
		var house := get_tree().current_scene.find_child(p.home, true, false) if get_tree().current_scene else null
		if house and house.has_node("HomeLight"):
			house.get_node("HomeLight").queue_free()
		p.home = ""
		p.rent_until = -1.0
		SaveGame.say(tr("Your rent ran out: the house isn't yours any more. Rent or buy one again to get to your chest."))


func _buy_house(sign: Node3D, price: int) -> void:
	var p := _player()
	_box().close()
	if p.coins < price:
		SaveGame.say(tr("You need %d coins for this house.") % price)
		return
	p.coins -= price
	p.home = sign.get_meta("house")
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
	World.clock.minutes = morning
	p.health.heal_full()
	SaveGame.say(tr("You slept until morning."))
	SaveGame.autosave.call_deferred()


func open_chest(note: String = "") -> void:
	var p := _player()
	var choices: Array = []
	for id: String in p.bag:
		choices.append({"text": tr("Put in: %s x%d") % [tr(items.items.get(id, {}).get("name", id)), p.bag[id]], "call": _move.bind(p.bag, p.stash, id)})
	for id: String in p.stash:
		choices.append({"text": tr("Take out: %s x%d") % [tr(items.items.get(id, {}).get("name", id)), p.stash[id]], "call": _move.bind(p.stash, p.bag, id)})
	choices.append({"text": "Close", "call": _box().close})
	_box().menu(tr("Your chest") + ("\n" + tr(note) if note != "" else ""), choices)


func _move(from: Dictionary, to: Dictionary, id: String) -> void:
	Trade.take(from, id)
	to[id] = int(to.get(id, 0)) + 1
	open_chest()


func _light_home() -> void:
	var p := _player()
	_lit_home = p.home
	if p.home == "":
		return
	var house := get_tree().current_scene.find_child(p.home, true, false) if get_tree().current_scene else null
	if house == null or house.has_node("HomeLight"):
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
## Someone lying out cold at your feet (alive).
func _downed_near(p: Node3D) -> Node3D:
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.knocked_out and not n.dead and not n.aboard and n.global_position.distance_to(p.global_position) < REACH:
			return n
	return null


## Killing is always asked, never a stray punch.
func _downed_menu(npc: Node) -> void:
	var tricks: RefCounted = _player().stealth.tricks
	var choices: Array = [
		{"text": tr("Leave them."), "call": func() -> void: _box().close()},
		{"text": tr("Kill them."), "call": func() -> void:
			_box().close()
			npc.kill()},
		{"text": tr("Carry them off."), "call": func() -> void:
			_box().close()
			_player().stealth.pick_up(npc)}]
	if items.items.has(npc.weapon):
		choices.append({"text": tr("Take their weapon (%s).") % tr(items.items[npc.weapon].name).to_lower(), "confirm": tr("Take it"),
			"item": Deal.box(self, tr(items.items[npc.weapon].name), 0, Trade.specs(items, npc.weapon).map(func(r: Array) -> Array: return [tr(r[0]), tr(r[1])])), "call": func() -> void:
			_box().close()
			_player().bag[npc.weapon] = int(_player().bag.get(npc.weapon, 0)) + 1
			npc.weapon = ""})
	if npc.role == "soldier" and npc.faction == "navy" and not tricks.uniform:
		choices.append({"text": tr("Put on their uniform."), "call": func() -> void:
			_box().close()
			tricks.take_uniform(npc)})
	_box().menu(tr("%s is out cold.") % npc.display_name, choices)


func interact(p: Node3D) -> bool:
	if p._boat == null and p.stealth.use():  # a purse, a counter, somebody over your shoulder
		return true
	var down: Node3D = null if p._boat else _downed_near(p)
	if down:
		_downed_menu(down)
		return true
	var best := _nearest_interactable(p)
	if best == null:
		var place := _place_at(p)
		if place.is_empty():
			return false
		get_tree().get_first_node_in_group("world_gen").get_node("Places").look(place)
		return true
	match best.get_meta("kind"):
		"thing":
			_pick(best)
		"bed":
			_sleep(best)
		"chest":
			if best.get_meta("house") == p.home:
				open_chest()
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
		if d < REACH and score < best_d and absf(n.global_position.y - p.global_position.y) < 2.0:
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
		var does: String = p.deck_prompt()
		return "" if does == "Leave the boat" and Naval.ship_alongside(p) != null else does  # a ship alongside has its own lines in the HUD
	var sly: String = p.stealth.prompt()
	if sly != "":
		return sly
	var down := _downed_near(p)
	if down:
		return tr("%s is out cold.") % down.display_name
	var n := _nearest_interactable(p)
	if n != null:
		match n.get_meta("kind"):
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
				return tr("Open your chest") if n.get_meta("house") == p.home else tr("Open the chest (not yours)")
			"sign":
				return tr("Read the sign")
			"notice":
				return "Read the notice board"
			"shipyard":
				return "Shipyard: buy or upgrade a ship"
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if p.global_position.distance_to(b.global_position) < 6.0:
			return tr("Board your boat")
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
				what = (tr("Teach %s a lesson, for %s") % [a.target_name, a.giver_name] + _where_note(a.get("target_where", ""))) if a.state == "open" else tr("Tell %s it's done") % a.giver_name + _where_note(a.get("giver_where", ""))
			"wanted":
				what = (tr("Beat the crew of %s (notices of %s)") % [a.target_name, a.board]) if a.state == "open" else tr("Claim the reward at the notices of %s") % a.board
			"mail":
				what = tr("Sail the mail to %s, before it is late") % a.island
			"parcel":
				what = tr("Bring the parcel to %s") % a.target_name + _where_note(a.get("target_where", ""))
			"visit", "crew", "return", "place":  # quest chain steps: their own words
				what = "%s: %s" % [tr(a.title), a.text]
			"delivery":
				what = tr("Carry %d %s to %s's trader, for %s") % [a.units, tr(goods.get(a.good, {}).get("name", a.good)).to_lower(), a.to, a.giver_name]
			"grudge":
				what = (tr("Kill %s, for %s") if a.wish == "kill" else tr("Beat up %s, for %s")) % [a.target_name, a.giver_name] + _where_note(a.get("target_where", "")) if a.state == "open" else tr("Tell %s it's done") % a.giver_name + _where_note(a.get("giver_where", ""))
		if a.state == "open" and a.has("deadline"):  # Q1: the giver's terms and the time left
			what += "  [%dh%s%s]" % [maxi(0, ceili((float(a.deadline) - World.clock.minutes) / 60.0)), ", " + tr("nobody dies") if a.get("no_kill", false) else "", ", " + tr("unseen") if a.get("unseen", false) else ""]
		if int(a.get("pay", 0)) > 0:  # (2026-12-16) what it's worth, like any quest log
			what += "  " + tr("(%d coins)") % int(a.pay)
		t += "\n• " + what
	for m: Dictionary in p.maps:  # Q4
		t += "\n• " + tr("Treasure map: %s") % m.clue
	var wanted: Array = []
	for f: String in p.bounty:
		var gen := _gen()
		if gen and gen.politics.factions.has(f) and p.bounty[f] >= 1.0:
			wanted.append("%s %d" % [gen.politics.factions[f].name.capitalize(), int(p.bounty[f])])
	if not wanted.is_empty():
		t += "\n• " + tr("WANTED by") + " " + ", ".join(wanted)
	return t


var mates := preload("res://src/view/crew.gd").new()  ## your crew aboard: posts, food, wages, mutiny
var command := preload("res://src/view/command.gd").new()  ## orders to the crew: the key, the wheel, your own words
var hurry := preload("res://src/view/hurry.gd").new()  ## quick pause, and faster time at the helm


func _ready() -> void:
	add_child(mates)
	add_child(hurry)
	add_child(command)
	guide.name = "Guide"
	add_child(guide)


func _process(delta: float) -> void:
	if _player() == null or get_tree().paused:
		return
	_job_tick()
	_tick -= delta / maxf(Engine.time_scale, 1.0)
	if _tick > 0.0:
		return
	_tick = 1.0
	_crew_tick()
	_asks_tick()
	preload("res://src/view/happenings.gd").watch(_player())  # rain, night, you running past
	QuestWorld.tick(self, _player())  # boards, treasure maps, bounty hunters, Marine posts
	_posters()
	_rent_tick()
	Quarrels.tick(_player(), 1.0)
	load("res://src/view/deeds.gd").voyages_tick(_player())
	if _lit_home != _player().home:
		_light_home()


## A pirate crew beaten by you (sunk, boarded, all down): wanted jobs, a captain's chart (src/view/quest_world.gd).
func on_crew_beaten(crew: int) -> void:
	QuestWorld.on_crew_beaten(self, crew)
