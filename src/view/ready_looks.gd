extends RefCounted
## One of every kind of plain material that things make in the middle of play (sparks, smoke, a ball's line, the flash of a hit,
## lightning...), kept for good (2026-12-28). The engine writes and compiles a shader for each new COMBINATION of features, and throws it
## away with the last material that used it: every blow on a guard compiled its sparks anew, 30 ms each. The loading screen draws
## these once (shader_warmup.gd). A new effect with another combination of features needs its line here.


const SHINE := BaseMaterial3D.SHADING_MODE_UNSHADED
const ALPHA := BaseMaterial3D.TRANSPARENCY_ALPHA
const KINDS := [
	{},  # a cannonball, a stone, a tool
	{"cull_mode": BaseMaterial3D.CULL_DISABLED},
	{"transparency": ALPHA},
	{"transparency": ALPHA, "cull_mode": BaseMaterial3D.CULL_DISABLED, "vertex_color_use_as_albedo": true},  # a wake
	{"shading_mode": SHINE},  # a flame
	{"shading_mode": SHINE, "no_depth_test": true},  # the arc of a shot
	{"shading_mode": SHINE, "transparency": ALPHA},  # the flash of a hit, a ball's line
	{"shading_mode": SHINE, "transparency": ALPHA, "cull_mode": BaseMaterial3D.CULL_DISABLED},
	{"shading_mode": SHINE, "transparency": ALPHA, "cull_mode": BaseMaterial3D.CULL_DISABLED, "vertex_color_use_as_albedo": true},  # the trail of a blade
	{"shading_mode": SHINE, "transparency": ALPHA, "disable_fog": true},
	{"shading_mode": SHINE, "transparency": ALPHA, "disable_fog": true, "cull_mode": BaseMaterial3D.CULL_DISABLED},  # lightning
	{"shading_mode": SHINE, "transparency": ALPHA, "billboard_mode": BaseMaterial3D.BILLBOARD_PARTICLES},  # drips, bubbles, mist
	{"shading_mode": SHINE, "transparency": ALPHA, "billboard_mode": BaseMaterial3D.BILLBOARD_PARTICLES, "vertex_color_use_as_albedo": true},  # smoke, dust (with a picture)
	{"transparency": ALPHA, "billboard_mode": BaseMaterial3D.BILLBOARD_PARTICLES, "vertex_color_use_as_albedo": true},
	{"shading_mode": SHINE, "emission_enabled": true},  # sparks
	{"transparency": ALPHA, "billboard_mode": BaseMaterial3D.BILLBOARD_PARTICLES, "vertex_color_use_as_albedo": true, "proximity_fade_enabled": true, "backlight_enabled": true},  # smoke, dust
	{"vertex_color_use_as_albedo": true},  # splinters
]
static var _kept: Array[Material] = []


static func all() -> Array[Material]:
	if _kept.is_empty():
		for k: Dictionary in KINDS:
			var m := StandardMaterial3D.new()
			for p: String in k:
				m.set(p, k[p])
			_kept.append(m)
	return _kept
