extends RefCounted
## Quests the world gives besides a person's own ask (ROADMAP "Quests and mysteries", 2026-12-14):
##   Q2 notice-board work: wanted crews and rough locals the island's law will pay for, with a deadline.
##   Q4 treasure maps: a spot on land or a wreck on the sea floor, with a clue; got from beaten crews or a board.
##   Q5 bounty hunters (One Piece style): once your bounty is known where you stand, people come for it.
##   Q6 Marine posts: each base/fortress/HQ keeps a pay chest and stores you can take or burn.
## Board jobs live in player.asks like a person's (src/sim/asks.gd terms, failing, the log); the giver is the board.
## Static: called from Errands (src/view/errands.gd) with the nodes it needs. Info rule: a board posts only what its
## island knows (posters = gen.board_posters); hunters come only where your bounty is known (gen.known_at).

const Deal := preload("res://src/view/deal.gd")
const Happenings := preload("res://src/view/happenings.gd")
const Asks := preload("res://src/sim/asks.gd")
const Sfx := preload("res://src/view/sfx.gd")
const Market := preload("res://src/sim/market.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")

const MAP_PRICE := 500  ## a treasure rumour on a board
const MAP_NEAR := 30.0  ## the chest shows when you're this near the spot
const HUNT_MIN := 200.0  ## known bounty (all sides) before anyone hunts you
const HUNT_EVERY := 1440.0  ## at most once a game day; sooner the bigger your head (see hunt_gap)
const FORT_NEAR := 220.0
const FORT_PAY := {"base": 1500, "fortress": 4000, "hq": 12000}

static var _chests := {}  ## map key -> chest node
static var _forts := {}  ## site key -> [chest, stores]


# ---------------------------------------------------------------- Q2 notice boards

## What is open on a board today, as jobs you can take (src/view/notice_life.gd keeps the boards alive).
static func board_jobs(errands: Node, island: String) -> Array:
	var life: Node = _life(errands)
	if life == null:
		return []
	var p: Node = errands._player()
	var now: float = errands.get_node("/root/World").clock.minutes
	if not errands._gen().notices.get(island, []).any(func(n: Dictionary) -> bool: return n.state == "open"):
		life.over(island, now)
	var list: Array = errands._gen().notices[island]
	if not p.guide.get("over", false) and not list.any(func(n: Dictionary) -> bool: return n.kind == "parcel" and n.state in ["open", "taken"]):
		life.post("parcel", island, life.folk_on(island), now)  # (the newcomer's first paid work)
		list = errands._gen().notices[island]
	var out: Array = []
	for n: Dictionary in list:
		if n.state == "open" and now <= float(n.until) and not p.asks.has(n.id):
			var job := n.duplicate(true)
			for k: String in ["coming", "posted", "until", "by", "taker", "taker_name"]:
				job.erase(k)
			job.merge({"giver": n.id, "giver_name": "Notices of %s" % island}, true)
			out.append(job)
	return out.filter(func(j: Dictionary) -> bool: return j.kind != "wanted") + out.filter(func(j: Dictionary) -> bool: return j.kind == "wanted")  # (work for anybody first)


static func _life(errands: Node) -> Node:
	return errands._gen().get_node_or_null("NoticeLife") if errands._gen() else null


## The coins laid aside for a notice are yours (tests and old saves: a job no board knows pays out of the island's purse).
static func _paid(errands: Node, key: String, a: Dictionary) -> int:
	var life: Node = _life(errands)
	var n: Dictionary = life.find(key) if life else {}
	if not n.is_empty() and n.kind != "wanted":
		return life.done_by_you(key, int(a.pay))
	if life:
		life.done_by_you(key, 0)
	var law: String = errands.law_of(str(a.get("board", "")))
	var gen: Node = errands._gen()
	var got := int(gen.order.Spend(float(a.pay))) if a.kind == "wanted" and law in ["navy", ""] and gen.order else 0  # a pirate's head: the Marines' chest
	return got + errands.Books.take(errands._region_named(str(a.get("board", ""))), float(int(a.pay) - got))


static func _parcel_tick(errands: Node, p: Node3D) -> void:
	for g: String in p.asks.keys():
		var a: Dictionary = p.asks[g]
		if not (a.kind == "parcel" or a.kind == "lost" and int(a.get("held", 0)) > 0) or p._boat != null:
			continue
		for n: Node3D in p.get_tree().get_nodes_in_group("npc"):
			if n.id == a.target and not n.knocked_out and n.global_position.distance_to(p.global_position) < 2.8:
				p.asks.erase(g)
				var pay := 0
				if a.kind == "lost":  # their purse, with a quarter of it out again for you
					pay = int(a.held) / 4
					n.coins += float(int(a.held) - pay)
					n.memory.remember("brought_my_purse", "player", 15.0)
					var life: Node = _life(errands)
					if life:
						life.done_by_you(g, 0)
				else:
					pay = _paid(errands, g, a)
					n.memory.remember("brought_my_parcel", "player", 8.0)
				p.coins += pay
				p.gain_xp("board_job")
				n.attention.look(p, 4.0)
				if n._rig and not n.pastime.seated:
					n._rig.gesture("interact")
				n.say_line(preload("res://src/view/talk.gd").line(n, "ev_parcel" if a.kind == "parcel" else "notice_my_purse"), 5.0)
				Happenings.tell("job_done", n.global_position, n.real_name, false, [n])
				success(errands, errands.tr("Parcel delivered") if a.kind == "parcel" else errands.tr("Purse returned"), errands.tr("%s: +%d coins") % [a.target_name, pay])
				break


## E on a purse in the street: whose it is stands on the board.
static func pick_purse(errands: Node, node: Node3D) -> void:
	var life: Node = _life(errands)
	var id := str(node.get_meta("notice"))
	var n: Dictionary = life.find(id)
	if n.is_empty() or n.get("held", false):
		return
	var p: Node = errands._player()
	var sum := int(n.sum)
	errands._box().menu(errands.tr("A purse with %d coins in it, and a name: %s.") % [sum, n.target_name], [
		{"text": "Take it back to them.", "confirm": errands.tr("Take it along"), "item": Deal.box(errands, errands.tr("Somebody's purse"), 0, [[errands.tr("Whose"), str(n.target_name)], [errands.tr("In it"), errands.tr("%d coins") % sum], [errands.tr("Yours if you bring it"), errands.tr("%d coins") % (sum / 4)]]), "call": func() -> void:
			errands._box().close()
			_hold_purse(n)
			var job := n.duplicate(true)
			job.merge({"giver": id, "giver_name": "Notices of %s" % n.board, "state": "open", "held": sum}, true)
			p.asks[id] = job
			node.queue_free()
			errands.get_node("/root/SaveGame").announce(errands.tr("Purse found"), errands.tr("Bring it to %s.") % n.target_name)},
		{"text": "Keep it.", "confirm": errands.tr("Keep it"), "item": Deal.box(errands, errands.tr("Somebody's purse"), sum, [[errands.tr("Whose"), str(n.target_name)]]), "call": func() -> void:
			errands._box().close()
			_hold_purse(n)
			p.asks.erase(id)
			p.coins += sum
			node.queue_free()
			life._close(n, "gone", errands.get_node("/root/World").clock.minutes)
			var owner: Node3D = life.person(str(n.owner))
			var land: Node = errands._gen().get_node_or_null("Land")
			if owner and land:  # (whoever saw you will say so)
				land.thefts.note("purse", node.global_position, sum, [owner], p.stealth.watchers())},
		{"text": "Leave it lying.", "call": errands._box().close}])


static func _hold_purse(n: Dictionary) -> void:
	n.merge({"held": true, "state": "taken", "taker": "player", "taker_name": "you"}, true)


## Ashore on their island: your passenger goes their way and pays.
static func _passage_tick(errands: Node, p: Node3D) -> void:
	for g: String in p.asks.keys():
		var a: Dictionary = p.asks[g]
		if a.kind != "passage" or not a.get("aboard", false) or p._boat != null:
			continue
		var there: bool = _on_island(errands, p, a.island)
		var who: Node3D = _life(errands).person(str(a.target))
		if who == null:
			p.asks.erase(g)
		elif there:
			p.asks.erase(g)
			_ashore(errands, p, who, str(a.island))
			var pay := _paid(errands, g, a)
			p.coins += pay
			p.gain_xp("board_job")
			who.memory.remember("took_me_across", "player", 12.0)
			who.say_line(preload("res://src/view/talk.gd").line(who, "notice_landed").replace("{name}", str(a.island)), 5.0)
			success(errands, errands.tr("Passenger landed"), errands.tr("%s, on %s: +%d coins") % [a.target_name, a.island, pay])


static func _ashore(errands: Node, p: Node3D, who: Node3D, island: String) -> void:
	who._set_aboard(false)
	errands._gen().settle(who, island, errands.get_node("/root/World").clock.minutes)
	who.global_position = p.global_position + Vector3(1.4, 0.4, 0.6)
	who.reset_physics_interpolation()


## "Get your things, we sail for X": they come aboard (out of sight below, like a navigator does).
static func board_passenger(errands: Node, npc: Node, key: String) -> void:
	errands._box().close()
	var a: Dictionary = errands._player().asks[key]
	a.aboard = true
	npc.join_crew()
	errands.get_node("/root/SaveGame").announce(errands.tr("%s is aboard") % npc.real_name, errands.tr("Sail to %s.") % a.island)


## Goods somebody asked for, out of your hold: [[ask key, ask]] that you could hand over at this board now.
static func _supplies(errands: Node, island: String) -> Array:
	var p: Node = errands._player()
	var boat: Node3D = errands._boat_near(p)
	var out: Array = []
	for g: String in p.asks:
		var a: Dictionary = p.asks[g]
		if a.kind == "supply" and a.get("board") == island and boat and int(boat.cargo.get(a.good, 0)) >= int(a.units):
			out.append([g, a])
	return out


static func hand_over(errands: Node, key: String) -> void:
	var p: Node = errands._player()
	var a: Dictionary = p.asks[key]
	var boat: Node3D = errands._boat_near(p)
	var n := int(a.units)
	if boat == null or int(boat.cargo.get(a.good, 0)) < n:
		return
	boat.cargo[a.good] = int(boat.cargo[a.good]) - n
	boat.bought[a.good] = mini(int(boat.bought.get(a.good, 0)), int(boat.cargo[a.good]))
	for d: Dictionary in [boat.cargo, boat.bought]:
		if int(d.get(a.good, 0)) <= 0:
			d.erase(a.good)
	errands.Books.store(errands._region_named(a.board), a.good, float(n))
	p.asks.erase(key)
	var pay := _paid(errands, key, a)
	p.coins += pay
	p.gain_xp("board_job")
	p.gain_xp("trade")
	errands._box().close()
	Happenings.tell("job_done", p.global_position, str(a.target_name), true)
	success(errands, errands.tr("Goods delivered"), errands.tr("%s for %s: +%d coins") % [a.target_name, a.board, pay])


## "Hands wanted": loads off the quay, up to a trader's store. They are the very ones the porters would carry.
static func _start_haul(errands: Node, job: Dictionary) -> bool:
	var p: Node = errands._player()
	var gen: Node = errands._gen()
	var life: Node = _life(errands)
	var shore: Node = gen.get_node_or_null("OrderShips/Shore")
	var load: Dictionary = life._load_of(job)
	var boss: Node3D = null
	for n: Node3D in p.get_tree().get_nodes_in_group("npc"):
		if n.role == "trader" and n.island == job.board and not n.dead and not n.knocked_out and not n.aboard and (boss == null or n.global_position.distance_to(p.global_position) < boss.global_position.distance_to(p.global_position)):
			boss = n
	var dock: Vector3 = shore._dock(gen.world.islands[gen.island_index(job.board)]) if shore else Vector3(INF, INF, INF)
	if boss == null or load.is_empty() or not dock.is_finite() or not p.job.is_empty():
		return false
	var k := mini(int(job.loads), int(load.loads))
	load.loads = int(load.loads) - k
	var thing := str(shore.CARGO.get(str(job.good), "crate"))
	var things: Array = []
	for i in k:
		var at: Vector3 = dock + Vector3(1.0 * (i % 2) - 0.5, 0.1, 0.9 * (i / 2))
		things.append(errands._thing(p.get_parent(), at, thing))
	p.job = {"boss": boss, "task": job.text, "thing": thing, "color": "#8b5a2b", "count": k, "left": k, "carrying": false, "things": things, "pay": int(job.pay), "done": "That's all of it. Here's your pay.", "notice": job.giver, "good": job.good, "to_store": true}
	return true


## The one a notice is about hears that somebody took it (they have friends): when you come near they do what such a person
## does: the timid run, the hot-headed and the proud come at you, the rest say their piece and fight.
static func _wanted_tick(p: Node3D) -> void:
	for g: String in p.asks:
		var a: Dictionary = p.asks[g]
		if a.kind != "bully" or not a.has("board") or a.state != "open" or a.get("met", false):
			continue
		for n: Node3D in p.get_tree().get_nodes_in_group("npc"):
			if n.id != a.target or n.knocked_out or not n.is_physics_processing() or n.global_position.distance_to(p.global_position) > 11.0 or not n.sees(p.global_position):
				continue
			a.met = true
			var runs: bool = n.temper == "timid" or (n.temper == "kind" and float(n.traits.get("bravery", 0.5)) < 0.5)
			n.say_line(preload("res://src/view/talk.gd").line(n, "ev_bully_run" if runs else "ev_bully_fight"), 4.5)
			if runs:
				n.scare(p, 9.0)
			else:
				n.hunts = true


## The board's menu lines: take a job, claim a reward, buy a treasure rumour.
static func board_choices(errands: Node, island: String) -> Array:
	var p: Node = errands._player()
	var out: Array = []
	for g: String in p.asks:
		var a: Dictionary = p.asks[g]
		if a.get("board") == island and a.state in ["done", "collected"]:
			out.append({"text": errands.tr("Claim the reward: %s (%d coins)") % [a.target_name, int(a.pay)], "call": claim.bind(errands, g), "confirm": errands.tr("Claim it"),
				"item": Deal.box(errands, errands.tr("Reward"), int(a.pay), [[errands.tr("For"), str(a.target_name)]])})
	for s: Array in _supplies(errands, island):
		out.append({"text": errands.tr("Hand over %s (%d coins)") % [s[1].target_name, int(s[1].pay)], "call": hand_over.bind(errands, s[0]), "confirm": errands.tr("Hand it over"),
			"item": Deal.box(errands, errands.tr("Goods they asked for"), int(s[1].pay), [[errands.tr("Out of your hold"), str(s[1].target_name)]])})
	for job: Dictionary in board_jobs(errands, island):
		var title: String = str(preload("res://src/view/notice_life.gd").TITLES.get(job.kind, "WANTED")).replace("\n", " ").capitalize()
		out.append({"text": errands.tr("%s: %s  —  %d coins") % [errands.tr(title), str(job.target_name).trim_prefix("Mail for "), int(job.pay)], "kind": job.kind, "call": take_job.bind(errands, job), "confirm": errands.tr("Take the job"),
			"item": Deal.box(errands, errands.tr("A job off the board"), 0, [[errands.tr("Task"), errands.tr(job.text)], [errands.tr("Pay when done"), errands.tr("%d coins") % int(job.get("pay", 0))], [errands.tr("Terms"), errands.terms_text(job.merged({"pay": 0}, true))]])})
	if p.coins >= MAP_PRICE:
		out.append({"text": errands.tr("Buy a treasure rumour (%d coins).") % MAP_PRICE, "call": buy_map.bind(errands, island), "confirm": errands.tr("Buy it"),
			"kind": "map", "item": Deal.box(errands, errands.tr("Treasure rumour"), -MAP_PRICE, [[errands.tr("You get"), errands.tr("a map with a clue")]], errands.tr("No returns on rumours."))})
	return out


static func take_job(errands: Node, job: Dictionary) -> void:
	var p: Node = errands._player()
	var life: Node = _life(errands)
	if life:
		var n: Dictionary = life.find(job.giver)
		if not n.is_empty() and n.state != "open":
			errands._box().close()
			errands.get_node("/root/SaveGame").say(errands.tr("Too late: %s has it.") % n.taker_name)
			return
		life.yours(job.giver)
	if job.kind == "haul":
		errands._box().close()
		if not _start_haul(errands, job):
			life.yours_no_more(job.giver)
			errands.get_node("/root/SaveGame").say(errands.tr("Not now: finish the job you have, or nobody is at the store."))
			return
		p.guide.job = true
		errands.get_node("/root/SaveGame").announce(errands.tr("Job taken"), errands.tr(job.text))
		return
	job.deadline = errands.get_node("/root/World").clock.minutes + float(job.hours) * 60.0
	job.state = "open"
	if job.kind == "mail":
		job.sailed0 = p.sailed  # (it has to go by sail: a passage you slept through on the map doesn't count)
	p.asks[job.giver] = job
	p.guide.job = true
	errands._box().close()
	Happenings.tell("job", p.global_position, str(job.target_name))
	errands.get_node("/root/SaveGame").announce(errands.tr("Job taken"), "%s\n%s" % [errands.tr(job.text), errands.terms_text(job)])
	Sfx.ui(errands.get_tree(), "select_001")


static func claim(errands: Node, giver: String) -> void:
	var p: Node = errands._player()
	var a: Dictionary = p.asks[giver]
	p.asks.erase(giver)
	var pay := _paid(errands, giver, a)
	p.coins += pay
	var law: String = errands.law_of(a.board)
	if law != "":
		p.change_reputation(law, 6.0)
	p.gain_xp("board_job")
	errands._box().close()
	Happenings.tell("job_done", p.global_position, str(a.target_name), true)
	var there: Dictionary = errands._region_named(a.board)
	if there.has("news"):
		there.news.append({"minutes": errands.get_node("/root/World").clock.minutes, "kind": "order", "text": errands.tr("%s has been dealt with; the reward is paid.") % str(a.target_name)})
	success(errands, errands.tr("Job done"), errands.tr("%s: +%d coins") % [a.target_name, pay])


## A crew the player beat (sunk, boarded, all down): wanted jobs on it are done; a captain's chart may turn up.
static func on_crew_beaten(errands: Node, crew: int) -> void:
	if errands._gen():
		Wrongs.settle(errands._gen(), crew)
	var p: Node = errands._player()
	if p == null:
		return
	for g: String in p.asks:
		var a: Dictionary = p.asks[g]
		if a.kind in ["wanted", "crew"] and int(a.crew) == crew and a.state == "open":  # (crew = a quest chain step)
			a.state = "done"
			if a.kind == "wanted":
				errands.get_node("/root/SaveGame").announce(errands.tr("Wanted crew beaten"), errands.tr("Claim the reward at the notices of %s.") % a.board)
	if posmod(hash(["chart", crew]), 2) == 0:
		give_map(errands, "crew%d_%d" % [crew, int(errands.get_node("/root/World").clock.minutes)], errands.tr("in the captain's sea chest"))


## Handed in the moment you are on that island, if you sailed at least half the way yourself.
static func _mail_tick(errands: Node, p: Node3D) -> void:
	for g: String in p.asks.keys():
		var a: Dictionary = p.asks[g]
		if a.kind != "mail" or not _on_island(errands, p, a.island):
			continue
		if float(p.sailed) - float(a.get("sailed0", 0.0)) < float(a.get("far", 0.0)) * 0.5:
			continue
		p.asks.erase(g)
		var pay := _paid(errands, g, a)
		p.coins += pay
		p.gain_xp("board_job")
		p.gain_xp("voyage")
		Happenings.tell("mail", p.global_position, "", true)
		success(errands, errands.tr("Mail delivered"), errands.tr("%s, in time: +%d coins") % [a.target_name, pay])


# ---------------------------------------------------------------- Q3 the moment

static func success(errands: Node, title: String, text: String) -> void:
	errands.get_node("/root/SaveGame").announce(title, text)
	errands.get_node("/root/SaveGame").auto.ask("quest")
	Sfx.ui(errands.get_tree(), "confirmation_001")


# ---------------------------------------------------------------- Q4 treasure maps

static func buy_map(errands: Node, island: String) -> void:
	var p: Node = errands._player()
	p.coins -= MAP_PRICE
	errands.Books.give(errands._region_named(island), float(MAP_PRICE))
	errands._box().close()
	give_map(errands, "board_%s_%d" % [island, int(errands.get_node("/root/World").clock.minutes)], errands.tr("from a sailor's rumour"))


## A new map: land treasure or a wreck, from the key (same key = same spot). Kept in player.maps (saved).
static func give_map(errands: Node, key: String, source: String) -> void:
	var m := make_map(errands._gen(), key)
	if m.is_empty():
		return
	errands._player().maps.append(m)
	success(errands, errands.tr("Treasure map"), "%s (%s)" % [m.clue, source])


static func make_map(gen: Node, key: String) -> Dictionary:
	var islands: Array = gen.world.islands
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([gen.world.get("seed", 0), "map", key])
	for _try in 40:
		var i := rng.randi_range(1, islands.size() - 1)
		var isl: Dictionary = islands[i]
		var c := Vector2(isl.pos[0], isl.pos[1])
		var a := rng.randf() * TAU
		var wreck := rng.randf() < 0.35
		var at := Vector2.ZERO
		var h := 0.0
		if wreck:  # out from the shore until the floor is 4-14 m down: a diver's depth
			for k in 40:
				at = c + Vector2.from_angle(a) * (float(isl.radius) * 0.8 + k * 25.0)
				h = gen.terrain.terrain.height(at.x, at.y)
				if h < -4.0:
					break
			if h > -4.0 or h < -14.0:
				continue
		else:
			at = c + Vector2.from_angle(a) * float(isl.radius) * rng.randf_range(0.2, 0.7)
			h = gen.terrain.terrain.height(at.x, at.y)
			if h < 2.0 or gen.terrain.terrain.water_at(at.x, at.y) > h:
				continue
		var town: Dictionary = isl.towns[0] if not isl.get("towns", []).is_empty() else {"pos": isl.pos, "name": isl.name}
		var d := at - Vector2(town.pos[0], town.pos[1])
		var clue := ("The wreck of the %s lies off %s, about %d metres %s of %s. Dive for her." if wreck else "On %s: about %d metres %s of %s, dig where the X is.")
		var where: String = town.get("name", isl.name)
		var text: String = clue % ([_ship_name(rng), isl.name, int(round(d.length() / 10.0)) * 10, WorldGen.compass(d), where] if wreck else [isl.name, int(round(d.length() / 10.0)) * 10, WorldGen.compass(d), where])
		return {"key": "map_" + key, "island": isl.name, "x": at.x, "z": at.y, "y": h, "wreck": wreck, "clue": text}
	return {}


static func _ship_name(rng: RandomNumberGenerator) -> String:
	var a := ["Grey", "Silent", "Golden", "Black", "Last", "Drowned", "Wandering", "Crimson"]
	var b := ["Gull", "Widow", "Crown", "Promise", "Lantern", "Serpent", "Mary", "Fortune"]
	return "%s %s" % [a[rng.randi() % a.size()], b[rng.randi() % b.size()]]


static func _maps_tick(errands: Node, p: Node3D) -> void:
	var raids: Node = errands._gen().get_node_or_null("OrderShips/Raids")
	for m: Dictionary in p.maps.duplicate():
		if m.key in p.dug:
			p.maps.erase(m)
			_chests.erase(m.key)
			p.gain_xp("treasure")
			success(errands, errands.tr("Treasure found!"), m.clue)
			continue
		var near := Vector2(p.global_position.x - m.x, p.global_position.z - m.z).length() < MAP_NEAR
		if near and raids and not is_instance_valid(_chests.get(m.key)):
			_chests[m.key] = raids._chest(Vector3(m.x, float(m.get("y", 0.0)), m.z), m.key)
			if not m.has("coins"):  # what lies there went down with somebody's ship once (ADR-020)
				m.coins = int(errands._gen().order.RaiseSunk(400.0 + posmod(hash([m.key, "gold"]), 40) * 100.0))
			_chests[m.key].set_meta("coins", int(m.coins))


static var _boards: Array = []
static var _boards_of: Array = []
static var _boards_n := -1
static var _found := {}  ## person id -> their body, once found (markers: asked every frame)
static var _look_again := {}  ## person id -> when to look for them again, ms


static func _person(tree: SceneTree, id: String) -> Node3D:
	var had: Variant = _found.get(id)
	if is_instance_valid(had) and had.is_inside_tree() and had.id == id:
		return had
	var now := Time.get_ticks_msec()
	if now < int(_look_again.get(id, 0)):
		return null
	for n: Node3D in tree.get_nodes_in_group("npc"):
		if n.id == id:
			_found[id] = n
			_look_again.erase(id)
			return n
	_look_again[id] = now + 250
	return null


## Where an island's notice board nearest to you stands (INF = none).
static func board_of(p: Node3D, island: String) -> Vector3:
	var best := Vector3(INF, INF, INF)
	var props: Array = p.get_tree().get_first_node_in_group("world_gen").world.get("props", [])
	if not is_same(props, _boards_of) or props.size() != _boards_n:  # (thousands of props, a handful of boards: picked out once a world)
		_boards_of = props
		_boards_n = props.size()
		_boards = props.filter(func(d: Dictionary) -> bool: return d.get("type", "") == "board")
	for prop: Dictionary in _boards:
		if (island == "" or prop.get("island", "") == island):
			var at := Vector3(prop.pos[0], float(prop.get("y", 0.0)), prop.pos[1])
			if not best.is_finite() or at.distance_squared_to(p.global_position) < best.distance_squared_to(p.global_position):
				best = at
	return best


## For the HUD and map: where your maps point (the map IS what you were told).
static func markers(p: Node) -> Array:
	var out: Array = []
	for m: Dictionary in p.maps:
		out.append({"name": "X", "pos": Vector3(m.x, float(m.get("y", 0.0)), m.z)})
	for b: Node3D in p.get_tree().get_nodes_in_group("boat"):
		if b.prize and b.gift:
			out.append({"name": p.tr("Your new ship"), "pos": b.global_position})
	for g: String in p.asks:
		var a: Dictionary = p.asks[g]
		if (a.get("kind") in ["delivery", "visit", "mail"] or a.get("kind") == "passage" and a.get("aboard", false)) and a.get("state") == "open":  # (2026-12-16) a contract or a chain's voyage: the island's dock town
			for isl: Dictionary in p.get_tree().get_first_node_in_group("world_gen").world.islands:
				if isl.name == a.get("to", a.get("island", "")) and not isl.get("towns", []).is_empty():
					out.append({"name": (p.tr("Deliver: %s") if a.kind == "delivery" else p.tr("Go to: %s")) % a.get("to", a.get("island", "")), "pos": Vector3(isl.towns[0].pos[0], 0.0, isl.towns[0].pos[1])})
		if a.get("kind") == "place" and a.get("state") == "open":
			out.append({"name": str(a.get("place", "?")), "pos": Vector3(a.x, 0.0, a.z)})
		if a.has("board") and a.get("state") in ["done", "collected"]:  # your reward waits at the board
			var b := board_of(p, str(a.board))
			if b.is_finite():
				out.append({"name": p.tr("Claim your reward"), "pos": b})
		if a.get("kind") == "supply" and int(p.get_tree().get_nodes_in_group("boat").reduce(func(m: int, b: Node3D) -> int: return maxi(m, int(b.cargo.get(a.good, 0))), 0)) >= int(a.units):
			var at := board_of(p, str(a.board))
			if at.is_finite():
				out.append({"name": p.tr("Hand over: %s") % a.target_name, "pos": at})
		if a.get("state") == "open" and a.has("target") and not a.get("aboard", false) and not (a.kind == "lost" and int(a.get("held", 0)) == 0):
			var n := _person(p.get_tree(), str(a.target))
			if n != null and not n.dead:
				out.append({"name": a.get("target_name", "?"), "pos": n._home})
	return out


# ---------------------------------------------------------------- Q5 bounty hunters

## Game minutes between hunts: a day at the start, down to a quarter of one for a huge head.
static func hunt_gap(bounty: float) -> float:
	return HUNT_EVERY * clampf(2000.0 / maxf(bounty, 1.0), 0.25, 1.0)


## How strong each hunter is (character power): a small head gets dock toughs, a big one gets killers.
static func hunter_power(bounty: float) -> float:
	return clampf(4.0 + bounty / 400.0, 4.0, 80.0)


## Who comes for the price on your head (ADR-009: nobody from nowhere): a real crew within a day's sail, those with a letter of marque
## first, then the greedy, then the cruel. Not yours, not one lying beaten.
static func _hunters(gen: Node, p: Node3D) -> Dictionary:
	var best := {}
	var score := -INF
	for e: Dictionary in gen.order.Drawable(p.global_position.x, p.global_position.z, 30000.0, gen.get_node("/root/World").clock.minutes, 200, -1):
		if e.kind != "pirate" or int(e.id) == int(p.pirate_crew) or (str(e.get("faction", "")) != "" and e.faction in p.member_of):
			continue
		var s := (3.0 if e.get("corsair", false) else 0.0) + (2.0 if e.nature == "greedy" else (1.0 if e.nature == "cruel" else -5.0)) + float(posmod(hash([int(e.id), int(p.xp)]), 100)) / 100.0
		if s > score and s > 0.0:
			score = s
			best = e
	return best


static func _hunt_tick(errands: Node, p: Node3D) -> void:
	var gen: Node = errands._gen()
	if p._boat != null or gen.island_on(p.global_position) == "":
		return
	var raids: Node = gen.get_node_or_null("OrderShips/Raids")
	if raids == null:
		return
	var bounty := 0.0
	for f: String in gen.known_at(gen.island_on(p.global_position)).bounty:
		bounty += float(gen.known_at(gen.island_on(p.global_position)).bounty[f])
	var now: float = errands.get_node("/root/World").clock.minutes
	if bounty < HUNT_MIN or now - p.hunted_at < hunt_gap(bounty):
		return
	for key: String in raids.parties:
		if raids.parties[key].task == "hunt":
			return
	var a := Vector2.from_angle(float(posmod(hash([now, "hunt"]), 628)) / 100.0) * 45.0
	var spot := Vector2(p.global_position.x, p.global_position.z) + a
	if gen.terrain.terrain.height(spot.x, spot.y) < 0.5:
		return  # sea there: try again next second
	var crew := _hunters(gen, p)
	if crew.is_empty():
		p.hunted_at = now - hunt_gap(bounty) * 0.8  # (nobody about who would: somebody may sail in later)
		return
	p.hunted_at = now
	var leader := str(crew.captain.title)
	var party: Dictionary = raids.spawn("hunt_%d" % int(now), {"id": int(crew.id), "name": str(crew.name), "nature": str(crew.nature), "price": int(bounty)}, "hunt", spot)
	var each: float = preload("res://src/sim/order.gd").fighters(int(crew.members), float(crew.power))[1]
	for n: Node in party.bodies:
		n._stats.faction_label = "Bounty hunter"
		n.power = clampf(each, hunter_power(HUNT_MIN), hunter_power(bounty) * 1.5)
	errands.get_node("/root/SaveGame").announce(errands.tr("Bounty hunters!"), errands.tr("%s of %s heard of the %d coins on your head.") % [leader, str(crew.name).capitalize(), int(bounty)])
	Sfx.ui(errands.get_tree(), "back_001")


# ---------------------------------------------------------------- Q6 Marine posts

static func _forts_tick(errands: Node, p: Node3D) -> void:
	var gen: Node = errands._gen()
	var name: String = gen.island_on(p.global_position)
	var i: int = gen.island_index(name) if name != "" else -1
	if i < 0:
		return
	var sites: Array = gen.world.islands[i].get("sites", [])
	for s in sites.size():
		var site: Dictionary = sites[s]
		if not FORT_PAY.has(site.kind):
			continue
		var key := "fort_%d_%d" % [i, s]
		var at := Vector2(site.pos[0], site.pos[1])
		if at.distance_to(Vector2(p.global_position.x, p.global_position.z)) > FORT_NEAR or _forts.has(key) and is_instance_valid(_forts[key][0]):
			continue
		var taken: Dictionary = p.forts.get(key, {})
		var dir := Vector2(site.dir[0], site.dir[1]).normalized()
		var nodes: Array = []
		for part: Array in [["fort_chest", dir * 3.0, "#3a2a1a"], ["stores", -dir * 3.0, "#7a6a48"]]:
			if taken.get(part[0], false):
				nodes.append(null)
				continue
			var n: Node3D = preload("res://src/view/props.gd").goods("chest" if part[0] == "fort_chest" else "stores")
			n.add_to_group("interactable")
			n.set_meta("kind", part[0])
			n.set_meta("fort", key)
			n.set_meta("fort_kind", site.kind)
			n.set_meta("island", name)
			gen.add_child(n)
			var spot: Vector2 = at + part[1]
			n.global_position = Vector3(spot.x, gen.terrain.terrain.height(spot.x, spot.y), spot.y)
			nodes.append(n)
		_forts[key] = nodes if nodes.any(func(n: Variant) -> bool: return n != null) else [Node3D.new()]


## E on a Marine pay chest or stores. Seen = the Marines know (bounty); both = the post is raided.
static func use_fort(errands: Node, n: Node3D) -> void:
	var p: Node = errands._player()
	var key: String = n.get_meta("fort")
	var what: String = n.get_meta("kind")
	var t: Dictionary = p.forts.get(key, {})
	t[what] = true
	p.forts[key] = t
	var seen: bool = errands._seen_doing(n)
	if what == "fort_chest":
		var pay := int(errands._gen().order.Spend(float(FORT_PAY[n.get_meta("fort_kind")])))  # out of the Marines' own chest
		p.coins += pay
		errands.get_node("/root/SaveGame").say(errands.tr("The Marines' pay chest: %d coins.") % pay)
	else:
		errands.get_node("/root/SaveGame").say(errands.tr("You set the stores alight."))
		Sfx.play(n, "hammer_wood")
	if seen:
		p.change_reputation("navy", -25.0)
	n.queue_free()
	if t.get("fort_chest", false) and t.get("stores", false):
		p.gain_xp("fort")
		p.deed_of_note("rob")
		var r: Dictionary = errands._region_named(n.get_meta("island"))
		if r.has("news"):
			r.news.append({"minutes": errands.get_node("/root/World").clock.minutes, "kind": "battle", "text": "The Marine post on %s was raided: pay taken, stores burnt." % n.get_meta("island")})
		success(errands, errands.tr("Marine post raided"), errands.tr("Pay taken, stores burnt. Word will spread."))


# ---------------------------------------------------------------- once a second, from Errands

static func tick(errands: Node, p: Node3D) -> void:
	_mail_tick(errands, p)
	_parcel_tick(errands, p)
	_passage_tick(errands, p)
	_wanted_tick(p)
	_chains_tick(errands, p)
	_maps_tick(errands, p)
	_hunt_tick(errands, p)
	_forts_tick(errands, p)
	Wrongs.tick(errands, p)


# ---------------------------------------------------------------- quest chains (2026-12-16, developer: "implement quest chains", then "procedurally generated, like the buildings, according to the simulation")
## A person's chain is GROWN from their world (src/sim/chain_gen.gd + the words in data/chains.json): a relative on
## another island, their island's cargo ship taken by pirates (island news), a shortage there (market prices), a crew
## on their notices. Each step is a normal ask in player.asks (key "chain_<giver id>", "chain" = giver id), so terms,
## the time limit, failing, the journal, the markers and saving work as for any quest; player.chains holds each
## chain whole ({giver, giver_name, title, offer, steps, step, reward}), player.chains_done who you finished one for.

const Wrongs := preload("res://src/view/wrongs.gd")
const ChainGen := preload("res://src/sim/chain_gen.gd")
const STEP_KINDS := ["visit", "crew", "delivery", "return", "place"]
static var _words := {}


static func grammar() -> Dictionary:
	if _words.is_empty():
		_words = preload("res://src/sim/data.gd").load_json("res://data/chains.json").get("grammar", {})
	return _words


## What this person's world holds today (only what they could know: their family, their island's news and prices,
## the notices of their island and the ones near it).
static func chain_facts(errands: Node, npc: Node) -> Dictionary:
	var gen: Node = errands._gen()
	var home: String = npc.island
	var near: Array = errands._near_islands(npc, 3).map(func(i: Dictionary) -> String: return String(i.name))
	var crews := {}
	for isl: String in [home] + near:
		crews[isl] = gen.board_posters(isl).filter(func(c: Dictionary) -> bool: return c.has("id")).slice(0, 2).map(
			func(c: Dictionary) -> Dictionary: return {"id": int(c.id), "name": String(c.name).capitalize()})
	var f := {"giver": npc.real_name, "home": home, "near": near, "crews": crews}
	for rid: Variant in npc.family:  # a relative who lives on another island now (people migrate: Ledger.step)
		var kin: Node = errands._npc_by_id(str(rid))
		if kin and kin.island != home and kin.island != "" and not kin.dead:
			f.kin = {"name": kin.real_name, "rel": "sister" if String(kin._stats.get("model", "")).get_file().begins_with("Female") else "brother", "island": kin.island}
			var s: Dictionary = errands._short_elsewhere(npc)
			if s.get("island", "") == kin.island:
				f.short_there = s.good
			break
	var region: Dictionary = errands._region(npc)
	var now: float = errands.get_node("/root/World").clock.minutes
	for n: Dictionary in region.get("news", []):  # "The timber ship from X never came. Pirates, they say."
		if String(n.get("kind", "")).begins_with("lost_") and now - float(n.minutes) < 20.0 * 1440.0:
			var m := RegEx.create_from_string("from (.+) never came").search(String(n.text))
			if m and m.get_string(1) in near:
				f.lost = {"good": String(n.kind).trim_prefix("lost_"), "from": m.get_string(1)}
	var dear := {}
	for g: String in errands.goods:  # their island pays far over the odds for a good another island near sells cheap
		var here := Market.price(region, g) / maxf(float(errands.goods[g].base_price), 1.0)
		for isl: String in near:
			var there := Market.price(errands._region_named(isl), g) / maxf(float(errands.goods[g].base_price), 1.0)
			if here > 1.25 and there < here * 0.8 and (dear.is_empty() or here > float(dear.ratio)):
				dear = {"good": g, "cheap": isl, "ratio": here}
	if not dear.is_empty():
		f.short = {"good": dear.good, "cheap": dear.cheap}
	var land: Node = gen.get_node_or_null("Land")
	if land:
		_land_facts(f, land, gen, npc, now)
	return f


## What the land holds for this person's quests: a spot they know, pirates camped at one, where somebody of theirs was killed.
static func _land_facts(f: Dictionary, land: Node, gen: Node, npc: Node, now: float) -> void:
	var here := Vector2(npc.global_position.x, npc.global_position.z)
	var some: Array = land.known(npc).filter(func(g: Dictionary) -> bool:
		var d := here.distance_to(Vector2(g.pos.x, g.pos.z))
		return d > 90.0 and d < 900.0)
	if not some.is_empty():
		var g: Dictionary = some[posmod(hash([npc.id, "spot"]), some.size())]
		f.spot = {"place": land._the(str(g.name)), "x": g.pos.x, "z": g.pos.z, "dir": gen.WorldGen.compass(Vector2(g.pos.x, g.pos.z) - here).capitalize()}
	for e: Dictionary in land.told_of(npc):
		if e.event == "kill" and str(npc.id) in e.get("kin", []).map(func(k: Variant) -> String: return str(k)) and str(e.who) != "":
			var by: String = land.by(gen.island_index(npc.island), Vector3(e.x, 0, e.z), 70.0)
			f.dead = {"place": by if by != "" else "there", "who": e.who, "x": e.x, "z": e.z}
			if e.has("crew") and str(e.get("by", "")) != "" and not gen.order.CrewInfo(int(e.crew)).is_empty():
				f.dead.merge({"crew": str(e.by).capitalize(), "crew_id": int(e.crew)})
	var raids: Node = gen.get_node_or_null("OrderShips/Raids")
	if raids:
		for c: Dictionary in raids.camps(npc.island):
			f.camp = {"place": land._the(str(c.place)), "x": c.x, "z": c.z, "crew": str(c.crew).capitalize(), "crew_id": int(c.crew_id), "dir": gen.WorldGen.compass(Vector2(c.x, c.z) - here).capitalize()}


## The chain this person could give, grown from today's world, or {}. One person in three has one (by their id,
## no random draws); never one you're doing or did for them.
static func chain_for(errands: Node, npc: Node) -> Dictionary:
	var p: Node = errands._player()
	if p == null or npc.id in p.chains_done or p.chains.has(npc.id):
		return {}
	var made := Wrongs.chain(errands._gen(), npc)  # (what was done to them comes first)
	if made.is_empty() and posmod(hash([npc.id, "chain"]), 3) != 0:
		return {}
	if made.is_empty():
		made = ChainGen.make(chain_facts(errands, npc), hash([npc.id, "chain_seed"]), grammar())
	if made.is_empty():
		return {}
	made.reward = mini(int(made.reward), int(npc.coins * 0.5 + errands.Books.purse(errands._region(npc)) * errands.Books.SHARE))  # (nobody promises what isn't there)
	made.merge({"giver": npc.id, "giver_name": npc.real_name, "step": 0})
	return made


static func offer_chain(errands: Node, npc: Node, chain: Dictionary) -> void:
	errands._box().menu("%s:  %s" % [npc.display_name, _named(errands, chain.offer)] + "\n" + errands.tr("%s: a quest in %d parts. Reward: %d coins.") % [_named(errands, chain.title), chain.steps.size(), int(chain.reward)], [
		{"text": "I'll do it.", "confirm": errands.tr("Take the quest"), "item": Deal.box(errands, _named(errands, chain.title), 0, [[errands.tr("Parts"), str(chain.steps.size())], [errands.tr("Reward when done"), errands.tr("%d coins") % int(chain.reward)]]), "call": func() -> void:
			errands._box().close()
			start_chain(errands, chain)},
		{"text": "Not now.", "call": errands._box().close}], npc)


## Goods are named by their trade id in the grammar's {good}: show their names.
static func _named(errands: Node, text: String) -> String:
	for g: String in errands.goods:
		text = text.replace(g, String(errands.goods[g].name).to_lower())
	return text


static func start_chain(errands: Node, chain: Dictionary) -> void:
	var p: Node = errands._player()
	p.chains[chain.giver] = chain
	errands.get_node("/root/SaveGame").announce(errands.tr("New quest: %s") % _named(errands, chain.title), _named(errands, chain.steps[0].text))
	_make_step(errands, chain)


## The chain's current step as an ask.
static func _make_step(errands: Node, chain: Dictionary) -> void:
	var p: Node = errands._player()
	var step: Dictionary = chain.steps[int(chain.step)]
	var a := {"kind": step.kind, "chain": chain.giver, "giver_id": chain.giver, "giver_name": chain.giver_name, "state": "open",
		"title": _named(errands, chain.title), "text": _named(errands, step.text)}
	if step.has("days"):
		a.deadline = errands.get_node("/root/World").clock.minutes + float(step.days) * 1440.0
	match step.kind:
		"visit":
			a.island = step.island
		"place":
			a.merge({"x": step.x, "z": step.z, "place": step.place})
		"crew":
			a.crew = int(step.crew_id)
			a.target_name = step.crew
		"delivery":
			a.merge({"good": step.good, "units": 10, "to": step.to, "pay": 0})
		"return":
			a.target = chain.giver  # (the map and the HUD mark the giver; no other rule reads a "return" target)
			a.target_name = chain.giver_name
	p.asks["chain_" + chain.giver] = a


## Once a second (tick): a step done moves the chain on. visit = you're on the island; crew = beaten (on_crew_beaten);
## delivery = handed in (_deliver removed the ask); return = told (chain_done). A failed step drops the chain (_fail).
static func _chains_tick(errands: Node, p: Node3D) -> void:
	for giver: String in p.chains.keys():
		var a: Dictionary = p.asks.get("chain_" + giver, {})
		if a.is_empty():
			_next_step(errands, giver)
		elif a.kind == "visit" and _on_island(errands, p, a.island):
			_next_step(errands, giver)
		elif a.kind == "place" and Vector2(p.global_position.x - float(a.x), p.global_position.z - float(a.z)).length() < 12.0:
			_next_step(errands, giver)
		elif a.kind == "crew" and a.state == "done":
			_next_step(errands, giver)


static func _on_island(errands: Node, p: Node3D, island: String) -> bool:
	for isl: Dictionary in errands._gen().world.islands:
		if isl.name == island:
			return Vector2(p.global_position.x - isl.pos[0], p.global_position.z - isl.pos[1]).length() < float(isl.radius)
	return false


static func _next_step(errands: Node, giver: String) -> void:
	var p: Node = errands._player()
	var chain: Dictionary = p.chains[giver]
	var done: Dictionary = chain.steps[int(chain.step)]
	p.asks.erase("chain_" + giver)
	if done.has("after"):
		errands.get_node("/root/SaveGame").announce(_named(errands, chain.title), _named(errands, done.after))
	chain.step = int(chain.step) + 1
	if int(chain.step) >= chain.steps.size():
		p.chains.erase(giver)
		return
	_make_step(errands, chain)


## The last step: you tell the giver. The reward, their gratitude, and the chain is done.
static func chain_done(errands: Node, npc: Node) -> void:
	var p: Node = errands._player()
	var chain: Dictionary = p.chains.get(npc.id, {})
	if chain.is_empty():
		return
	p.asks.erase("chain_" + npc.id)
	p.chains.erase(npc.id)
	p.chains_done.append(npc.id)
	var own := int(minf(npc.coins * 0.5, float(chain.reward)))  # (they give what they can; the rest is their island's thanks)
	npc.coins -= float(own)
	var paid: int = own + errands.Books.take(errands._region(npc), float(int(chain.reward) - own))
	p.coins += paid
	npc.memory.remember("helped_me", "player", 25.0 if not str(chain.get("motive", "")).begins_with("wrong") else 45.0)
	p.gain_xp("favour")
	p.gain_xp("favour")
	errands._box().close()
	preload("res://src/view/ship_gifts.gd").thanks(p, npc)
	success(errands, errands.tr("Quest done: %s") % _named(errands, chain.title), errands.tr("%s thanks you. %d coins.") % [chain.giver_name, paid])
