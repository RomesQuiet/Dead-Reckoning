extends "res://tests/probe_look.gd"
## Hair and clothes close up, in few frames: quick enough to be drawn by the processor alone (docs/reports/2026-12-29_hair_and_clothes.md).
## Godot --path . --script tests/probe_wear.gd -- /abs/prefix <shot,shot>    (run it hidden: tests/hidden.ps1)
## Shots: head:<name>:<turn> one head near; heads:m or heads:f every hairstyle; beards; body:<role>:<f|m>:<turn>; row six people.

var frames := int(OS.get_environment("FRAMES")) if OS.has_environment("FRAMES") else 5


func snap(name: String, from: Vector3, to: Vector3, fov: float) -> void:
	var t := Time.get_ticks_msec()
	await shot(name, from, to, fov, frames)
	print("shot took ", Time.get_ticks_msec() - t, " ms")


func still(look: Dictionary, at: Vector3, turn: float) -> Rig:
	var n := Node3D.new()
	stage.add_child(n)
	n.position = at
	n.rotation.y = turn
	var r: Rig = Rig.attach(n, look)
	r.body.TurnOnSpot(false)
	r.body.Finish()
	r.body.Snap(turn)
	return r


## A head with this hair, no hat, no strange features.
func headed(style: String, female: bool, tone: String, i: int) -> Dictionary:
	var look := Looks.person("Hair %d" % (3 if female else 1), {"female": female, "culture": "northern", "role": "fisher"})
	look.shape.wears = look.shape.wears.filter(func(w: Dictionary) -> bool: return not w.piece in Looks.PLACES.hat and w.piece != "kerchief")
	look.shape.hair = style if style in Looks.HAIRS else "short02"
	look.shape.beard = style if style in Looks.BEARDS else ""
	look.shape.queue = style == "short04" and not female
	look.skin.w = 0.92
	look.skin.z = 0.85 if look.shape.beard != "" else 0.2
	look.hair_tone = Color(tone, 0.0)
	look.shape.sliders = {"african": 0.8} if style == "afro01" else {}
	if style == "afro01":
		look.skin.x = 12.0 if female else 3.0
	look.tall = 1.0
	return look


func _go(want: String) -> void:
	var t0 := Time.get_ticks_msec()
	if OS.has_environment("CLOCK"):
		print("start ", t0)
	for s in want.split(","):
		light()
		var p := s.split(":")
		var tones := ["#6a4a2c", "#2a1e16", "#9d7f55", "#1c1512", "#7a4526"]
		if p[0] == "heads" or p[0] == "beards":
			var female := p.size() > 1 and p[1] == "f"
			var list: Array = Looks.BEARDS.slice(1) if p[0] == "beards" else Looks.HAIRS.slice(1)
			for i in list.size():
				for k in 3:
					still(headed(list[i], female, tones[i % 5], i), Vector3((i - (list.size() - 1) / 2.0) * 0.40, k * 0.46 - 0.46, (k - 1) * 0.7), [0.45, 1.6, 2.9][k])
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = 1.36  # (three rows: the lower ones stand in front)
			var high: float = 1.50 if female else 1.63
			await snap(p[0] + (p[1] if p.size() > 1 else ""), Vector3(0, high, -6), Vector3(0, high, 0), 20)
		elif p[0] == "head":  # head:long01:0.4:f
			var female := p.size() > 3 and p[3] == "f"
			var r := still(headed(p[1], female, tones[int(p[4]) if p.size() > 4 else 0], 0), Vector3.ZERO, float(p[2]) if p.size() > 2 else 0.4)
			var eye: Vector3 = r.body.BoneAt("Head") + Vector3(0, 0.07, 0)
			await snap("head_%s_%s" % [p[1], p[2] if p.size() > 2 else ""], eye + Vector3(0, 0.05, -1.05), eye + Vector3(0, -0.02, 0), 27)
		elif p[0] == "body" or p[0] == "bust":  # body:captain:m:0.4
			var female := p.size() > 2 and p[2] == "f"
			var look := Looks.person("Wear %s" % p[1], {"female": female, "role": p[1].get_slice("+", 0), "culture": "harbour", "wealth": 0.5})
			var r := still(look, Vector3.ZERO, float(p[3]) if p.size() > 3 else 0.4)
			for k in 30:
				r.body.StepNow(0.05)
			if p[0] == "body":
				await snap("body_%s_%s" % [p[1], p[2]], Vector3(0, 1.15, -4.6), Vector3(0, 0.92, 0), 26)
			else:
				await snap("bust_%s_%s" % [p[1], p[2]], Vector3(0, 1.42, -2.0), Vector3(0, 1.27, 0), 24)
		elif p[0] == "row":
			var roles := ["fisher", "trader", "captain", "farmer", "weaver", "soldier", "pirate", ""]
			for i in roles.size():
				var r := still(Looks.person("Row %d of %s" % [i, roles[i]], {"female": i in [1, 4, 7], "role": roles[i], "culture": ["harbour", "whitewash", "thatch", "northern"][i % 4], "wealth": i / 8.0}), Vector3((i - 3.5) * 0.80, 0, 0), 0.25)
				for k in 30:
					r.body.StepNow(0.05)
			await snap("row", Vector3(0, 1.35, -8.0), Vector3(0, 0.92, 0), 26)
		stage.free()
	print("done in ", Time.get_ticks_msec() - t0, " ms")
	quit()
