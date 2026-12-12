## Shooter HUD displaying health, score, hit indicator, best hunter, and game-over state.
extends Control

@export var score_label: Label
@export var best_hunter_label: RichTextLabel
@export var win_label: RichTextLabel
@export var health_group: Control
@export var hit_indicator: ColorRect
@export var alive_group: Control
@export var death_group: Control
@export var hit_sound: AudioStreamPlayer
@export var death_sound: AudioStreamPlayer

# NODE METHODS

func _ready() -> void:
	SceneContext.local_player_changed.connect(_on_local_player_changed)

	var game = SceneContext.shooter_game
	game.best_hunter_changed.connect(_on_best_hunter_changed)
	game.game_state_changed.connect(_on_game_state_changed)

	hit_indicator.modulate.a = 0.0
	death_group.visible = false

	# Update UI
	_on_best_hunter_changed(game.net_best_hunter_id)
	_on_game_state_changed(game.net_is_finished)

func _process(delta: float) -> void:
	# Fade hit indicator
	hit_indicator.modulate.a = maxf(hit_indicator.modulate.a - delta, 0.0)

# SIGNAL HANDLERS

func _on_local_player_changed(player: ShooterPlayer) -> void:
	if player == null:
		return

	player.health.health_changed.connect(_on_health_changed)
	player.score_changed.connect(_on_score_changed)

	# Update UI
	_on_health_changed(player.health.net_health, 0)
	_on_score_changed(player.net_score)

func _on_health_changed(current: int, previous: int) -> void:
	if current < previous:
		hit_indicator.modulate.a = 0.8

		if current > 0:
			hit_sound.play()
		else:
			death_sound.play()

	alive_group.visible = current > 0
	death_group.visible = current <= 0

	for i in health_group.get_child_count():
		var heart := health_group.get_child(i)
		heart.modulate.a = 1.0 if i < current else 0.2

func _on_score_changed(score: int) -> void:
	score_label.text = str(score)

func _on_best_hunter_changed(player_id: int) -> void:
	best_hunter_label.visible = player_id >= 0

	if player_id < 0:
		return

	for player_node in get_tree().get_nodes_in_group("Players"):
		var player := player_node as ShooterPlayer
		if player_id == player.replicator.get_owner_id():
			best_hunter_label.text = "Best hunter: %s" % player.net_nickname
			return

	# Fallback
	best_hunter_label.text = "Best hunter: Unknown"

func _on_game_state_changed(is_finished: bool):
	win_label.visible = is_finished

	if is_finished:
		best_hunter_label.visible = false
		win_label.text = "Game finished, unknown winner"

		var game = SceneContext.shooter_game

		for player_node in get_tree().get_nodes_in_group("Players"):
			var player := player_node as ShooterPlayer
			if game.net_best_hunter_id == player.replicator.get_owner_id():
				win_label.text = "Winner is %s!" % player.net_nickname
				break
