extends Node
## Runs the local language model (llama.cpp's llama-server + a small model from llm/) next to the game
## and talks to it over http://127.0.0.1. Autoload "Llm". Settings and the global "orders" for every
## character live in data/llm/config.json ("quality": "off" turns AI talk off; scripted dialogue still works).
## Offline: the server only listens on this computer. Model size/threads per PC: src/sim/llm_setup.gd.
## GPU: the Windows build (Vulkan) puts what fits on the graphics card, always leaving 2 GB of VRAM for
## the game; with a weak/no GPU it runs on the CPU. macOS Intel build = CPU only.

const Data := preload("res://src/sim/data.gd")
const LlmSetup := preload("res://src/sim/llm_setup.gd")

var config: Dictionary = Data.load_json("res://data/llm/config.json")
var status: String = "off"  ## "off" | "starting" | "ready" | "failed: <why>"
var tier: String = ""  ## "high" | "best" (see llm_setup.gd)
var download: String = ""  ## the 4B model, fetched once in the background: "" | "34%" | "checking" | "done" | "failed: <why>"
var gpu := 0  ## model layers on the graphics card now (99 = all)
var _card := 0  ## the card's memory, MB
var _look_left := 150.0
var _end := -1  ## the token that ends a turn
var lately := {}  ## the server's own times for the last answer (tests/probe_talk_player.gd prints them)
var _pid: int = -1
var _download: HTTPRequest
var _round := 0  ## a stop() ends any start() still waiting
var _again := 0.0  ## seconds until the server comes back after make_room()
var _area := 0  ## the window's pixels, last seen


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # must answer while the dialogue box pauses the world
	# The server is NOT started here any more (2026-12-17): the world starts it once it has loaded (shader_warmup.gd
	# _finish; tests start it themselves). At the title screen the game used little video memory, so --fit-target gave
	# the AI nearly all of it, then the world grew into it and the card ran over (8 GB: AI 3.0, desktop 2.5, game 1.7,
	# Steam 1.0): the driver paged memory and the game froze for ~25 s at random. Started after the world, the AI fits
	# itself round what the game really uses.
	# A server left by a crash is ended HERE, before the world loads: its 3 GB made the next start crash too (2027-01-02).
	if OS.get_environment("DR_NO_AI") == "":
		_sweep()
	get_tree().root.size_changed.connect(_resized)


func _resized() -> void:
	var size := get_tree().root.size
	if _area > 0 and size.x * size.y > _area:
		make_room()
	_area = size.x * size.y


## The picture is about to need more of the card (a bigger window, FSR 2, Ultra): the AI gets off it, then fits itself
## round what is left. A full card crashes the game inside Godot (its FSR 2 cannot take "out of memory").
func make_room() -> void:
	if status == "starting" or (status == "ready" and gpu > 0):
		stop()
		_again = 5.0


func is_ready() -> bool:
	return status == "ready"


## Starts the server in the background and waits (async) until it answers.
func start() -> void:
	if status in ["starting", "ready"] or OS.get_environment("DR_NO_AI") != "":  # (picture and speed probes run without it: tests/hidden.ps1)
		return
	_sweep()
	var ram_gb: float = OS.get_memory_info().physical / 1073741824.0
	var with_setting := config.duplicate()
	with_setting.quality = Settings.values.ai_quality  # the player's choice (Settings menu) wins over the data default
	tier = LlmSetup.pick_tier(with_setting, ram_gb, OS.get_processor_count())
	if tier == "off":
		status = "failed: turned off in Settings (AI talk: off)"
		return
	if not config.servers.has(OS.get_name()):
		status = "failed: no AI server for %s yet" % OS.get_name()
		return
	if config.tiers[tier].has("url") and not FileAccess.file_exists(config.tiers[tier].model):
		_fetch(config.tiers[tier])  # first run: get it in the background...
		tier = "high"  # ...and talk with the 2B meanwhile
	var server := real_path(config.servers[OS.get_name()])
	# Windows Smart App Control blocks unsigned programs: use the signed server (from Ollama) when it is there.
	if OS.get_name() == "Windows" and FileAccess.file_exists(real_path(config.get("windows_signed", ""))):
		server = real_path(config.windows_signed)
	var model := real_path(config.tiers[tier].model)
	if not FileAccess.file_exists(server) or not FileAccess.file_exists(model):
		status = "failed: missing llm/ files (Git LFS not pulled?)"
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(KEPT))
	status = "starting"
	_round += 1
	var mine := _round
	gpu = await _layers(server, 0)
	if mine != _round:
		return  # (stopped meanwhile)
	OS.set_environment("LLAMA_ARG_CACHE_RAM", str(int(config.cache_ram_mb)))  # (env, not a flag: an older server ignores it)
	config.port = _free_port(int(config.port))
	_pid = OS.create_process(server, ["-m", model, "--host", "127.0.0.1", "--port", str(config.port),
		"-t", str(LlmSetup.threads(OS.get_processor_count())), "-c", str(config.context), "-np", "2",
		"--fit-target", str(config.keep_vram_free_mb), "-ngl", str(gpu), "--log-disable", "--no-webui", "--slot-save-path", ProjectSettings.globalize_path(KEPT),
		"--reasoning-budget", "0"])  # no hidden "thinking" before answering (2026-12-13: LFM2.5 ignored enable_thinking and spent every word on it)
	var note := FileAccess.open(LEFT, FileAccess.WRITE)
	if note:
		note.store_string(str(_pid))
		note = null
	for i in 120:  # up to 60 s
		await get_tree().create_timer(0.5, true, false, true).timeout
		var reply := await _request("/health", HTTPClient.METHOD_GET, "")
		if mine != _round:
			return
		if reply.contains("ok"):
			var ends: Variant = JSON.parse_string(await _request("/tokenize", HTTPClient.METHOD_POST, JSON.stringify({"content": "<|im_end|>", "parse_special": true})))
			_end = int(ends.tokens[0]) if ends is Dictionary and not ends.get("tokens", []).is_empty() else -1
			status = "ready"
			return
	status = "failed: server did not start"


## How much of the model goes on the graphics card now. Windows says how much of the card everything together uses (the AI server's own
## "free" leaves out the other programs: that filled the card and froze the game, 2026-12-17). own = MB of it that are the AI's.
func _layers(server: String, own: int) -> int:
	var otherwise := int(config.get("gpu_layers", 16))
	if OS.get_name() != "Windows" or not config.tiers[tier].has("gpu"):
		return otherwise
	var out := [[], []]
	var task := WorkerThreadPool.add_task(func() -> void:
		if _card == 0:
			OS.execute(server, ["--list-devices"], out[0], true)
		OS.execute("powershell", ["-NoProfile", "-Command", "(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory | Measure-Object DedicatedUsage -Maximum).Maximum"], out[1]), false, "how full is the card")
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().create_timer(0.1, true, false, true).timeout
	WorkerThreadPool.wait_for_task_completion(task)
	if _card == 0 and not out[0].is_empty():
		var m := RegEx.create_from_string("\\((\\d+) MiB").search(str(out[0][0]))
		_card = int(m.get_string(1)) if m else 0
	var used := int(float(str(out[1][0]).strip_edges()) / 1048576.0) if not out[1].is_empty() else 0
	if _card <= 0 or used <= 0:
		return otherwise if _card > 0 else 0
	free_mb = _card - used
	return LlmSetup.layers(_card, used - own, config.tiers[tier].gpu, int(config.gpu_reserve_mb))


var free_mb := 0  ## of the card, at the last look


## Now and then, with nobody talking: has the card filled up (another program, a bigger town)? Then the AI makes room.
func _look_again() -> void:
	if not is_ready() or gpu == 0 or OS.get_name() != "Windows":
		return
	var g: Dictionary = config.tiers[tier].get("gpu", {})
	if g.is_empty():
		return
	var own := int(g.full) if gpu >= 99 else int(g.base) + gpu * int(g.layer)
	var fits: int = await _layers(real_path(config.windows_signed), own)
	var box := get_tree().get_first_node_in_group("dialogue_box")
	if is_ready() and free_mb < 350 and fits < gpu and not (box and (box.busy or box.visible)):
		stop()
		start()


## Two games at once (a test beside a real game) must not share a server: their words got mixed (2026-12-29).
static func _free_port(from: int) -> int:
	for p in range(from, from + 20):
		var probe := TCPServer.new()
		if probe.listen(p, "127.0.0.1") == OK:
			probe.stop()
			return p
	return from


## A res:// or user:// path as the computer sees it. In an exported game llm/ lies next to the exe, not inside it.
static func real_path(path: String) -> String:
	if path.begins_with("res://") and OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join(path.trim_prefix("res://"))
	return ProjectSettings.globalize_path(path)


## Sends a chat request (see src/sim/npc_talk.gd) and returns the text answer, or "" if anything failed.
## slot: each kind of request keeps its own slot so the server can reuse its cached prompt (much faster).
func chat(body: Dictionary, slot: int) -> String:
	if not is_ready():
		return ""
	body.id_slot = slot
	body.cache_prompt = true
	body.chat_template_kwargs = {"enable_thinking": false}  # Qwen3.5: answer directly, no hidden reasoning
	var json := JSON.new()
	if json.parse(await _request("/v1/chat/completions", HTTPClient.METHOD_POST, JSON.stringify(body))) != OK:
		return ""  # server busy/stopped: the dialogue box shows "..."
	var reply: Variant = json.data
	if reply is Dictionary and reply.has("choices"):
		return str(reply.choices[0].message.content)
	return ""


## A conversation's next answer (src/sim/talk_thread.gd): prompt = texts and token numbers, going on exactly where the slot
## stopped. on_text(raw so far) as it comes; return false from it to hang up. Returns {text, tokens, used, ms: {...}} or {}.
func write(prompt: Array, slot: int, grammar: String, sampling: Dictionary, tokens: int, on_text := Callable()) -> Dictionary:
	if not is_ready():
		return {}
	var one: Array = []  # (neighbouring texts as one: a list of nothing but texts means several prompts to the server)
	for p: Variant in prompt:
		if p is String and not one.is_empty() and one[-1] is String:
			one[-1] += p
		else:
			one.append(p)
	var body := {"prompt": one, "id_slot": slot, "cache_prompt": true, "stream": true, "return_tokens": true, "n_predict": tokens, "stop": ["<|im_end|>"]}
	if grammar != "":
		body.grammar = grammar
	body.merge(sampling)
	var http := HTTPClient.new()
	if http.connect_to_host("127.0.0.1", int(config.port)) != OK:
		return {}
	var t0 := Time.get_ticks_msec()
	var out := {"text": "", "tokens": [], "used": 0, "ms": {}}
	var pending := PackedByteArray()
	var sent := false
	while Time.get_ticks_msec() - t0 < 60000:
		http.poll()
		var st := http.get_status()
		if st == HTTPClient.STATUS_CONNECTED and not sent:
			if http.request(HTTPClient.METHOD_POST, "/completion", ["Content-Type: application/json"], JSON.stringify(body)) != OK:
				return {}
			sent = true
			continue
		if st == HTTPClient.STATUS_BODY:
			var chunk := http.read_response_body_chunk()
			while not chunk.is_empty():
				pending.append_array(chunk)
				http.poll()
				chunk = http.read_response_body_chunk() if http.get_status() == HTTPClient.STATUS_BODY else PackedByteArray()
			var cut := pending.rfind(10)
			if cut >= 0:
				var grew := false
				for line: String in pending.slice(0, cut).get_string_from_utf8().split("\n"):
					var j: Variant = JSON.parse_string(line.substr(6)) if line.begins_with("data: ") else null
					if not j is Dictionary:
						continue
					if j.get("content", "") is String and j.get("content", "") != "":
						out.text += j.content
						grew = true
					for t: Variant in j.get("tokens", []) if j.get("tokens") is Array and not j.get("stop", false) else []:
						if int(t) != _end:  # (the end is ours to write: left in, the model went on as if it were you)
							out.tokens.append(int(t))
					if j.get("stop", false):
						lately = j.get("timings", {})
						out.ms = j.get("timings", {})
						out.used = int(j.get("tokens_cached", 0))
				pending = pending.slice(cut + 1)
				if grew and on_text.is_valid() and on_text.call(out.text) == false:
					http.close()
					return out
			if http.get_status() == HTTPClient.STATUS_BODY:
				await get_tree().process_frame
			continue
		elif sent and st != HTTPClient.STATUS_REQUESTING:
			http.close()
			return out
		elif st in [HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_CANT_RESOLVE]:
			break
		await get_tree().process_frame
	http.close()
	return {}


const KEPT := "user://ai_kept/"  ## what the model had read (llama.cpp slot files): the part of every talk that is the same

## Puts a slot where it had read exactly `text`: from disk in a blink, or by reading it now and keeping it for next time.
func recall(text: String, slot: int) -> void:
	if not is_ready():
		return
	var name := "%s.bin" % (tier + text + str(config.tiers[tier].model)).md5_text()
	if FileAccess.file_exists(KEPT + name):
		var got: Variant = JSON.parse_string(await _request("/slots/%d?action=restore" % slot, HTTPClient.METHOD_POST, JSON.stringify({"filename": name})))
		if got is Dictionary and int(got.get("n_restored", 0)) > 0:
			return
	for old: String in DirAccess.get_files_at(KEPT):  # (one is enough: the rules changed, or the model)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(KEPT + old))
	await write([text], slot, "", {}, 0)
	await _request("/slots/%d?action=save" % slot, HTTPClient.METHOD_POST, JSON.stringify({"filename": name}))


## Downloads a tier's model to `<model>.part`, checks it, then renames it to `model` (only a checked file ever has
## that name). Restarts the AI with it if no conversation is open (else from the next start).
## shortcut: no resume; a broken download starts over next launch. Add HTTP Range requests if players complain.
func _fetch(spec: Dictionary) -> void:
	if _download or download == "checking":
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(spec.model).get_base_dir())
	_download = HTTPRequest.new()
	_download.use_threads = true
	_download.download_file = spec.model + ".part"
	_download.set_meta("bytes", spec.bytes)
	add_child(_download)
	download = "0%"
	if _download.request(spec.url) != OK:
		_download.queue_free()
		_download = null
		download = "failed: could not start the download"
		return
	var result: Array = await _download.request_completed
	_download.queue_free()
	_download = null
	if result[0] != HTTPRequest.RESULT_SUCCESS or result[1] != 200:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(spec.model + ".part"))
		download = "failed: no connection (result %d, HTTP %d); tries again next launch" % [result[0], result[1]]
		return
	download = "checking"
	var task := WorkerThreadPool.add_task(func() -> void: download = verify(spec))  # hashing 2.7 GB takes seconds: not on the game thread
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().create_timer(0.25, true, false, true).timeout
	WorkerThreadPool.wait_for_task_completion(task)
	if download == "done" and status == "ready" and tier != "best" and not get_tree().paused:
		stop()
		start()


func _process(delta: float) -> void:
	if _again > 0.0:
		_again -= delta
		if _again <= 0.0:
			start()
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = 150.0
		_look_again()
	if _download:  # (Hugging Face's redirect hides the size: get_body_size() stays -1, so use the size we expect)
		download = "%d%%" % (100 * _download.get_downloaded_bytes() / maxi(1, int(_download.get_meta("bytes"))))


## The downloaded `<model>.part` is kept only if its size and SHA-256 match the data (trust boundary: it came from
## the internet). Returns "done" or "failed: <why>"; a bad file is deleted.
static func verify(spec: Dictionary) -> String:
	var part := ProjectSettings.globalize_path(spec.model + ".part")
	var f := FileAccess.open(part, FileAccess.READ)
	var size := f.get_length() if f else -1
	f = null
	if size != int(spec.bytes) or FileAccess.get_sha256(part) != String(spec.sha256):
		DirAccess.remove_absolute(part)
		return "failed: the download was damaged (%d bytes); tries again next launch" % size
	DirAccess.rename_absolute(part, ProjectSettings.globalize_path(spec.model))
	return "done"


const LEFT := "user://ai_server.pid"


## If the game was cut off last time (a crash, the task manager), its AI server is still sitting on 2 GB: end that one.
## Only that one: the number must still belong to a llama-server.
func _sweep() -> void:
	if not FileAccess.file_exists(LEFT):
		return
	var old := FileAccess.get_file_as_string(LEFT).to_int()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LEFT))
	if old <= 0 or old == _pid:
		return
	var out: Array = []
	if OS.get_name() == "Windows":
		OS.execute("tasklist", ["/FI", "PID eq %d" % old, "/FO", "CSV", "/NH"], out)
	else:
		OS.execute("ps", ["-p", str(old), "-o", "comm="], out)
	if not out.is_empty() and String(out[0]).contains("llama-server"):
		OS.kill(old)


func stop() -> void:
	_round += 1
	if _pid > 0:
		OS.kill(_pid)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LEFT))
	_pid = -1
	status = "off"


func pid() -> int:
	return _pid


func _exit_tree() -> void:
	stop()  # (force-killed, it stays behind until the next start: _sweep)


func _request(path: String, method: int, body: String) -> String:
	var http := HTTPRequest.new()
	http.timeout = 60.0
	add_child(http)
	var url := "http://127.0.0.1:%d%s" % [config.port, path]
	if http.request(url, ["Content-Type: application/json"], method, body) != OK:
		http.queue_free()
		return ""
	var result: Array = await http.request_completed
	http.queue_free()
	return (result[3] as PackedByteArray).get_string_from_utf8() if result[0] == HTTPRequest.RESULT_SUCCESS else ""
