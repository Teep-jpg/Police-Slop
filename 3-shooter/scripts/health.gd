## Networked health component handling damage, death, and kill reward notification.
class_name Health extends Node

signal hit_received
signal health_changed(current: int, previous: int)

@export var initial_health: int = 3
## Score reward sent to the killer via [method rpc_kill_confirmed].
@export var kill_reward: int = 1

@export var replicator: FusionSharedReplicator

@onready var finish_timer: Timer = $FinishTimer

var is_alive: bool:
	get: return net_health > 0

## Returns [code]true[/code] when dead and the respawn timer has elapsed.
var is_finished: bool:
	get: return not is_alive and finish_timer.is_stopped()

var net_health: int:
	set(value):
		var previous := net_health
		net_health = value
		health_changed.emit(value, previous)

# Replicated hit counter — compared against _local_hits to detect new hits from network sync
# and emit hit_received only once per hit.
var net_hits: int:
	set(value):
		net_hits = value
		if net_hits > _local_hits:
			_local_hits = net_hits
			hit_received.emit()

var _local_hits: int

# PUBLIC METHODS

## Sends damage to the authority via RPC. Emits [signal hit_received] locally for responsive visuals.
func take_damage(damage: int, report_kill := false) -> void:
	if not is_alive or damage <= 0:
		return

	Fusion.rpc_to(Fusion.TARGET_OWNER, rpc_take_damage, damage, report_kill)

	# To have responsive hit reactions on all clients,
	# hit received signal is emitted right away.
	if not replicator.has_authority():
		hit_received.emit()
		_local_hits += 1

# NODE METHODS

func _ready() -> void:
	_local_hits = net_hits

# RPCs

@rpc("any_peer")
func rpc_take_damage(damage: int, report_kill: bool) -> void:
	if not is_alive or damage <= 0:
		return

	var new_health = maxi(net_health - damage, 0)
	if new_health == 0:
		finish_timer.start()

	# Set of net_health will trigger health_changed signal, it is better to already have
	# finish_timer running so is_finished returns correct value in signal handlers.
	net_health = new_health
	net_hits += 1

	if not is_alive and report_kill:
		Fusion.rpc_to_player(Fusion.get_rpc_sender(), rpc_kill_confirmed)

@rpc
func rpc_kill_confirmed() -> void:
	# This RPC will be received only by the killer player
	# so we can assume the reward goes to the local player.
	SceneContext.shooter_game.kill_confirmed(kill_reward)
