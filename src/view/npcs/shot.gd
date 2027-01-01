extends RefCounted
## A shot of somebody who isn't you: one real ball (or the pellets of a blunderbuss) out of their own bag, along a real line that
## goes as wide as their hand is unsteady. Whoever stands in it is hit, a wall takes it and, if it is thin, lets what is left
## through: the same as yours (gunplay.gd). Static. Numbers: data/own_will.json "shot", data/combat.json npc.guns.

const Bag := preload("res://src/view/npcs/bag.gd")
const Combat := preload("res://src/sim/combat.gd")
const Reach := preload("res://src/view/reach.gd")
const Force := preload("res://src/view/force.gd")
const Attention := preload("res://src/view/people/attention.gd")
const Pastime := preload("res://src/view/pastime.gd")
const Sfx := preload("res://src/view/sfx.gd")
const BODY := 0.34
const SKULL := 0.17


## Pulls the trigger. What it hit: [person, ...] ([] = nobody).
static func fire(n: CharacterBody3D, target: Node3D) -> Array:
	if not Bag.use(n, "shot"):
		return []
	var gun: Dictionary = Combat.npc_gun(n.weapon)
	var item: Dictionary = n._item()
	var c: Dictionary = Bag.cfg().shot
	var me: Node3D = n._player()
	var from := n.global_position + Vector3.UP * 1.4
	var low: bool = target == me and me.stealth.crouched
	var at := target.global_position + Vector3.UP * (0.7 if low else 1.15)
	var wide: float = float(c.wide[Combat.rank_index(n.power)]) * (n.fighter.ease_for(target) if n.fighter else 1.0)
	var pellets := int(item.get("pellets", 1))
	Sfx.play(n, "pistol", 0.0, float(item.get("pitch", 1.0)))
	if n._rig:
		n._rig.once("rifle_fire" if item.get("long", false) else "pistol_fire", 0.5)
	if from.distance_squared_to(me.global_position) < 90.0 * 90.0:
		Attention.alarm(n.get_tree(), "shot", n.global_position, float(Pastime.data().notice.shot_reach), n)
	var hurt := {}  # person -> damage
	var end := at
	var reach := float(gun.range) * 1.2
	var about: Array = (n.get_tree().get_nodes_in_group("npc") + [me]).filter(func(o: Node3D) -> bool:  # (whoever a ball could meet: looked up once, not for every pellet)
		return o != n and o.get("dead") != true and o.visible and not (o.get("aboard") == true and not o.has_meta("on_deck")) and o.global_position.distance_squared_to(from) < (reach + 2.0) * (reach + 2.0))
	for k in pellets:
		var dir := (at - from).normalized()
		var off := deg_to_rad(wide * sqrt(randf()) + (2.2 * randf() if pellets > 1 else 0.0))
		dir = dir.rotated(Vector3.UP, off * cos(k * 2.4 + randf() * TAU)).rotated(dir.cross(Vector3.UP).normalized(), off * 0.6 * sin(k * 2.4 + randf() * TAU))
		var hit := meets(n, from, dir, reach, about)
		end = hit.at
		if hit.who:
			hurt[hit.who] = float(hurt.get(hit.who, 0.0)) + float(gun.damage) / pellets * (float(c.head_x) if hit.head else 1.0) * float(hit.left)
		if k < 3:
			me.shot_effect(from, end)
	for who: Node3D in hurt:
		if who == me:
			me.take_hit(int(round(hurt[who])), n.global_position, 3.0, n, true)
		else:
			who.take_hit(maxi(1, int(round(float(hurt[who]) * Combat.fight_factor(n.power, who.power)))), n.global_position, 3.0, str(n.name), true)
	return hurt.keys()


## What a ball on that line meets: {at, who (or null), head, left: the share of its force it still has}.
static func meets(n: CharacterBody3D, from: Vector3, dir: Vector3, far: float, about: Array) -> Dictionary:
	var left := 1.0
	var joules := clampf(float(Combat.npc_gun(n.weapon).damage) * 34.0, 120.0, 3200.0)
	var skip: Array = [n]
	for through in 2:
		var wall := Reach.first(n, from, from + dir * far, skip)
		var reach := far if wall.is_empty() else from.distance_to(wall.position)
		var who: Node3D = null
		var head := false
		var at := from + dir * reach
		for o: Node3D in about:
			if o.global_position.distance_squared_to(from) > (reach + 2.0) * (reach + 2.0):
				continue
			var low: bool = o.get("crouched") == true or o.get("stealth") != null and o.stealth.crouched
			var pts := Geometry3D.get_closest_points_between_segments(from, from + dir * (reach + 0.2), o.global_position + Vector3.UP * 0.2, o.global_position + Vector3.UP * (1.0 if low else 1.6))
			var d := from.distance_to(pts[0])
			if pts[0].distance_to(pts[1]) <= BODY and d < reach + 0.1:
				reach = d
				who = o
				at = pts[0]
				head = pts[1].y > o.global_position.y + (0.95 if low else 1.5) and pts[0].distance_to(pts[1]) <= SKULL
		if who or wall.is_empty():
			return {"at": at, "who": who, "head": head, "left": left}
		var v: Dictionary = Force.hit(wall.collider, wall.position, dir, joules * left, str(n.name), "ball", int(wall.shape))
		if float(v.through) < 200.0:
			return {"at": at, "who": null, "head": false, "left": 0.0}
		left *= 0.8 * float(v.through) / (joules * left)
		far -= reach
		from = wall.position + dir * 0.12
		skip = [n, wall.collider]
	return {"at": from, "who": null, "head": false, "left": 0.0}
