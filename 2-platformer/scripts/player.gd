## Networked platformer character with double jump, coin collection, and orbit camera.
class_name PlatformerPlayer extends CharacterBody3D

signal coins_changed(coins: int)

@export_group("Movement")
@export var move_speed: float = 4.0
@export var acceleration: float = 10.0
@export var jump_force: float = 8.0
@export var rotation_speed: float = 10.0

@export_group("Camera Setup")
@export var camera: Camera3D
@export var camera_pivot: Node3D
@export_range(0.0, 1.0) var look_sensitivity := 0.01
@export var tilt_limit := Vector2(5, -80)

@export_group("Sounds")
@export var jump_sound: AudioStream
@export var land_sound: AudioStream

@onready var replicator: FusionSharedReplicator = $FusionReplicator
@onready var audio_effect: AudioEffect3D = $AudioEffect
@onready var particles_trail: GPUParticles3D = $ParticlesTrail
@onready var sound_footsteps: AudioStreamPlayer = $SoundFootsteps
@onready var model = $Character
@onready var animation: AnimationPlayer = $Character/AnimationPlayer
@onready var nickname_label: Label3D = $NicknameLabel

var net_is_grounded: bool

var net_jump_count: int:
	set(value):
		# Jump count value is interpolated (set in the Fusion Replicator panel),
		# therefore jump visual better aligns with the motion.
		net_jump_count = value
		_show_jump()

var net_land_count: int:
	set(value):
		# Land count value is interpolated (set in the Fusion Replicator panel),
		# therefore land visual better aligns with the motion.
		net_land_count = value
		_show_land()

var net_coins: int = 0:
	set(value):
		net_coins = value
		coins_changed.emit(value)

var net_nickname: String:
	set(value):
		net_nickname = value
		nickname_label.text = value

var _gravity: float = 0.0
var _target_rotation: float = 0.0

var _jump_single: bool = true
var _jump_double: bool = true

var _camera_pivot_offset: Vector3
var _is_web: bool

# PUBLIC METHODS

func collect_coin() -> void:
	net_coins += 1

# NODE METHODS

func _ready() -> void:
	_is_web = OS.has_feature("web")
	_camera_pivot_offset = camera_pivot.position

	if replicator.has_authority():
		SceneContext.local_player = self
		camera.current = true

		net_nickname = SceneContext.connection.nickname_input.text
		nickname_label.visible = false
	else:
		# Godot's physics interpolation needs to be turned off for remote objects
		# to not interfere with FusionReplicator's root smoothing.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func _exit_tree() -> void:
	if SceneContext.local_player == self:
		SceneContext.local_player = null

func _input(event: InputEvent) -> void:
	if not replicator.has_authority():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		var look_delta: Vector2 = event.screen_relative

		if _is_web:
			# Prevent glitch in Chrome with high polling mice where
			# cursor jumps rapidly from time to time.
			if absf(look_delta.x) > 300.0 or absf(look_delta.y) > 300.0:
				return

		# Accumulate mouse rotation and clamp it within tilt limits.
		camera_pivot.rotation.x -= look_delta.y * look_sensitivity * 0.01
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x, deg_to_rad(tilt_limit.y), deg_to_rad(tilt_limit.x))
		camera_pivot.rotation.y -= look_delta.x * look_sensitivity * 0.01

func _physics_process(delta: float) -> void:
	if not replicator.has_authority():
		return

	# Check fall.
	if global_position.y < -10:
		SceneContext.platformer_game.respawn_player(self)
		return

	var process_input: bool = not SceneContext.platformer_game.is_finished
	_process_movement(delta, process_input)

func _process(delta: float) -> void:
	_handle_effects(delta)

	# Update camera position. Camera pivot is set as "top level" with disabled physics interpolation
	# so it does not inherit player transform changes. This way camera is smooth and camera rotation
	# input is not fighting with player's physics interpolation.
	camera_pivot.global_position = get_global_transform_interpolated().origin + _camera_pivot_offset

# PRIVATE METHODS

func _process_movement(delta: float, process_input: bool) -> void:
	_gravity += 25 * delta

	if _gravity > 0 and is_on_floor():
		_jump_single = true
		_gravity = 0

	if process_input and Input.is_action_just_pressed("jump"):
		if _jump_single or _jump_double:
			_jump()

	var desired_velocity := _get_desired_velocity() if process_input else Vector3.ZERO
	var current_horizontal := Vector3(velocity.x, 0, velocity.z)

	var new_velocity := current_horizontal.lerp(desired_velocity, minf(acceleration * delta, 1.0))
	new_velocity.y = -_gravity

	velocity = new_velocity
	move_and_slide()

	# Rotate character model to face movement direction.
	if Vector2(velocity.x, velocity.z).length() > 0:
		_target_rotation = atan2(-velocity.x, -velocity.z)

	rotation.y = lerp_angle(rotation.y, _target_rotation, delta * rotation_speed)

	# Trigger landing effects only after a significant fall (gravity > 2 filters tiny drops).
	if not net_is_grounded and _gravity > 2 and is_on_floor():
		net_land_count += 1

	net_is_grounded = is_on_floor()

func _get_desired_velocity() -> Vector3:
	var move := Vector3.ZERO

	move.x = Input.get_axis("move_left", "move_right")
	move.z = Input.get_axis("move_forward", "move_back")
	move = move.limit_length(1.0)

	move = move.rotated(Vector3.UP, camera_pivot.rotation.y)

	return move * move_speed

func _handle_effects(delta: float) -> void:
	particles_trail.emitting = false

	# Animation for scale (jumping and landing).
	model.scale = model.scale.lerp(Vector3(1, 1, 1), delta * 10)

	var play_footsteps := false

	if net_is_grounded:
		var horizontal_velocity := Vector2(velocity.x, velocity.z)
		var speed_factor := horizontal_velocity.length() / move_speed

		if speed_factor > 0.05:
			if animation.current_animation != "walk":
				animation.play("walk", 0.1)

			if speed_factor > 0.3:
				play_footsteps = true
				sound_footsteps.pitch_scale = speed_factor

			if speed_factor > 0.75:
				particles_trail.emitting = true

		elif animation.current_animation != "idle":
			animation.play("idle", 0.1)

		if animation.current_animation == "walk":
			animation.speed_scale = speed_factor
		else:
			animation.speed_scale = 1.0

	elif animation.current_animation != "jump":
		animation.play("jump", 0.1)

	# Pause/unpause instead of stop/play to keep the looping stream position.
	if sound_footsteps.stream_paused == play_footsteps:
		sound_footsteps.stream_paused = !play_footsteps

func _jump():
	_gravity = -jump_force

	# Two-stage flag: first jump enables double jump, second jump consumes it.
	if _jump_single:
		_jump_single = false
		_jump_double = true
	else:
		_jump_double = false

	net_jump_count += 1

func _show_jump() -> void:
	audio_effect.play(jump_sound, Vector2(0.9, 1.1))
	model.scale = Vector3(0.5, 1.5, 0.5)

func _show_land() -> void:
	audio_effect.play(land_sound, Vector2(0.9, 1.1))
	model.scale = Vector3(1.25, 0.75, 1.25)
