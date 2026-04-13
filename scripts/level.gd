extends Node3D

@export var grid_map: GridMap
@export var player_start_tile_id: int = 2
@export var player_start2_tile_id: int = 3
@export var player_start3_tile_id: int = 4
@export var player_start4_tile_id: int = 5
@export var door_tile_id: int = 6
@export var objective_tile_id: int = 7
@export var squad_member_scene: PackedScene
@export var door_scene: PackedScene
@export var objective_scene: PackedScene

func _ready() -> void:
	LevelMap.setup(grid_map)
	_spawn_doors()
	_spawn_objectives()
	_apply_player_start(player_start_tile_id, true)
	_apply_player_start(player_start2_tile_id, false)
	_apply_player_start(player_start3_tile_id, false)
	_apply_player_start(player_start4_tile_id, false)

func _spawn_objectives() -> void:
	if objective_scene == null:
		return
	for cell3 in grid_map.get_used_cells_by_item(objective_tile_id):
		grid_map.set_cell_item(cell3, -1)
		var obj: Node3D = objective_scene.instantiate()
		obj.grid_pos = Vector2i(cell3.x, cell3.z)
		obj.connect("objective_destroyed", _on_objective_destroyed)
		add_child(obj)
		_objectives_total += 1

var _objectives_total: int = 0
var _objectives_destroyed: int = 0

func _on_objective_destroyed() -> void:
	_objectives_destroyed += 1
	if _objectives_destroyed >= _objectives_total:
		_trigger_win()

func _trigger_win() -> void:
	get_tree().call_group("hud", "show_win")

func _spawn_doors() -> void:
	if door_scene == null:
		return
	for cell3 in grid_map.get_used_cells_by_item(door_tile_id):
		grid_map.set_cell_item(cell3, -1)
		var door: Node3D = door_scene.instantiate()
		door.grid_pos = Vector2i(cell3.x, cell3.z)
		add_child(door)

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
