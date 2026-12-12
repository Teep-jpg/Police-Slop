## Networked platform that falls when stepped on and reactivates after a cooldown.
## Uses cooldown estimation so all clients see the fall and reactivation at the same time.
class_name FallingPlatform extends Node3D

## Delay before the platform starts falling after being stepped on.
@export var fall_delay: float = 0.2
## Delay before the platform reactivates after falling.
@export var reactivation_delay: float = 1.0
@export var fall_speed: float = 30.0
@export var fall_gravity: float = 25.0

@onready var fall_sound: AudioStreamPlayer3D = $FallSound
@onready var platform: RigidBody3D = $"Platform"
@onready var platform_collision: CollisionShape3D = $"Platform/CollisionShape3D"
@onready var replicator: FusionSharedReplicator = $"FusionReplicator"

## Synced active state. When false, the platform is falling/hidden.
var net_is_active: bool = true
var net_cooldown_finish_time: float = 0.0

var _original_position: Vector3
var _fall_velocity: float = 0.0
var _is_falling: bool = false

var _cooldown_expired: bool:
	get:
		return net_cooldown_finish_time > 0.0 and Fusion.get_network_time() > net_cooldown_finish_time

# NODE METHODS

func _ready() -> void:
	_original_position = platform.position
	platform.freeze = true

func _process(delta: float) -> void:
	# Animate scale back to normal
	if scale != Vector3.ONE:
		scale = scale.lerp(Vector3.ONE, delta * 10.0)

	# Animate the fall manually instead of relying on RigidBody3D physics
	if _is_falling:
		_fall_velocity += fall_gravity * delta
		platform.position.y -= _fall_velocity * delta

func _physics_process(_delta: float) -> void:
	_update_state()

	# We are not waiting until net_is_active state comes from state authority
	# but we estimate the current correct state based on the cooldown expiration.
	# This ensures that clients don't have an advantage (otherwise their time to
	# jump before the platform falls would be fall_delay + ping).
	# Invert authority state when local cooldown expired — this is client-side prediction
	# so the platform falls immediately without waiting for the network round-trip.
	var is_active: bool = !net_is_active if _cooldown_expired else net_is_active

	if is_active == !_is_falling and platform_collision.disabled == !is_active:
		return # No change

	#print("Platform ", name, " state change, is_active: ", is_active)

	platform_collision.disabled = !is_active

	if is_active:
		_is_falling = false
		_fall_velocity = 0.0
		platform.position = _original_position
	else:
		_is_falling = true
		_fall_velocity = fall_speed
		fall_sound.play()
		scale = Vector3(1.25, 1, 1.25)

# SIGNAL HANDLERS

func _on_fall_area_body_entered(body: Node3D) -> void:

	if body is not PlatformerPlayer:
		return

	#print("PLATFORM ", name, " authority:", replicator.get_owner_id(), " player: ", (body as PlatformerPlayer).replicator.get_owner_id())

	scale = Vector3(1.25, 1, 1.25)

	# Platforms falling is initiated only on state authority
	if not replicator.has_authority():
		return

	if not net_is_active:
		return

	if net_cooldown_finish_time > 0:
		return # Falling is already initiated

	# Start the fall delay cooldown
	net_cooldown_finish_time = Fusion.get_network_time() + fall_delay

# PRIVATE METHODS

func _update_state() -> void:
	# Only state authority can change state
	if not replicator.has_authority():
		return

	# Cooldown not set
	if net_cooldown_finish_time <= 0:
		return

	# Cooldown not finished
	if Fusion.get_network_time() < net_cooldown_finish_time:
		return

	if net_is_active:
		# Schedule reactivation
		net_is_active = false
		net_cooldown_finish_time = Fusion.get_network_time() + reactivation_delay
	else:
		# Platform is active again
		net_is_active = true
		net_cooldown_finish_time = 0.0
