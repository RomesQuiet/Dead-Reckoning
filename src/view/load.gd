extends RefCounted
## A thing somebody carries in their arms (ADR-023: a job's barrel vanished when you lifted it, a porter's crate appeared and disappeared):
## the very node is lifted off the ground or a pile, goes along in front of the chest, and is set down again where it is to lie. You and
## everybody else alike.

const Props := preload("res://src/view/props.gd")
const AT := Vector3(0, 0.9, -0.42)
const BEND := 0.45  ## seconds into the bend at which the hands have it


static var _lifts := 0


## Lifts `thing` (a Node3D lying somewhere) into `who`'s arms.
static func take(who: Node3D, thing: Node3D) -> void:
	var model: Node3D = who.get_node("Model")
	who.set_meta("carries", true)
	_lifts += 1
	var no := _lifts
	thing.set_meta("lift", no)
	var rig: Variant = who.get("_rig")
	if rig:
		rig.once("pick_up", 0.9)
	var up := func() -> void:
		if is_instance_valid(thing) and is_instance_valid(model) and int(thing.get_meta("lift", 0)) == no:  # (not put down again meanwhile)
			thing.reparent(model, true)
			if DisplayServer.get_name() == "headless":
				thing.position = AT
				thing.rotation = Vector3.ZERO
			else:
				var t := thing.create_tween().set_parallel()
				t.tween_property(thing, "position", AT, 0.35)
				t.tween_property(thing, "rotation", Vector3.ZERO, 0.35)
	if DisplayServer.get_name() == "headless":
		up.call()
	else:
		who.get_tree().create_timer(BEND, false).timeout.connect(up)


## Sets it down at `at` (on the ground there), under `into`. It stays there.
static func put(who: Node3D, thing: Node3D, into: Node, at: Vector3) -> void:
	who.remove_meta("carries")
	if not is_instance_valid(thing):
		return
	thing.remove_meta("lift")
	var rig: Variant = who.get("_rig")
	if rig:
		rig.once("pick_up", 0.9)
	if DisplayServer.get_name() == "headless":
		thing.reparent(into, true)
		thing.global_position = at
		thing.rotation = Vector3.ZERO
		return
	thing.reparent(into, true)
	var t := thing.create_tween().set_parallel()
	t.tween_property(thing, "global_position", at, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(thing, "rotation", Vector3(0.0, thing.rotation.y, 0.0), 0.45)


## The k-th place of a pile round `middle`: three in a row, rows behind, then a second layer.
static func slot(middle: Vector3, k: int, size := 0.62) -> Vector3:
	var layer := k / 6
	var i := k % 6
	return middle + Vector3((i % 3 - 1) * size + (size * 0.5 if layer % 2 else 0.0), layer * size * 0.72, (i / 3 - 0.5) * size)
