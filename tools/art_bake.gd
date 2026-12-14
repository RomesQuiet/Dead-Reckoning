extends SceneTree
## Art pass (2026-12-14): bakes the CC0 PBR sets in assets/textures/pbr/ into what the shaders read, in
## assets/textures/baked/. Run once after changing a set or a list here (the outputs are committed):
##   Godot --headless --path . --script tools/art_bake.gd
## Outputs (vertical strips, imported as 2D texture arrays by their .import files):
##   ground_albedo.webp / ground_nrao.webp: TERRAIN layers (terrain.gdshader, rock.gdshader; order = TERRAIN)
##   surface_albedo.webp / surface_nrao.webp: SURFACE layers (buildings, props, bark; order = SURFACE)
##   albedo: RGB colour, A height · nrao: R normal x, G normal y (OpenGL), B roughness, A ambient occlusion
## and plain RGBA pictures with alpha: leaves_broad.png (a leafy twig cluster), leaves_needle.png (conifer sprigs),
## frond.png (a palm frond), blades.png (single grass blades in a row).

const SRC := "res://assets/textures/pbr/"
const OUT := "res://assets/textures/baked/"
const TERRAIN := ["Ground080", "Grass004", "Ground037", "Ground078", "Ground111", "Rock058", "Rock063", "Rock051", "Moss002", "Ground054", "Rock030", "PavingStones138"]
const SURFACE := ["Plaster001", "PaintedPlaster017", "Bricks105", "Rock051", "RoofingTiles013A", "RoofingTiles006", "WoodSiding008", "Planks037A", "Wood092", "Bark014", "Bark016", "PavingStones138"]
const SIZE := 1024


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_strip(TERRAIN, "ground")
	_strip(SURFACE, "surface")
	_leaves()
	print("baked")
	quit()


func _load(set: String, map: String, fmt: int, size: Vector2i) -> Image:
	var path := ProjectSettings.globalize_path(SRC + set + "/" + map + ".jpg")
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	img.convert(fmt)
	img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	return img


func _strip(sets: Array, name: String) -> void:
	var n := sets.size()
	var alb := PackedByteArray()
	var nr := PackedByteArray()
	alb.resize(SIZE * SIZE * 4 * n)
	nr.resize(SIZE * SIZE * 4 * n)
	var sz := Vector2i(SIZE, SIZE)
	for k in n:
		var col := _load(sets[k], "color", Image.FORMAT_RGB8, sz).get_data()
		var hei := _load(sets[k], "height", Image.FORMAT_L8, sz).get_data()
		var nor := _load(sets[k], "normal", Image.FORMAT_RGB8, sz).get_data()
		var rou := _load(sets[k], "rough", Image.FORMAT_L8, sz).get_data()
		var ao_img := _load(sets[k], "ao", Image.FORMAT_L8, sz)
		var ao := ao_img.get_data() if ao_img else PackedByteArray()
		var base := SIZE * SIZE * 4 * k
		for p in SIZE * SIZE:
			var o := base + p * 4
			alb[o] = col[p * 3]
			alb[o + 1] = col[p * 3 + 1]
			alb[o + 2] = col[p * 3 + 2]
			alb[o + 3] = hei[p]
			nr[o] = nor[p * 3]
			nr[o + 1] = nor[p * 3 + 1]
			nr[o + 2] = rou[p]
			nr[o + 3] = ao[p] if not ao.is_empty() else 255
		print(name, " ", k, " ", sets[k])
	Image.create_from_data(SIZE, SIZE * n, false, Image.FORMAT_RGBA8, alb).save_webp(ProjectSettings.globalize_path(OUT + name + "_albedo.webp"), true, 0.92)
	Image.create_from_data(SIZE, SIZE * n, false, Image.FORMAT_RGBA8, nr).save_webp(ProjectSettings.globalize_path(OUT + name + "_nrao.webp"), true, 0.95)
	for kind in ["albedo", "nrao"]:
		var f := FileAccess.open(ProjectSettings.globalize_path(OUT + name + "_" + kind + ".webp.import"), FileAccess.WRITE)
		f.store_string("[remap]\n\nimporter=\"2d_array_texture\"\ntype=\"CompressedTexture2DArray\"\n\n[deps]\n\nsource_file=\"%s\"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=%s\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal=1\nslices/vertical=%d\n" % [OUT + name + "_" + kind + ".webp", "true" if kind == "nrao" else "false", n])


## A picture with alpha from a set's colour + opacity maps.
func _cutout(set: String, size: Vector2i) -> Image:
	var c := _load(set, "color", Image.FORMAT_RGBA8, size)
	var a := _load(set, "opacity", Image.FORMAT_L8, size).get_data()
	var d := c.get_data()
	for p in size.x * size.y:
		d[p * 4 + 3] = a[p]
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, d)


## The opaque bounds of each cell of a cols x rows atlas.
func _cells(img: Image, cols: int, rows: int) -> Array:
	var out := []
	var cw := img.get_width() / cols
	var ch := img.get_height() / rows
	for r in rows:
		for c in cols:
			var used := img.get_region(Rect2i(c * cw, r * ch, cw, ch)).get_used_rect()
			if used.size.x > 8 and used.size.y > 8:
				out.append(Rect2i(used.position + Vector2i(c * cw, r * ch), used.size))
	return out


## Draws `rect` of `src` onto `dst` (alpha over), its bottom-middle at `at`, turned by `angle` (0 = pointing up), scaled.
func _blit(dst: Image, src: Image, rect: Rect2i, at: Vector2, angle: float, scale: float, tint: Color) -> void:
	var w := rect.size.x * scale
	var h := rect.size.y * scale
	var ax := Vector2(cos(angle), sin(angle))  # the leaf's width direction
	var ay := Vector2(sin(angle), -cos(angle))  # base -> tip
	var corners := [at - ax * w * 0.5, at + ax * w * 0.5, at - ax * w * 0.5 + ay * h, at + ax * w * 0.5 + ay * h]
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p: Vector2 in corners:
		lo = lo.min(p)
		hi = hi.max(p)
	for y in range(maxi(int(lo.y), 0), mini(int(hi.y) + 1, dst.get_height())):
		for x in range(maxi(int(lo.x), 0), mini(int(hi.x) + 1, dst.get_width())):
			var d := Vector2(x, y) - at
			var u := d.dot(ax) / w + 0.5
			var v := d.dot(ay) / h
			if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
				continue
			var s := src.get_pixel(rect.position.x + int(u * (rect.size.x - 1)), rect.position.y + int((1.0 - v) * (rect.size.y - 1)))
			if s.a < 0.02:
				continue
			s = Color(s.r * tint.r, s.g * tint.g, s.b * tint.b, s.a)
			var o := dst.get_pixel(x, y)
			dst.set_pixel(x, y, o.blend(s) if o.a > 0.0 else s)


func _leaves() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	# Broad leaves: a forked twig with ~60 beech leaves fanned along it.
	var leaf := _cutout("LeafSet024", Vector2i(1024, 1024))
	var cells := _cells(leaf, 3, 3)
	var img := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	var twig := Color(0.32, 0.24, 0.16)
	var branches := [[Vector2(512, 1010), Vector2(512, 120)], [Vector2(512, 640), Vector2(200, 260)], [Vector2(512, 520), Vector2(840, 200)], [Vector2(512, 800), Vector2(150, 560)], [Vector2(512, 760), Vector2(880, 520)]]
	for b: Array in branches:
		_line(img, b[0], b[1], 7.0, twig)
	for b: Array in branches:
		var from: Vector2 = b[0]
		var to: Vector2 = b[1]
		var dir := (to - from).normalized()
		for k in 13:
			var t := 0.2 + 0.8 * float(k) / 12.0
			var p := from.lerp(to, t)
			var side := 1.0 if k % 2 == 0 else -1.0
			var ang := atan2(dir.x, -dir.y) + side * rng.randf_range(0.5, 1.1)
			var g := rng.randf_range(0.75, 1.05)
			_blit(img, leaf, cells[rng.randi() % cells.size()], p, ang, rng.randf_range(0.5, 0.7) * (1.15 - t * 0.35), Color(g, g * rng.randf_range(0.95, 1.05), g * 0.9))
		_blit(img, leaf, cells[rng.randi() % cells.size()], to, atan2(dir.x, -dir.y), 0.6, Color(0.95, 1.0, 0.9))
	_edge_bleed(img)
	img.save_png(ProjectSettings.globalize_path(OUT + "leaves_broad.png"))
	print("leaves_broad")
	# Conifer sprigs as they are (three sprigs, pointing left: base on the right).
	var needle := _cutout("LeafSet019", Vector2i(1024, 1024))
	_edge_bleed(needle)
	needle.save_png(ProjectSettings.globalize_path(OUT + "leaves_needle.png"))
	# Grass blades: nine blades in a row, base at the bottom.
	var blades := _cutout("Foliage001", Vector2i(1024, 1024))
	_edge_bleed(blades)
	blades.save_png(ProjectSettings.globalize_path(OUT + "blades.png"))
	# A palm frond: a spine along x (base on the left), leaflets out to both sides, shorter toward the tip.
	var blade_cells := _cells(blades, 9, 1).slice(0, 8)  # (the ninth is a curled, dead one)
	var frond := Image.create(1024, 512, false, Image.FORMAT_RGBA8)
	_line(frond, Vector2(0, 256), Vector2(1010, 256), 6.0, Color(0.45, 0.5, 0.25))
	for k in 46:
		var t := float(k) / 45.0
		var p := Vector2(40.0 + t * 960.0, 256.0)
		var len_s := sin(PI * (0.15 + 0.85 * t)) * 0.95 + 0.15
		for side: float in [-1.0, 1.0]:
			var a := deg_to_rad(lerpf(55.0, 35.0, t))  # leaflets sweep toward the tip
			var dir := Vector2(cos(a), side * sin(a))
			var cell: Rect2i = blade_cells[rng.randi() % blade_cells.size()]
			var g := rng.randf_range(0.8, 1.05)
			_blit(frond, blades, cell, p, atan2(dir.x, -dir.y), 0.27 * len_s, Color(g * 0.95, g, g * 0.8))
	_edge_bleed(frond)
	frond.save_png(ProjectSettings.globalize_path(OUT + "frond.png"))
	print("frond")


func _line(img: Image, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var n := int(a.distance_to(b))
	for i in n:
		var p := a.lerp(b, float(i) / float(n))
		var w := width * lerpf(1.0, 0.4, float(i) / float(n))
		for dy in range(-int(w), int(w) + 1):
			for dx in range(-int(w), int(w) + 1):
				if dx * dx + dy * dy <= w * w:
					var x := int(p.x) + dx
					var y := int(p.y) + dy
					if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
						img.set_pixel(x, y, color)


## Transparent pixels take the colour of their opaque neighbours (alpha stays 0): mipmaps of the cut-out edge stay
## green instead of fading to black.
func _edge_bleed(img: Image) -> void:
	var small := img.duplicate() as Image
	small.resize(img.get_width() / 16, img.get_height() / 16, Image.INTERPOLATE_BILINEAR)
	var w := small.get_width()
	var h := small.get_height()
	var fill := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var sum := Color(0, 0, 0, 0)
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var c := small.get_pixel(clampi(x + dx, 0, w - 1), clampi(y + dy, 0, h - 1))
					sum += Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
			fill.set_pixel(x, y, Color(sum.r / sum.a, sum.g / sum.a, sum.b / sum.a, 1.0) if sum.a > 0.001 else Color(0.2, 0.3, 0.12, 1.0))
	fill.resize(img.get_width(), img.get_height(), Image.INTERPOLATE_BILINEAR)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				var f := fill.get_pixel(x, y)
				img.set_pixel(x, y, Color(f.r, f.g, f.b, c.a))
