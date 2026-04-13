extends Node3D

@export var grid_map: GridMap
@export var player_start_tile_id: int = 2
@export var player_start2_tile_id: int = 3
@export var player_start3_tile_id: int = 4
@export var player_start4_tile_id: int = 5
@export var door_tile_id: int = 6
@export var objective_tile_id: int = 7
@export var light_tile_id: int = 8
@export var squad_member_scene: PackedScene
@export var door_scene: PackedScene
@export var objective_scene: PackedScene

func _ready() -> void:
	SquadManager.reset()
	Player.reset_state()
	SquadManager.register(Player)
	LevelMap.setup(grid_map)
	_spawn_floors_and_ceilings()
	_spawn_ceiling_lights()
	_spawn_doors()
	_spawn_objectives()
	_apply_player_start(player_start_tile_id, true)
	_apply_player_start(player_start2_tile_id, false)
	_apply_player_start(player_start3_tile_id, false)
	_apply_player_start(player_start4_tile_id, false)

func _spawn_floors_and_ceilings() -> void:
	# Build set of non-wall walkable cells from GridMap bounding box
	var all_cells := grid_map.get_used_cells()
	if all_cells.is_empty():
		return
	var min_x := all_cells[0].x; var max_x := all_cells[0].x
	var min_z := all_cells[0].z; var max_z := all_cells[0].z
	for c in all_cells:
		min_x = min(min_x, c.x); max_x = max(max_x, c.x)
		min_z = min(min_z, c.z); max_z = max(max_z, c.z)

	var wall_set: Dictionary = {}
	for c in grid_map.get_used_cells_by_item(0):
		wall_set[Vector2i(c.x, c.z)] = true

	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(3.0, 0.1, 3.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.08, 0.08, 0.10, 1)
	floor_mat.metallic = 0.2
	floor_mat.roughness = 0.9
	floor_mesh.material = floor_mat

	var ceil_mesh := BoxMesh.new()
	ceil_mesh.size = Vector3(3.0, 0.1, 3.0)
	var ceil_mat := StandardMaterial3D.new()
	ceil_mat.albedo_color = Color(0.10, 0.10, 0.12, 1)
	ceil_mat.metallic = 0.3
	ceil_mat.roughness = 0.8
	ceil_mesh.material = ceil_mat

	for ix in range(min_x, max_x + 1):
		for iz in range(min_z, max_z + 1):
			if wall_set.has(Vector2i(ix, iz)):
				continue
			var world_x := ix * 3.0 + 1.5
			var world_z := iz * 3.0 + 1.5

			var floor_mi := MeshInstance3D.new()
			floor_mi.mesh = floor_mesh
			floor_mi.position = Vector3(world_x, 0.05, world_z)
			add_child(floor_mi)

			var ceil_mi := MeshInstance3D.new()
			ceil_mi.mesh = ceil_mesh
			ceil_mi.position = Vector3(world_x, 2.95, world_z)
			add_child(ceil_mi)

func _spawn_ceiling_lights() -> void:
	for cell3 in grid_map.get_used_cells_by_item(light_tile_id):
		grid_map.set_cell_item(cell3, -1)
		var center := Grid.grid_to_world(Vector2i(cell3.x, cell3.z))

		# Flat emissive disc flush with ceiling
		var bulb_mat := StandardMaterial3D.new()
		bulb_mat.albedo_color = Color(1.0, 0.95, 0.7, 1)
		bulb_mat.emission_enabled = true
		bulb_mat.emission = Color(1.0, 0.95, 0.7, 1)
		bulb_mat.emission_energy_multiplier = 4.0
		var bulb_mesh := BoxMesh.new()
		bulb_mesh.size = Vector3(1.2, 0.02, 1.2)
		bulb_mesh.material = bulb_mat
		var bulb_mi := MeshInstance3D.new()
		bulb_mi.mesh = bulb_mesh
		bulb_mi.position = Vector3(center.x, 2.99, center.z)
		add_child(bulb_mi)

		# OmniLight with shadows for pool-of-light effect
		var light := OmniLight3D.new()
		light.position = Vector3(center.x, 2.7, center.z)
		light.light_color = Color(1.0, 0.92, 0.72, 1)
		light.light_energy = 2.5
		light.omni_range = 7.0
		light.omni_attenuation = 2.0
		light.shadow_enabled = true
		add_child(light)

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
