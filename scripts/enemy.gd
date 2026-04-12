extends Node3D

@export var grid_pos := Vector2i(0, 0)
@export var max_hp: int = 3
@export var attack_damage: int = 1

var hp: int
var is_moving := false

func _ready() -> void:
	hp = max_hp
	position = Grid.grid_to_world(grid_pos)

func take_damage(amount: int) -> void:
	hp -= amount
	if hp <= 0:
		die()

func die() -> void:
	queue_free()

func take_turn() -> void:
	if is_moving:
		return
	var next: Vector2i = LevelMap.get_step_toward(grid_pos, Player.grid_pos)
	if next == Vector2i(-9999, -9999):
		return  # no path to player
	if next == Player.grid_pos:
		# Adjacent — melee attack
		Player.take_damage(attack_damage)
	elif LevelMap.is_walkable(next):
		grid_pos = next
		_animate_move(Grid.grid_to_world(grid_pos))

func _animate_move(target_world: Vector3) -> void:
	is_moving = true
	var tween := create_tween()
	tween.tween_property(self, "position", target_world, 0.15)
	tween.tween_callback(func(): is_moving = false)
