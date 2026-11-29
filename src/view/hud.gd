extends Label
## Tiny debug HUD: controls reminder + FPS, so every review build shows its state.


func _process(_delta: float) -> void:
	text = "WASD move | Shift run | Space jump | Mouse look | Esc free mouse\nFPS: %d" % Engine.get_frames_per_second()
