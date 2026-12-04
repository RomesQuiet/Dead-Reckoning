extends SceneTree
## Headless, REAL download (2.7 GB): AI talk = "best" on a PC without the 4B model -> the game fetches it in the
## background (llm.gd _fetch), checks it, and the next start uses it. Prints progress every 30 s.
## Godot --headless --path . --script tests/probe_download.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var llm: Node = root.get_node("Llm")
	root.get_node("Settings").values.ai_quality = "best"
	var t0 := Time.get_ticks_msec()
	llm.start()
	print("first start: tier %s (talks with the 2B while the 4B comes), download %s" % [llm.tier, llm.download])
	while llm.download not in ["done", ""] and not llm.download.begins_with("failed"):
		await create_timer(30.0).timeout
		print("  %s after %d s" % [llm.download, (Time.get_ticks_msec() - t0) / 1000])
	print("download: %s after %d s" % [llm.download, (Time.get_ticks_msec() - t0) / 1000])
	llm.stop()
	llm.start()
	while llm.status == "starting":
		await create_timer(0.5).timeout
	print("second start: tier %s, status %s" % [llm.tier, llm.status])
	llm.stop()
	quit()
