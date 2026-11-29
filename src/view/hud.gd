extends Label
## Tiny debug HUD: controls reminder, player health and FPS, so every review build shows its state.


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var npc: Node = player.talk_target()
	var special := "ready" if player.shockwave_cooldown_left == 0.0 else "%.0fs" % ceilf(player.shockwave_cooldown_left)
	text = ("WASD move | Shift run | Space jump | Click/F punch (x3 combo) | C block | R Shockwave | Right-click/Q dodge | E talk/boat | F5/F9 save/load\n"
		+ World.clock.text() + "    HP: %d/%d    FPS: %d    AI talk: %s" % [player.health.current, player.health.maximum, Engine.get_frames_per_second(), Llm.status + (" (%s)" % Llm.tier if Llm.tier else "")]
		+ "\nGuard: %d%s    Shockwave: %s" % [int(player.guard), "  (BROKEN!)" if player.stunned_left > 0.0 else "", special]
		+ ("\n\nE: talk to " + npc.display_name if npc else "")
		+ ("\n\n" + SaveGame.message if SaveGame.message else "")
		+ ("\n\nQUESTS" + Quests.log_text() if Quests.log_text() else "")
		+ ("\n\nDATA ERRORS: %d (see the log)" % SaveGame.data_problems.size() if SaveGame.data_problems else "")
		+ (_debug_text() if World.debug_overlay else ""))


## F3: every character's decision, routine and needs (readability for reviews and tuning).
func _debug_text() -> String:
	var t := "\n\n[F3 debug]  seed %d  simulation depth %s  reflections queued %d" % [World.world_seed, Reflection.depth(), Reflection.queue.size()]
	for npc in get_tree().get_nodes_in_group("npc"):
		t += "\n%s: %s / %s  hunger %.2f  rest %.2f  opinion %+d  goal %s" % [npc.display_name, npc.action, npc.doing if npc.doing else "-",
			npc.needs.hunger, npc.needs.rest, int(npc.memory.opinion_of("player")), npc.goal]
	return t
