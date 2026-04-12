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
	SquadManager.register(self )
	SquadManager.active_changed.connect(_on_active_changed)
	# Only the first registered member starts as active camera
	_update_camera()

var _highlighted_enemy: Node = null
var _viewport_size: Vector2 = Vector2(1152, 648) # updated each frame

func _update_camera() -> void:
	var cam := get_node_or_null("Camera3D")
	if cam:
		cam.current = (SquadManager.active_member == self )
	# Hide weapon when not active
	var weapon := get_node_or_null("Camera3D/Weapon")
	if weapon:
		weapon.visible = (SquadManager.active_member == self )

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
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			shoot_at_mouse(mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_update_aim(mm.position)

func _update_aim(mouse_pos: Vector2) -> void:
	# Weapon sway: rotate weapon node based on mouse X offset from screen center
	var weapon := get_node_or_null("Camera3D/Weapon") as Node3D
	var cam := get_node_or_null("Camera3D") as Camera3D
	if weapon and cam:
		_viewport_size = get_viewport().get_visible_rect().size
		var offset_x := (mouse_pos.x / _viewport_size.x - 0.5) * 2.0 # -1 to 1
		var target_rot_y := -offset_x * deg_to_rad(45.0)
		var offset_y := (mouse_pos.y / _viewport_size.y - 0.5) * 2.0
		var target_rot_x := -offset_y * deg_to_rad(20.0)
		weapon.rotation.y = lerp(weapon.rotation.y, target_rot_y, 0.2)
		weapon.rotation.x = lerp(weapon.rotation.x, target_rot_x, 0.2)
	# Enemy highlight: tint hovered targetable enemies red
	var hovered := _get_hovered_enemy(mouse_pos)
	if hovered != _highlighted_enemy:
		if _highlighted_enemy != null and is_instance_valid(_highlighted_enemy):
			_set_enemy_highlight(_highlighted_enemy, false)
		_highlighted_enemy = hovered
		if _highlighted_enemy != null:
			_set_enemy_highlight(_highlighted_enemy, true)

func _get_hovered_enemy(mouse_pos: Vector2) -> Node:
	var cam := get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return null
	var origin := cam.project_ray_origin(mouse_pos)
	var ray_end := origin + cam.project_ray_normal(mouse_pos) * shoot_range * Grid.CELL_SIZE
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, ray_end)
	query.collision_mask = 2
	query.collide_with_areas = true
	var result := space.intersect_ray(query)
	if result.is_empty():
		return null
	var hit_node: Node = result["collider"].get_parent()
	if not hit_node.is_in_group("enemies"):
		return null
	var enemy_cell: Vector2i = hit_node.grid_pos
	var forward: Vector2i = DIR_VECTORS[facing]
	var to_enemy: Vector2i = enemy_cell - grid_pos
	var dot: int = forward.x * to_enemy.x + forward.y * to_enemy.y
	if dot <= 0:
		return null
	if not _has_clear_line(grid_pos, enemy_cell):
		return null
	return hit_node

func _set_enemy_highlight(enemy: Node, on: bool) -> void:
	var mesh := enemy.get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mesh == null:
		return
	if on:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.2, 0.2)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.1, 0.1)
		mat.emission_energy_multiplier = 0.6
		mesh.material_overlay = mat
	else:
		mesh.material_overlay = null

func take_damage(amount: int) -> void:
	hp -= amount
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		SquadManager.unregister(self )
		member_died.emit(self )
		queue_free()

func shoot_at_mouse(mouse_pos: Vector2) -> void:
	var cam := get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return
	var origin := cam.project_ray_origin(mouse_pos)
	var ray_end := origin + cam.project_ray_normal(mouse_pos) * shoot_range * Grid.CELL_SIZE
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, ray_end)
	query.collision_mask = 2 # layer 2 = enemy Area3D
	query.collide_with_areas = true
	var result := space.intersect_ray(query)
	if result.is_empty():
		return
	var hit_node: Node = result["collider"].get_parent()
	if not hit_node.is_in_group("enemies"):
		return
	var enemy_cell: Vector2i = hit_node.grid_pos
	var forward: Vector2i = DIR_VECTORS[facing]
	var to_enemy := enemy_cell - grid_pos
	var dot: int = forward.x * to_enemy.x + forward.y * to_enemy.y
	if dot <= 0:
		return
	if not _has_clear_line(grid_pos, enemy_cell):
		return
	hit_node.take_damage(shoot_damage)
	TurnManager.end_player_turn()

func _has_clear_line(from: Vector2i, to: Vector2i) -> bool:
	var dir := (to - from)
	var steps: int = max(abs(dir.x), abs(dir.y))
	for i in range(1, steps):
		var cell := Vector2i(
			from.x + roundi(float(dir.x) * i / steps),
			from.y + roundi(float(dir.y) * i / steps)
		)
		if _walls_block(cell) or _marine_at(cell):
			return false
	return true

func _walls_block(cell: Vector2i) -> bool:
	return not LevelMap.is_walkable(cell) and not _enemy_at(cell) and not _marine_at(cell)

func _marine_at(cell: Vector2i) -> bool:
	for member in SquadManager.members:
		if member != self and member.grid_pos == cell:
			return true
	return false

# Called by TurnManager after enemies act — fires at closest enemy in 180° front arc
func do_overwatch() -> void:
	if hp <= 0:
		return
	var forward: Vector2i = DIR_VECTORS[facing]
	var best_enemy: Node = null
	var best_dist: int = shoot_range + 1
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var to_enemy: Vector2i = enemy.grid_pos - grid_pos
		var dist: int = abs(to_enemy.x) + abs(to_enemy.y)
		if dist > shoot_range:
			continue
		# Must be in front 180° arc
		var dot: int = forward.x * to_enemy.x + forward.y * to_enemy.y
		if dot <= 0:
			continue
		# Must have clear line of sight
		if not _has_clear_line(grid_pos, enemy.grid_pos):
			continue
		if dist < best_dist:
			best_dist = dist
			best_enemy = enemy
	if best_enemy != null:
		best_enemy.take_damage(shoot_damage)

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
