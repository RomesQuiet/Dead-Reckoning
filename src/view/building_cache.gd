extends RefCounted
## Houses worked out once stay worked out (developer, 2026-12-14: "brick building code, stored in RAM and on disk
## when saved"): each house's wall mesh (facade.gd) by its name and shape. In memory for the whole session; on disk
## when you save (SaveGame), one file per world. The builder code is part of the file name: change it and old files
## are ignored. Safe to call from worker threads.

const KEEP_WORLDS := 3  ## older worlds' files are deleted


static var dir := "user://buildings"  ## tests point this elsewhere
static var _world := ""
static var _data := {}  ## house key -> {"wall": mesh arrays, "stone": mesh arrays}
static var _dirty := false
static var _lock := Mutex.new()


## The world these heights belong to. The ground's own code is part of the name: change it and old files are ignored.
static func open(world_seed: int, builder: int, islands: Array) -> void:
	var code: String = (load("res://src/view/facade.gd") as GDScript).source_code
	var world := "%d_%d_%d" % [world_seed, builder, hash([code, islands])]  # (a test world has other islands)
	if world == _world:
		return  # (the same world again: what is in memory still holds)
	_world = world
	_data = {}
	_dirty = false
	var f := FileAccess.open_compressed(_path(), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f:
		var read: Variant = f.get_var()
		if read is Dictionary:
			_data = read


static func fetch(key: String) -> Variant:
	_lock.lock()
	var found: Variant = _data.get(key)
	_lock.unlock()
	return found


static func keep(key: String, value: Variant) -> void:
	_lock.lock()
	_data[key] = value
	_dirty = true
	_lock.unlock()


static func size() -> int:
	return _data.size()


static func save() -> void:
	if _world == "" or not _dirty:
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var temp := _path() + ".tmp"
	var f := FileAccess.open_compressed(temp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return
	_lock.lock()
	f.store_var(_data)
	_dirty = false
	_lock.unlock()
	f.close()
	DirAccess.rename_absolute(temp, _path())
	_prune()


## Forgets what is in memory (tests, to read the file back).
static func close() -> void:
	_world = ""
	_data = {}
	_dirty = false


static func _path() -> String:
	return "%s/%s.bin" % [dir, _world]


static func _prune() -> void:
	var files := Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool: return n.ends_with(".bin"))
	files.sort_custom(func(a: String, b: String) -> bool: return FileAccess.get_modified_time(dir + "/" + a) > FileAccess.get_modified_time(dir + "/" + b))
	for n: String in files.slice(KEEP_WORLDS):
		DirAccess.remove_absolute(dir + "/" + n)
