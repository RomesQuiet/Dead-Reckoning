extends SceneTree
## NOT headless: only the loading of the models and pictures behind the loading screen, as world_gen does it (a crash
## here came about once in ten starts). Run it many times through tests/hidden.ps1.


func _init() -> void:
	await process_frame
	var props: GDScript = load("res://src/view/props.gd")
	var t := Time.get_ticks_msec()
	props.ask()
	OS.delay_msec(int(OS.get_environment("WAIT")))
	props.warm()
	print("WARMED ", props._mesh.size(), " in ", Time.get_ticks_msec() - t)
	quit()
