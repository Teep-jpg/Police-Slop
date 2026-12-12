## Game manager that spawns players on room join and handles respawning.
class_name ThirdPersonGame extends Node3D

@onready var player_spawner: FusionSpawner = $PlayerSpawner

# PUBLIC METHODS

## Teleports [param player] to the spawn point with a small random offset.
func respawn_player(player: ThirdPersonPlayer) -> void:
	var spawn_position: Vector3 = player_spawner.get_node(player_spawner.spawn_path).position

	var angle := randf() * TAU
	var radius := sqrt(randf()) * 1.0
	var offset := Vector3(cos(angle), 0.0, sin(angle)) * radius

	player.global_position = spawn_position + offset
	player.velocity = Vector3.ZERO

# NODE METHODS

func _enter_tree() -> void:
	SceneContext.third_person_game = self

func _ready() -> void:
	Fusion.room_joined.connect(_on_room_joined)

# SIGNAL HANDLERS

func _on_room_joined() -> void:
	# Each client spawns its own player and has authority over it
	var local_player := player_spawner.spawn() as ThirdPersonPlayer
	respawn_player(local_player)

	# Make sure the scene objects are registered
	if Fusion.is_master_client():
		Fusion.register_current_scene()
