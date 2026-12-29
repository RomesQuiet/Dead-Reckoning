extends "res://tests/test_base.gd"
## How smooth it is on the way (2026-12-28): 35 s of moving through the real game, every frame timed; prints fps, percentiles and what the
## slow frames were busy with. WHERE=start|city|sea, MINE=1 = the settings in user://settings.json, WHO=1 = also times every script's
## calls (then the frame as a whole is slower), SECONDS=35, WORK=ms = name
## the frames in which this thread WORKED longer than that (right even while other programs run), OVER=ms a call must take to be named (3).
## POPULATION_MAX=1000000 Godot --path . --script tests/probe_smooth.gd      (hidden.ps1; headless with WHO=1 for the scripts alone)

var _list := {}
var _off_f: Array = []
var _off_p: Array = []
var _ph := {}
var _ph_t := 0
var _ph_c := 0
var mem: RefCounted = load("res://src/bridge/MemoryBridge.cs").new()
var _hands := {}  ## LIST=1: which script hands how many things over to C# (its list doubles = a hitch)
var _stops: Array = []  ## every time .NET stopped the game
var _given := 0.0
var _made := 0.0
var _big: Array = []  ## frames in which .NET handed out over 1 MB (on any thread)
var _work := {}  ## of each phase, the ms this thread really worked (the rest: waiting, or another program had the processor)
var _per_ms := 1.0  ## cycles in a ms
var _in := "rest"
var _tot := {}
var _sum := {}
var _slow := {}
var _mir := {}
var _came: Array = []
var _went: Array = []
var _now: Array = []  ## slow calls of this frame
var _over := 3000.0
var _count := OS.has_environment("LIST")
var gc: RefCounted = load("res://src/bridge/LivingBridge.cs").new()


## Stands first or last in the line of nodes of a frame: what comes before all of them (signals), between, and after (timers, tweens, freeing).
class Post extends Node:
	var owner_: SceneTree
	var name_ := ""

	func _process(_d: float) -> void:
		owner_._phase(name_)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var where := OS.get_environment("WHERE")
	var settings: Node = root.get_node("Settings")
	if OS.has_environment("MINE"):
		var mine: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		settings.path = "user://probe_settings.json"
		for k: String in mine:
			if settings.values.has(k):
				settings.values[k] = mine[k]
	if OS.get_environment("PRESET") != "":
		settings.path = "user://probe_settings.json"
		settings.set_value("preset", OS.get_environment("PRESET"))
	settings.values.vsync = "off"
	settings.apply()
	settings.apply_scene()
	if OS.has_environment("OVER"):
		_over = float(OS.get_environment("OVER")) * 1000.0
	var gen: Node = main.get_node("Generated")
	await wait(60)
	player.god = true
	var from := Vector2(player.global_position.x, player.global_position.z)
	var way := Vector2(5.0, 0.0)
	if where == "city":
		var best: Dictionary = {}
		for isl: Dictionary in gen.world.islands:
			for t: Dictionary in isl.get("towns", []):
				if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
					best = t
		from = Vector2(best.pos[0], best.pos[1]) - Vector2(90.0, 0.0)
	elif where == "sea" and OS.has_environment("ASHORE"):
		player.global_position = boat.global_position + Vector3(2.2, 1, 0)
		player._toggle_boat()
	elif where == "sea":
		var isl: Dictionary = gen.world.islands[1]
		from = Vector2(isl.pos[0] - 250.0, isl.pos[1] + float(isl.radius) + 150.0)
		way = Vector2(9.0, 0.0)
		boat.global_position = Vector3(from.x, boat.global_position.y, from.y)
		player.global_position = boat.global_position + Vector3(2.2, 1, 0)
		player._toggle_boat()
	if where != "sea":
		gen.terrain.stream_around(from, 999)
		player.global_position = Vector3(from.x, gen.terrain.terrain.height(from.x, from.y) + 1.0, from.y)
	var c0: int = gc.Cycles()  # (the most cycles any 5 ms of plain counting gets: undisturbed)
	for k in 20:
		var a0 := Time.get_ticks_usec()
		c0 = gc.Cycles()
		while Time.get_ticks_usec() - a0 < 5000:
			pass
		_per_ms = maxf(_per_ms, (gc.Cycles() - c0) / 5.0)
	var spans: GDScript = load("res://src/sim/spans.gd")
	var mir: Node = null
	for c: Node in gen.get_node("Sky").get_children():
		if c.get_script() and c.get_script().resource_path.ends_with("mirrors.gd"):
			mir = c
	spans.on = true
	node_added.connect(func(n: Node) -> void:
		if _came.size() < 60:
			_came.append(str(n.name).rstrip("0123456789_").left(16)))
	node_removed.connect(func(n: Node) -> void:
		if _went.size() < 60:
			_went.append(str(n.name).rstrip("0123456789_").left(16)))
	var who := OS.has_environment("WHO")
	physics_frame.connect(func() -> void:
		_phase("steps")
		if who:
			_tick(true))
	process_frame.connect(func() -> void:
		_phase("signal")
		if who:
			_tick(false))
	for k: Array in [[-100000, "process"], [100000, "after"]]:
		var post := Post.new()
		post.owner_ = self
		post.name_ = k[1]
		post.process_priority = k[0]
		post.process_mode = Node.PROCESS_MODE_ALWAYS
		root.add_child(post)
	RenderingServer.frame_pre_draw.connect(_phase.bind("draw"))
	RenderingServer.frame_post_draw.connect(_phase.bind("rest"))
	if who:
		_walk(root)
		node_added.connect(_known)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 18000:  # (it settles)
		await process_frame
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	_sum.clear()
	_slow.clear()
	var all: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var lines: Array = []
	var length := float(OS.get_environment("SECONDS")) if OS.has_environment("SECONDS") else 35.0
	t0 = Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var g0: Array = gc.Gc()
	_given = gc.Allocated()
	_made = _given
	var given0 := _given
	var list0: int = mem.Tracked()
	_hands.clear()
	var gall: float = g0[3]
	var ticks := Engine.get_physics_frames()
	var tick0 := ticks
	var pl := pipes()
	_ph.clear()
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var ashore := OS.has_environment("ASHORE")  # (sea: lies at the start dock, steps off and on again every 3 s, and names the frames after each)
	var stepped := 0
	var steps_: Array[String] = []  # (told at the end: writing the log can make the game wait)
	var after := 99
	while Time.get_ticks_msec() - t0 < length * 1000.0:
		after += 1
		if ashore and Time.get_ticks_msec() - t0 > (stepped + 1) * 3000:
			stepped += 1
			after = 0
			var ta := Time.get_ticks_usec()
			if player._boat == null:
				player.global_position = boat.global_position + Vector3(2.2, 1, 0)
			player._toggle_boat()
			steps_.append("STEP %s at %.1f s: %.1f ms" % ["on" if player._boat else "off", (Time.get_ticks_msec() - t0) / 1000.0, (Time.get_ticks_usec() - ta) / 1000.0])
		var dt := (Time.get_ticks_usec() - last) / 1000000.0
		if ashore:
			pass
		elif where == "sea":
			boat.global_position += Vector3(way.x, 0.0, way.y) * minf(dt, 0.1)
		else:
			from += way * minf(dt, 0.1)
			player.global_position = Vector3(from.x, gen.terrain.terrain.height(from.x, from.y) + 0.05, from.y)
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		all.append(ms)
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		var gg: Array = gc.Gc()
		var g: float = gg[3]
		var made: float = gc.Allocated()
		if made - _made > 1048576.0:
			_big.append([(made - _made) / 1048576.0, "%.1f s: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, ", ".join(spans.frame)]])
		_made = made
		if g - g0[3] > 0.5:
			_stops.append("%.1f ms gen %d after %.0f MB" % [g - g0[3], 2 if gg[2] > g0[2] else (1 if gg[1] > g0[1] else 0), (gc.Allocated() - _given) / 1048576.0])
			_given = gc.Allocated()
		g0 = [gg[0], gg[1], gg[2], g0[3], gg[4]]
		var n := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		var work: float = _work.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0)
		if (work if OS.has_environment("WORK") else ms) > (float(OS.get_environment("WORK")) if OS.has_environment("WORK") else 25.0) or after < 5:
			lines.append([work if OS.has_environment("WORK") else ms, ("off+%d " % after if after < 5 else "") + "HITCH %5.1f s %5.0f ms | steps %.1f (%d) signal %.1f process %.1f after %.1f draw %.1f rest %.1f | gpu %.1f | .NET stop %.1f | nodes %+d | pipelines %+d | %s" % [(Time.get_ticks_msec() - t0) / 1000.0, ms, _ph.get("steps", 0.0), Engine.get_physics_frames() - ticks, _ph.get("signal", 0.0), _ph.get("process", 0.0), _ph.get("after", 0.0), _ph.get("draw", 0.0), _ph.get("rest", 0.0), gpu[-1],
				g - g0[3], n - nodes, pipes() - pl, ", ".join(spans.frame + _now) + " | mirror %d | came %s | went %s | WORKED %s" % [mir._since if mir else -9, ",".join(_came.slice(0, 5)), ",".join(_went.slice(0, 4)), ", ".join(_work.keys().map(func(k: String) -> String: return "%s %.1f" % [k, _work[k]]))]]])
		if mir:
			var k := mini(mir._since, 9)
			var b: Array = _mir.get_or_add(k, [0, 0.0, 0.0, 0.0])
			b[0] += 1
			b[1] += ms
			b[2] += float(_ph.get("draw", 0.0))
			b[3] = maxf(b[3], float(_ph.get("draw", 0.0)))
		for k: String in _ph:
			_tot[k] = float(_tot.get(k, 0.0)) + _ph[k]
		_ph.clear()
		_work.clear()
		pl = pipes()
		_now.clear()
		spans.frame.clear()
		_came.clear()
		_went.clear()
		g0[3] = g
		ticks = Engine.get_physics_frames()
		nodes = n
	var s: Array = all.duplicate()
	s.sort()
	var total: float = s.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	cpu.sort()
	gpu.sort()
	print("SMOOTH %-6s %5.1f fps | median %.1f, 95%% %.1f, 99%% %.1f, worst %.0f ms | over 25 ms: %d, over 50: %d of %d | draw cpu %.1f gpu %.1f (95%% %.1f) | .NET stops %.0f ms | %dk triangles, %d draws, %s" % [where, 1000.0 * s.size() / total, s[s.size() / 2], s[int(s.size() * 0.95)], s[int(s.size() * 0.99)], s[-1],
		s.filter(func(a: float) -> bool: return a > 25.0).size(), s.filter(func(a: float) -> bool: return a > 50.0).size(), s.size(), cpu[cpu.size() / 2], gpu[gpu.size() / 2], gpu[int(gpu.size() * 0.95)], float(gc.Gc()[3]) - gall,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), root.size])
	for l: String in steps_:
		print(l)
	print("STOPS %d: %s | .NET holds %.0f MB" % [_stops.size(), "; ".join(_stops), gc.Gc()[4]])
	var held := [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)]
	var top := _hands.keys()
	top.sort_custom(func(a: String, b: String) -> bool: return _hands[a] > _hands[b])
	print("STOPS on the list: %d, at the start %d; from %s" % [mem.Tracked(), list0, ", ".join(top.slice(0, 9).map(func(k: String) -> String: return "%s %d" % [k, _hands[k]]))])
	_big.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("STOPS %d frames made over 1 MB: " % _big.size(), "; ".join(_big.slice(0, 14).map(func(b: Array) -> String: return "%.0f MB at %s" % b)))
	print("STOPS .NET made %.0f MB on the way" % ((gc.Allocated() - given0) / 1048576.0))
	gen.population.Tidy()
	await process_frame
	await process_frame
	print("STOPS waiting to be cleared away: %.0f MB of memory, %.0f MB on the card, %d resources, %d objects" % [held[0] - Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, held[1] - Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, held[2] - Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), held[3] - Performance.get_monitor(Performance.OBJECT_COUNT)])
	print("PHASES a frame: ", ", ".join(_tot.keys().map(func(k: String) -> String: return "%s %.2f" % [k, _tot[k] / all.size()])), " | steps a frame %.2f" % (float(Engine.get_physics_frames() - tick0) / all.size()))
	for k in range(-1, 10):
		if _mir.has(k):
			print("PHASES mirror %d: %d frames, %.1f ms, draw %.1f, worst draw %.1f" % [k, _mir[k][0], _mir[k][1] / _mir[k][0], _mir[k][2] / _mir[k][0], _mir[k][3]])
	lines.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for l: Array in lines.slice(0, 60 if ashore else 25):
		print(l[1])
	if who:
		var keys := _sum.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return _sum[a] > _sum[b])
		for k: String in keys.slice(0, 22):
			var per: float = _sum[k] / 1000.0 / (float(Engine.get_physics_frames() - tick0) if k.ends_with("physics") else float(all.size()))
			print("WHO %-34s %.3f ms a %s" % [k, per, "step" if k.ends_with("physics") else "frame"])
		var sl := _slow.keys()
		sl.sort_custom(func(a: String, b: String) -> bool: return _slow[a][1] > _slow[b][1])
		for k: String in sl.slice(0, 20):
			print("SLOW %-34s %3d times, worst %.1f ms" % [k, _slow[k][0], _slow[k][1] / 1000.0])


## Every script's step is called here with a stopwatch, just before the engine would do it; the engine's own call is held back by
## switching the node off until the end of its phase (so who goes to sleep, sleeps).
func _tick(physics: bool) -> void:
	_wake()
	for n: Variant in _list.keys():
		if not is_instance_valid(n):
			_list.erase(n)
			continue
		if not n.is_inside_tree() or not (n.is_physics_processing() if physics else n.is_processing()):
			continue
		var s: Script = n.get_script()
		if s == null or not n.has_method("_physics_process" if physics else "_process") or not n.can_process():
			continue
		var n0: int = mem.Tracked() if _count else 0
		var t := Time.get_ticks_usec()
		if physics:
			n._physics_process(1.0 / 60.0)
		else:
			n._process(root.get_process_delta_time())
		var d := Time.get_ticks_usec() - t
		if _count:
			var hk: String = s.resource_path.get_file() + (" physics" if physics else "")
			_hands[hk] = int(_hands.get(hk, 0)) + mem.Tracked() - n0
		if is_instance_valid(n):
			if physics and n.is_physics_processing():
				n.set_physics_process(false)
				_off_f.append(n)
			elif not physics and n.is_processing():
				n.set_process(false)
				_off_p.append(n)
		var key: String = s.resource_path.get_file() + (" physics" if physics else "")
		_sum[key] = int(_sum.get(key, 0)) + d
		if d > _over:
			var was: Array = _slow.get(key, [0, 0])
			_slow[key] = [was[0] + 1, maxi(was[1], d)]
			var more := ""
			if key.begins_with("character"):
				more = " [%s %s role %s plan %.1f ms route %d model %s d %.0f bubble '%s' doing %s errand %s]" % [n.name, n.action, n.role, float(n.get("_plan_us")) / 1000.0, n.get("_route").size(), n.has_model(), n.global_position.distance_to(player.global_position), str(n._bubble.text).left(20) if n.get("_bubble") else "", n.doing, n.pastime.kind if n.pastime else ""]
			elif s.resource_path == "":
				more = " [%s: %s]" % [n.get_path(), s.source_code.left(60) if "source_code" in s else s.get_class()]
			_now.append("%s %.1f%s" % [key, d / 1000.0, more])


func _wake() -> void:
	for n: Variant in _off_f:
		if is_instance_valid(n):
			n.set_physics_process(true)
	for n: Variant in _off_p:
		if is_instance_valid(n):
			n.set_process(true)
	_off_f.clear()
	_off_p.clear()


func _known(n: Node) -> void:
	if n != self and n.get_script() != null and (n.has_method("_process") or n.has_method("_physics_process")):
		_list[n] = true


func _walk(n: Node) -> void:
	_known(n)
	for c in n.get_children():
		_walk(c)


## The phases of a frame: "steps" (scripts of the physics steps + Jolt), "process", "draw", "rest" (the engine's own, waiting for the card).
func _phase(name: String) -> void:
	var t := Time.get_ticks_usec()
	_ph[_in] = float(_ph.get(_in, 0.0)) + (t - _ph_t) / 1000.0
	var c: int = gc.Cycles()
	_work[_in] = float(_work.get(_in, 0.0)) + (c - _ph_c) / _per_ms
	_ph_c = c
	_ph_t = t
	_in = name


func pipes() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))
