extends Node3D
## What windows, puddles, wet cobbles and polished metal mirror when it is not on your screen (2026-12-26): the street round
## you, photographed in six directions by a reflection probe. Two take turns: one shows while the other, further along your
## way, is being photographed (a side a frame), so nothing flickers. Settings > Graphics > Light and reflections: high.

## What stands in the picture is only what is on these two layers (2026-12-28): the ground, the sea, town walls, Marine buildings and far
## trees (IN), and one plain copy of every house that no camera sees (ONLY, far_house.gd). With every chair, tree and passer-by of the
## street in it, one side of it held the game up for 24 ms, every 14 m you walked; and the people stood in the windows like ghosts.
const IN := 4
const ONLY := 1 << 18

const STEP := 14.0  ## metres you go before a new picture
const HOURS := 0.4  ## ...or this much of the day passes
const READY := 14  ## frames until a new picture is complete

var _probes: Array[ReflectionProbe] = []
var _shows := 0
var _since := -1
var _at := Vector3.INF
var _hour := -1.0
var _waited := 0.0  ## seconds a new picture has been put off


func _ready() -> void:
	name = "Mirrors"
	for k in 2:
		var p := ReflectionProbe.new()
		p.size = Vector3(160, 80, 160)
		p.max_distance = 260.0
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED  # (only mirrors: the light in the shade stays the sky's)
		p.blend_distance = 30.0
		p.mesh_lod_threshold = 8.0
		p.enable_shadows = false
		p.cull_mask = IN | ONLY
		p.intensity = 0.0
		p.visible = false
		p.top_level = true
		add_child(p)
		_probes.append(p)


func _process(delta: float) -> void:
	var on: bool = get_node("/root/Settings").values.get("post_fx", "high") in ["high", "ultra"]
	var cam := get_viewport().get_camera_3d()
	if not on or cam == null:
		for p in _probes:
			p.visible = false
		_at = Vector3.INF
		return
	if cam.cull_mask & ONLY:
		cam.cull_mask &= ~ONLY
	if _since >= 0:
		_since += 1
		if _since > READY:  # the new one is complete: over to it
			var t := clampf((_since - READY) / 20.0, 0.0, 1.0)
			_probes[1 - _shows].intensity = t
			_probes[_shows].intensity = 1.0 - t
			if t >= 1.0:
				_probes[_shows].intensity = 0.0  # (not hidden: switched on again it cost 20 ms)
				_shows = 1 - _shows
				_since = -1
		return
	var here := cam.global_position
	var gen := get_tree().get_first_node_in_group("world_gen")
	var town: bool = gen != null and not gen.town_at(here).is_empty() if here.distance_to(_at) > STEP else true
	if not town:  # in the wild and at sea the sky is all there is to mirror
		_probes[_shows].intensity = move_toward(_probes[_shows].intensity, 0.0, 0.02)
		_probes[_shows].visible = _probes[_shows].intensity > 0.0
		return
	var hour: float = get_node("/root/World").clock.hour()
	if here.distance_to(_at) < STEP and absf(hour - _hour) < HOURS:
		return
	_waited += delta  # not on the frames where houses or ground are being put down: a calmer moment, 1.5 s off at most
	if _waited < 1.5 and gen != null and (not gen._building.is_empty() or not gen._leaving.is_empty()
			or (gen.terrain != null and (not gen.terrain._ring_tasks.is_empty() or not gen.terrain._chunk_tasks.is_empty()))):
		return
	_waited = 0.0
	_at = here
	_hour = hour
	var next := _probes[1 - _shows]
	next.global_position = here + Vector3.UP * 0.4  # (moving it takes the picture anew)
	next.intensity = 0.0
	next.visible = true
	_probes[_shows].visible = true
	_since = 0
