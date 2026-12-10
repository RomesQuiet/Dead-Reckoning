extends RefCounted
## What you hold, made of boxes (blockout, spec section 4): on the right-hand bone of a Quaternius body.

const IRON := Color("#b9c0c6")
const DARK := Color("#3a3f45")
const WOOD := Color("#6b4a2f")
const BRASS := Color("#b08a3e")
## look -> parts [size, centre, colour]; the hand is at 0, a blade or barrel runs along +Y (+Z = the pistol's top).
const LOOKS := {
	"knife": [[Vector3(0.035, 0.12, 0.035), Vector3(0, 0, 0), WOOD], [Vector3(0.012, 0.24, 0.045), Vector3(0, 0.18, 0), IRON]],
	"club": [[Vector3(0.05, 0.3, 0.05), Vector3(0, 0.08, 0), WOOD], [Vector3(0.1, 0.28, 0.1), Vector3(0, 0.36, 0), WOOD]],
	"cutlass": [[Vector3(0.04, 0.14, 0.04), Vector3(0, 0, 0), WOOD], [Vector3(0.05, 0.03, 0.17), Vector3(0, 0.09, 0), BRASS], [Vector3(0.016, 0.62, 0.08), Vector3(0, 0.41, 0), IRON]],
	"sabre": [[Vector3(0.04, 0.16, 0.04), Vector3(0, 0, 0), DARK], [Vector3(0.1, 0.03, 0.18), Vector3(0, 0.1, 0), BRASS], [Vector3(0.015, 0.88, 0.055), Vector3(0, 0.55, 0), IRON]],
	"hoe": [[Vector3(0.035, 1.05, 0.035), Vector3(0, 0.25, 0), WOOD], [Vector3(0.18, 0.03, 0.1), Vector3(0.06, 0.78, 0), DARK]],
	"axe": [[Vector3(0.04, 0.6, 0.04), Vector3(0, 0.18, 0), WOOD], [Vector3(0.2, 0.14, 0.035), Vector3(0.08, 0.43, 0), IRON]],
	"hammer": [[Vector3(0.035, 0.36, 0.035), Vector3(0, 0.1, 0), WOOD], [Vector3(0.16, 0.08, 0.08), Vector3(0, 0.3, 0), DARK]],
	"rod": [[Vector3(0.025, 1.7, 0.025), Vector3(0, 0.65, 0), WOOD], [Vector3(0.004, 0.004, 0.5), Vector3(0, 1.5, 0.25), DARK]],
	"basket": [[Vector3(0.26, 0.18, 0.2), Vector3(0, -0.04, 0), BRASS], [Vector3(0.02, 0.14, 0.2), Vector3(0, 0.1, 0), WOOD]],
	"pistol": [[Vector3(0.045, 0.05, 0.13), Vector3(0, 0, -0.015), WOOD], [Vector3(0.05, 0.28, 0.05), Vector3(0, 0.11, 0.045), WOOD], [Vector3(0.028, 0.3, 0.028), Vector3(0, 0.17, 0.075), DARK]],
}


## Puts `look` in the model's right hand ("" = empty hand).
static func hold(model: Node3D, look: String) -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skel := skeletons[0] as Skeleton3D
	var old := skel.get_node_or_null("Held")
	if old:
		skel.remove_child(old)
		old.queue_free()
	if not LOOKS.has(look) or skel.find_bone("hand_r") < 0:
		return
	var hand := BoneAttachment3D.new()
	hand.name = "Held"
	skel.add_child(hand)
	hand.bone_name = "hand_r"
	var grip := Node3D.new()
	grip.position = Vector3(0, 0.08, 0.02)  # from the wrist into the palm
	grip.rotation = Vector3(0.0 if look == "pistol" else PI / 2.0, 0, 0)  # a barrel runs along the fingers, a blade across the fist
	hand.add_child(grip)
	for part: Array in LOOKS[look]:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		mat.roughness = 1.0
		box.material = mat
		m.mesh = box
		m.position = part[1]
		grip.add_child(m)
