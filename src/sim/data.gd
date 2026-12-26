extends RefCounted
## Loads game data (abilities, NPC stats...) from the JSON files in data/.


static func load_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("Missing or invalid data file: " + path)
		return {}
	return parsed


## The same file for everybody who only READS it: read and parsed once (each person who came into view read their
## behaviour and their dialogue from the disk again).
static var _shared := {}


static func shared(path: String) -> Dictionary:
	if not _shared.has(path):
		_shared[path] = load_json(path)
	return _shared[path]
