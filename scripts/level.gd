extends Node3D

@export var grid_map: GridMap
@export var player_start_tile_id: int = 2

func _ready() -> void:
	LevelMap.setup(grid_map)
	_apply_player_start()

func _apply_player_start() -> void:
	var cells := grid_map.get_used_cells_by_item(player_start_tile_id)
	if cells.is_empty():
		return
	var cell3: Vector3i = cells[0]
	var start := Vector2i(cell3.x, cell3.z)
	Player.grid_pos = start
	Player.position = Grid.grid_to_world(start)
	# Erase the marker tile so it's invisible at runtime
	grid_map.set_cell_item(cell3, -1)
