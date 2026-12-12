extends Node
## What the water does to people and decks (developer, 2026-12-12: "real fluid physics... and many more"):
##  - spray: in a big sea the wind tears spray off the wave crests round you;
##  - wet: a swim, the rain or a sea over the rail soaks people (a dark glossy film, wet.gdshader, and drips), and they
##    dry off over a couple of minutes; meta "wet" 0..1 on each body (yours and everyone's near you);
##  - deck wash: when a wave stands higher than your boat's rail (a small hull in a big sea, or one that can't rise fast
##    enough), green water comes over: a burst of spray, the deck soaked, whoever stands there shoved across it, way lost.
## Node "WaterLife" under Generated (world_gen).

const Waves := preload("res://src/sim/waves.gd")
const Order := preload("res://src/sim/order.gd")
const WaterSim := preload("res://src/view/water_sim.gd")
const SEA := -0.4
const WET_RANGE := 30.0  ## people further than this are not worth soaking
const DRY_SECONDS := 140.0

var deck_wet := 0.0  ## your boat's decks (0..1)
var washes := 0  ## seas that came over your rail (tests)
var _spray_pool: Array[CPUParticles3D] = []
var _spray_wait := 0.0
var _wet_wait := 0.0
var _wash_wait := 0.0
var _shown_wet := -1.0
var _shown_on: Node = null
static var _overlay: ShaderMaterial = null


func _ready() -> void:
	add_to_group("water_life")


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or delta <= 0.0:
		return
	_spray(delta)
	_wet_wait -= delta
	if _wet_wait <= 0.0:
		_wet_wait = 0.25
		_soak(0.25, player)
	_deck_wash(delta, player)


# --- spray off the crests ---

func _spray(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var rough := clampf((Waves.state - 1.5) / 3.0, 0.0, 1.0)
	if rough <= 0.0:
		return
	_spray_wait -= delta
	if _spray_wait > 0.0:
		return
	_spray_wait = lerpf(0.45, 0.05, rough)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var look := -cam.global_basis.z
	var ang := atan2(look.z, look.x) + randf_range(-1.2, 1.2)
	var p := cam.global_position + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(10.0, 90.0)
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.get("terrain") and gen.terrain.terrain and gen.terrain.terrain.height_fast(p.x, p.z) > -2.0:
		return  # land or shallows
	var full := 0.0
	for w: Vector4 in Waves.uniforms():
		full += w.z
	var h := Waves.surface_at(p.x, p.z)
	if full <= 0.0 or h / full < 0.5:
		return  # only off the tops
	var world := get_node_or_null("/root/World")
	var wind: Vector2 = world.wind if world else Vector2(1, 0)
	var e := _spray_emitter()
	e.global_position = Vector3(p.x, SEA + h + 0.2, p.z)
	e.direction = Vector3(wind.x, 0.5, wind.y).normalized()
	e.gravity = Vector3(wind.x * 7.0, -5.0, wind.y * 7.0)
	e.initial_velocity_min = 2.0 + 4.0 * rough
	e.initial_velocity_max = 4.0 + 8.0 * rough
	e.restart()


func _spray_emitter() -> CPUParticles3D:
	for e in _spray_pool:
		if not e.emitting:
			return e
	if _spray_pool.size() >= 14:
		return _spray_pool[randi() % _spray_pool.size()]
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.explosiveness = 0.75
	e.amount = 28
	e.lifetime = 1.3
	e.spread = 28.0
	e.local_coords = false
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 1.5
	e.scale_amount_min = 0.6
	e.scale_amount_max = 1.8
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.9, 0.95, 1.0, 0.45)
	q.material = m
	e.mesh = q
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(e)
	_spray_pool.append(e)
	return e


# --- wet people ---

func _soak(dt: float, player: Node3D) -> void:
	var sky := get_parent().get_node_or_null("Sky") if get_parent() else null
	var rain: float = float(sky.get("rain_now")) if sky and sky.get("rain_now") != null else 0.0
	var who: Array = [player]
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.global_position.distance_squared_to(player.global_position) < WET_RANGE * WET_RANGE:
			who.append(n)
	for n: Node3D in who:
		var w: float = n.get_meta("wet", 0.0)
		var p := n.global_position
		var in_water := bool(n.get("swimming")) or p.y < WaterSim.level_at(p) - 0.5
		if in_water:
			w = 1.0
		else:
			var sheltered: bool = n.get("indoors") != null and not (n.get("indoors") is bool and not n.get("indoors"))
			var target := 0.0 if sheltered else rain * 0.85
			w = move_toward(w, target, dt * (0.08 if target > w else 1.0 / DRY_SECONDS))
		if absf(w - float(n.get_meta("wet", 0.0))) > 0.0005 or w > 0.0:
			n.set_meta("wet", w)
			_show_wet(n, w, in_water)


## Wet = a dark glossy film over the body (only while wet: it draws the body twice) and drips while out of the water.
func _show_wet(n: Node3D, w: float, in_water: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _overlay == null:
		_overlay = ShaderMaterial.new()
		_overlay.shader = load("res://src/view/wet.gdshader")
	var shown: float = n.get_meta("wet_shown", -1.0)
	if absf(shown - w) < 0.01 and (w > 0.03) == (shown > 0.03):
		_drip(n, w, in_water)
		return  # (nothing to change: a body dries over minutes)
	n.set_meta("wet_shown", w)
	for m: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.get_parent() is Skeleton3D:
			continue  # (labels, bubbles, held things)
		if mi.material_overlay != null and mi.material_overlay != _overlay:
			continue  # a hit flash owns it for now
		mi.material_overlay = _overlay if w > 0.03 else null
		if w > 0.03:
			mi.set_instance_shader_parameter("wet", w)
	_drip(n, w, in_water)


func _drip(n: Node3D, w: float, in_water: bool) -> void:
	var drips := n.get_node_or_null("Drips") as CPUParticles3D
	var dripping := w > 0.3 and not in_water
	if drips == null and dripping:
		drips = CPUParticles3D.new()
		drips.name = "Drips"
		drips.amount = 16
		drips.lifetime = 0.6
		drips.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		drips.emission_box_extents = Vector3(0.22, 0.5, 0.15)
		drips.position = Vector3(0, 1.0, 0)
		drips.direction = Vector3.DOWN
		drips.spread = 5.0
		drips.initial_velocity_min = 0.2
		drips.initial_velocity_max = 0.6
		drips.gravity = Vector3(0, -9.8, 0)
		drips.local_coords = false
		var q := QuadMesh.new()
		q.size = Vector2(0.014, 0.07)
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		dm.albedo_color = Color(0.85, 0.93, 1.0, 0.45)
		q.material = dm
		drips.mesh = q
		drips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(drips)
	if drips:
		drips.emitting = dripping


# --- seas over the rail ---

func _deck_wash(delta: float, player: Node3D) -> void:
	_wash_wait -= delta
	deck_wet = move_toward(deck_wet, 0.0, delta / DRY_SECONDS)
	var boat := get_tree().get_first_node_in_group("boat") as Node3D
	if boat == null:
		return
	var dressed: Node = boat._model.get_node_or_null("Model") if boat.get("_model") else null
	var motion: Transform3D = dressed.motion if dressed and "motion" in dressed else Transform3D.IDENTITY
	_wet_decks(dressed)
	if boat.get("moored") or boat.global_position.distance_to(player.global_position) > 200.0:
		return
	var length := 7.0
	if boat.get("ship_class") != null:
		length = float(Order.ship(boat.ship_class).length)
	var beam := clampf(length * 0.3, 2.4, 14.0)
	var free := clampf(length * 0.06, 0.45, 3.5)  # height of her rail over the water at rest
	var over := 0.0
	var where := Vector3.ZERO
	for z: float in [-0.42, -0.15, 0.15, 0.42]:
		for side: float in [-1.0, 1.0]:
			var local := Vector3(side * beam * 0.5, 0.0, z * length)
			var p := boat.global_transform * local
			var rail := SEA + free + (motion * local).y
			var water := SEA + Waves.surface_at(p.x, p.z) + WaterSim.height_at(p)
			if water - rail > over:
				over = water - rail
				where = Vector3(p.x, water, p.z)
	if over < 0.03 or _wash_wait > 0.0:
		return
	_wash_wait = 0.8
	washes += 1
	deck_wet = 1.0
	load("res://src/view/splash.gd").burst(get_tree(), where, clampf(over * 2.0, 0.3, 1.3))
	if boat.get("_speed") != null:
		boat._speed *= 0.88  # she staggers
	var mid := boat.global_position
	if player.get("_boat") == boat and not bool(player.get("at_helm")) and player.global_position.distance_to(mid) < length:
		var across := Vector3(mid.x - where.x, 0.0, mid.z - where.z).normalized()
		player.velocity += across * clampf(over * 6.0, 1.0, 5.0)  # the water runs across the deck and takes you with it
		player.set_meta("wet", 1.0)


func _wet_decks(dressed: Node) -> void:
	if dressed == null or DisplayServer.get_name() == "headless":
		return
	if absf(deck_wet - _shown_wet) < 0.004 and dressed == _shown_on:
		return  # (unchanged: dries over minutes)
	_shown_wet = deck_wet
	_shown_on = dressed
	var list: Array = dressed.get_meta("hull_meshes", [])
	if list.is_empty():
		var hull := load("res://src/view/hull.gdshader")
		for m: Node in dressed.find_children("*", "MeshInstance3D", true, false):
			var mat := (m as MeshInstance3D).material_override as ShaderMaterial
			if mat == null and (m as MeshInstance3D).mesh and (m as MeshInstance3D).mesh.get_surface_count() > 0:
				mat = (m as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
			if mat and mat.shader == hull:
				list.append(m)
		dressed.set_meta("hull_meshes", list)
	for m: Variant in list:
		if is_instance_valid(m):
			(m as MeshInstance3D).set_instance_shader_parameter("deck_wet", deck_wet)
