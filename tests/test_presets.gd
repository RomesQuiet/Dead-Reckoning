extends "res://tests/test_base.gd"
## Graphics presets (2026-12-14, developer: "presets for weaker PCs"): a preset sets every one of its rows; changing
## one row by hand makes it "custom"; "light and reflections" switches the sky's screen effects.


func run() -> void:
	var s: Node = root.get_node("Settings")
	s.path = "user://test_settings.json"
	s.set_value("preset", "low")
	check(s.values.shadows == "low" and s.values.crowds == "few" and s.values.water == "low" and s.values.post_fx == "low" and s.values.resolution_3d == "70%", "Low sets short shadows, few people, water low, effects low, 70% 3D resolution")
	s.set_value("preset", "ultra")
	check(s.values.shadows == "ultra" and s.values.view_distance == "far" and s.values.resolution_3d == "100%", "Ultra sets far view, ultra shadows, full resolution")
	s.set_value("shadows", "ultra")
	check(s.values.preset == "ultra", "setting a row to the preset's own value keeps the preset")
	s.set_value("shadows", "low")
	check(s.values.preset == "custom", "changing a row by hand makes it Custom")
	var env := Environment.new()
	s.values.post_fx = "low"
	s.apply_post(env)
	var low_ok: bool = not env.ssr_enabled and not env.ssao_enabled
	s.values.post_fx = "high"
	s.apply_post(env)
	check(low_ok and env.ssr_enabled and env.ssao_enabled and env.volumetric_fog_enabled, "light and reflections: low turns reflections and shade off, high on")
	s.reset_to_defaults()
