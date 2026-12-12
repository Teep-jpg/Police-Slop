## Networked third-person character with mouse-look camera, gravity, jumping, and animation blending.
class_name ThirdPersonPlayer extends CharacterBody3D

@export_group("Movement")
@export var move_speed: float = 4.0
@export var acceleration: float = 10.0
@export var jump_force: float = 8.0

@export_group("Camera Setup")
@export var camera: Camera3D
@export var camera_pivot: Node3D
@export_range(0.0, 1.0) var look_sensitivity := 0.01
@export var tilt_limit := Vector2(5, -80)

@onready var replicator: FusionSharedReplicator = $FusionReplicator
@onready var character: Node3D = $Character
@onready var animation_tree: AnimationTree = $Character/AnimationTree
@onready var ground_ray: RayCast3D = $GroundRay

@onready var footstep_sound: AudioStreamPlayer3D = $Sounds/FootstepSound
@onready var landing_sound: AudioStreamPlayer3D = $Sounds/LandingSound

@onready var state_machine: AnimationNodeStateMachinePlayback = animation_tree.get("parameters/playback")

var net_is_grounded: bool

var _gravity: float = 0.0
var _last_step: int = -1
var _was_grounded: bool = true

var _camera_pivot_offset: Vector3

# PUBLIC METHODS

## Helper method used by AnimationTree
func is_near_ground() -> bool:
	return ground_ray.is_colliding()

## Helper method used by AnimationTree
func is_moving() -> bool:
	return abs(velocity.x) > 1 || abs(velocity.z) > 1

# NODE METHODS

func _ready() -> void:
	_camera_pivot_offset = camera_pivot.position

	if replicator.has_authority():
		SceneContext.local_player = self
		camera.current = true
	else:
		# Godot's physics interpolation needs to be turned off for remote objects
		# to not interfere with FusionReplicator's root smoothing.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func _exit_tree() -> void:
	if SceneContext.local_player == self:
		SceneContext.local_player = null

func _physics_process(delta: float) -> void:
	if not replicator.has_authority():
		return

	# Body yaw follows the camera. Applied in physics process so the rotation change
	# is correctly picked up by physics interpolation.
	global_rotation.y = lerp_angle(global_rotation.y, camera_pivot.global_rotation.y, 8 * delta)

	_gravity += 25.0 * delta
	if is_on_floor() and _gravity > 0:
		_gravity = 0.0

	if is_on_floor() and Input.is_action_just_pressed("jump"):
		_gravity = -jump_force
		Fusion.rpc(rpc_jump)

	var desired_velocity := _get_desired_velocity()
	var current_horizontal := Vector3(velocity.x, 0, velocity.z)

	var new_velocity := current_horizontal.lerp(desired_velocity, minf(acceleration * delta, 1.0))
	new_velocity.y = -_gravity

	velocity = new_velocity
	move_and_slide()

	net_is_grounded = is_on_floor()

func _process(delta: float) -> void:
	# Animation - blend position in local space
	var local_vel := global_transform.basis.inverse() * Vector3(velocity.x, 0, velocity.z)

	var target_blend := Vector2(local_vel.x, -local_vel.z) / move_speed
	var last_blend: Vector2 = animation_tree.get("parameters/Locomotion/blend_position")

	animation_tree.set("parameters/Locomotion/blend_position", lerp(last_blend, target_blend, delta * 8))

	if local_vel.length_squared() > 4:
		_play_footsteps(local_vel.length() / move_speed)

	var is_grounded := ground_ray.is_colliding()
	if is_grounded != _was_grounded:
		_was_grounded = is_grounded
		if is_grounded:
			_play_landing_sound()

	# Update camera position. Camera pivot is set as "top level" with disabled physics interpolation
	# so it does not inherit player transform changes. This way camera is smooth and camera rotation
	# input is not fighting with player's physics interpolation.
	camera_pivot.global_position = get_global_transform_interpolated().origin + _camera_pivot_offset

func _input(event: InputEvent) -> void:
	if not replicator.has_authority():
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		# Horizontal mouse -> rotate the camera pivot (body follows it in physics process)
		camera_pivot.rotation.y -= event.screen_relative.x * look_sensitivity * 0.01

		# Vertical mouse -> tilt the camera pivot
		camera_pivot.rotation.x -= event.screen_relative.y * look_sensitivity * 0.01
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x, deg_to_rad(tilt_limit.y), deg_to_rad(tilt_limit.x))

# RPCs

@rpc("call_local")
func rpc_jump() -> void:
	state_machine.travel("Jump")
	footstep_sound.volume_linear = 0.3
	footstep_sound.play()

# PRIVATE METHODS

func _get_desired_velocity() -> Vector3:
	var move := Vector3.ZERO

	move.x = Input.get_axis("move_left", "move_right")
	move.z = Input.get_axis("move_forward", "move_back")
	move = move.limit_length(1.0)

	# Movement relative to character facing direction
	move = move.rotated(Vector3.UP, global_rotation.y)

	return move * move_speed

func _play_footsteps(normalized_speed: float) -> void:
	var length := state_machine.get_current_length()
	if length <= 0:
		return

	# Derive a 0/1 step index from animation progress to trigger sound at each foot strike.
	var play_position := state_machine.get_current_play_position()
	var step := int(play_position / length * 2) % 2

	if step != _last_step:
		_last_step = step
		print(normalized_speed)
		footstep_sound.volume_linear = maxf(normalized_speed - 0.8, 0.0)
		footstep_sound.play()

func _play_landing_sound() -> void:
	var distance := ground_ray.global_position.distance_to(ground_ray.get_collision_point())
	if distance > 0.2:
		# Still quite far from the ground, wait a bit
		await get_tree().create_timer(0.1 * distance).timeout

	landing_sound.play()
