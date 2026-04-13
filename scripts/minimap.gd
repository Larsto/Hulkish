extends Control

const CELL_PX := 12

# Facing: NORTH=0, EAST=1, SOUTH=2, WEST=3 (mirrors player.gd enum)
const FACING_DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

const C_BG        := Color(0.04, 0.06, 0.09, 0.95)
const C_BORDER    := Color(0.4, 0.85, 1.0, 1.0)
const C_WALL      := Color(0.32, 0.35, 0.40, 1.0)
const C_DOOR      := Color(0.25, 0.45, 0.70, 1.0)
const C_DOOR_OPEN := Color(0.15, 0.30, 0.50, 0.5)
const C_OBJ       := Color(0.95, 0.55, 0.05, 1.0)
const C_ENEMY     := Color(0.85, 0.15, 0.10, 1.0)
const C_MARINE    := Color(0.25, 0.75, 0.35, 1.0)
const C_ACTIVE    := Color(0.40, 1.00, 0.50, 1.0)
const C_ACTIVE_OUTLINE := Color(1.0, 1.0, 1.0, 1.0)

func _draw() -> void:
	var sz := size
	var center := sz / 2.0

	# Background + border
	draw_rect(Rect2(Vector2.ZERO, sz), C_BG)
	draw_rect(Rect2(Vector2.ZERO, sz), C_BORDER, false, 2.0)

	# Center on active marine
	var focus := Vector2i(0, 0)
	var active: Node = SquadManager.active_member
	if active != null and is_instance_valid(active):
		focus = active.grid_pos

	# Walls (skip door cells — drawn separately)
	for cell: Vector2i in LevelMap._walls.keys():
		if LevelMap._door_cells.has(cell):
			continue
		_draw_cell(cell, focus, center, C_WALL)

	# Closed doors
	for cell: Vector2i in LevelMap._door_cells.keys():
		_draw_cell(cell, focus, center, C_DOOR)

	# Open doors
	for door in get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.is_open:
			_draw_cell(door.grid_pos, focus, center, C_DOOR_OPEN)

	# Objectives
	for obj in get_tree().get_nodes_in_group("objectives"):
		if is_instance_valid(obj):
			_draw_cell(obj.grid_pos, focus, center, C_OBJ)

	# Enemies — red dots
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			var cp := _cell_pos(enemy.grid_pos, focus, center)
			draw_circle(cp + Vector2(CELL_PX, CELL_PX) * 0.5, CELL_PX * 0.45, C_ENEMY)

	# Inactive marines — smaller green dots
	for member in SquadManager.members:
		if not is_instance_valid(member) or member == SquadManager.active_member:
			continue
		var cp := _cell_pos(member.grid_pos, focus, center)
		draw_circle(cp + Vector2(CELL_PX, CELL_PX) * 0.5, CELL_PX * 0.38, C_MARINE)

	# Active marine — large filled triangle pointing in facing direction
	if active != null and is_instance_valid(active):
		var cp := _cell_pos(focus, focus, center)
		var dot := cp + Vector2(CELL_PX, CELL_PX) * 0.5
		var fdir := Vector2(FACING_DIRS[active.facing])
		var perp := Vector2(-fdir.y, fdir.x)
		var r := CELL_PX * 0.85
		var tip   := dot + fdir * r
		var base_l := dot - fdir * r * 0.5 + perp * r * 0.6
		var base_r := dot - fdir * r * 0.5 - perp * r * 0.6
		draw_colored_polygon(PackedVector2Array([tip, base_l, base_r]), C_ACTIVE)
		# White outline for contrast
		draw_polyline(PackedVector2Array([tip, base_l, base_r, tip]), C_ACTIVE_OUTLINE, 1.5)

func _draw_cell(cell: Vector2i, focus: Vector2i, center: Vector2, color: Color) -> void:
	var cp := _cell_pos(cell, focus, center)
	draw_rect(Rect2(cp, Vector2(CELL_PX, CELL_PX)), color)

func _cell_pos(cell: Vector2i, focus: Vector2i, center: Vector2) -> Vector2:
	return center + Vector2(cell - focus) * CELL_PX - Vector2(CELL_PX, CELL_PX) * 0.5
