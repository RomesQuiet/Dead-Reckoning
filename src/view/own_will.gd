extends Node
## What people near you do because THEY want to (law 6, ADR-023), node Generated/OwnWill: eat when they are hungry, pick up what lies
## about (honest ones bring you what you lost), put a hand in a purse, yours too. Once a second a few of those who are awake are asked,
## in turn; nobody else costs anything. What they then do: src/view/npcs/chore.gd. Numbers: data/own_will.json.

const Bag := preload("res://src/view/npcs/bag.gd")
const Chore := preload("res://src/view/npcs/chore.gd")
const Drops := preload("res://src/view/drops.gd")
const Traits := preload("res://src/sim/traits.gd")
const Talk := preload("res://src/view/talk.gd")
const Progression := preload("res://src/sim/progression.gd")

var _wait := 0.0
var _turn := 0
var _thief_wait := 20.0
var _robbed_you := -1  ## the day somebody last had a hand in YOUR purse: once a day is enough


func _me() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _process(delta: float) -> void:
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0:
		return
	_wait = 1.0
	_thief_wait -= 1.0
	var me := _me()
	if me == null or me.get("dropped") == null:
		return
	var c: Dictionary = Bag.cfg().look
	var all := awake(me)
	for k in mini(int(c.each), all.size()):
		_turn += 1
		ask(all[_turn % all.size()], me)


## Everybody on their feet near you (the list character.gd keeps of who is awake).
func awake(me: Node3D) -> Array:
	var out: Array = []
	var near := float(Bag.cfg().look.near)
	var Character: GDScript = load("res://src/view/npcs/character.gd")
	for cell: Vector2i in Character._crowd:
		for n: Variant in Character._crowd[cell]:
			if is_instance_valid(n) and n.is_inside_tree() and n.global_position.distance_squared_to(me.global_position) < near * near:
				out.append(n)
	return out


## May they think of themselves now?
static func at_leisure(n: Node3D) -> bool:
	return n.is_physics_processing() and not n.out_of_it() and n.chore.is_empty() and n.hidden == null and n.action == "idle" and n.doing != "sleep" and not n.sparring and not n.following and not n.aboard and n.fetching == null \
		and not n.has_meta("on_ship") and not n.has_meta("marching") and not n.has_meta("transit") and not n.has_meta("leads") and not n.has_meta("led") and not n.has_meta("carries") and not n.has_meta("errand") and not n.has_meta("order_at") and not n.swimming


## One of them looks about. What they set out to do ("" = nothing).
func ask(n: Node3D, me: Node3D) -> String:
	if not at_leisure(n):
		return ""
	if n.needs.hunger > float(Bag.cfg().eat.hungry):
		Bag.open(n)
		if Bag.food(n) != "" and Chore.start(n, "eat"):
			return "eat"
	if n.has_meta("outing") and get_meta_or(n, "outing", {}).get("stay", false):
		return ""
	var thing := finds(n, me)
	if not thing.is_empty() and Chore.start(n, "pick", Drops.node_of(int(thing.no))):
		if thing.brings:
			n.set_meta("brings", int(thing.no))
		return "pick"
	if _dives(n):
		return "dive"
	if joins(n, me):
		return "join"
	if _thief_wait <= 0.0:
		var from := purse(n, me)
		if from and Chore.start(n, "steal", from):
			_thief_wait = float(Bag.cfg().steal.gap_seconds)
			return "steal"
	return ""


# ---------------------------------------------------------------- down to a wreck

## An islander by the sea, a wreck in reach of a good breath, and daylight: somebody with little to lose goes down to her.
func _dives(n: Node3D) -> bool:
	var wrecks: Node = get_parent().get_node_or_null("Wrecks")
	var day: int = get_node("/root/World").clock.day()
	if wrecks == null or wrecks.list.is_empty() or int(get_meta_or(n, "dove_day", -1)) == day or n.role in ["soldier", "trader", "mentor", "navigator"] or Traits.of(n.traits, "bravery") < 0.55 or n.coins > 500.0 and n.role != "fisher":
		return false
	var hour: float = get_node("/root/World").clock.hour()
	if hour < 8.0 or hour > 18.0:
		return false
	var c: Dictionary = Bag.cfg().dive
	for w: Dictionary in wrecks.list:
		if Vector2(n.global_position.x - w.x, n.global_position.z - w.z).length() < float(c.near):
			var deep: float = wrecks.floor_under(self, w.x, w.z)
			if deep > 2.2 and deep < float(c.deep):
				n.set_meta("dove_day", day)
				return Chore.start(n, "dive", Vector3(w.x, -0.4, w.z), {"floor": -0.4 - deep, "wide": float(w.long) * 0.22 + 1.6})  # (down beside her, not through her planks)
	return false


# ---------------------------------------------------------------- whom they serve

var _joined := {}  ## island -> the day somebody there last made up their mind


## Somebody has had enough of their life: to the Marines at their post, or to a crew that lies here. Once a day on an island at most.
func joins(n: Node3D, me: Node3D) -> bool:
	var gen: Node = get_parent()
	var day: int = get_node("/root/World").clock.day()
	if gen.get("order") == null or int(n.get_meta("row", -1)) < 0 or n.faction != "" or n.role in ["soldier", "pirate", "trader", "mentor", "navigator"] or int(_joined.get(n.island, -1)) == day or gen.pinned(n.id) or n.met() or n.id in me.crew or not n.family.is_empty() and Traits.of(n.traits, "loyalty") > 0.5:
		return false
	var c: Dictionary = Bag.cfg().join
	var at: Node3D = null
	var with := {}
	if Traits.of(n.traits, "bravery") + Traits.of(n.traits, "honesty") > float(c.marine):
		for o: Node3D in get_tree().get_nodes_in_group("npc"):
			if o.has_meta("unit") and not o.out_of_it() and o.global_position.distance_to(n.global_position) < float(c.near):
				at = o
				with = {"marine": true, "id": int(o.get_meta("unit"))}
	elif Traits.of(n.traits, "greed") + Traits.of(n.traits, "aggression") > float(c.pirate) and Traits.of(n.traits, "honesty") < 0.5:
		var raids: Node = gen.get_node_or_null("OrderShips/Raids")
		for key: String in raids.parties if raids else {}:
			var p: Dictionary = raids.parties[key]
			var up: Array = raids._up(p.bodies)
			if p.task in ["supply", "revel", "camp"] and not p.has("leaving") and p.get("crew", -1) >= 0 and not up.is_empty() and up[0].global_position.distance_to(n.global_position) < float(c.near):
				at = up[0]
				with = {"marine": false, "id": int(p.crew), "party": key}
	if at == null:
		return false
	_joined[n.island] = day
	n.say_line(Talk.line(n, "joins_marines" if with.marine else "joins_crew"), 4.0, false)
	if not Chore.start(n, "join", at):
		return false
	n.set_meta("joins", with)
	return true


## They stand before the officer (or the crew's fire) and it is done: one fewer on the island, one more with them, the same person.
func signs_on(n: Node3D) -> void:
	var with: Dictionary = n.get_meta("joins", {})
	n.remove_meta("joins")
	var gen: Node = get_parent()
	if with.is_empty() or not gen.order.Recruit(with.marine, int(with.id)):
		return
	var row := int(n.get_meta("row", -1))
	var home: Dictionary = gen.region_of(n)
	n.Bag.close(n)
	var purse_: float = n.coins  # (stays on them, not in the row)
	n.coins = 0.0
	gen.population.Unbind(row, n.save_state())
	n.coins = purse_
	gen.population.Die(row)  # (that row of the crowd is nobody's any more; they themselves stand here)
	gen._bg.erase(row)
	gen._people.erase(n)
	n.remove_meta("row")
	if not home.is_empty():
		gen.Books.people(home, int(home.population) - 1)
	n.home_island = n.island
	n.island = ""
	n.set_meta("purse_of", "navy" if with.marine else int(with.id))  # (their coins are theirs; whoever they leave with has them in its books)
	n._stats.stroll = true
	if with.marine:
		n.role = "soldier"
		n.faction = "navy"
		n._stats.faction = "navy"
		n._stats.faction_label = "Marine soldier"
		n._stats.cloth = "#dfe6f5"
		n.set_meta("soldier_of", int(with.id))
		for key: String in gen.get_node("OrderShips")._squads:
			var men: Array = gen.get_node("OrderShips")._squads[key]
			if not men.is_empty() and is_instance_valid(men[0]) and int(men[0].get_meta("unit", -1)) == int(with.id):
				men.append(n)
				break
	else:
		n.role = "pirate"
		n.set_meta("pirate_of", int(with.id))
		var raids: Node = gen.get_node("OrderShips/Raids")
		if raids.parties.has(with.party):
			raids.parties[with.party].bodies.append(n)
	n._stats.role = n.role
	n.set_meta("new_coat", true)  # (they change into it when nobody looks: character._think_)
	n._update_label()


static func get_meta_or(n: Node, key: String, other: Variant) -> Variant:
	return n.get_meta(key) if n.has_meta(key) else other


## Something on the ground they see, and would take: {no, brings} or {}.
func finds(n: Node3D, me: Node3D) -> Dictionary:
	var c: Dictionary = Bag.cfg().look
	var greed := Traits.of(n.traits, "greed")
	var honest := Traits.of(n.traits, "honesty")
	for d: Dictionary in me.dropped:
		var at := Vector3(d.x, d.y, d.z)
		if at.distance_to(n.global_position) > float(c.sees) or Drops.node_of(int(d.no)) == null or at.distance_to(me.global_position) < 3.5:
			continue
		var it: Dictionary = Bag.items(n).items.get(d.id, {})
		if it.is_empty() or it.get("kind", "") == "parcel":
			continue
		var theirs: bool = d.get("by", "") == n.id
		var yours: bool = d.get("by", "") == "player"
		var wants: bool = theirs or greed >= float(c.pockets) or it.kind == "food" and n.needs.hunger > 0.4 or it.kind == "weapon" and n.weapon == "" and n.born_weapon != ""
		var brings: bool = yours and honest >= float(c.brings) and at.distance_to(me.global_position) < 45.0
		if (wants or brings) and n.sees(at):
			return {"no": int(d.no), "brings": brings}
	return {}


## Whose purse this one goes for (null = they are honest, or well off, or somebody of the law stands by).
func purse(n: Node3D, me: Node3D) -> Node3D:
	var c: Dictionary = Bag.cfg().steal
	var day: int = get_node("/root/World").clock.day()
	if Traits.of(n.traits, "honesty") > float(c.honesty) or n.role in ["soldier", "trader", "mentor", "navigator"] or int(get_meta_or(n, "stole_day", -1)) == day \
			or n.coins > float(c.poor) and Traits.of(n.traits, "greed") < float(c.greedy) or randf() > float(c.chance):
		return null
	for o: Node3D in get_tree().get_nodes_in_group("npc"):
		if o.role == "soldier" and not o.out_of_it() and o.global_position.distance_squared_to(n.global_position) < 400.0:
			return null
	if me._boat == null and not me.is_busy() and me.coins >= 60 and _robbed_you != day and Progression.level_for(me.xp) >= int(c.from_level) and me.guide.get("over", false) \
			and me.global_position.distance_to(n.global_position) < float(c.reach) and Vector2(me.velocity.x, me.velocity.z).length() < 2.5 and not n.memory.has("became_friends") and randf() < 0.5:
		_robbed_you = day
		return me
	var best: Node3D = null
	for o: Node3D in awake(me).filter(func(x: Node3D) -> bool: return x.global_position.distance_to(n.global_position) < float(c.reach)):
		if o != n and not o.out_of_it() and o.coins >= 60.0 and not o.id in n.family and not o.role in ["soldier", "pirate"] and (o.pastime.kind == "chat" or o.pastime.at_work or o.pastime.seated or o.pastime.kind != "") and (best == null or o.coins > best.coins):
			best = o
	return best
