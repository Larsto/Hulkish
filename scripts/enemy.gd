extends Node3D

var grid_pos := Vector2i(0, 0)

func take_turn() -> void:
	# Simple example: move toward player one axis at a time
	var dir := (Player.grid_pos - grid_pos).sign()
	var target := grid_pos + Vector2i(dir.x, 0)
	if LevelMap.is_walkable(target):
		grid_pos = target
		position = Grid.grid_to_world(grid_pos)
