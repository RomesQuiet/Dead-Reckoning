extends RefCounted
## Loads game data (abilities, NPC stats...) from the JSON files in data/.


static func load_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("Missing or invalid data file: " + path)
		return {}
	return parsed
