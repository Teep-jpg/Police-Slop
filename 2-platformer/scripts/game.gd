## Platformer game manager handling player spawning, flag-based win condition, and round resets.
class_name PlatformerGame extends Node3D

## Emitted when the round winner changes. Value is the winner's player ID or -1 if no winner.
signal game_winner_changed(winner: int)

## Number of coins a player must collect before reaching the flag to win.
@export var min_coins_to_win: int = 15

@onready var replicator: FusionSharedReplicator = $FusionReplicator
@onready var player_spawner: FusionSpawner = $PlayerSpawner
@onready var game_over_timer: Timer = $GameOverTimer

var is_finished: bool:
	get: return net_winner >= 0

var net_winner: int = -1:
	set(value):
		net_winner = value
		game_winner_changed.emit(value)

# PUBLIC METHODS

func respawn_player(player: PlatformerPlayer) -> void:
	var spawn_position: Vector3 = player_spawner.get_node(player_spawner.spawn_path).position

	var angle := randf() * TAU
	var radius := sqrt(randf()) * 1.0
	var offset := Vector3(cos(angle), 0.0, sin(angle)) * radius

	player.global_position = spawn_position + offset
	player.velocity = Vector3.ZERO

func flag_reached(player: PlatformerPlayer) -> void:
	if not replicator.has_authority():
		return
	if player == null || player.net_coins < min_coins_to_win:
		return # Not enough coins
	if net_winner >= 0:
		return # Someone was faster

	net_winner = player.replicator.get_owner_id()

	game_over_timer.start()

# NODE METHODS

func _enter_tree() -> void:
	SceneContext.platformer_game = self

func _ready() -> void:
	Fusion.room_joined.connect(_on_room_joined)

# RPCs

@rpc("call_local")
func rpc_respawn_all_players() -> void:
	var player = SceneContext.local_player as PlatformerPlayer
	if player == null:
		return

	# Each client will respawn just its own player
	respawn_player(player)
	player.net_coins = 0

# SIGNAL HANDLERS

func _on_room_joined() -> void:
	# Each client spawns its own player and has authority over it
	_add_player()

	# Make sure the scene objects are registered
	if Fusion.is_master_client():
		Fusion.register_current_scene()

func _on_game_over_timer_timeout() -> void:
	# Prepare next round
	net_winner = -1
	Fusion.rpc(rpc_respawn_all_players)

# PRIVATE METHODS

func _add_player() -> void:
	if SceneContext.local_player != null:
		player_spawner.despawn(SceneContext.local_player)

	var local_player = player_spawner.spawn() as PlatformerPlayer
	respawn_player(local_player)
