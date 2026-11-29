extends Node
## Autoload "Reflection": AI reflection v0. When a character goes to bed, they're queued; the local AI
## (src/view/llm.gd) picks tomorrow's goal (src/sim/npc_talk.gd reflect_request).
## "simulation_depth" (data/world.json, later Settings): "off" | "light" (characters on the player's
## island) | "deep" (everyone with goals).
## When it may compute, so gameplay FPS stays safe on low-end PCs:
##   - "high" AI tier (median Steam PC, model on the GPU): any time.
##   - "low" tier (low-end PC / the dev Mac): only while the game is paused, and never while a
##     conversation is waiting for an answer.

const NpcTalk := preload("res://src/sim/npc_talk.gd")
const LIGHT_RANGE := 60.0  ## "light" = characters within this distance of the player (≈ same island)
const SLOT := 2  ## AI server slot for reflections (0 = talk labels, 1 = replies)

var queue: Array[Node] = []
var _running := false
var _check_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = 1.0
	_queue_due()
	if not queue.is_empty() and not _running and may_compute():
		var npc: Node = queue.pop_front()
		if is_instance_valid(npc):
			reflect(npc)


func depth() -> String:
	return World.config.get("simulation_depth", "light")


func may_compute() -> bool:
	if depth() == "off" or not Llm.is_ready():
		return false
	var box := get_tree().get_first_node_in_group("dialogue_box")
	if box and box.busy:
		return false
	return Llm.tier == "high" or get_tree().paused


func _queue_due() -> void:
	if depth() == "off":
		return
	var player := get_tree().get_first_node_in_group("player")
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.talk.get("goals", {}).is_empty() or npc in queue:
			continue
		if npc.doing != "sleep" or npc.last_reflection_day >= World.clock.day():
			continue
		if depth() == "light" and player and npc.global_position.distance_to(player.global_position) > LIGHT_RANGE:
			continue
		queue.append(npc)


## Asks the AI for this character's goal and applies it. Returns the goal ("none" if the AI failed).
func reflect(npc: Node) -> String:
	_running = true
	npc.last_reflection_day = World.clock.day()
	var raw: String = await Llm.chat(NpcTalk.reflect_request(npc.talk, npc.display_name, npc.memory, Llm.config, npc.needs), SLOT)
	_running = false
	if not is_instance_valid(npc):
		return "none"
	npc.goal = NpcTalk.parse_goal(npc.talk, raw)
	return npc.goal
