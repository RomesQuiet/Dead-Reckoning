extends "res://tests/test_base.gd"
## 2026-12-28 (developer: "the splashes and particles on the hull should follow real physics, they are spitted to the front"): the bow
## pushes water aside, it doesn't throw it ahead of the ship (src/view/spray.gd); and the skipper has both hands on the wheel.

const Spray := preload("res://src/view/spray.gd")
const ShipModel := preload("res://src/view/ship_model.gd")


func run() -> void:
	for kind: String in ["boat", "sloop", "frigate"]:
		var share: float = ShipModel.CLASSES[kind].beam
		for speed: float in [4.0, 9.0]:
			var worst := 0.0
			var least := 99.0
			for k in 12:
				var d := Spray.bow_drop(0.01 + k * 0.025, share, speed, 0.0)
				worst = maxf(worst, d.z / speed)
				least = minf(least, d.x - d.z)
				check(d.y > 0.0 and d.length() < speed * 1.3 + 0.5, "") if d.y <= 0.0 or d.length() >= speed * 1.3 + 0.5 else null
			check(worst < 0.42 and least >= 0.0, "%s at %d m/s: thrown aside more than ahead, and never as fast as she comes (ahead %.2f of her speed)" % [kind, speed, worst])
	var still := Spray.bow_drop(0.05, 0.3, 0.0, 3.0)
	check(still.x > 1.0 and still.y > 1.0 and absf(still.z) < 0.01, "a bow that only comes down throws water up and out, not ahead")
	await wait(20)
	var size := Spray.measure(boat)
	check(absf(size.x - 7.0) < 0.3 and absf(size.y - 7.0 * 0.37) < 0.2, "her true size: %.1f m by %.1f (the drops began ahead of the bow)" % [size.x, size.y])
	# hands on the wheel
	player.global_position = boat.global_position + Vector3(0, 1.0, 0)
	player._toggle_boat(boat)
	await wait(90)
	if player._rig:
		var hands: Array = boat.wheel_hands()
		var l: Vector3 = player._rig.body.BoneAt("hand_l")
		var r: Vector3 = player._rig.body.BoneAt("hand_r")
		check(l.distance_to(hands[0]) < 0.14 and r.distance_to(hands[1]) < 0.14, "both hands on the wheel (%.2f and %.2f m off it)" % [l.distance_to(hands[0]), r.distance_to(hands[1])])
		player.leave_helm()
		await wait(60)
		check(player._rig.body.BoneAt("hand_l").distance_to(boat.wheel_hands()[0]) > 0.2, "and off it again")
