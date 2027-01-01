extends RefCounted
## The way through a town as somebody who lives there tells it (ADR-023, developer, 2026-12-31): "Down Tar Lane, past the well, then left into
## Hill Road, the third door on the left." Pure: streets as segments, houses, landmarks -> words. Points are (x, z): north is -z.

const Whereabouts := preload("res://src/sim/whereabouts.gd")
const STEP := 5.0  ## metres between the points of a street
const COUNT := ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth"]


## The net of a town's streets: segs = [{street, a: Vector2, b: Vector2, w}]. Made once a town (asking.gd keeps it).
## square = {pos, r}: the open ground in the middle, which every street that ends there is joined by.
static func net(segs: Array, square := {}) -> Dictionary:
	var star := AStar2D.new()
	var street := PackedStringArray()
	var cells := {}
	for s: Dictionary in segs:
		var n := maxi(int(ceil((s.a as Vector2).distance_to(s.b) / STEP)), 1)
		var before := -1
		for k in n + 1:
			var id := street.size()
			var at: Vector2 = (s.a as Vector2).lerp(s.b, float(k) / n)
			star.add_point(id, at)
			street.append(str(s.street))
			if before >= 0:
				star.connect_points(before, id)
			before = id
			var key := Vector2i(floori(at.x / 8.0), floori(at.y / 8.0))
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for o: int in cells.get(key + Vector2i(dx, dz), []):
						if star.get_point_position(o).distance_to(at) < 7.6:
							star.connect_points(id, o)
			if not cells.has(key):
				cells[key] = []
			cells[key].append(id)
	if not square.is_empty():
		var hub := street.size()
		star.add_point(hub, square.pos, 1.5)  # (a little dear: a street that goes round is as good)
		street.append(_t("the square"))
		for id in hub:
			if star.get_point_position(id).distance_to(square.pos) < float(square.r) + 5.0:
				star.connect_points(hub, id)
	return {"star": star, "street": street}


## houses: [{pos, street, rot (degrees), name}], marks: [{pos, name}] (a well, a board, the trader's stall...).
## to_house = the index of the house it is about (-1: a spot). "" = there is no way by street.
static func words(net_: Dictionary, houses: Array, marks: Array, from: Vector2, to: Vector2, to_house := -1) -> String:
	var star: AStar2D = net_.star
	if star.get_point_count() == 0:
		return ""
	var a := star.get_closest_point(from)
	var b := _door_point(net_, to, str(houses[to_house].street) if to_house >= 0 else "")
	if star.get_point_position(a).distance_to(from) > 45.0 or star.get_point_position(b).distance_to(to) > 40.0:
		return ""
	var ids := star.get_id_path(a, b)
	if ids.is_empty():
		return ""
	var legs: Array = []  # [street, points]
	for id: int in ids:
		var name: String = net_.street[id]
		var at := star.get_point_position(id)
		if legs.is_empty() or legs[-1][0] != name:
			legs.append([name, [at]])
		else:
			legs[-1][1].append(at)
	# a few steps over a corner are no leg of their own
	var k := 0
	while k < legs.size():
		if legs.size() > 1 and k < legs.size() - 1 and _long(legs[k][1]) < 7.0 and legs[k][0] != _t("the square"):
			legs.remove_at(k)
			if k > 0 and k < legs.size() and legs[k][0] == legs[k - 1][0]:
				legs[k - 1][1].append_array(legs[k][1])
				legs.remove_at(k)
		else:
			k += 1
	if legs.size() == 1 and _heading(legs[0][1], false) == Vector2.ZERO and to_house < 0:
		return _t("here on %s, %d steps %s") % [legs[0][0], maxi(int(from.distance_to(to) * 1.3), 5), _side(to - from)]
	var out: Array[String] = []
	var told := {}
	if legs.size() > 4:  # (nobody keeps more than that in mind: which way, and the end of it)
		out.append(TranslationServer.translate("%s, about %d metres") % [_side(to - from), Whereabouts.about(from.distance_to(to))])
		legs = legs.slice(-2)
	for i in legs.size():
		var pts: Array = legs[i][1]
		var street: String = legs[i][0]
		var way := _heading(pts, false)
		var text := ""
		if i == 0 and out.is_empty():
			var off := (pts[0] as Vector2).distance_to(from)
			if way == Vector2.ZERO:
				text = _t("right here on %s") % street if legs.size() == 1 else _t("over %s") % street
			elif off > 14.0:
				text = _t("%s to %s, then along it") % [_side(pts[0] - from), street]
			else:
				text = _t("%s %s, %s") % [_t("down") if posmod(hash(street), 2) else _t("along"), street, _side(way)]
		elif i > 0 and street == _t("the square"):
			text = _t("over the square")
		elif i > 0 and legs[i - 1][0] == _t("the square"):
			text = _t("into %s on the %s side") % [street, _side(way)]
		elif i > 0:
			text = _t("%s into %s") % [_turn(_heading(legs[i - 1][1], true), way), street]
		else:
			text = _t("to %s") % street
		for m: Dictionary in marks:  # something that stands on the way
			if told.has(m.name) or (m.pos as Vector2).distance_to(to) < 6.0:
				continue
			if pts.slice(1, -1).any(func(p: Vector2) -> bool: return p.distance_to(m.pos) < 9.0):
				told[m.name] = true
				text += _t(", past %s") % _t(str(m.name))
				break
		out.append(text)
	var last: Array = legs[-1][1]
	out.append(_end(houses, legs[-1][0], last, from, to, to_house))
	return ", ".join(out.filter(func(s: String) -> bool: return s != ""))


static func _t(s: String) -> String:
	return str(TranslationServer.translate(s))


static func _side(d: Vector2) -> String:
	return _t(Whereabouts.side(d))


## The point of the net a door gives onto: of its own street, if it has one.
static func _door_point(net_: Dictionary, to: Vector2, street: String) -> int:
	var star: AStar2D = net_.star
	var best := star.get_closest_point(to)
	if street == "" or net_.street[best] == street:
		return best
	var near := star.get_point_position(best).distance_to(to) + 9.0
	for id in net_.street.size():
		if net_.street[id] == street:
			var d := star.get_point_position(id).distance_to(to)
			if d < near:
				near = d
				best = id
	return best


static func _long(pts: Array) -> float:
	var d := 0.0
	for k in range(1, pts.size()):
		d += (pts[k] as Vector2).distance_to(pts[k - 1])
	return d


## Which way a leg goes at its start (or end).
static func _heading(pts: Array, at_end: bool) -> Vector2:
	if pts.size() < 2:
		return Vector2.ZERO
	return ((pts[-1] as Vector2) - pts[maxi(pts.size() - 4, 0)]).normalized() if at_end else ((pts[mini(3, pts.size() - 1)] as Vector2) - pts[0]).normalized()


static func _turn(was: Vector2, now: Vector2) -> String:
	if was == Vector2.ZERO or now == Vector2.ZERO:
		return _t("then")
	var a := was.angle_to(now)
	return _t("straight on") if absf(a) < 0.55 else (_t("right") if a > 0.0 else _t("left"))  # (z points south: a turn to the right grows)


## The end of the way: which door, counted from where you come into the street.
static func _end(houses: Array, street: String, pts: Array, from: Vector2, to: Vector2, to_house: int) -> String:
	var way := _heading(pts, true)
	if way == Vector2.ZERO:
		way = (to - from).normalized()
	var side := way.cross(to - (pts[-1] as Vector2))
	var hand := _t("right") if side > 0.0 else _t("left")
	if to_house < 0:
		var left := (pts[-1] as Vector2).distance_to(to)
		return _t("on the %s") % hand if left > 4.0 else ""
	var before := 0
	for i in houses.size():
		if i == to_house or str(houses[i].street) != street:
			continue
		var h: Vector2 = houses[i].pos
		for k in range(1, pts.size()):
			var p: Vector2 = pts[k]
			var step := (p - (pts[k - 1] as Vector2)).normalized()
			if p.distance_to(h) < 16.0 and absf(step.dot(h - p)) <= STEP * 0.5 + 0.1:
				var goes := step.cross(h - p) > 0.0
				if goes == (side > 0.0) and (h - (houses[to_house].pos as Vector2)).dot(way) < -3.0:
					before += 1
				break
	if before >= COUNT.size():
		return _t("the %s, a good way along") % hand
	return _t("the %s door on the %s") % [_t(COUNT[before]), hand]
