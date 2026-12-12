extends RefCounted
## Save files: one JSON per slot in user:// (on macOS: ~/Library/Application Support/Godot/app_userdata/...).
## Holds SIM state only (positions, health, memories), never scene/visual data, so old saves survive scene edits.
## Format: {"save_version": 1, "player": {...}, "boats": {name: {...}}, "characters": {name: {...}}}.
## A save file is outside data the game controls (players can edit it), so everything read back is checked.

const VERSION := 1


## Writes atomically: a crash mid-save never destroys the previous save.
static func write(path: String, data: Dictionary) -> Error:
	data.save_version = VERSION
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data))  # (compact: a full world's save is tens of MB)
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))


## Returns the save, or {"error": "<why>"} if it's missing, broken or from a newer game version.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "no save yet"}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {"error": "save file is damaged"}
	var data: Dictionary = json.data
	var version: Variant = data.get("save_version")
	if not (version is float or version is int):
		return {"error": "save file has no version"}
	if int(version) > VERSION:
		return {"error": "save is from a newer game version (%d)" % int(version)}
	# Older versions: upgrade here, one step per version, when VERSION goes up.
	return data


static func vec_to(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


## Falls back if the value isn't 3 numbers.
static func vec_from(value: Variant, fallback: Vector3) -> Vector3:
	if value is Array and value.size() == 3 and value.all(func(n: Variant) -> bool: return n is float or n is int):
		return Vector3(value[0], value[1], value[2])
	return fallback


static func memory_to(memory: RefCounted) -> Array:
	return memory.entries.duplicate(true)


## Replaces the memory with the saved entries, skipping any malformed one.
static func memory_from(memory: RefCounted, value: Variant) -> void:
	memory.entries.clear()
	if not value is Array:
		return
	for e: Variant in value:
		if e is Dictionary and e.get("event") is String and e.get("about") is String and (e.get("weight") is float or e.get("weight") is int):
			var entry := {"event": e.event, "about": e.about, "weight": float(e.weight)}  # as saved: not remember() (that would scale insults again)
			if e.get("minutes") is float or e.get("minutes") is int:
				entry.minutes = float(e.minutes)  # keep its real age, so fading continues
			memory.entries.append(entry)


static func number(value: Variant, fallback: float) -> float:
	return float(value) if value is float or value is int else fallback


## A saved {item id: count} bag, checked: only text ids and whole positive counts survive.
static func counts(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for k: Variant in value:
			var n := int(number(value[k], 0.0))
			if k is String and n > 0:
				out[k] = mini(n, 999)
	return out
