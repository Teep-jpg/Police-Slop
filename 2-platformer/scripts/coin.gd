## Collectible coin that respawns after a cooldown. Uses client-side prediction for immediate visual feedback.
class_name Coin extends Area3D

@onready var cooldown_timer: Timer = $CooldownTimer
@onready var replicator: FusionSharedReplicator = $FusionReplicator
@onready var collect_sound: AudioStreamPlayer3D = $CollectSound

## Networked active state. Clients predict this locally for instant feedback.
var net_active: bool = true:
	set(value):
		net_active = value
		_set_active(value)

var _time := 0.0

# NODE METHODS

func _ready() -> void:
	# Update visual on ready
	_set_active(net_active)

func _process(delta: float) -> void:
	rotate_y(2 * delta)
	position.y += cos(_time * 5) * delta

	_time += delta

# SIGNAL HANDLERS

func _on_body_entered(body: Node3D) -> void:
	var player := body as PlatformerPlayer
	if player == null or player != SceneContext.local_player:
		return

	Fusion.rpc_to(Fusion.TARGET_OWNER, rpc_request_collect, player.replicator.get_owner_id())

	# Even clients without authority will temporarily modify (predict) this networked property to have
	# immediate visual feedback. Process method makes sure the coin disappears and particle is stopped.
	net_active = false

func _on_cooldown_timer_timeout() -> void:
	net_active = true

# RPCs

@rpc("any_peer")
func rpc_request_collect(collector_id: int) -> void:
	if not net_active:
		return

	net_active = false
	cooldown_timer.start()

	Fusion.rpc_to_player(collector_id, rpc_collected)

@rpc
func rpc_collected() -> void:
	if SceneContext.local_player != null:
		SceneContext.local_player.collect_coin()

	collect_sound.play()

# PRIVATE METHODS

func _set_active(active: bool) -> void:
	# Monitoring cannot be set directly here as it is called from the detection loop.
	set_deferred("monitoring", active)

	$Mesh.visible = active
	$Particles.emitting = active # Start/Stop emitting stars
