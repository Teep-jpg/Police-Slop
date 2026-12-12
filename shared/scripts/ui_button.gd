## Button that plays a click sound on press.
extends Button

func _ready() -> void:
	pressed.connect(_on_button_pressed)
	
func _on_button_pressed() -> void:
	SceneContext.click_sound.play()
