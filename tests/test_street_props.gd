extends "res://tests/test_base.gd"
## Every kind of fountain, bench, stall roof, board and lamp gets built, has its solid shape, and towns differ.

const SP := preload("res://src/view/street_props.gd")
const SiteStyle := preload("res://src/view/site_style.gd")


func run() -> void:
	var tris := {}
	for kind: String in ["basin", "tiers", "obelisk", "star", "spouts", "trough", "pump", "well"]:
		var body := StaticBody3D.new()
		main.add_child(body)
		body.position = Vector3(0, 200, 0)
		var reach := SiteStyle.fountain(body, kind, "4_1")
		var box: AABB = (body.get_node("Fountain") as MeshInstance3D).mesh.get_aabb()
		var n := 0
		for s in (body.get_node("Fountain") as MeshInstance3D).mesh.get_surface_count():
			n += (body.get_node("Fountain") as MeshInstance3D).mesh.surface_get_arrays(s)[0].size() / 3
		tris[kind] = n
		check(box.position.y > -0.02 and box.size.y > 0.8 and box.size.y < 5.2, "%s stands on the ground (%.1f m high, %d triangles)" % [kind, box.size.y, n])
		check(n < 9000, "%s is not heavy" % kind)
		check(body.find_children("*", "CollisionShape3D", false, false).size() >= 1, "%s stops you" % kind)
		check(body.find_children("Water*", "MeshInstance3D", false, false).size() >= 1, "%s holds water" % kind)
		check(reach > maxf(box.size.x, box.size.z) / 2.0 - 1.6 and reach < 4.0, "people stand beside the %s (%.1f m)" % [kind, reach])
		body.queue_free()
	var seen := {}
	var looks := {}
	for i in 40:
		var tag := "%d_%d" % [i / 3, i % 3]
		var k := SP.fountain_kind("GenWell" + tag, [3, 12, 60][i % 3], "harbour")
		seen[k] = true
		looks["%s %d %d %d" % [k, SP.roll(tag, "bench", 5), SP.roll(tag, "lamp", 3), SP.roll(tag, "board", 3)]] = true
	check(seen.size() >= 7, "towns have different fountains (%s)" % ", ".join(seen.keys()))
	check(looks.size() >= 28, "hardly two squares look alike (%d looks in 40 towns)" % looks.size())
	check(SP.town_of("GenBench4_1_2") == "4_1" and SP.town_of("GenStall4_1_0") == "4_1" and SP.town_of("GenWell4_1") == "4_1", "a town's things belong together")
	check(SP.town_of("GenBench999_3") == "999" and SP.town_of("GenWell999") == "999", "the first town's too")
	for kind in 6:  # benches, roofs, boards and lamps of many towns: they build
		var body := StaticBody3D.new()
		body.name = "GenStall%d_1_0" % kind
		main.add_child(body)
		for i in 5:
			SP.bench(body, "GenBench%d_%d_0" % [kind, i])
			SP.stall_roof(body, "GenStall%d_%d" % [kind, i], Vector3(3.2, 2.4, 2.0), Color("#8e4a3c"))
			SP.board_top(body, "GenBoard%d_%d" % [kind, i])
		SiteStyle.lamp_post(null, body, Vector3.ZERO, Vector3(-0.42, 0, 0)) if SP.roll("%d_1" % kind, "lamp", 3) > 0 else null
		check(body.get_child_count() > 6, "town %d's things are built (%d)" % [kind, body.get_child_count()])
		body.queue_free()
