extends Node

# All living squad members (Node3D with player.gd)
var members: Array = []
var active_index: int = 0

# All members ever registered this level — never removed, used for stable panel slots
var all_members: Array = []
var _squad_counter: int = 0

var active_member: Node3D:
	get:
		if members.is_empty():
			return null
		return members[active_index]

signal active_changed(new_member: Node3D)
signal all_dead

func reset() -> void:
	members.clear()
	all_members.clear()
	active_index = 0
	_squad_counter = 0

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("select_marine_1"):
		switch_to_number(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("select_marine_2"):
		switch_to_number(2)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("select_marine_3"):
		switch_to_number(3)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("select_marine_4"):
		switch_to_number(4)
		get_viewport().set_input_as_handled()

func register(member: Node3D) -> void:
	_squad_counter += 1
	member.squad_number = _squad_counter
	members.append(member)
	all_members.append(member)

func unregister(member: Node3D) -> void:
	var idx := members.find(member)
	if idx == -1:
		return
	var was_active := (idx == active_index)
	members.remove_at(idx)
	if members.is_empty():
		active_index = 0
		all_dead.emit()
		return
	# If the removed member was before or at active_index, shift it back
	if idx <= active_index:
		active_index = max(0, active_index - 1)
	# If it was the active one, pick the next (now at same index after shift)
	if was_active:
		active_index = active_index % members.size()
	active_changed.emit(active_member)

# Select by permanent squad_number — ignores dead marines
func switch_to_number(num: int) -> void:
	for i in members.size():
		if members[i].squad_number == num:
			active_index = i
			active_changed.emit(active_member)
			return

func switch_to(index: int) -> void:
	if index < 0 or index >= members.size():
		return
	active_index = index
	active_changed.emit(active_member)

func switch_next() -> void:
	if members.size() < 2:
		return
	active_index = (active_index + 1) % members.size()
	active_changed.emit(active_member)

func nearest_member_to(cell: Vector2i) -> Node3D:
	var best: Node3D = null
	var best_dist := 999999
	for m in members:
		if not is_instance_valid(m):
			continue
		var d: int = abs(m.grid_pos.x - cell.x) + abs(m.grid_pos.y - cell.y)
		if d < best_dist:
			best_dist = d
			best = m
	return best
