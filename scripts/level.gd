extends Node3D

@export var grid_map: GridMap
@export var player_start_tile_id: int = 2
@export var player_start2_tile_id: int = 3
@export var player_start3_tile_id: int = 4
@export var player_start4_tile_id: int = 5
@export var squad_member_scene: PackedScene

func _ready() -> void:
	LevelMap.setup(grid_map)
	_apply_player_start(player_start_tile_id, true)
	_apply_player_start(player_start2_tile_id, false)
	_apply_player_start(player_start3_tile_id, false)
	_apply_player_start(player_start4_tile_id, false)

func _apply_player_start(tile_id: int, is_first: bool) -> void:
	var cells := grid_map.get_used_cells_by_item(tile_id)
	if cells.is_empty():
		return
	var cell3: Vector3i = cells[0]
	var start := Vector2i(cell3.x, cell3.z)
	grid_map.set_cell_item(cell3, -1)
	if is_first:
		# First member is the existing Player autoload
		Player.grid_pos = start
		Player.position = Grid.grid_to_world(start)
	else:
		# Spawn additional squad members from scene
		if squad_member_scene == null:
			return
		var member: Node3D = squad_member_scene.instantiate()
		add_child(member)
		# Set after add_child so it overrides _ready()'s default position
		member.grid_pos = start
		member.position = Grid.grid_to_world(start)
