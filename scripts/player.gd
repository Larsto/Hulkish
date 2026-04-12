extends Node3D

enum Facing {NORTH, EAST, SOUTH, WEST}

var grid_pos := Vector2i(0, 0)
var facing := Facing.NORTH
var is_moving := false

var max_hp: int = 10
var hp: int = 10
var shoot_damage: int = 2
var shoot_range: int = 8  # max cells the shot travels

signal hp_changed(new_hp: int, max_hp: int)
signal player_died

func _ready() -> void:
	position = Grid.grid_to_world(grid_pos)

const DIR_VECTORS := {
	Facing.NORTH: Vector2i(0, -1),
	Facing.EAST: Vector2i(1, 0),
	Facing.SOUTH: Vector2i(0, 1),
	Facing.WEST: Vector2i(-1, 0),
}

func _unhandled_input(event: InputEvent) -> void:
	if is_moving:
		return
	if event.is_action_pressed("move_forward"):
		try_move(DIR_VECTORS[facing])
	elif event.is_action_pressed("move_back"):
		try_move(-DIR_VECTORS[facing])
	elif event.is_action_pressed("strafe_left"):
		try_move(DIR_VECTORS[(facing + 3) % 4])
	elif event.is_action_pressed("strafe_right"):
		try_move(DIR_VECTORS[(facing + 1) % 4])
	elif event.is_action_pressed("turn_left"):
		turn(-1)
	elif event.is_action_pressed("turn_right"):
		turn(1)
	elif event.is_action_pressed("shoot"):
		shoot()

func take_damage(amount: int) -> void:
	hp -= amount
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		player_died.emit()

func shoot() -> void:
	var dir: Vector2i = DIR_VECTORS[facing]
	for i in range(1, shoot_range + 1):
		var cell: Vector2i = grid_pos + dir * i
		# Stop at walls
		if not LevelMap.is_walkable(cell) and not _enemy_at(cell):
			break
		var enemy := _enemy_at(cell)
		if enemy:
			enemy.take_damage(shoot_damage)
			TurnManager.end_player_turn()
			return
	# Shot hit nothing — still costs a turn
	TurnManager.end_player_turn()

func _enemy_at(cell: Vector2i) -> Node:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.grid_pos == cell:
			return enemy
	return null

func try_move(dir: Vector2i) -> void:
	var target := grid_pos + dir
	if not LevelMap.is_walkable(target):
		return
	grid_pos = target
	_animate_move(Grid.grid_to_world(target))
	TurnManager.end_player_turn()

func turn(delta: int) -> void:
	facing = (facing + delta + 4) % 4 as Facing
	_animate_turn(delta)
	TurnManager.end_player_turn()

func _animate_move(target_world: Vector3) -> void:
	is_moving = true
	var tween := create_tween()
	tween.tween_property(self , "position", target_world, 0.15)
	tween.tween_callback(func(): is_moving = false)

func _animate_turn(delta: int) -> void:
	is_moving = true
	var target_rot := rotation.y + delta * -PI / 2.0
	var tween := create_tween()
	tween.tween_property(self , "rotation:y", target_rot, 0.12)
	tween.tween_callback(func(): is_moving = false)
