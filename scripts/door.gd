extends Node3D

@export var grid_pos := Vector2i(0, 0)

var is_open: bool = false

func _ready() -> void:
	position = Grid.grid_to_world(grid_pos)
	add_to_group("doors")
	LevelMap.register_door(grid_pos, self)

func toggle() -> void:
	if is_open:
		close()
	else:
		open()

func open() -> void:
	if is_open:
		return
	is_open = true
	LevelMap.unregister_door(grid_pos)
	_play_sound()
	# Slide the full cube upward out of the way
	var tween := create_tween()
	tween.tween_property($Slab, "position:y", 4.5, 0.35)

func close() -> void:
	if not is_open:
		return
	if not LevelMap.is_walkable(grid_pos):
		return
	is_open = false
	LevelMap.register_door(grid_pos, self)
	_play_sound()
	var tween := create_tween()
	tween.tween_property($Slab, "position:y", 1.5, 0.35)

func _play_sound() -> void:
	var snd := AudioStreamPlayer3D.new()
	snd.stream = load("res://audio/door_sound.wav")
	snd.max_distance = 30.0
	snd.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
	add_child(snd)
	snd.play()
	snd.finished.connect(func(): if is_instance_valid(snd): snd.queue_free())
