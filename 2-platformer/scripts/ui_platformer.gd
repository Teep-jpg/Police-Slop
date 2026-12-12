## Platformer HUD displaying coin count and winner announcement.
extends Control

@export var coins_label: Label

@onready var win_label: RichTextLabel = $WinLabel

# NODE METHODS

func _ready() -> void:
	SceneContext.local_player_changed.connect(_on_local_player_changed)

	var game = SceneContext.platformer_game
	game.game_winner_changed.connect(_on_game_winner_changed)

	# Update UI on start
	_on_game_winner_changed(game.net_winner)

# SIGNAL HANDLERS

func _on_local_player_changed(player: PlatformerPlayer):
	if player != null:
		player.coins_changed.connect(_update_coins)
		_update_coins(player.net_coins)
	else:
		_update_coins(0)

func _on_game_winner_changed(winner: int):
	if winner < 0:
		win_label.visible = false
		return

	win_label.visible = true

	for player_node in get_tree().get_nodes_in_group("Players"):
		var player := player_node as PlatformerPlayer
		if winner == player.replicator.get_owner_id():
			win_label.text = "Winner is %s!" % player.net_nickname
			return

	win_label.text = "Game finished, unknown winner"

# PRIVATE METHODS

func _update_coins(coins: int):
	coins_label.text = str(coins)
