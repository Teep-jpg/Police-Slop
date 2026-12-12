## Pooled 3D audio player that cycles through multiple [AudioStreamPlayer3D] instances to allow overlapping sounds.
class_name AudioEffect3D extends Node3D

## How many [AudioStreamPlayer3D] nodes will be created.
@export var player_count: int = 5
## Audio bus to route all players through.
@export var bus: StringName = &"Master"

var _audio_players: Array[AudioStreamPlayer3D] = []
var _last_player_index: int = -1

# PUBLIC METHODS

## Plays [param sound] on the next available player. [param pitch_scale] randomizes pitch
## within the given range. Returns [code]false[/code] if no player is available and [param force] is disabled.
func play(sound: AudioStream, pitch_scale := Vector2(1.0, 1.0), force := true) -> bool:
	var player_index = _get_player_index(sound, force)

	if player_index < 0:
		return false

	var player = _audio_players[player_index]
	player.stream = sound
	player.pitch_scale = randf_range(pitch_scale.x, pitch_scale.y)
	player.play()

	_last_player_index = player_index
	return true

# NODE METHODS

func _ready() -> void:
	for i in player_count:
		var player := AudioStreamPlayer3D.new()
		player.bus = bus
		add_child(player)
		_audio_players.append(player)

# PRIVATE METHODS

func _get_player_index(sound: AudioStream, force: bool) -> int:
	# Try to return first free player
	for i in player_count:
		if not _audio_players[i].playing:
			return i

	if not force:
		return -1;

	# Prefer reusing a player already playing the same sound to avoid
	# cutting a different sound that might still be audible.
	for i in player_count:
		var index := (_last_player_index + 1 + i) % player_count
		var player := _audio_players[index]

		if player.stream == sound:
			return index

	# As a fallback, just return next player
	return (_last_player_index + 1) % player_count
