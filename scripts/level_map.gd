extends Node

var _walls: Dictionary = {}  # Vector2i -> true

func is_walkable(cell: Vector2i) -> bool:
	return not _walls.has(cell) and not _has_enemy_at(cell)

func add_wall(cell: Vector2i) -> void:
	_walls[cell] = true

func remove_wall(cell: Vector2i) -> void:
	_walls.erase(cell)

func _has_enemy_at(cell: Vector2i) -> bool:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.grid_pos == cell:
			return true
	return false
