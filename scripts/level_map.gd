extends Node

var _walls: Dictionary = {} # Vector2i -> true
var _door_cells: Dictionary = {} # Vector2i -> Door node (closed doors)
var _astar: AStarGrid2D

func setup(grid_map: GridMap) -> void:
	_walls.clear()
	_door_cells.clear()
	_astar = null
	for cell in grid_map.get_used_cells_by_item(0): # item 0 = Wall only
		add_wall(Vector2i(cell.x, cell.z))
	_build_astar()

func _build_astar() -> void:
	if _walls.is_empty():
		return
	# Compute bounding box from wall cells
	var keys := _walls.keys()
	var min_x: int = keys[0].x
	var max_x: int = keys[0].x
	var min_z: int = keys[0].y
	var max_z: int = keys[0].y
	for cell: Vector2i in keys:
		min_x = min(min_x, cell.x)
		max_x = max(max_x, cell.x)
		min_z = min(min_z, cell.y)
		max_z = max(max_z, cell.y)
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(min_x - 1, min_z - 1, max_x - min_x + 3, max_z - min_z + 3)
	_astar.cell_size = Vector2(1, 1)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_astar.update()
	for cell: Vector2i in _walls.keys():
		_astar.set_point_solid(cell, true)

# Returns the next cell to step into when moving from 'from' toward 'to'.
# Returns Vector2i(-9999, -9999) if no path exists.
func get_step_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	if _astar == null:
		return Vector2i(-9999, -9999)
	if not _astar.region.has_point(from) or not _astar.region.has_point(to):
		return Vector2i(-9999, -9999)
	var path := _astar.get_id_path(from, to)
	if path.size() < 2:
		return Vector2i(-9999, -9999)
	return path[1]

func is_walkable(cell: Vector2i) -> bool:
	return not _walls.has(cell) and not _has_enemy_at(cell) and not _has_marine_at(cell)

func _has_marine_at(cell: Vector2i) -> bool:
	for member in SquadManager.members:
		if is_instance_valid(member) and member.grid_pos == cell:
			return true
	return false

func add_wall(cell: Vector2i) -> void:
	_walls[cell] = true
	if _astar != null and _astar.region.has_point(cell):
		_astar.set_point_solid(cell, true)

func remove_wall(cell: Vector2i) -> void:
	_walls.erase(cell)
	if _astar != null and _astar.region.has_point(cell):
		_astar.set_point_solid(cell, false)

# Register a door: blocks movement (adds to _walls) but A* stays passable so
# enemies can plan routes through closed doors.
func register_door(cell: Vector2i, door_node) -> void:
	_door_cells[cell] = door_node
	_walls[cell] = true
	# Deliberately NOT marking A* solid — enemies pathfind through doors.

func unregister_door(cell: Vector2i) -> void:
	_door_cells.erase(cell)
	_walls.erase(cell)

func has_door_at(cell: Vector2i) -> bool:
	return _door_cells.has(cell)

func get_door_at(cell: Vector2i) -> Node:
	return _door_cells.get(cell, null)

func _has_enemy_at(cell: Vector2i) -> bool:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.grid_pos == cell:
			return true
	return false
