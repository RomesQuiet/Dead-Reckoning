extends Node
## What people near you do because THEY want to (law 6, ADR-023), node Generated/OwnWill: eat when they are hungry, pick up what lies
## about (honest ones bring you what you lost), put a hand in a purse, yours too. Once a second a few of those who are awake are asked,
## in turn; nobody else costs anything. What they then do: src/view/npcs/chore.gd. Numbers: data/own_will.json.

const Bag := preload("res://src/view/npcs/bag.gd")
const Chore := preload("res://src/view/npcs/chore.gd")
const Drops := preload("res://src/view/drops.gd")
const Traits := preload("res://src/sim/traits.gd")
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
	if _thief_wait <= 0.0:
		var from := purse(n, me)
		if from and Chore.start(n, "steal", from):
			_thief_wait = float(Bag.cfg().steal.gap_seconds)
			return "steal"
	return ""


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
