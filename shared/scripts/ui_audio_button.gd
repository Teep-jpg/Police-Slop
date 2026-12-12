## Toggle button for muting and unmuting the Master audio bus.
extends TextureButton

@export var volume_on_icon: Texture2D
@export var volume_off_icon: Texture2D

func _ready() -> void:
	pressed.connect(_on_volume_pressed)
	_update_volume_icon()

func _on_volume_pressed() -> void:
	var bus_index := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus_index, not AudioServer.is_bus_mute(bus_index))
	_update_volume_icon()
	
	SceneContext.click_sound.play()

func _update_volume_icon() -> void:
	var is_muted := AudioServer.is_bus_mute(AudioServer.get_bus_index("Master"))
	texture_normal = volume_off_icon if is_muted else volume_on_icon
