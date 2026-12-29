extends Control
## Everything written over heads and ships (names, words, health bars), drawn flat on the screen (developer,
## 2026-12-29: "letters on people's heads mix with others behind, or materials make them vanish"). The Label3D nodes
## stay as the holders of the text (layers = 0: no camera draws them); this draws each person's lot as one plate:
## the nearest over the farther ones, a plate moved up where two would cross, hidden only when a wall is in the way.

const Ui := preload("res://src/view/ui_theme.gd")
const PAD := Vector2(8, 3)
const NAME := 18
const SPEECH := 20
const WRAP := 380.0
const BAR := Vector2(110, 8)
const TAIL := 34.0  ## a balloon stands this far over its speaker, the tail between them

var _blocks: Array = []
var _seen := {}  ## owner id -> [ticks of the last look, in sight?]
var _plate := StyleBoxFlat.new()


static func hold(label: Label3D) -> void:
	label.layers = 0
	label.add_to_group("overhead")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS  # (words stay while you talk)
	z_index = 1  # over the strip and bars: nothing is written across the letters
	_plate.bg_color = Color(0.07, 0.04, 0.03, 0.82)
	_plate.set_corner_radius_all(4)


## Moves rects (nearest first) up until none crosses an earlier one. Pure: tests/test_overhead.gd.
static func place(rects: Array) -> Array:
	var out: Array = []
	for r: Rect2 in rects:
		var moved := true
		while moved:
			moved = false
			for o: Rect2 in out:
				if r.intersects(o):
					r.position.y = o.position.y - r.size.y - 2.0
					moved = true
		out.append(r)
	return out


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var had := not _blocks.is_empty()
	_blocks = []
	if cam != null and not get_node("/root/Pause").is_open() and not get_viewport().disable_3d:
		_gather(cam)
	if had or not _blocks.is_empty():
		queue_redraw()


func _gather(cam: Camera3D) -> void:
	var font := get_theme_default_font()
	var by := {}  # key -> {owner, at, far, lines: [{text, size, color}], share, level}
	var eye := cam.global_position
	for n: Node in get_tree().get_nodes_in_group("overhead"):
		var l := n as Label3D
		if l == null or l.text == "" or not l.is_visible_in_tree():
			continue
		var at := l.global_position
		if eye.distance_to(at) > l.visibility_range_end and l.visibility_range_end > 0.0:
			continue
		var speech := l.name == "Speech" or l.autowrap_mode != TextServer.AUTOWRAP_OFF
		var b := _block(by, l.get_parent(), at, l.no_depth_test)
		b.speech = b.get("speech", false) or speech
		b.lines.append({"text": l.text, "size": SPEECH if speech else NAME, "color": l.modulate, "at": at.y})
	for n: Node in get_tree().get_nodes_in_group("overhead_tag"):
		var tag := n as Node3D
		if not tag.is_visible_in_tree() or (tag.share <= 0.0 and tag.level == 0 and tag.text == "") or eye.distance_to(tag.global_position) > tag.reach:
			continue
		var b := _block(by, tag.get_parent(), tag.global_position, false)
		b.share = tag.share
		b.level = tag.level
		b.level_color = tag.level_color
		if tag.text != "":
			b.lines.append({"text": tag.text, "size": NAME, "color": Color("#f3ead6"), "at": tag.global_position.y - 0.01})
	var list: Array = []
	var talk := get_tree().get_first_node_in_group("dialogue_box") as Control
	var limit := talk.get_global_rect().position.y - 36.0 if talk != null and talk.visible and talk.modulate.a > 0.0 else INF
	for b: Dictionary in by.values():
		if cam.is_position_behind(b.at) or not _in_sight(cam, b):
			continue
		b.lines.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.at > y.at)  # words over the name
		var box := Vector2.ZERO
		if b.share > 0.0 or b.level > 0:
			box = Vector2(BAR.x + 34.0, 20.0)
		for line: Dictionary in b.lines:
			line.box = font.get_multiline_string_size(line.text, HORIZONTAL_ALIGNMENT_CENTER, WRAP, line.size)
			box = Vector2(maxf(box.x, line.box.x), box.y + line.box.y)
		var s := cam.unproject_position(b.at) * (size / get_viewport_rect().size)
		b.tip = s
		b.rect = Rect2(s - Vector2(box.x / 2.0, box.y) - PAD, box + PAD * 2.0)
		if b.get("speech", false):
			b.rect.position.y -= TAIL
		if b.rect.end.y > limit:  # what is said is never under the talk box
			b.rect.position.y = limit - b.rect.size.y
		b.far = eye.distance_to(b.at)
		if Rect2(Vector2.ZERO, size).intersects(b.rect):
			list.append(b)
	list.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.far < y.far)
	var placed := place(list.map(func(b: Dictionary) -> Rect2: return b.rect))
	for i in list.size():
		list[i].rect = placed[i]
	list.reverse()  # far first, so the near cover them
	_blocks = list


## One block to a person or a ship (a shout from the deck stays apart from the tag at the masthead).
func _block(by: Dictionary, who: Node, at: Vector3, through: bool) -> Dictionary:
	var key := str(who.get_instance_id())
	if by.has(key) and absf(by[key].at.y - at.y) > 2.5:
		key += "b"
	if not by.has(key):
		by[key] = {"owner": who, "at": at, "lines": [], "share": 0.0, "level": 0, "level_color": Color.WHITE, "through": through}
	var b: Dictionary = by[key]
	if at.y < b.at.y:
		b.at = at
	b.through = b.through or through
	return b


## Is there no wall or hill between your eye and their head? Asked a few times a second; a mast never hides a ship.
func _in_sight(cam: Camera3D, b: Dictionary) -> bool:
	var who: Node = b.owner
	if b.through or (who.has_method("hit_radius")):
		return true
	var id := who.get_instance_id()
	var now := Time.get_ticks_msec()
	var last: Array = _seen.get(id, [-1000, true])
	if now - int(last[0]) < 150:
		return last[1]
	var space := cam.get_world_3d().direct_space_state
	var ok := false
	for drop: float in [0.0, 0.7]:  # (the name, or failing that the head under it)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, b.at - Vector3(0, drop, 0), 1)).is_empty():
			ok = true
			break
	if _seen.size() > 400:
		_seen.clear()
	_seen[id] = [now, ok]
	return ok


## The balloon's pointer: from under the plate toward the speaker (a longer one if the plate had to move up).
## Empty if they are not below it. Pure: tests/test_overhead.gd.
static func tail(r: Rect2, tip: Vector2) -> PackedVector2Array:
	if tip.y < r.end.y + 3.0:
		return PackedVector2Array()
	var x := clampf(tip.x, r.position.x + 14.0, r.end.x - 14.0) if r.size.x > 28.0 else r.get_center().x
	var from := Vector2(x, r.end.y)
	return PackedVector2Array([from + Vector2(-13, 0), from + Vector2(13, 0), from + (tip - from).limit_length(120.0)])


func _draw() -> void:
	var font := get_theme_default_font()
	for b: Dictionary in _blocks:
		var r: Rect2 = b.rect
		if b.get("speech", false):
			var foot := tail(r, b.tip)
			if not foot.is_empty():
				draw_colored_polygon(foot, _plate.bg_color)
		draw_style_box(_plate, r)
		var y := r.position.y + PAD.y
		var mid := r.get_center().x
		for line: Dictionary in b.lines:
			var color: Color = line.color
			color.a = 1.0
			draw_multiline_string(font, Vector2(mid - line.box.x / 2.0, y + font.get_ascent(line.size)), line.text, HORIZONTAL_ALIGNMENT_CENTER, line.box.x, line.size, -1, color)
			y += line.box.y
		if b.share > 0.0 or b.level > 0:
			var x := mid - (BAR.x + 34.0) / 2.0
			if b.level > 0:
				draw_string(font, Vector2(x, y + 15.0), str(b.level), HORIZONTAL_ALIGNMENT_RIGHT, 28.0, NAME, b.level_color)
			if b.share > 0.0:
				var at := Vector2(x + 34.0, y + 6.0)
				draw_rect(Rect2(at, BAR), Color(0, 0, 0, 0.9))
				draw_rect(Rect2(at, Vector2(BAR.x * b.share, BAR.y)), Color(0.85, 0.18, 0.12).lerp(Color(0.35, 0.75, 0.3), clampf((b.share - 0.25) * 1.6, 0.0, 1.0)))
