extends Node3D

enum Facing {NORTH, EAST, SOUTH, WEST}

@export var grid_pos := Vector2i(0, 0)
var facing := Facing.NORTH
var is_moving := false

var squad_number: int = 0 # assigned once at registration, never changes
var max_hp: int = 10
var hp: int = 10
var shoot_damage: int = 2
var melee_damage: int = 4
var shoot_range: int = 8
var shoot_cooldown: float = 0.4 # seconds between shots
var _shoot_timer: float = 0.0
var move_cooldown: float = 0.25 # seconds between moves/turns
var _move_timer: float = 0.0

signal hp_changed(new_hp: int, max_hp: int)
signal member_died(member: Node3D)

func _ready() -> void:
	hp = max_hp
	position = Grid.grid_to_world(grid_pos)
	# Third-person gun visible when this marine is inactive
	_tp_weapon = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.08, 0.55)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.1, 0.08) # near-black gunmetal
	_tp_weapon.mesh = box
	_tp_weapon.material_override = mat
	_tp_weapon.position = Vector3(0.28, 1.25, -0.25)
	_tp_weapon.rotation_degrees = Vector3(0, 0, 0)
	_tp_weapon.visible = false
	add_child(_tp_weapon)
	SquadManager.register(self )
	SquadManager.active_changed.connect(_on_active_changed)
	# Only the first registered member starts as active camera
	_update_camera()

var _highlighted_enemy: Node = null
var _viewport_size: Vector2 = Vector2(1152, 648) # updated each frame
var _tp_weapon: MeshInstance3D

func _update_camera() -> void:
	var is_active := SquadManager.active_member == self
	var cam := get_node_or_null("Camera3D")
	if cam:
		cam.current = is_active
	# FPS weapon visible only when active
	var weapon := get_node_or_null("Camera3D/Weapon")
	if weapon:
		weapon.visible = is_active
	# Third-person weapon visible only when inactive
	if is_instance_valid(_tp_weapon):
		_tp_weapon.visible = not is_active

func _on_active_changed(_new_member: Node3D) -> void:
	_update_camera()

const DIR_VECTORS := {
	Facing.NORTH: Vector2i(0, -1),
	Facing.EAST: Vector2i(1, 0),
	Facing.SOUTH: Vector2i(0, 1),
	Facing.WEST: Vector2i(-1, 0),
}

func _process(delta: float) -> void:
	if _shoot_timer > 0.0:
		_shoot_timer -= delta
	if _move_timer > 0.0:
		_move_timer -= delta
	_update_sprite_direction()

func _update_sprite_direction() -> void:
	var spr := get_node_or_null("MeshInstance3D") as AnimatedSprite3D
	if spr == null:
		return
	var active := SquadManager.active_member
	if active == null or not is_instance_valid(active) or active == self:
		return
	var cam := active.get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return
	# Flat vector from sprite to camera (ignore Y)
	var to_cam := cam.global_position - global_position
	to_cam.y = 0.0
	to_cam = to_cam.normalized()
	# This marine's forward and right vectors (flat)
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var dot_fwd := fwd.dot(to_cam)
	var dot_right := right.dot(to_cam)
	var anim: StringName
	var flip := false
	if abs(dot_fwd) >= abs(dot_right):
		# Front or back
		anim = &"walk" if dot_fwd >= 0.0 else &"walk_back"
	else:
		# Side — use flip_h to mirror for opposite side
		anim = &"walk_side"
		flip = dot_right > 0.0
	if spr.animation != anim:
		spr.play(anim)
	spr.flip_h = flip

func _unhandled_input(event: InputEvent) -> void:
	# Only the active squad member accepts input
	if SquadManager.active_member != self:
		return
	if is_moving:
		return
	if _move_timer > 0.0:
		return
	if event.is_action_pressed("move_forward"):
		_move_timer = move_cooldown
		try_move(DIR_VECTORS[facing])
	elif event.is_action_pressed("move_back"):
		_move_timer = move_cooldown
		try_move(-DIR_VECTORS[facing])
	elif event.is_action_pressed("strafe_left"):
		_move_timer = move_cooldown
		try_move(DIR_VECTORS[(facing + 3) % 4])
	elif event.is_action_pressed("strafe_right"):
		_move_timer = move_cooldown
		try_move(DIR_VECTORS[(facing + 1) % 4])
	elif event.is_action_pressed("turn_left"):
		_move_timer = move_cooldown
		turn(-1)
	elif event.is_action_pressed("turn_right"):
		_move_timer = move_cooldown
		turn(1)
	elif event.is_action_pressed("interact"):
		_try_interact_door()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if _shoot_timer <= 0.0:
				_shoot_timer = shoot_cooldown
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
		var target_rot_y := -offset_x * deg_to_rad(60.0)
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
	var spr := enemy.get_node_or_null("MeshInstance3D") as Node3D
	if spr == null:
		return
	spr.modulate = Color(0.1, 0.9, 0.3) if on else Color(1, 1, 1)

func take_damage(amount: int) -> void:
	hp -= amount
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		_play_sound_at_self("res://audio/player_death.wav")
		SquadManager.unregister(self )
		member_died.emit(self )
		if self == Player:
			visible = false # autoload — can't be freed, just hide
		else:
			queue_free()
	else:
		_play_sound_at_self("res://audio/player_hurt.wav")

func _play_sound_at_self(path: String) -> void:
	var snd := AudioStreamPlayer3D.new()
	snd.stream = load(path)
	snd.max_distance = 40.0
	snd.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
	get_tree().current_scene.add_child(snd)
	snd.global_position = global_position
	snd.play()
	snd.finished.connect(func(): if is_instance_valid(snd): snd.queue_free())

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
		# Nothing targeted — fire into empty space until a wall stops the bullet
		var weapon_miss := get_node_or_null("Camera3D/Weapon") as Node3D
		var miss_muzzle: Vector3
		if weapon_miss:
			miss_muzzle = weapon_miss.global_position + weapon_miss.global_transform.basis.z * -0.6
		else:
			miss_muzzle = cam.global_position + cam.global_transform.basis.z * -0.5
		var ray_dir := cam.project_ray_normal(mouse_pos)
		var miss_end := _trace_to_wall(miss_muzzle, ray_dir)
		for i in 3:
			if i > 0:
				await get_tree().create_timer(0.05).timeout
			var spread := Vector3(randf_range(-0.08, 0.08), randf_range(-0.04, 0.04), 0.0)
			_fire_projectile(miss_muzzle, miss_end + spread)
		TurnManager.end_player_turn()
		return
	var hit_node: Node = result["collider"].get_parent()
	# Check objectives first — no arc restriction
	if hit_node.is_in_group("objectives"):
		var target_pos_obj: Vector3 = (hit_node as Node3D).global_position + Vector3(0, 0.75, 0)
		hit_node.take_damage(shoot_damage)
		var obj_cam := get_node_or_null("Camera3D") as Camera3D
		if obj_cam:
			var obj_weapon := get_node_or_null("Camera3D/Weapon") as Node3D
			var obj_muzzle: Vector3
			if obj_weapon:
				obj_muzzle = obj_weapon.global_position + obj_weapon.global_transform.basis.z * -0.6
			else:
				obj_muzzle = obj_cam.global_position + obj_cam.global_transform.basis.z * -0.5
			for i in 3:
				if i > 0:
					await get_tree().create_timer(0.05).timeout
				var spread := Vector3(randf_range(-0.08, 0.08), randf_range(-0.04, 0.04), 0.0)
				_fire_projectile(obj_muzzle, target_pos_obj + spread)
		TurnManager.end_player_turn()
		return
	if not hit_node.is_in_group("enemies"):
		return
	var enemy_cell: Vector2i = hit_node.grid_pos
	var forward: Vector2i = DIR_VECTORS[facing]
	var to_enemy := enemy_cell - grid_pos
	var dot: int = forward.x * to_enemy.x + forward.y * to_enemy.y
	if dot <= 0:
		return
	# Melee if adjacent, shoot otherwise
	var dist: int = abs(to_enemy.x) + abs(to_enemy.y)
	if dist == 1:
		_do_melee(hit_node as Node3D)
		return
	if not _has_clear_line(grid_pos, enemy_cell):
		return
	# Capture target position BEFORE take_damage (enemy may queue_free on death)
	var target_pos: Vector3 = (hit_node as Node3D).global_position + Vector3(0, 1.5, 0)
	hit_node.take_damage(shoot_damage)
	var shot_cam := get_node_or_null("Camera3D") as Camera3D
	if shot_cam:
		var weapon := get_node_or_null("Camera3D/Weapon") as Node3D
		var muzzle: Vector3
		if weapon:
			muzzle = weapon.global_position + weapon.global_transform.basis.z * -0.6
		else:
			muzzle = shot_cam.global_position + shot_cam.global_transform.basis.z * -0.5
		# 3-round burst — each shot noticeable but rapid
		for i in 3:
			if i > 0:
				await get_tree().create_timer(0.05).timeout
			var spread := Vector3(randf_range(-0.08, 0.08), randf_range(-0.04, 0.04), 0.0)
			_fire_projectile(muzzle, target_pos + spread)
	TurnManager.end_player_turn()

func _do_melee(enemy: Node3D) -> void:
	# Weapon lunge forward then back
	var weapon := get_node_or_null("Camera3D/Weapon") as Node3D
	if weapon:
		var orig := weapon.position
		var lunge := orig + Vector3(0.0, 0.0, -0.45)
		var tw := create_tween()
		tw.tween_property(weapon, "position", lunge, 0.07)
		tw.tween_property(weapon, "position", orig, 0.12)

	# Flash the enemy white
	var spr := enemy.get_node_or_null("MeshInstance3D") as Node3D
	if spr:
		spr.modulate = Color(2.5, 2.5, 2.5)
		get_tree().create_timer(0.12).timeout.connect(func():
			if is_instance_valid(spr): spr.modulate = Color(1, 1, 1))
	enemy.take_damage(melee_damage)
	TurnManager.end_player_turn()

func _fire_projectile(from: Vector3, to: Vector3) -> void:
	# Gunshot sound
	var snd := AudioStreamPlayer3D.new()
	snd.stream = load("res://audio/gunshot.wav")
	snd.max_distance = 40.0
	snd.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
	get_tree().current_scene.add_child(snd)
	snd.global_position = from
	snd.play()
	snd.finished.connect(func(): if is_instance_valid(snd): snd.queue_free())

	# Muzzle flash — brief bright light at the gun barrel
	var flash := OmniLight3D.new()
	flash.top_level = true
	flash.light_color = Color(1.0, 0.75, 0.3, 1)
	flash.light_energy = 8.0
	flash.omni_range = 5.0
	get_tree().current_scene.add_child(flash)
	flash.global_position = from
	get_tree().create_timer(0.07).timeout.connect(func(): if is_instance_valid(flash): flash.queue_free())

	# Bullet with trailing light
	var bullet := Node3D.new()
	bullet.top_level = true
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.05
	sphere.height = 0.1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.0, 1)
	mat.emission_energy_multiplier = 6.0
	mesh.mesh = sphere
	mesh.material_override = mat
	bullet.add_child(mesh)
	var blight := OmniLight3D.new()
	blight.light_color = Color(1.0, 0.7, 0.2, 1)
	blight.light_energy = 3.0
	blight.omni_range = 4.0
	bullet.add_child(blight)
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = from
	var tween := get_tree().create_tween()
	tween.tween_property(bullet, "global_position", to, 0.2)
	await tween.finished
	if is_instance_valid(bullet):
		bullet.queue_free()

func _trace_to_wall(from: Vector3, direction: Vector3) -> Vector3:
	# Walk along the ray in per-cell steps; stop just before the first blocked cell.
	var step := Grid.CELL_SIZE
	var prev := from
	for i in range(1, shoot_range + 1):
		var pos := from + direction * step * i
		var cell := Vector2i(floori(pos.x / Grid.CELL_SIZE), floori(pos.z / Grid.CELL_SIZE))
		if LevelMap._walls.has(cell):
			return prev
		prev = pos
	return prev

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
		# Must be in front 90° arc (dot > |perpendicular component|)
		var dot: int = forward.x * to_enemy.x + forward.y * to_enemy.y
		var perp: int = abs(forward.y * to_enemy.x - forward.x * to_enemy.y)
		if dot <= perp:
			continue
		# Must have clear line of sight
		if not _has_clear_line(grid_pos, enemy.grid_pos):
			continue
		if dist < best_dist:
			best_dist = dist
			best_enemy = enemy
	if best_enemy == null:
		return
	var target_pos: Vector3 = (best_enemy as Node3D).global_position + Vector3(0, 1.5, 0)
	best_enemy.take_damage(shoot_damage)
	var weapon := get_node_or_null("Camera3D/Weapon") as Node3D
	var muzzle: Vector3
	if weapon:
		muzzle = weapon.global_position + weapon.global_transform.basis.z * -0.6
	else:
		muzzle = global_position + Vector3(0, 1.5, 0)
	for i in 3:
		if i > 0:
			await get_tree().create_timer(0.05).timeout
		var spread := Vector3(randf_range(-0.08, 0.08), randf_range(-0.04, 0.04), 0.0)
		_fire_projectile(muzzle, target_pos + spread)

func _try_interact_door() -> void:
	var facing_cell: Vector2i = grid_pos + DIR_VECTORS[facing]
	for door in get_tree().get_nodes_in_group("doors"):
		if door.grid_pos == facing_cell:
			door.toggle()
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

func reset_state() -> void:
	facing = Facing.NORTH
	rotation = Vector3.ZERO
	hp = max_hp
	is_moving = false
	visible = true
	hp_changed.emit(hp, max_hp)

func _animate_move(target_world: Vector3) -> void:
	is_moving = true
	_play_sound_at_self("res://audio/player_move.ogg")
	var tween := create_tween()
	tween.tween_property(self , "position", target_world, 0.15)
	tween.tween_callback(func(): is_moving = false)

func _animate_turn(delta: int) -> void:
	is_moving = true
	var target_rot := rotation.y + delta * -PI / 2.0
	var tween := create_tween()
	tween.tween_property(self , "rotation:y", target_rot, 0.12)
	tween.tween_callback(func(): is_moving = false)
