extends Node

signal player_turn_ended

func end_player_turn() -> void:
	get_tree().call_group("enemies", "take_turn")
	_do_overwatch()
	player_turn_ended.emit()

func _do_overwatch() -> void:
	# All inactive squad members shoot enemies in their line of sight
	for member in SquadManager.members:
		if member != SquadManager.active_member:
			member.do_overwatch()
