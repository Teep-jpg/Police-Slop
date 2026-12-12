## Autoloaded singleton providing global references to the local player, active game, and camera.
extends Node

## Emitted when the local player node changes (e.g. on spawn or despawn).
signal local_player_changed(player: Node)

@export var click_sound: AudioStreamPlayer

var connection: UIConnection

# To retain type safety, we are using specific game reference for each example.
var third_person_game: ThirdPersonGame
var platformer_game: PlatformerGame
var shooter_game: ShooterGame

var local_player: Node:
	get:
		return local_player
	set(value):
		local_player = value
		local_player_changed.emit(value)
