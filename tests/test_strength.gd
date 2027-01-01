extends SceneTree
## Law 5 on paper: what each force does to each material (src/sim/strength.gd). Pure.

const S := preload("res://src/sim/strength.gd")
var _bad := false


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	_bad = _bad or not ok


## How many blows until it is in pieces.
func blows(matter: String, how: Array, bulk: float, limit := 0.0) -> int:
	var hurt := 0.0
	for k in range(1, 400):
		var v := S.verdict(matter, how[1], how[0], bulk, 0.05, hurt, limit)
		hurt = v.hurt
		if v.state == "broken":
			return k
	return 400


func _init() -> void:
	const BARREL := 0.03
	check(blows("wood", S.blow("axe"), BARREL) <= 2, "an axe breaks a barrel in a blow or two (%d)" % blows("wood", S.blow("axe"), BARREL))
	check(blows("wood", S.blow("cutlass"), BARREL) in range(4, 12), "a cutlass needs a handful (%d)" % blows("wood", S.blow("cutlass"), BARREL))
	check(blows("wood", S.blow("fists"), BARREL) > blows("wood", S.blow("cutlass"), BARREL), "fists take longer")
	check(S.verdict("stone", "blade", S.blow("cutlass")[0], 16.0, 1.0).state == "nothing", "a cutlass does nothing at all to a town wall")
	check(S.verdict("iron", "axe", S.blow("axe", 1.0, true)[0], 0.1, 0.1).state == "nothing", "nor an axe to an anvil")
	var door := S.verdict("wood", "ball", 3000.0, 0.23, 0.06, 0.0, 2500.0)
	check(door.state == "holed" and door.through > 1000.0, "a musket ball goes through a door and on (%s)" % str(door))
	check(S.verdict("wood", "ball", 600.0, 0.23, 0.06, 0.0, 2500.0).state == "marked", "a pistol ball stays in it")
	check(S.verdict("stone", "ball", 3000.0, 16.0, 1.0).through == 0.0, "no gun shoots through a town wall")
	var fort := 30 * S.SHOT_J
	check(S.verdict("wood", "cannon", fort, BARREL, 0.05).state == "broken", "a round shot smashes a barrel")
	var need := 0
	var hurt := 0.0
	while need < 100:
		need += 1
		var v := S.verdict("stone", "cannon", fort, 16.0, 1.0, hurt)
		hurt = v.hurt
		if v.state == "broken":
			break
	check(need in range(5, 16), "a town wall is breached by some ten round shots (%d)" % need)
	check(S.verdict("stone", "cannon", fort, 10.0, 0.3).through > 0.0, "through the 30 cm wall of a house a ball goes in")
	check(S.verdict("wood", "blast", S.GRENADE_J * 0.02, BARREL, 0.05).state == "broken", "a grenade beside a crate leaves splinters")
	check(S.blow("fists", 600.0)[0] > S.blow("fists", 100.0)[0] * 4.0 and S.blow("fists", 100.0)[0] < 1000.0, "only a legend's fist breaks what no arm could")
	check(S.salvage(S.units("wood", 0.03)) <= S.units("wood", 0.03) and S.salvage(20) == 12, "pieces are never worth more than the thing was")
	check(S.ram(6.0, 20.0, 40.0) < S.ram(6.0, 20.0) and S.ram(2.0, 20.0) < S.ram(4.0, 20.0) / 3.0, "ramming: a quay gives no way, and speed counts twice")
	check(S.verdict("stone", "fire", 1.0e6, 1.0, 0.3).state == "nothing" and S.verdict("wood", "fire", S.fire(1.0, 60.0), BARREL, 0.05).state == "broken", "fire eats wood, not stone")
	print("RESULT: " + ("FAIL" if _bad else "PASS"))
	quit(1 if _bad else 0)
