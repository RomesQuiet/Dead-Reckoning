extends SceneTree
## Does every script still compile? (seconds; run it after any edit: `Godot --headless --path . --script tests/parse.gd`)
## Prints each script that doesn't and "PARSE: PASS" or "PARSE: FAIL".


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	var bad := 0
	var all := _files("res://src")
	for f in all:
		var s := load(f) as GDScript
		if s == null or not s.can_instantiate():
			print("DOESN'T COMPILE  ", f)
			bad += 1
	print("PARSE: %s (%d scripts)" % ["PASS" if bad == 0 else "FAIL", all.size()])
	quit(1 if bad else 0)


func _files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir + "/" + d))
	return out
