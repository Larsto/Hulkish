extends Node3D

@export var enemy_scene: PackedScene
@export var grid_map: GridMap
@export var spawn_tile_id: int = 1 # MeshLibrary item ID used to mark spawn cells
@export var max_enemies: int = 3
@export var spawn_every_turns: int = 5

var _turns_since_spawn: int = 0
var _spawn_cells: Array = []

func _ready() -> void:
	TurnManager.player_turn_ended.connect(_on_player_turn_ended)
	# Cache spawn cells then erase the marker tiles so they're invisible in game
	if grid_map:
		for cell3 in grid_map.get_used_cells_by_item(spawn_tile_id):
			_spawn_cells.append(Vector2i(cell3.x, cell3.z))
			grid_map.set_cell_item(cell3, -1)

func _on_player_turn_ended() -> void:
	_turns_since_spawn += 1
	if _turns_since_spawn >= spawn_every_turns:
		_turns_since_spawn = 0
		try_spawn()

func try_spawn() -> void:
	if enemy_scene == null or grid_map == null:
		return
	var current := get_tree().get_nodes_in_group("enemies").size()
	if current >= max_enemies:
		return
	var spawn_cell := _find_spawn_cell()
	if spawn_cell == Vector2i(-9999, -9999):
		return
	var enemy: Node3D = enemy_scene.instantiate()
	enemy.grid_pos = spawn_cell
	get_parent().add_child(enemy)
	enemy.add_to_group("enemies")
	# Randomise HP: weak(2-4) or normal(5-7)
	var new_hp: int = randi_range(2, 4) if randi_range(0, 1) == 0 else randi_range(5, 7)
	enemy.max_hp = new_hp
	enemy.hp = new_hp

func _find_spawn_cell() -> Vector2i:
	var cells := _spawn_cells.duplicate()
	cells.shuffle()
	for cell in cells:
		if LevelMap.is_walkable(cell):
			return cell
	return Vector2i(-9999, -9999)
