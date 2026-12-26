extends "res://tests/probe_look.gd"
## NOT headless: every hairstyle and beard, from the front, the side and above (tests/hidden.ps1).
## Godot --path . --script tests/probe_hair.gd -- /abs/prefix m|f [style,style...]


func _go(want: String) -> void:
	var female := want == "f"
	var args := OS.get_cmdline_user_args()
	var styles: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray(Looks.HAIRS.slice(1) if female else Looks.HAIRS.slice(1) + Looks.BEARDS.slice(1))
	light()
	var all: Array[Node3D] = []
	for i in styles.size():
		if true:
			var look := Looks.person("Hair %d" % (3 if female else 1), {"female": female, "culture": "northern", "role": "fisher"})
			look.shape.wears = look.shape.wears.filter(func(w: Dictionary) -> bool: return not w.piece in Looks.PLACES.hat and w.piece != "kerchief")
			var s := styles[i]
			look.shape.hair = s if s in Looks.HAIRS else "short01"
			look.shape.beard = s if s in Looks.BEARDS else ""
			look.shape.queue = s == "short04" and not female
			look.skin.w = 0.92
			look.skin.z = 0.85 if look.shape.beard != "" else 0.2
			look.hair_tone = Color(["#6a4a2c", "#2a1e16", "#9d7f55"][i % 3], 0.0)
			look.shape.sliders = {}
			look.tall = 1.0
			var n := Node3D.new()
			stage.add_child(n)
			n.position = Vector3((i - (styles.size() - 1) / 2.0) * 0.52, 0, 0)
			all.append(n)
			Rig.attach(n, look).body.TurnOnSpot(false)
	await all_dressed()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.52
	for k in 3:
		for n: Node3D in all:
			n.rotation.y = [0.45, 1.5, 2.8][k]
			for p: Node in n.get_children():
				if p.has_method("Snap"):
					p.Snap(n.rotation.y)
		var high: float = 1.52 if female else 1.64
		await shot("hair_%s%d" % [want, k], Vector3(0, high + 0.5, -4), Vector3(0, high, 0), 20, 25)
	quit()
