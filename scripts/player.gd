extends Node3D

enum Facing {NORTH, EAST, SOUTH, WEST}

var grid_pos := Vector2i(0, 0)
var facing := Facing.NORTH
var is_moving := false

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

func try_move(dir: Vector2i) -> void:
	var target := grid_pos + dir
	if not LevelMap.is_walkable(target):
		return
	grid_pos = target
	_animate_move(Grid.grid_to_world(target))
	TurnManager.end_player_turn()

func turn(delta: int) -> void:
	facing = (facing + delta + 4) % 4 as Facing
	_animate_turn()
	TurnManager.end_player_turn()

func _animate_move(target_world: Vector3) -> void:
	is_moving = true
	var tween := create_tween()
	tween.tween_property(self , "position", target_world, 0.15)
	tween.tween_callback(func(): is_moving = false)

func _animate_turn() -> void:
	is_moving = true
	var target_rot := facing * -PI / 2.0
	var tween := create_tween()
	tween.tween_property(self , "rotation:y", target_rot, 0.12)
	tween.tween_callback(func(): is_moving = false)
