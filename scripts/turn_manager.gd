extends Node

signal player_turn_ended

func end_player_turn() -> void:
	# Notify all enemies to take their step
	get_tree().call_group("enemies", "take_turn")
	player_turn_ended.emit()
