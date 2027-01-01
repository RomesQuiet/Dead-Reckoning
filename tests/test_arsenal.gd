extends "res://tests/test_base.gd"
## 2026-12-27, developer: "a much wider range of weapons, and enhance their quality and mechanics. And make stronger level people
## have more abilities. The guns for example, their aim doesn't make any sense."

const Arsenal := preload("res://src/sim/arsenal.gd")
const Combat := preload("res://src/sim/combat.gd")
const Weapons := preload("res://src/view/weapons.gd")
const Fighter := preload("res://src/view/npcs/fighter.gd")


func _foe(at: Vector3) -> Node3D:
	var n: Node3D = main.find_child("Brawler", true, false)
	n.set_physics_process(false)
	n.power = 1.0
	n.global_position = at
	n.health.heal_full()
	return n


func run() -> void:
	var errands: Node = root.get_node("Errands")
	var items: Dictionary = errands.items
	# what there is
	var plain: Array = items.items.keys().filter(func(i: String) -> bool: return items.items[i].kind in Arsenal.ARMS and not items.items[i].has("make"))
	check(plain.size() >= 23, "%d kinds of weapon: %s" % [plain.size(), ", ".join(plain)])
	var s: Dictionary = items.items["sabre"]
	var f: Dictionary = items.items["sabre+master"]
	check(f.damage > s.damage and f.swing < s.swing and f.units > s.units * 5 and items.items["musket+fine"].tight < items.items["musket"].tight and items.items["sabre+rusty"].damage < s.damage, "and each in makes: rusty, fine, master's (%s: %d against %d)" % [f.name, f.damage, s.damage])
	for i: String in plain:
		check(items.items[i].kind != "weapon" or Combat.cfg().weapons.has(items.items[i].family), "%s has its family" % i)
	var a := Arsenal.on_offer(items, "t1", 3, 2000.0)
	var b := Arsenal.on_offer(items, "t2", 3, 2000.0)
	check(a != b and "shot" in a and "knife" in a and a.size() <= 18, "traders lay out different things (%d and %d)" % [a.size(), b.size()])
	# how they shoot: the ring tells the truth
	await remove_npcs(["Brawler"])
	await wait(20)
	player.bag = {"pistol": 1, "blunderbuss": 1, "musket": 1, "double_pistol": 1, "throwing_knife": 3, "grenade": 2, "shot": 40}
	player.select_weapon("musket")
	await wait(3)
	var g: RefCounted = player.gunplay
	g.steady = 0.0
	g.kick = 0.0
	var hip: float = g.spread()
	g.steady = 1.0
	check(hip > g.spread() * 5.0, "steady aim closes the ring (%.2f to %.2f degrees)" % [hip, g.spread()])
	var from: Vector3 = player.global_position + Vector3(0, 1.4, 0)
	var foe := _foe(player.global_position + Vector3(0, 0, -20))
	await wait(2)
	var at_chest: Vector3 = (foe.global_position + Vector3.UP * 1.1 - from).normalized()
	check(g.meets(from, at_chest, 60.0).npc == foe and not g.meets(from, at_chest, 60.0).head, "a ball at the chest hits the body")
	var at_head: Vector3 = (foe.global_position + Vector3.UP * player.HEAD_HEIGHT - from).normalized()
	check(g.meets(from, at_head, 60.0).head, "a ball at the head hits the head")
	var over: Vector3 = (foe.global_position + Vector3.UP * 2.4 - from).normalized()
	var beside: Vector3 = (foe.global_position + Vector3(0.7, 1.1, 0) - from).normalized()
	check(g.meets(from, over, 60.0).npc == null and g.meets(from, beside, 60.0).npc == null, "over the head or past the shoulder is a miss (both used to hit)")
	check(g.meets(from, at_chest, 15.0).npc == null, "short of them it ends in the air")
	# a real shot: two barrels
	player.select_weapon("double_pistol")
	var shots: int = player.bag.shot
	player.reload_left = 0.0
	g.shoot()
	check(player.reload_left < 0.5 and player.bag.shot == shots - 1, "two barrels: the second shot is ready at once")
	player.reload_left = 0.0
	g.shoot()
	check(player.reload_left > 2.0, "...then it wants loading")
	check(g.kick > 1.0, "a shot throws the ring open")
	# thrown: a knife and a grenade
	for id: String in ["throwing_knife", "grenade"]:
		foe = _foe(player.global_position + Vector3(0, 0, -7))
		revive(foe, foe.global_position)
		foe.set_physics_process(false)
		foe.health.heal_full()
		player.select_weapon(id)
		await wait(2)
		var thing: Node3D = load("res://src/view/player/thrown.gd").new()
		main.add_child(thing)
		thing.fly(player, id, items.items[id], from, foe.global_position + Vector3.UP * (1.1 if id == "throwing_knife" else 0.1))
		var had: int = foe.health.current
		await wait(170 if id == "grenade" else 50)
		check(foe.health.current < had, "%s: %d health gone" % [items.items[id].name, had - foe.health.current])
	var count: int = player.bag.throwing_knife
	player.select_weapon("throwing_knife")
	player.reload_left = 0.0
	g.throw()
	check(player.bag.throwing_knife == count - 1, "one fewer in the bag")
	# the strong know more
	var known: Array = [1.0, 3.0, 12.0, 50.0, 200.0, 800.0].map(func(p: float) -> int: return Combat.moves_of(Combat.rank_index(p), "hacker", "x").size())
	check(known == [0, 0, 1, 2, 3, 4], "techniques known, from an ordinary hand to a legend: %s" % str(known))
	check(Arsenal.make_for(5, "k1").length() + Arsenal.make_for(5, "k2").length() + Arsenal.make_for(5, "k3").length() > 0, "and better steel")
	# ...and use them: each one begins with a warning, and does what it says
	foe = _foe(player.global_position + Vector3(0, 0, -2.0))
	revive(foe, foe.global_position)
	foe.set_physics_process(false)
	foe.global_position = player.global_position + Vector3(0, 0.05, -2.0)
	foe.weapon = "sabre"
	foe.power = 100.0
	var fi: RefCounted = foe._fighter()
	fi.pick()
	player.god = false
	for id: String in ["whirl", "quake", "lunge", "dust"]:
		player.knocked_down_left = 0.0
		player.stunned_left = 0.0
		player.health.heal_full()
		player.health.invulnerable = false
		player.velocity = Vector3.ZERO
		await wait(45)
		fi.moves = [id]
		fi.move_wait = 0.0
		foe._cooldown_left = 0.0
		foe._windup_left = 0.0
		foe.sparring = false
		Fighter._on.clear()
		foe.global_position = player.global_position + Vector3(0, 0.05, -4.5 if id == "lunge" else -2.0)
		var to: Vector3 = player.global_position - foe.global_position
		to.y = 0.0
		var began: bool = fi._technique(player, to.length(), to.normalized())
		check(began and foe._windup_left >= 0.5 and foe._attack_kind == id, "%s: %.2f s of warning" % [id, foe._windup_left])
		var life: int = player.health.current
		foe._windup_left = 0.0
		foe._finish_attack()
		if id == "lunge":
			for k in 40:
				foe.global_position += fi._dashing(player, 1.0 / 60.0) / 60.0
				if fi._dash_left <= 0.0:
					break
		check(player.stunned_left > 0.5 if id == "dust" else player.health.current < life, "...and it lands (%d of %d)" % [player.health.current, life])
	fi.moves = ["wind"]
	fi.move_wait = 0.0
	foe.health.current = int(foe.health.maximum * 0.3)
	foe._cooldown_left = 0.0
	var low: int = foe.health.current
	foe._parries_used = 1
	foe._guard_used = 20.0
	fi._technique(player, 2.0, Vector3.FORWARD)
	check(foe.health.current == low and foe._parries_used == 0 and foe._guard_used == 0.0, "second wind: a breath, parries and guard back, but no wound closes in a fight (law 11)")
	foe.power = 200.0  # a master: "extreme power"
	fi._winded = false
	fi.move_wait = 0.0
	foe._cooldown_left = 0.0
	fi._technique(player, 2.0, Vector3.FORWARD)
	check(foe.health.current > low, "a master's second wind: up to %d again" % foe.health.current)
	fi.move_wait = 0.0
	foe.health.current = low
	fi._technique(player, 2.0, Vector3.FORWARD)
	check(foe.health.current == low, "...once")
