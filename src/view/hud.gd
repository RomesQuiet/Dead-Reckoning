extends Label
## Tiny debug HUD: controls reminder, player health and FPS, so every review build shows its state.


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var npc: Node = player.talk_target()
	text = ("WASD move | Shift run | Space jump | Click/F punch | Right-click/Q dodge | E talk/boat | F5 save | F9 load | Esc free mouse\n"
		+ "HP: %d/%d    FPS: %d    AI talk: %s" % [player.health.current, player.health.maximum, Engine.get_frames_per_second(), Llm.status + (" (%s)" % Llm.tier if Llm.tier else "")]
		+ ("\n\nE: talk to " + npc.display_name if npc else "")
		+ ("\n\n" + SaveGame.message if SaveGame.message else "")
		+ ("\n\nDATA ERRORS: %d (see the log)" % SaveGame.data_problems.size() if SaveGame.data_problems else ""))
