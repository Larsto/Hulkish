extends Node

const CELL_SIZE := 3.0 # world units per cell

func grid_to_world(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * CELL_SIZE + CELL_SIZE / 2.0, 0, cell.y * CELL_SIZE + CELL_SIZE / 2.0)
