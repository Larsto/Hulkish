extends CanvasLayer

# Panel size as fraction of screen width (each panel = 1/6 of screen width)
const PANEL_WIDTH_FRAC := 0.16
const PANEL_ASPECT := 16.0 / 9.0
const PANEL_MARGIN := 8
const HP_BAR_HEIGHT := 14

# Each entry: {slot, panel, viewport, camera, name_label, hp_bar, member}
var _panels: Array = []

# Active marine display
var _active_name_label: Label
var _active_hp_bar: ProgressBar
var _active_member: Node = null

# Map overlay
var _map_overlay: Control = null
var _map_canvas: Control = null

func _ready() -> void:
	add_to_group("hud")
	await get_tree().process_frame # wait so viewport size is known
	_build_ui()
	SquadManager.active_changed.connect(_on_active_changed)
	SquadManager.all_dead.connect(show_game_over)
	await get_tree().process_frame
	_on_active_changed(SquadManager.active_member)

func _build_ui() -> void:
	var screen := get_viewport().get_visible_rect().size
	var panel_w := int(screen.x * PANEL_WIDTH_FRAC)
	var panel_h := int(panel_w / PANEL_ASPECT)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- Inactive marine panels (top-center) ---
	var total_width := 3 * (panel_w + PANEL_MARGIN) - PANEL_MARGIN
	var slot_height := panel_h + 4 + HP_BAR_HEIGHT

	var hbox := HBoxContainer.new()
	hbox.anchor_left = 1.0
	hbox.anchor_top = 0.0
	hbox.anchor_right = 1.0
	hbox.anchor_bottom = 0.0
	hbox.offset_left = - (total_width + PANEL_MARGIN)
	hbox.offset_top = PANEL_MARGIN
	hbox.offset_bottom = PANEL_MARGIN + slot_height
	hbox.offset_right = - PANEL_MARGIN
	hbox.add_theme_constant_override("separation", PANEL_MARGIN)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hbox)

	for i in 3:
		var slot := VBoxContainer.new()
		slot.custom_minimum_size = Vector2(panel_w, slot_height)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.visible = false
		slot.add_theme_constant_override("separation", 4)

		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(panel_w, panel_h)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var container := SubViewportContainer.new()
		container.stretch = true
		container.custom_minimum_size = Vector2(panel_w, panel_h)
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var viewport := SubViewport.new()
		viewport.size = Vector2i(panel_w, panel_h)
		viewport.own_world_3d = false
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.transparent_bg = false

		var cam := Camera3D.new()
		cam.fov = 75
		viewport.add_child(cam)
		container.add_child(viewport)
		panel.add_child(container)
		slot.add_child(panel)

		var name_label := Label.new()
		name_label.text = "MARINE"
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(name_label)

		var hp_bar := _make_hp_bar(panel_w)
		slot.add_child(hp_bar)
		hbox.add_child(slot)

		_panels.append({
			"slot": slot,
			"panel": panel,
			"viewport": viewport,
			"camera": cam,
			"name_label": name_label,
			"hp_bar": hp_bar,
			"member": null
		})

	# --- Active marine HP display (bottom-left) ---
	var active_bar_w := int(screen.x * 0.15)
	var active_box := VBoxContainer.new()
	active_box.anchor_left = 0.0
	active_box.anchor_top = 1.0
	active_box.anchor_right = 0.0
	active_box.anchor_bottom = 1.0
	active_box.offset_left = PANEL_MARGIN
	active_box.offset_top = - (PANEL_MARGIN + 14 + 4 + HP_BAR_HEIGHT)
	active_box.offset_bottom = - PANEL_MARGIN
	active_box.offset_right = PANEL_MARGIN + active_bar_w
	active_box.add_theme_constant_override("separation", 4)
	active_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(active_box)

	_active_name_label = Label.new()
	_active_name_label.text = "MARINE 1"
	_active_name_label.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
	_active_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	active_box.add_child(_active_name_label)

	_active_hp_bar = _make_hp_bar(active_bar_w)
	active_box.add_child(_active_hp_bar)

	_build_map_overlay(root)

func _build_map_overlay(root: Control) -> void:
	var screen := get_viewport().get_visible_rect().size
	var map_size := int(screen.y * 0.70)
	_map_overlay = Control.new()
	_map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_overlay.visible = false

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_overlay.add_child(bg)

	var minimap_script := load("res://scripts/minimap.gd")
	_map_canvas = Control.new()
	_map_canvas.set_script(minimap_script)
	_map_canvas.anchor_left = 0.5
	_map_canvas.anchor_top = 0.5
	_map_canvas.anchor_right = 0.5
	_map_canvas.anchor_bottom = 0.5
	_map_canvas.offset_left = -map_size / 2.0
	_map_canvas.offset_top = -map_size / 2.0
	_map_canvas.offset_right = map_size / 2.0
	_map_canvas.offset_bottom = map_size / 2.0
	_map_overlay.add_child(_map_canvas)

	var hint := Label.new()
	hint.text = "[ M ] CLOSE MAP"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.anchor_left = 0.0
	hint.anchor_top = 1.0
	hint.anchor_right = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -(PANEL_MARGIN + 20)
	hint.offset_bottom = -PANEL_MARGIN
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0, 0.7))
	_map_overlay.add_child(hint)

	root.add_child(_map_overlay)

func _make_hp_bar(width: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, HP_BAR_HEIGHT)
	bar.min_value = 0
	bar.max_value = 10
	bar.value = 10
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Cyan fill style
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.0, 0.75, 0.9)
	bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.08, 0.12)
	bar.add_theme_stylebox_override("background", bg)
	return bar

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map_toggle"):
		if _map_overlay != null:
			_map_overlay.visible = not _map_overlay.visible
			if _map_overlay.visible and _map_canvas != null:
				_map_canvas.queue_redraw()
			get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if _map_overlay != null and _map_overlay.visible and _map_canvas != null:
		_map_canvas.queue_redraw()
	# Sync inactive marine camera transforms and HP bars
	for entry in _panels:
		if entry.member == null or not is_instance_valid(entry.member):
			continue
		var marine_cam := entry.member.get_node_or_null("Camera3D") as Camera3D
		if marine_cam:
			entry.camera.global_transform = marine_cam.global_transform
			entry.camera.fov = marine_cam.fov
		entry.hp_bar.max_value = entry.member.max_hp
		entry.hp_bar.value = entry.member.hp

	# Sync active marine HP bar
	if _active_member != null and is_instance_valid(_active_member):
		_active_hp_bar.max_value = _active_member.max_hp
		_active_hp_bar.value = _active_member.hp

func _on_active_changed(_active: Node) -> void:
	_active_member = SquadManager.active_member
	if _active_member != null and is_instance_valid(_active_member):
		var idx: int = SquadManager.members.find(_active_member)
		_active_name_label.text = "MARINE %d" % (idx + 1)
		_active_hp_bar.max_value = _active_member.max_hp
		_active_hp_bar.value = _active_member.hp

	var inactive: Array = []
	for m in SquadManager.members:
		if is_instance_valid(m) and m != SquadManager.active_member:
			inactive.append(m)

	for i in _panels.size():
		var entry = _panels[i]
		if i < inactive.size():
			var m: Node = inactive[i]
			entry.member = m
			var idx: int = SquadManager.members.find(m)
			entry.name_label.text = "MARINE %d" % (idx + 1)
			entry.hp_bar.max_value = m.max_hp
			entry.hp_bar.value = m.hp
			entry.slot.visible = true
		else:
			entry.member = null
			entry.slot.visible = false

func show_win() -> void:
	get_tree().paused = true
	_show_end_screen("MISSION COMPLETE", Color(0.4, 0.85, 1.0), true)

func show_game_over() -> void:
	get_tree().paused = true
	_show_end_screen("SQUAD ELIMINATED", Color(0.9, 0.15, 0.1), false)

func _show_end_screen(title: String, title_color: Color, is_win: bool) -> void:
	var screen := get_viewport().get_visible_rect().size
	var root := get_children()[0]

	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.82)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)

	var vbox := VBoxContainer.new()
	vbox.process_mode = Node.PROCESS_MODE_ALWAYS
	vbox.anchor_left = 0.5
	vbox.anchor_top = 0.5
	vbox.anchor_right = 0.5
	vbox.anchor_bottom = 0.5
	vbox.offset_left = -300
	vbox.offset_right = 300
	vbox.offset_top = -120
	vbox.offset_bottom = 120
	vbox.add_theme_constant_override("separation", 20)
	root.add_child(vbox)

	var lbl := Label.new()
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", title_color)
	lbl.add_theme_font_size_override("font_size", int(screen.y * 0.07))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(lbl)

	var btn_style := func(btn: Button) -> void:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.08, 0.12, 0.18)
		s.border_color = title_color
		s.set_border_width_all(2)
		s.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", s)
		var sh := StyleBoxFlat.new()
		sh.bg_color = Color(0.15, 0.22, 0.32)
		sh.border_color = title_color
		sh.set_border_width_all(2)
		sh.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("hover", sh)
		btn.add_theme_color_override("font_color", title_color)
		btn.add_theme_font_size_override("font_size", int(screen.y * 0.035))
		btn.custom_minimum_size = Vector2(260, 52)

	var retry_lbl := "RETRY" if not is_win else "PLAY AGAIN"
	var retry_btn := Button.new()
	retry_btn.text = retry_lbl
	retry_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn_style.call(retry_btn)
	retry_btn.pressed.connect(func():
		get_tree().paused = false
		get_tree().reload_current_scene())
	vbox.add_child(retry_btn)

	var quit_btn := Button.new()
	quit_btn.text = "QUIT"
	quit_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn_style.call(quit_btn)
	quit_btn.pressed.connect(func(): get_tree().quit())
	vbox.add_child(quit_btn)
