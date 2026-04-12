extends Node3D

enum Facing {NORTH, EAST, SOUTH, WEST}

@export var grid_pos := Vector2i(0, 0)
var facing := Facing.NORTH
var is_moving := false

var max_hp: int = 10
var hp: int = 10
var shoot_damage: int = 2
var shoot_range: int = 8

signal hp_changed(new_hp: int, max_hp: int)
signal member_died(member: Node3D)

func _ready() -> void:
	hp = max_hp
	position = Grid.grid_to_world(grid_pos)
	SquadManager.register(self)
	SquadManager.active_changed.connect(_on_active_changed)
	# Only the first registered member starts as active camera
	_update_camera()

func _update_camera() -> void:
	var cam := get_node_or_null("Camera3D")
	if cam:
		cam.current = (SquadManager.active_member == self)

func _on_active_changed(_new_member: Node3D) -> void:
	_update_camera()

const DIR_VECTORS := {
	Facing.NORTH: Vector2i(0, -1),
	Facing.EAST: Vector2i(1, 0),
	Facing.SOUTH: Vector2i(0, 1),
	Facing.WEST: Vector2i(-1, 0),
}

func _unhandled_input(event: InputEvent) -> void:
	# Only the active squad member accepts input
	if SquadManager.active_member != self:
		return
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
		SquadManager.unregister(self )
		member_died.emit(self )
		queue_free()

func shoot() -> void:
	var dir: Vector2i = DIR_VECTORS[facing]
	for i in range(1, shoot_range + 1):
		var cell: Vector2i = grid_pos + dir * i
		# Stop at walls
		if _walls_block(cell):
			break
		# Stop at squad members (can't shoot through them)
		if _marine_at(cell):
			break
		var enemy := _enemy_at(cell)
		if enemy:
			enemy.take_damage(shoot_damage)
			TurnManager.end_player_turn()
			return
	TurnManager.end_player_turn()

func _walls_block(cell: Vector2i) -> bool:
	return not LevelMap.is_walkable(cell) and not _enemy_at(cell) and not _marine_at(cell)

func _marine_at(cell: Vector2i) -> bool:
	for member in SquadManager.members:
		if member != self and member.grid_pos == cell:
			return true
	return false

# Called by TurnManager after enemies act — fires at any enemy in line of sight
func do_overwatch() -> void:
	if hp <= 0:
		return
	var dir: Vector2i = DIR_VECTORS[facing]
	for i in range(1, shoot_range + 1):
		var cell: Vector2i = grid_pos + dir * i
		if not LevelMap.is_walkable(cell) and not _enemy_at(cell):
			break
		var enemy := _enemy_at(cell)
		if enemy:
			enemy.take_damage(shoot_damage)
			return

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
