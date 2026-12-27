extends RefCounted
## Ground worked out once stays worked out (developer, 2026-12-10: "keep the terrain of the map in the ram, or in
## the disk when the player saves, so it isn't always loading"). What is kept is the slow part: the heights (a chunk
## is ~10 KB of them; the mesh is rebuilt from them quickly). In memory for the whole session; on disk when you
## save, one file per world. Safe to call from worker threads.

const KEEP_WORLDS := 3  ## older worlds' files are deleted

enum Kind { CHUNK, MID, FINE, FAR, COAST, RELIEF, CHART }  ## (COAST, RELIEF: the old map's; kept so older files still read)

static var dir := "user://terrain"  ## tests point this elsewhere
static var _world := ""
static var _data := {}  ## Vector3i(kind, x, y) -> packed array
static var _dirty := false
static var _lock := Mutex.new()


## The world these heights belong to. The ground's own code is part of the name: change it and old files are ignored.
static func open(world_seed: int, builder: int, islands: Array) -> void:
	var code: String = (load("res://src/sim/terrain.gd") as GDScript).source_code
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


static func fetch(kind: Kind, x: int, y: int = 0) -> Variant:
	_lock.lock()
	var found: Variant = _data.get(Vector3i(kind, x, y))
	_lock.unlock()
	return found


static func keep(kind: Kind, x: int, y: int, value: Variant) -> void:
	_lock.lock()
	_data[Vector3i(kind, x, y)] = value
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
