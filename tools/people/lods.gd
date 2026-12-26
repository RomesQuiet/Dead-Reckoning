extends SceneTree
## Lighter versions of every piece of a person for further away, by Godot's own mesh simplifier (same points, fewer triangles).
## Godot --headless --path . --script tools/people/lods.gd -- <work folder>   (reads people_raw.bin, writes lods.json + lods.bin)


func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var b := FileAccess.get_file_as_bytes(dir + "/people_raw.bin")
	var n := b.decode_u32(4)
	var head: Dictionary = JSON.parse_string(b.slice(8, 8 + n).get_string_from_utf8())
	var base := 8 + n
	var out := {}
	var ints := PackedInt32Array()
	for name: String in head.pieces:
		var p: Dictionary = head.pieces[name]
		if p.has("lods"):
			continue
		var k := int(p.points)
		var f := b.slice(base + int(p.pos[0]), base + int(p.pos[0]) + k * 12).to_float32_array()
		var u := b.slice(base + int(p.uv[0]), base + int(p.uv[0]) + k * 8).to_float32_array()
		var v := PackedVector3Array(); v.resize(k)
		var nn := PackedVector3Array(); nn.resize(k)
		var uv := PackedVector2Array(); uv.resize(k)
		for i in k:
			v[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
			uv[i] = Vector2(u[i * 2], u[i * 2 + 1])
			var a := base + int(p.nrm[0]) + i * 4
			nn[i] = Vector3(b.decode_s8(a), b.decode_s8(a + 1), b.decode_s8(a + 2)).normalized()
		var t := PackedInt32Array(); t.resize(int(p.tris[1]))
		for i in t.size():
			t[i] = b.decode_u16(base + int(p.tris[0]) + i * 2)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = nn
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = t
		var m := ImporterMesh.new()
		m.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		m.generate_lods(25.0, 60.0, [])
		var rows := []
		for i in m.get_surface_lod_count(0):
			var l := m.get_surface_lod_indices(0, i)
			rows.append([m.get_surface_lod_size(0, i), ints.size(), l.size()])
			ints.append_array(l)
		out[name] = rows
	var o := FileAccess.open(dir + "/lods.bin", FileAccess.WRITE)
	o.store_buffer(ints.to_byte_array())
	o.close()
	var j := FileAccess.open(dir + "/lods.json", FileAccess.WRITE)
	j.store_string(JSON.stringify(out))
	j.close()
	for name: String in ["m_head", "m_shirt", "m_coat", "m_hair_short02", "f_skirt"]:
		print(name, " ", int(head.pieces[name].tris[1]) / 3, " -> ", out[name].map(func(r: Array) -> String: return "%d@%.4f" % [int(r[2]) / 3, r[0]]))
	quit()
