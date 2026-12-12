## Networked first-person shooter player with raycast weapon, health, and score tracking.
class_name ShooterPlayer extends CharacterBody3D

signal score_changed(score: int)

@export var nickname_label: Label3D

@export_group("Movement")
@export var move_speed: float = 6.0
@export var acceleration: float = 10.0
@export var jump_force: float = 10.0

@export_group("Camera")
@export var camera_pivot: Node3D
@export var camera: Camera3D
@export var look_sensitivity: float = 0.002
@export var pitch_limit: float = 89.0

@export_group("Weapon")
@export var fire_cooldown: float = 0.3
@export var fire_sound: AudioStreamPlayer3D
@export var fire_ray: RayCast3D
@export var muzzle_flash: GPUParticles3D
@export var impact_effect: PackedScene

@export_group("Sounds")
@export var jump_sound: AudioStreamPlayer3D
@export var land_sound: AudioStreamPlayer3D

@export_group("Visuals")
@export var visual_root: Node3D
@export var head_meshes: Array[MeshInstance3D]
@export var scaling_root: Node3D
@export var death_effect: PackedScene

@onready var replicator: FusionSharedReplicator = $FusionReplicator
@onready var health: Health = $Health
@onready var collision_shape: CollisionShape3D = $CollisionShape

@onready var animation_tree: AnimationTree = $AnimationTree
@onready var weapon_state_machine: AnimationNodeStateMachinePlayback = animation_tree.get("parameters/Alive/Weapon/playback")
@onready var movement_state_machine: AnimationNodeStateMachinePlayback = animation_tree.get("parameters/Alive/Movement/playback")

var net_score: int = 0:
	set(value):
		net_score = value
		score_changed.emit(value)

var net_fire_count: int = 0
var net_hit_position: Vector3 = Vector3.ZERO
var net_hit_normal: Vector3 = Vector3.ZERO
var net_is_grounded: bool
var net_pitch: float = 0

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

var net_nickname: String:
	set(value):
		net_nickname = value
		nickname_label.text = value

var _fire_timer: float = 0.0
var _gravity: float = 0.0
var _visible_fire_count: int = 0

var _target_body_rotation: float
var _camera_pivot_offset: Vector3
var _is_web: bool

# PUBLIC METHODS

func respawn(pos: Vector3, rot: Vector3) -> void:
	replicator.teleport_3d(pos, rot)

	health.net_health = health.initial_health

	# Pivot is "top level" so it does not inherit the teleport rotation.
	_target_body_rotation = rot.y
	camera_pivot.rotation.x = 0

	# Reset properties
	net_pitch = 0.0
	velocity = Vector3.ZERO
	_gravity = 0.0

# NODE METHODS

func _ready() -> void:
	# Make sure fire ray is processed only on demand
	fire_ray.enabled = false

	_is_web = OS.has_feature("web")
	_camera_pivot_offset = camera_pivot.position

	if replicator.has_authority():
		SceneContext.local_player = self
		camera.current = true

		net_nickname = SceneContext.connection.nickname_input.text
		nickname_label.visible = false

		# Hide head meshes from the local camera but keep their shadows visible.
		for mesh in head_meshes:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	else:
		camera.current = false
		# Godot's physics interpolation needs to be turned off for remote objects
		# to not interfere with FusionReplicator's root smoothing.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	health.hit_received.connect(_on_hit_received)
	health.health_changed.connect(_on_health_changed)

	_visible_fire_count = net_fire_count

func _exit_tree() -> void:
	if SceneContext.local_player == self:
		SceneContext.local_player = null

func _input(event: InputEvent) -> void:
	if not replicator.has_authority():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if not health.is_alive:
		return

	if event is InputEventMouseMotion:
		var look_delta: Vector2 = event.screen_relative

		if _is_web:
			# Prevent glitch in Chrome with high polling mice where cursor
			# jumps rapidly from time to time.
			if absf(look_delta.x) > 300.0 or absf(look_delta.y) > 300.0:
				return

		# Yaw: Body rotation is applied in _physics_process to not interfere with physics interpolation.
		_target_body_rotation -= look_delta.x * look_sensitivity

		# Pitch: Rotate camera pivot (clamped)
		camera_pivot.rotation.x -= look_delta.y * look_sensitivity
		camera_pivot.rotation.x = clampf(
			camera_pivot.rotation.x,
			deg_to_rad(-pitch_limit),
			deg_to_rad(pitch_limit)
		)

		net_pitch = camera_pivot.rotation.x

func _physics_process(delta: float) -> void:
	if not replicator.has_authority():
		return

	# Respawn check
	if health.is_finished:
		SceneContext.shooter_game.respawn_player(self)
		return

	if not health.is_alive:
		return

	# Fall death
	if global_position.y < -15.0:
		health.take_damage(1000)

	# Apply desired body rotation.
	global_rotation.y = _target_body_rotation

	var process_input: bool = not SceneContext.shooter_game.net_is_finished
	_process_movement(delta, process_input)

func _process(delta: float) -> void:
	# Scale back to one
	scaling_root.scale = scaling_root.scale.lerp(Vector3.ONE, delta * 8)

	collision_shape.disabled = not health.is_alive

	if not replicator.has_authority():
		# Remote players don't process camera input.
		camera_pivot.rotation.x = lerp(camera_pivot.rotation.x, net_pitch, delta * 12)

	var process_input: bool = not SceneContext.shooter_game.net_is_finished
	_process_firing(delta, process_input)

	# Animation - blend position in local space
	var local_vel := global_transform.basis.inverse() * Vector3(velocity.x, 0, velocity.z)

	var target_blend := Vector2(local_vel.x, local_vel.z) / move_speed
	var last_blend: Vector2 = animation_tree.get("parameters/Alive/Movement/Locomotion/blend_position")

	animation_tree.set("parameters/Alive/Movement/Locomotion/blend_position", lerp(last_blend, target_blend, delta * 12))

# SIGNAL HANDLERS

func _on_hit_received() -> void:
	# Show hit reaction by simple scale (but not for local player).
	# Scaling root scale is lerped back to one in the _process function.
	if not replicator.has_authority():
		scaling_root.scale = Vector3(0.85, 1.15, 0.85)

func _on_health_changed(current: int, previous: int) -> void:
	visual_root.visible = current > 0

	if current <= 0 and previous > 0:
		var effect = death_effect.instantiate() as Node3D
		effect.position = global_position + Vector3.UP
		get_tree().root.add_child(effect)

# PRIVATE METHODS

func _process_movement(delta: float, process_input: bool) -> void:
	_gravity += 25 * delta
	if _gravity > 0 and is_on_floor():
		_gravity = 0

	if process_input and is_on_floor() and Input.is_action_just_pressed("jump"):
		_gravity = -jump_force
		net_jump_count += 1

	var desired_velocity := _get_desired_velocity() if process_input else Vector3.ZERO
	var current_horizontal := Vector3(velocity.x, 0, velocity.z)

	var new_velocity := current_horizontal.lerp(desired_velocity, minf(acceleration * delta, 1.0))
	new_velocity.y = -_gravity

	velocity = new_velocity
	move_and_slide()

	if not net_is_grounded and is_on_floor():
		net_land_count += 1

	net_is_grounded = is_on_floor()

func _get_desired_velocity() -> Vector3:
	var move := Vector3.ZERO

	move.x = Input.get_axis("move_left", "move_right")
	move.z = Input.get_axis("move_forward", "move_back")
	move = move.limit_length(1.0)

	# Direction relative to player facing
	move = move.rotated(Vector3.UP, global_rotation.y)

	return move * move_speed

func _process_firing(delta: float, process_input: bool) -> void:
	if replicator.has_authority():
		_fire_timer -= delta

		if process_input and _fire_timer <= 0 and Input.is_action_just_pressed("fire"):
			_fire_timer += fire_cooldown
			_fire()

	# Compare local counter to replicated counter to detect new fire events.
	if _visible_fire_count < net_fire_count:
		_show_fire_effects()

	_visible_fire_count = net_fire_count

func _fire() -> void:
	net_fire_count += 1
	fire_ray.force_raycast_update()

	if fire_ray.is_colliding():
		net_hit_position = fire_ray.get_collision_point()
		net_hit_normal = fire_ray.get_collision_normal()

		var collider := fire_ray.get_collider()

		# Duck-type check — both ShooterPlayer and Chicken expose a health property.
		if "health" in collider:
			collider.health.take_damage(1, true)

	else:
		net_hit_position = fire_ray.target_position
		# Zero normal signals "no surface hit" — used to skip impact effect spawning.
		net_hit_normal = Vector3.ZERO

func _show_fire_effects() -> void:
	muzzle_flash.restart()
	fire_sound.play()

	weapon_state_machine.travel("Fire")

	# Spawn impact effect
	if net_hit_normal != Vector3.ZERO:
		var impact := impact_effect.instantiate()
		get_tree().root.add_child(impact)

		impact.global_position = net_hit_position
		impact.look_at(camera.global_transform.origin, Vector3.UP, true)

func _show_jump() -> void:
	# Squash-stretch is applied only on remote players (local player is first person).
	if not replicator.has_authority():
		scaling_root.scale = Vector3(0.75, 1.2, 0.75)

	jump_sound.play()
	movement_state_machine.travel("Jump")

func _show_land() -> void:
	# Squash-stretch is applied only on remote players (local player is first person).
	if not replicator.has_authority():
		scaling_root.scale = Vector3(1.25, 0.75, 1.25)

	land_sound.play()
