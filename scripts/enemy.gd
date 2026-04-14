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
	# Play hit sound
	var snd := AudioStreamPlayer3D.new()
	snd.stream = load("res://audio/monster_damaged.wav")
	snd.max_distance = 40.0
	snd.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
	add_child(snd)
	snd.play()
	snd.finished.connect(func(): if is_instance_valid(snd): snd.queue_free())
	if hp <= 0:
		die()

func die() -> void:
	var snd := AudioStreamPlayer3D.new()
	snd.stream = load("res://audio/monster_death.wav")
	snd.max_distance = 40.0
	snd.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
	get_tree().current_scene.add_child(snd)
	snd.global_position = global_position
	snd.play()
	snd.finished.connect(func(): if is_instance_valid(snd): snd.queue_free())
	# Play death animation then remove
	var spr := get_node_or_null("MeshInstance3D") as AnimatedSprite3D
	if spr:
		spr.position.y = 0.8
		spr.play(&"death")
		spr.animation_finished.connect(func(): queue_free())
	else:
		queue_free()

func take_turn() -> void:
	if is_moving:
		return
	# Target the nearest squad member
	var target_member: Node3D = SquadManager.nearest_member_to(grid_pos)
	if target_member == null or not is_instance_valid(target_member):
		return
	# Check adjacency first — if next to target, attack directly
	var diff: Vector2i = target_member.grid_pos - grid_pos
	if abs(diff.x) + abs(diff.y) == 1:
		target_member.take_damage(attack_damage)
		return
	var next: Vector2i = LevelMap.get_step_toward(grid_pos, target_member.grid_pos)
	if next == Vector2i(-9999, -9999):
		return
	# If next step is a closed door, open it only if no marine is close to it
	if LevelMap.has_door_at(next):
		var door = LevelMap.get_door_at(next)
		if is_instance_valid(door) and not door.is_open:
			var marine_nearby := false
			for member in SquadManager.members:
				if is_instance_valid(member):
					var d: int = abs(member.grid_pos.x - next.x) + abs(member.grid_pos.y - next.y)
					if d <= 3:
						marine_nearby = true
						break
			if not marine_nearby:
				door.open()
			return
	if LevelMap.is_walkable(next):
		grid_pos = next
		_animate_move(Grid.grid_to_world(grid_pos))

func _animate_move(target_world: Vector3) -> void:
	is_moving = true
	var tween := create_tween()
	tween.tween_property(self , "position", target_world, 0.15)
	tween.tween_callback(func(): is_moving = false)
