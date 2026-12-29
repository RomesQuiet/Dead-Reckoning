extends Node3D
## The warning light on a blade, a fist or a muzzle (2026-12-26). gold = you can parry it, red = get out of the way.
## Timed to the blow (developer, 2026-12-29): a faint ember while they wind up, then a bright FLASH a moment before it
## lands: press then. It follows the real countdown, so a slowed, spoilt or lunging blow is still right.

const GOLD := Color(1.0, 0.82, 0.36)
const RED := Color(1.0, 0.16, 0.07)
const SELF := "res://src/view/glint.gd"
const AFTER := 0.12  ## seconds it takes to die away once the blow has fallen
static var _mat := {}

var left: Callable  ## seconds until it lands (0 or less = fallen or called off)
var lead := 0.36  ## the flash comes this long before
var flashed := false
var for_you := false  ## it is coming at you: you hear it too (also when it is behind you)
var _quad: MeshInstance3D
var _age := 0.0
var _gone := 0.0
var _color := GOLD


static func flash_lead(color: Color) -> float:
	var f: Dictionary = preload("res://src/sim/combat.gd").cfg().fighting
	return float(f.flash_red if color == RED else f.flash_gold)


## A light on `on` for a blow that lands when `till` says 0.
static func warn(on: Node3D, color: Color, tip: Vector3, till: Callable, at_you := false) -> Node3D:
	if on == null or not on.is_inside_tree():
		return null
	var g: Node3D = load(SELF).new()
	g.left = till
	g.lead = flash_lead(color)
	g.for_you = at_you
	g._color = color
	on.add_child(g)
	g.position = tip
	return g


## The same for something that happens `seconds` from now (a broadside running out).
static func at(on: Node3D, color: Color, tip := Vector3.ZERO, seconds := 0.30) -> Node3D:
	var until := [seconds, Time.get_ticks_msec()]
	return warn(on, color, tip, func() -> float:
		var now := Time.get_ticks_msec()
		until[0] -= (now - int(until[1])) / 1000.0 * Engine.time_scale
		until[1] = now
		return until[0])


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _mat.has(_color):
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/view/glint.gdshader")  # (a file: made ready behind the loading screen; it was built in the middle of the first blow, 35 ms)
		m.set_shader_parameter("tint", _color)
		_mat[_color] = m
	_quad = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55) * (1.35 if _color == RED else 1.0)
	_quad.mesh = quad
	_quad.material_override = _mat[_color]
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)
	_quad.set_instance_shader_parameter("life", 0.0)


func _process(delta: float) -> void:
	_age += delta
	var till: float = left.call() if left.is_valid() else 0.0
	var life := 0.0
	var size := 1.0
	if till <= 0.0:  # fallen, or called off
		_gone += delta
		if _gone >= AFTER:
			queue_free()
			return
		life = 0.5 + 0.5 * _gone / AFTER if flashed else 1.0
		size = 1.3 if flashed else 0.0
	elif till <= lead:  # NOW
		if not flashed:
			flashed = true
			if for_you:
				preload("res://src/view/sfx.gd").play(self, "glint", 0.0, 0.8 if _color == RED else 1.15)
		life = 0.5 - 0.12 * clampf(till / maxf(lead, 0.01), 0.0, 1.0)  # (all but full, and still swelling till it falls)
		size = 1.7
	else:  # the tell: something is coming
		life = minf(_age * 0.6, 0.09) + 0.015 * sin(_age * 9.0)
		size = 0.6
	if _quad:
		_quad.scale = Vector3.ONE * size
		_quad.set_instance_shader_parameter("life", life)
