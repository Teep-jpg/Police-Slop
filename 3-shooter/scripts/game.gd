## Shooter game manager tracking best hunter, win condition, and round resets.
class_name ShooterGame extends Node3D

signal best_hunter_changed(player_id: int)
signal game_state_changed(is_finished: bool)

## Score threshold that triggers the end of the round.
@export var min_score_to_win: int = 30
## Parent node whose children are used as spawn point transforms.
@export var spawn_points_root: Node3D

@onready var replicator: FusionSharedReplicator = $FusionReplicator
@onready var player_spawner: FusionSpawner = $PlayerSpawner
@onready var overview_camera: Camera3D = $OverviewCamera
@onready var game_over_timer: Timer = $GameOverTimer

var spawn_points: Array[Node3D] = []
var net_best_hunter_id: int = -1:
	set(value):
		if value != net_best_hunter_id:
			net_best_hunter_id = value
			best_hunter_changed.emit(value)

var net_is_finished: bool:
	set(value):
		net_is_finished = value
		game_state_changed.emit(value)

# PUBLIC METHODS

func respawn_player(player: ShooterPlayer) -> void:
	var spawn_position := Vector3.ZERO
	var spawn_rotation := Vector3.ZERO

	if not spawn_points.is_empty():
		var spawn_point = spawn_points.pick_random()
		spawn_position = spawn_point.global_position
		spawn_rotation = spawn_point.global_rotation

		var angle := randf() * TAU
		var radius := sqrt(randf())
		spawn_position += Vector3(cos(angle), 0.0, sin(angle)) * radius

	player.respawn(spawn_position, spawn_rotation)

func kill_confirmed(reward: int) -> void:
	if SceneContext.local_player == null:
		return

	SceneContext.local_player.net_score += reward

# NODE METHODS

func _enter_tree() -> void:
	SceneContext.shooter_game = self

func _ready() -> void:
	Fusion.room_joined.connect(_on_room_joined)
	SceneContext.local_player_changed.connect(_on_local_player_changed)

	for child in spawn_points_root.get_children():
		spawn_points.append(child)

func _physics_process(_delta: float) -> void:
	if not replicator.has_authority():
		return

	_update_best_hunter()

	# Reset the round once the game-over display timer expires.
	if net_is_finished and game_over_timer.time_left <= 0:
		net_is_finished = false
		net_best_hunter_id = -1

		Fusion.rpc(rpc_respawn_all_players)

		# Restart the timer to give players time to respawn before
		# best hunter recalculation kicks in again.
		game_over_timer.start()

# SIGNAL HANDLERS

func _on_room_joined() -> void:
	_add_player()

	# Make sure the scene objects are registered
	if Fusion.is_master_client():
		Fusion.register_current_scene()

func _on_local_player_changed(player: Node) -> void:
	if player == null and overview_camera:
		overview_camera.current = true

# RPCs

@rpc("call_local")
func rpc_respawn_all_players() -> void:
	var player = SceneContext.local_player as ShooterPlayer
	if player == null:
		return

	# Each client will respawn just its own player
	respawn_player(player)
	player.net_score = 0

# PRIVATE METHODS

func _add_player() -> void:
	if SceneContext.local_player != null:
		player_spawner.despawn(SceneContext.local_player)

	# Each client spawns its own player and has authority over it
	var local_player = player_spawner.spawn() as ShooterPlayer
	respawn_player(local_player)

func _update_best_hunter() -> void:
	if net_is_finished or game_over_timer.time_left > 0:
		return

	var best_hunter_id := -1
	var best_score := 0

	for player: ShooterPlayer in get_tree().get_nodes_in_group("Players"):
		if player.net_score > best_score:
			best_score = player.net_score
			best_hunter_id = player.replicator.get_owner_id()

	net_best_hunter_id = best_hunter_id

	if best_score >= min_score_to_win:
		net_is_finished = true
		game_over_timer.start()
