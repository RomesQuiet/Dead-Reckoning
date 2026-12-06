extends "res://tests/test_base.gd"
## Headless: the real game idling in the start town for SECONDS (env, default 90): attach `sample <pid>` to profile.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	print("PID ", OS.get_process_id())
	var s := int(OS.get_environment("SECONDS")) if OS.get_environment("SECONDS") != "" else 90
	var t := Time.get_ticks_msec()
	await wait(s * 60)
	var C = load("res://src/view/npcs/character.gd")
	print("PATHS plans %d, %d ms; partial %d, %d ms; over %d ms" % [C.PROF[0], C.PROF[1] / 1000, C.PROF[2], C.PROF[3] / 1000, Time.get_ticks_msec() - t])
