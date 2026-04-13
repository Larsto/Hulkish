extends Node

signal player_turn_ended

func end_player_turn() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			enemy.take_turn()
	_do_overwatch()
	player_turn_ended.emit()

func _do_overwatch() -> void:
	# All inactive squad members shoot enemies in their line of sight
	for member in SquadManager.members:
		if is_instance_valid(member) and member != SquadManager.active_member:
			member.do_overwatch()
