extends Node3D

@export var grid_pos := Vector2i(0, 0)
@export var max_hp: int = 5

var hp: int

signal objective_destroyed

func _ready() -> void:
	hp = max_hp
	position = Grid.grid_to_world(grid_pos)
	add_to_group("objectives")

func take_damage(amount: int) -> void:
	hp -= amount
	# Flash white on hit
	var mesh := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mesh:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1, 1, 1)
		mat.emission_enabled = true
		mat.emission = Color(1, 1, 1)
		mat.emission_energy_multiplier = 3.0
		mesh.material_overlay = mat
		get_tree().create_timer(0.1).timeout.connect(func(): if is_instance_valid(mesh): mesh.material_overlay = null)
	if hp <= 0:
		_destroy()

func _destroy() -> void:
	objective_destroyed.emit()
	queue_free()
