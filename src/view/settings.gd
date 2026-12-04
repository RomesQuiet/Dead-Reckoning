extends Node
## Autoload "Settings": player options, saved in user://settings.json, applied at once.
## Also registers the Portuguese text table (data/text/pt_PT.json): code calls tr with the English text,
## and English needs no table (the key IS the English text). Example: tr\(<the English line>\).

const Data := preload("res://src/sim/data.gd")
var path := "user://settings.json"  ## tests point this elsewhere so they never touch your real settings
const LANGUAGES := ["en", "pt_PT"]
const AI_QUALITY := ["auto", "low", "high", "best", "off"]
const DEPTHS := ["off", "light", "deep"]
const CROWDS := {"few": 6, "normal": 10, "many": 16}  ## islanders with a body near you (each costs frame rate)
const PEOPLE_DETAIL := ["high", "low"]  ## high: realistic people (Quaternius); low: simple KayKit ones (much cheaper)
const TALK_CHOICES := ["few", "all", "off"]  ## few: only what fits right now (the rest you just say); off: you only type
const DEFAULTS := {"language": "en", "mouse_sensitivity": 0.003, "volume": 0.8, "ai_quality": "auto", "simulation_depth": "light", "crowds": "normal", "talk_choices": "few", "people_detail": "high"}

## Chosen when you make a new world, saved with it: they change how that world is simulated, so changing them later
## asks first (src/view/menu/menu_ui.gd world_rows). Each save brings its own back (save_game.gd).
const WORLD_KEYS := ["simulation_depth", "crowds", "talk_choices"]
var values: Dictionary = DEFAULTS.duplicate()


func _enter_tree() -> void:
	get_tree().root.theme = preload("res://src/view/ui_theme.gd").make()  # one look for all UI
	for locale: String in LANGUAGES:
		var table := Translation.new()
		table.locale = locale
		var texts := Data.load_json("res://data/text/%s.json" % locale)
		for key: String in texts:
			if not key.begins_with("_"):
				table.add_message(key, texts[key])
		TranslationServer.add_translation(table)
	load_file()
	apply()


func load_file() -> void:
	values = DEFAULTS.duplicate()
	var json := JSON.new()
	if FileAccess.file_exists(path) and json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
		var d: Dictionary = json.data
		if d.get("language") in LANGUAGES:
			values.language = d.language
		if d.get("ai_quality") in AI_QUALITY:
			values.ai_quality = d.ai_quality
		if d.get("simulation_depth") in DEPTHS:
			values.simulation_depth = d.simulation_depth
		if d.get("crowds") in CROWDS:
			values.crowds = d.crowds
		if d.get("talk_choices") in TALK_CHOICES:
			values.talk_choices = d.talk_choices
		if d.get("people_detail") in PEOPLE_DETAIL:
			values.people_detail = d.people_detail
		if d.get("mouse_sensitivity") is float:
			values.mouse_sensitivity = clampf(d.mouse_sensitivity, 0.0005, 0.01)
		if d.get("volume") is float:
			values.volume = clampf(d.volume, 0.0, 1.0)


func world_state() -> Dictionary:
	var out := {}
	for k: String in WORLD_KEYS:
		out[k] = values[k]
	return out


## A save's world settings (an older save without them keeps the current ones). Unknown values are ignored.
func load_world(d: Variant) -> void:
	if not d is Dictionary:
		return
	if d.get("simulation_depth") in DEPTHS:
		values.simulation_depth = d.simulation_depth
	if d.get("crowds") in CROWDS:
		values.crowds = d.crowds
	if d.get("talk_choices") in TALK_CHOICES:
		values.talk_choices = d.talk_choices


## Tests call this so a player's saved settings (e.g. Portuguese, AI off) can't change test results.
func reset_to_defaults() -> void:
	values = DEFAULTS.duplicate()
	apply()


func set_value(key: String, value: Variant) -> void:
	var old: Variant = values.get(key)
	values[key] = value
	apply()
	save_file()
	if key == "ai_quality" and old != value and has_node("/root/Llm"):
		var llm := get_node("/root/Llm")
		llm.stop()
		llm.start()  # restart with the new model size (or stay off)


func save_file() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(values, "\t"))


func apply() -> void:
	TranslationServer.set_locale(values.language)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(values.volume, 0.0001)))
	if is_inside_tree():
		var player := get_tree().get_first_node_in_group("player")
		if player:
			player.mouse_sensitivity = values.mouse_sensitivity
