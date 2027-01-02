extends RefCounted
## The weapons' little pictures (2027-01-02, developer: "update the weapon 2d icons"): our own shapes. Each lies along
## +x (butt at -18, tip at +18) and is turned into its slot. `metal` is the slot's colour (gold = in your hand).

const WOOD := Color("#7a5230")
const WOOD_DARK := Color("#4e321c")
const BRASS := Color("#b9903f")
const EDGE := Color(0.05, 0.03, 0.02, 0.85)


## One part: filled, with a dark rim.
static func _part(on: CanvasItem, t: Transform2D, points: Array, fill: Color) -> void:
	var p := t * PackedVector2Array(points)
	on.draw_colored_polygon(p, fill)
	p.append(p[0])
	on.draw_polyline(p, EDGE, 1.0, true)


static func _bar(on: CanvasItem, t: Transform2D, x0: float, x1: float, half: float, fill: Color, y := 0.0) -> void:
	_part(on, t, [Vector2(x0, y - half), Vector2(x1, y - half), Vector2(x1, y + half), Vector2(x0, y + half)], fill)


static func _ball(on: CanvasItem, t: Transform2D, at: Vector2, r: float, fill: Color) -> void:
	on.draw_circle(t * at, r, fill)
	on.draw_arc(t * at, r, 0.0, TAU, 20, EDGE, 1.0, true)


## A hilted blade: grip, pommel, cross guard, blade (its back curves up by `curve`), a shine along it.
static func _blade(on: CanvasItem, t: Transform2D, metal: Color, from: float, to: float, half: float, curve := 0.0, guard := 6.0) -> void:
	_bar(on, t, from - 8.0, from, 2.0, WOOD)
	_ball(on, t, Vector2(from - 9.0, 0), 2.5, BRASS)
	var mid := (from + to) / 2.0
	_part(on, t, [Vector2(from, -half), Vector2(mid, -half - curve * 0.4), Vector2(to, -curve), Vector2(to - 5.0, half - curve * 0.7), Vector2(mid, half - curve * 0.2), Vector2(from, half)], metal.lightened(0.15))
	on.draw_polyline(t * PackedVector2Array([Vector2(from + 2, 0), Vector2(mid, -curve * 0.3), Vector2(to - 5, -curve * 0.8)]), metal.darkened(0.35), 1.0, true)
	_bar(on, t, from - 1.0, from + 1.5, guard, BRASS)


static func _haft(on: CanvasItem, t: Transform2D, to: float) -> void:
	_bar(on, t, -19.0, to, 1.6, WOOD)
	_bar(on, t, -19.0, -15.0, 2.0, BRASS)


## A gun: wooden stock bending down behind, lock, barrel with bands. `bell` widens the mouth.
static func _gun(on: CanvasItem, t: Transform2D, metal: Color, butt: float, to: float, bell := 0.0, drop := 6.0) -> void:
	_part(on, t, [Vector2(butt, drop - 3.0), Vector2(-6, -2.5), Vector2(to - 7.0, -1), Vector2(to - 7.0, 2.0), Vector2(-2, 3.0), Vector2(butt + 3.0, drop + 5.0)], WOOD)
	_part(on, t, [Vector2(-6, -4.0), Vector2(to, -3.5 - bell), Vector2(to, -0.5 + bell), Vector2(-6, -1.0)], metal.darkened(0.1))
	for x in [2.0, to - 5.0]:
		_bar(on, t, x, x + 1.6, 2.2, BRASS, -2.2)
	_part(on, t, [Vector2(-5, -4), Vector2(-3, -8), Vector2(0, -7), Vector2(-2, -4)], metal)  # the cock
	on.draw_arc(t * Vector2(-2, 3.5), 3.0, 0.2, PI - 0.2, 10, BRASS, 1.5, true)  # trigger guard


## False = not a weapon (food, parcels...): the caller draws those.
static func draw(on: CanvasItem, c: Vector2, look: String, metal: Color) -> bool:
	var t := Transform2D(-PI / 4.0, c)
	var gun := Transform2D(-0.35, c)
	match look:
		"knife": _blade(on, t, metal, -4.0, 14.0, 3.0, 2.0, 3.5)
		"dirk": _blade(on, t, metal, -5.0, 16.0, 2.5, 0.0, 5.0)
		"throwing_knife":
			_part(on, t, [Vector2(-3, -2), Vector2(4, -4), Vector2(17, 0), Vector2(4, 4), Vector2(-3, 2)], metal.lightened(0.15))
			_bar(on, t, -13.0, -3.0, 1.5, metal.darkened(0.2))
			on.draw_arc(t * Vector2(-15, 0), 2.8, 0.0, TAU, 16, metal, 1.6, true)
		"cutlass":
			_blade(on, t, metal, -6.0, 17.0, 3.6, 5.0, 4.0)
			on.draw_arc(t * Vector2(-10, 2), 5.5, -0.3, PI + 0.3, 14, BRASS, 2.0, true)  # the basket
		"sabre":
			_blade(on, t, metal, -7.0, 19.0, 2.6, 7.0, 4.0)
			on.draw_arc(t * Vector2(-11, 2), 5.0, -0.2, PI, 14, BRASS, 1.5, true)
		"rapier":
			_blade(on, t, metal, -7.0, 20.0, 1.3, 0.0, 6.0)
			on.draw_arc(t * Vector2(-7, 0), 5.0, PI * 0.5, PI * 1.5, 14, BRASS, 2.0, true)
		"estoc": _blade(on, t, metal, -7.0, 21.0, 1.8, 0.0, 8.0)
		"broadsword": _blade(on, t, metal, -6.0, 19.0, 4.0, 0.0, 8.0)
		"club":
			_part(on, t, [Vector2(-17, -2), Vector2(0, -3), Vector2(12, -6), Vector2(18, -3), Vector2(18, 3), Vector2(12, 6), Vector2(0, 3), Vector2(-17, 2)], WOOD)
			for p in [Vector2(9, -2), Vector2(14, 1), Vector2(6, 2)]:
				_ball(on, t, p, 1.3, metal)
			_bar(on, t, -14.0, -6.0, 2.4, WOOD_DARK)
		"pin":
			_part(on, t, [Vector2(-16, -2.5), Vector2(-9, -2), Vector2(-7, -4), Vector2(15, -3), Vector2(17, 0), Vector2(15, 3), Vector2(-7, 4), Vector2(-9, 2), Vector2(-16, 2.5)], WOOD)
			_ball(on, t, Vector2(-16, 0), 3.0, WOOD)
		"pike":
			_haft(on, t, 10.0)
			_part(on, t, [Vector2(9, -2), Vector2(13, -4), Vector2(21, 0), Vector2(13, 4), Vector2(9, 2)], metal.lightened(0.15))
		"harpoon":
			_haft(on, t, 8.0)
			_bar(on, t, 8.0, 17.0, 1.0, metal)
			_part(on, t, [Vector2(21, 0), Vector2(11, -5), Vector2(15, -1), Vector2(15, 1), Vector2(11, 3)], metal.lightened(0.15))
			on.draw_arc(t * Vector2(-17, 4), 3.5, 0.0, TAU, 14, Color("#c2a878"), 1.3, true)  # its line
		"boathook":
			_haft(on, t, 13.0)
			on.draw_arc(t * Vector2(12, -4), 4.5, -PI * 0.8, PI * 0.5, 14, metal, 2.4, true)
			_part(on, t, [Vector2(12, -1.5), Vector2(20, 0), Vector2(12, 1.5)], metal)
		"halberd":
			_haft(on, t, 11.0)
			_part(on, t, [Vector2(10, -1.5), Vector2(21, 0), Vector2(10, 1.5)], metal.lightened(0.15))
			_part(on, t, [Vector2(5, -1), Vector2(2, -10), Vector2(8, -8), Vector2(13, -11), Vector2(11, -1)], metal)
			_part(on, t, [Vector2(6, 1), Vector2(8, 7), Vector2(10, 1)], metal)
		"axe":
			_haft(on, t, 15.0)
			_part(on, t, [Vector2(7, -2), Vector2(4, -12), Vector2(11, -14), Vector2(18, -10), Vector2(13, -2), Vector2(13, 3), Vector2(7, 3)], metal)
			on.draw_polyline(t * PackedVector2Array([Vector2(5, -12), Vector2(11, -13.5), Vector2(17, -10)]), metal.lightened(0.5), 1.4, true)
		"hammer":
			_haft(on, t, 12.0)
			_part(on, t, [Vector2(8, -8), Vector2(15, -8), Vector2(15, 7), Vector2(8, 7)], metal.darkened(0.1))
			_bar(on, t, 8.0, 15.0, 1.5, BRASS)
		"warhammer":
			_haft(on, t, 15.0)
			_part(on, t, [Vector2(8, -11), Vector2(16, -11), Vector2(15, -2), Vector2(9, -2)], metal)
			_part(on, t, [Vector2(9, 2), Vector2(15, 2), Vector2(12, 11)], metal)
			_part(on, t, [Vector2(14, -2), Vector2(21, 0), Vector2(14, 2)], metal.lightened(0.15))
			_bar(on, t, 8.0, 16.0, 2.6, BRASS)
		"musket": _gun(on, gun, metal, -19.0, 21.0, 0.0, 4.0)
		"carbine": _gun(on, gun, metal, -16.0, 15.0, 0.0, 4.0)
		"blunderbuss": _gun(on, gun, metal, -17.0, 15.0, 3.0, 4.0)
		"dragon":
			_gun(on, gun, metal, -15.0, 13.0, 3.5, 6.0)
			_part(on, gun, [Vector2(12, -7), Vector2(19, -9), Vector2(16, -4), Vector2(19, 3), Vector2(12, 3)], BRASS)  # its jaws
		"pistol": _gun(on, gun, metal, -12.0, 16.0, 0.0, 8.0)
		"double_pistol":
			_gun(on, gun, metal, -12.0, 16.0, 0.0, 8.0)
			_bar(on, gun, -6.0, 16.0, 1.3, metal, 1.4)
		"grenade":
			_ball(on, Transform2D(0.0, c), Vector2(-2, 3), 10.0, metal.darkened(0.25))
			on.draw_arc(c + Vector2(-2, 3), 7.0, PI, PI * 1.5, 10, metal.lightened(0.4), 1.8, true)
			_part(on, Transform2D(-0.9, c + Vector2(4, -5)), [Vector2(-2, -3), Vector2(4, -3), Vector2(4, 3), Vector2(-2, 3)], BRASS)
			on.draw_polyline(PackedVector2Array([c + Vector2(6, -7), c + Vector2(8, -11), c + Vector2(12, -11)]), Color("#c2a878"), 1.5, true)
			_ball(on, Transform2D(0.0, c), Vector2(13, -12), 2.2, Color("#ffb23c"))
		_: return false
	return true
