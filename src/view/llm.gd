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
var _pid: int = -1
var _download: HTTPRequest


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # must answer while the dialogue box pauses the world
	# The server is NOT started here any more (2026-12-17): the world starts it once it has loaded (shader_warmup.gd
	# _finish; tests start it themselves). At the title screen the game used little video memory, so --fit-target gave
	# the AI nearly all of it, then the world grew into it and the card ran over (8 GB: AI 3.0, desktop 2.5, game 1.7,
	# Steam 1.0): the driver paged memory and the game froze for ~25 s at random. Started after the world, the AI fits
	# itself round what the game really uses.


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
	status = "starting"
	OS.set_environment("LLAMA_ARG_CACHE_RAM", str(int(config.cache_ram_mb)))  # (env, not a flag: an older server ignores it)
	_pid = OS.create_process(server, ["-m", model, "--host", "127.0.0.1", "--port", str(config.port),
		"-t", str(LlmSetup.threads(OS.get_processor_count())), "-c", str(config.context), "-np", "3",
		"--fit-target", str(config.keep_vram_free_mb), "-ngl", str(int(config.get("gpu_layers", 99))), "--log-disable", "--no-webui",
		"--reasoning-budget", "0"])  # no hidden "thinking" before answering (2026-12-13: LFM2.5 ignored enable_thinking and spent every word on it)
	var note := FileAccess.open(LEFT, FileAccess.WRITE)
	if note:
		note.store_string(str(_pid))
		note = null
	for i in 120:  # up to 60 s
		await get_tree().create_timer(0.5, true, false, true).timeout
		var reply := await _request("/health", HTTPClient.METHOD_GET, "")
		if reply.contains("ok"):
			status = "ready"
			return
	status = "failed: server did not start"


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


## Like chat(), but the answer comes word by word (server-sent events): on_text(text so far) is called as it grows,
## so the first words show while the rest is still being written. cancel() -> true hangs up (the server then stops).
## Returns the whole text, or "" if anything failed or it was cancelled.
func chat_stream(body: Dictionary, slot: int, on_text: Callable, cancel: Callable = Callable()) -> String:
	if not is_ready():
		return ""
	body = body.duplicate()
	body.id_slot = slot
	body.cache_prompt = true
	body.stream = true
	body.chat_template_kwargs = {"enable_thinking": false}
	var http := HTTPClient.new()
	if http.connect_to_host("127.0.0.1", int(config.port)) != OK:
		return ""
	var t0 := Time.get_ticks_msec()
	var text := ""
	var pending := PackedByteArray()  # bytes after the last full line (a UTF-8 letter may be split between chunks)
	var sent := false
	while Time.get_ticks_msec() - t0 < 60000:
		http.poll()
		var st := http.get_status()
		if cancel.is_valid() and cancel.call():
			break
		if st == HTTPClient.STATUS_CONNECTED and not sent:
			if http.request(HTTPClient.METHOD_POST, "/v1/chat/completions", ["Content-Type: application/json"], JSON.stringify(body)) != OK:
				break
			sent = true
			continue
		if st == HTTPClient.STATUS_BODY:
			var chunk := http.read_response_body_chunk()
			if not chunk.is_empty():
				pending.append_array(chunk)
				var cut := pending.rfind(10)  # newline
				if cut >= 0:
					var grew := false
					for line: String in pending.slice(0, cut).get_string_from_utf8().split("\n"):
						if not line.begins_with("data: ") or line == "data: [DONE]":
							continue
						var j: Variant = JSON.parse_string(line.substr(6))
						if j is Dictionary and not (j.get("choices", []) as Array).is_empty():
							var piece: Variant = j.choices[0].get("delta", {}).get("content", "")
							if piece is String and piece != "":
								text += piece
								grew = true
					pending = pending.slice(cut + 1)
					if grew and on_text.is_valid():
						on_text.call(text)
				continue
		elif sent and st != HTTPClient.STATUS_REQUESTING:
			http.close()
			return text  # done (or the server hung up)
		elif st in [HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_CANT_RESOLVE]:
			break
		await get_tree().process_frame
	http.close()
	return ""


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


func _process(_delta: float) -> void:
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
