## Maintains a population of chickens, respawning dead ones at random positions around the perimeter.
## Only the master client spawns and manages chickens.
class_name ChickenManager extends Node3D

@export var max_chickens: int = 20
## Chickens spawn on the edge of a circle with this radius.
@export var spawn_radius: float = 50
@export var spawn_height_min: float = 0
@export var spawn_height_max: float = 20
@export var speed_min: float = 5
@export var speed_max: float = 15
@export var direction_dispersion: float = 10

@onready var chicken_spawner: FusionSpawner = $ChickenSpawner

# NODE METHODS

func _physics_process(_delta: float) -> void:
	if not Fusion.is_in_room():
		return
	if not Fusion.is_master_client():
		return

	var current_chickens := get_tree().get_node_count_in_group("Chickens")

	# Add missing chickens
	for i in range(current_chickens, max_chickens):
		var chicken := chicken_spawner.spawn() as Chicken
		_respawn_chicken(chicken)

	# Respawn finished chickens
	for chicken: Chicken in get_tree().get_nodes_in_group("Chickens"):
		if chicken.health.is_finished:
			_respawn_chicken(chicken)

# PRIVATE METHODS

func _respawn_chicken(chicken: Chicken) -> void:
	var pos := _get_random_spawn_position()
	var rot := _get_rotation_toward_center(pos)
	var speed := randf_range(speed_min, speed_max)

	chicken.revive_at(pos, rot, speed, spawn_radius * 2.5)

func _get_random_spawn_position() -> Vector3:
	var angle := randf() * TAU
	var x := cos(angle) * spawn_radius
	var z := sin(angle) * spawn_radius
	var y := randf_range(spawn_height_min, spawn_height_max)
	return Vector3(x, y, z)

func _get_rotation_toward_center(pos: Vector3) -> Vector3:
	var spread_x := deg_to_rad(randf_range(-direction_dispersion, direction_dispersion))
	var spread_y := deg_to_rad(randf_range(-direction_dispersion, direction_dispersion))

	# Face toward center (-pos) so chickens fly through the play area, with random spread.
	var base_rotation := Basis.looking_at(-pos).get_euler()
	return base_rotation + Vector3(spread_x, spread_y, 0.0)
