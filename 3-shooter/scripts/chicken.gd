## Flying enemy target that moves forward from its spawn point and self-destructs at max distance.
class_name Chicken extends CharacterBody3D

@export var visual_root: Node3D
@export var death_effect: PackedScene

@onready var health: Health = $Health
@onready var replicator: FusionSharedReplicator = $FusionReplicator
@onready var fly_particles: GPUParticles3D = $FlyParticles

var net_start_position: Vector3 = Vector3.ZERO
var net_speed: float = 10.0
var net_max_travel_distance: float = 100.0

# PUBLIC METHODS

## Resets health and teleports the chicken to [param pos] with the given [param rot], [param speed], and [param max_dist].
func revive_at(pos: Vector3, rot: Vector3, speed: float, max_dist: float) -> void:
	net_start_position = pos
	net_speed = speed
	net_max_travel_distance = max_dist
	replicator.teleport_3d(pos, rot)

	health.net_health = health.initial_health

# NODE METHODS

func _ready() -> void:
	health.health_changed.connect(_on_health_changed)

func _process(delta: float) -> void:
	if replicator.has_authority():
		_update_movement(delta)

	visual_root.visible = health.is_alive
	fly_particles.emitting = health.is_alive

# SIGNAL HANDLERS

func _on_health_changed(current: int, previous: int) -> void:
	if current <= 0 and previous > 0:
		var effect = death_effect.instantiate() as Node3D
		effect.position = global_position
		get_tree().root.add_child(effect)

# PRIVATE METHODS

func _update_movement(delta: float) -> void:
	if not health.is_alive:
		return

	if global_position.distance_to(net_start_position) > net_max_travel_distance:
		# Chicken is too far, kill itself
		health.take_damage(1000)
		return

	# Move the chicken.
	# The chicken position and rotation is synchronized to all clients via FusionReplicator root replication.
	# Note: There is also a much more bandwidth efficient way when only start move parameters
	# are synchronized over the network and no root replication is necessary. It is a bit out of the scope
	# of this starter sample so check Projectile Essentials where same approach is explained for projectiles.
	translate(Vector3.FORWARD * net_speed * delta)
