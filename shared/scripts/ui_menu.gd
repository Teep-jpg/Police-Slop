## Main menu with buttons to load example game scenes.
extends Control

@export_file("*.tscn") var example_scenes: Array[String]

# SIGNAL HANDLERS

func _on_example_1_button_pressed() -> void:
	_load_scene(0)

func _on_example_2_button_pressed() -> void:
	_load_scene(1)

func _on_example_3_button_pressed() -> void:
	_load_scene(2)

# PRIVATE METHODS

func _load_scene(example_index: int) -> void:
	var scene_path = example_scenes[example_index]
	get_tree().change_scene_to_file(scene_path)
