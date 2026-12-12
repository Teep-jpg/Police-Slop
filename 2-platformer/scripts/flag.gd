## Goal area that triggers the win condition when a qualifying player enters.
extends Area3D

# SIGNAL HANDLERS

func _on_body_entered(body: Node3D) -> void:
	var player = body as PlatformerPlayer
	if player == null:
		return
	if not Fusion.is_master_client():
		return

	SceneContext.platformer_game.flag_reached(player)
