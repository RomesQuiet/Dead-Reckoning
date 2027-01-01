extends RefCounted
## E on somebody who can't lift a hand against you (law 11): the dead, the bound, and those who have given in. Searched by hand, a
## knee on the ground; nothing jumps into your purse by itself. Static; errands.gd asks near() / menu() / prompt().

const Deal := preload("res://src/view/deal.gd")
const Trade := preload("res://src/sim/trade.gd")
const Mortal := preload("res://src/view/npcs/mortal.gd")
const Mercy := preload("res://src/sim/mercy.gd")
const Reach := preload("res://src/view/reach.gd")
const REACH := 2.2


static func _E(p: Node) -> Node:
	return p.get_node("/root/Errands")


## Whoever of them is nearest to your hands, or null. On a deck: only who lies on it.
static func near(p: Node3D) -> Node3D:
	if p._boat != null and p.at_helm or p.stealth.carrying != null:
		return null
	var best: Node3D = null
	var far := REACH
	for n: Node3D in p.get_tree().get_nodes_in_group("npc"):
		if not n.out_of_it() or n.gone or n.aboard or n.has_meta("borne") or n.has_meta("led") or p._boat != null and not n.has_meta("on_ship"):
			continue
		var d := n.global_position.distance_to(p.global_position)
		if d < far and (n.has_meta("stowed") or n.has_meta("on_ship") or Reach.hand(p, p.global_position, n.global_position, [p._boat])):
			far = d
			best = n
	return best


static func how(npc: Node) -> String:
	if npc.dead:
		return npc.tr("%s is dead.") % npc.display_name
	if npc.bound:
		return npc.tr("%s is tied up.") % npc.display_name
	return npc.tr("%s has given in.") % npc.display_name


static func _box(p: Node) -> Node:
	return p.get_tree().get_first_node_in_group("dialogue_box")


static func _does(p: Node3D, clip := "fixing_kneeling", seconds := 1.2) -> void:
	_box(p).close()
	if p._rig:
		p._rig.once(clip, seconds)


static func menu(p: Node3D, npc: Node3D) -> void:
	var e := _E(p)
	var list: Array = []
	var mate: bool = npc.id in p.crew
	if npc.given_up and mate:
		list.append({"text": p.tr("On your feet. It's over."), "call": func() -> void: _box(p).close(); npc.Mortal.stand(npc)})
	elif npc.given_up:
		list.append({"text": p.tr("Go. And don't let me see you again."), "call": func() -> void: _box(p).close(); Mortal.let_go(npc)})
		if not npc.has_meta("purse_taken"):
			list.append({"text": p.tr("Your purse. All of it."), "call": rob.bind(p, npc)})
		if _wanted(p, npc):
			list.append({"text": p.tr("On your feet. The Marines will want you."), "call": func() -> void: _box(p).close(); Mortal.lead(npc, p)})
		list.append({"text": p.tr("Tie them up."), "call": func() -> void:
			_does(p)
			Mortal.bind(npc, "player")})
	else:
		if npc.coins >= 1.0 or not npc.bag.is_empty() or e.items.items.has(npc.weapon) or npc.dead and not npc.has_meta("searched"):
			list.append({"text": p.tr("Search them."), "call": search.bind(p, npc)})
		if npc.bound:
			list.append({"text": p.tr("Cut them loose."), "call": func() -> void:
				_does(p)
				Mortal.loosen(npc, p)})
		if npc.has_meta("on_ship") and p._boat != null:
			if npc.dead:
				list.append({"text": p.tr("Give them to the sea."), "call": func() -> void:
					_does(p, "pick_up", 1.0)
					e.bodies.over_the_side(npc, p._boat, p)})
		else:
			list.append({"text": p.tr("Carry them off."), "call": func() -> void:
				_box(p).close()
				p.stealth.pick_up(npc)})
		if npc.role == "soldier" and npc.faction == "navy" and not npc.has_meta("stripped") and not p.stealth.tricks.uniform:
			list.append({"text": p.tr("Put on their uniform."), "call": func() -> void:
				_does(p)
				p.stealth.tricks.take_uniform(npc)})
	if not npc.dead and int(p.bag.get("bandage", 0)) > 0 and npc.health.current < npc.health.maximum:
		list.append({"text": p.tr("Bind their wounds. (a bandage)"), "call": func() -> void:
			_does(p, "fixing_kneeling", 1.8)
			Trade.take(p.bag, "bandage")
			Mortal.bandage(npc, int(e.items.items.bandage.heal))
			npc.memory.remember("bound_my_wounds", "player", 18.0)})
	if not npc.dead and not mate:
		list.append({"text": p.tr("Kill them."), "call": finish.bind(p, npc)})
	list.append({"text": p.tr("Leave them."), "call": func() -> void: _box(p).close()})
	_box(p).menu(how(npc), list)


## Would the Marines have them, and pay?
static func _wanted(p: Node3D, npc: Node3D) -> bool:
	return npc.role == "pirate" or npc.has_meta("pirate_of") or npc.has_meta("outlaw")


## Through their pockets: the coins, and what they fought with.
static func search(p: Node3D, npc: Node3D) -> void:
	var e := _E(p)
	_does(p)
	npc.set_meta("searched", true)
	preload("res://src/view/chests.gd").pocket(npc)
	var got := int(npc.coins)
	npc.coins -= float(got)
	p.coins += got
	var found: Array = []
	if got > 0:
		found.append(p.tr("%d coins") % got)
	if npc.weapon != "" and e.items.items.has(npc.weapon):
		found.append(p.tr(e.items.items[npc.weapon].name).to_lower())
		p.bag[npc.weapon] = int(p.bag.get(npc.weapon, 0)) + 1
		npc.weapon = ""
	found.append_array(npc.Bag.empty_into(npc, p.bag))
	p.get_node("/root/SaveGame").say(p.tr("You found: %s.") % ", ".join(found) if not found.is_empty() else p.tr("Nothing on them."))
	_wrong(p, npc, got)


## Somebody on their knees gives you what they have. They will not forget it, and nor will who sees it.
static func rob(p: Node3D, npc: Node3D) -> void:
	_box(p).close()
	npc.set_meta("purse_taken", true)
	preload("res://src/view/chests.gd").pocket(npc)
	var got := int(npc.coins)
	npc.coins -= float(got)
	p.coins += got
	if got > 0 and npc.role != "pirate":
		npc.memory.remember("robbed_me", "player", -18.0)
	p.get_node("/root/SaveGame").say(p.tr("They hand you %d coins.") % got if got > 0 else p.tr("Nothing on them."))
	_wrong(p, npc, got)


static func _wrong(p: Node3D, npc: Node3D, coins: int) -> void:
	p.stealth.hands_left = 1.5
	p.stealth.wrong = "hands"
	if npc.role == "pirate" or npc.has_meta("deckhand") or coins <= 0 or not p.get_node("/root/Naval").fight.is_empty():
		return
	var seen: Array = p.stealth.watchers().filter(func(n: Node3D) -> bool: return n != npc)
	for n: Node3D in seen:
		if not n.memory.has("saw_crime"):
			n.memory.remember("saw_crime", "player", -15.0)
	var law: String = _E(p).law_of(npc.island)
	if not seen.is_empty() and law != "":
		p.change_reputation(law, -5.0)


## Asked, and done: never a stray blow.
static func finish(p: Node3D, npc: Node3D) -> void:
	_does(p, "Sword_Attack" if p.held().get("kind") == "weapon" else "Unarmed_Melee_Attack_Kick", 0.5)
	npc.kill("player")
