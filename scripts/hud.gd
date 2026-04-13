extends CanvasLayer

# Panel size as fraction of screen width
const PANEL_WIDTH_FRAC := 0.17
const PANEL_ASPECT := 16.0 / 9.0
const _REF_HEIGHT := 1080.0  # design resolution — all px values are tuned for this

# Each entry: {slot, panel, viewport, camera, name_label, hp_bar, dead_overlay, member, squad_number}
var _panels: Array = []
var _style_normal: StyleBoxFlat
var _style_active: StyleBoxFlat

# Active marine display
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
	var ui_scale := screen.y / _REF_HEIGHT
	var panel_w := int(screen.x * PANEL_WIDTH_FRAC)
	var panel_h := int(panel_w / PANEL_ASPECT)
	var margin := int(8 * ui_scale)
	var hp_bar_h := int(14 * ui_scale)
	var font_sz_label := int(13 * ui_scale)
	var font_sz_overlay := int(11 * ui_scale)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- Marine panels (fixed per squad member, panel i = squad_number i+1) ---
	var total_width := 4 * (panel_w + margin) - margin
	var slot_height := panel_h + 4 + hp_bar_h

	var hbox := HBoxContainer.new()
	hbox.anchor_left = 1.0
	hbox.anchor_top = 0.0
	hbox.anchor_right = 1.0
	hbox.anchor_bottom = 0.0
	hbox.offset_left = - (total_width + margin)
	hbox.offset_top = margin
	hbox.offset_bottom = margin + slot_height
	hbox.offset_right = - margin
	hbox.add_theme_constant_override("separation", margin)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hbox)

	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.06, 0.09, 0.14)
	_style_active = StyleBoxFlat.new()
	_style_active.bg_color = Color(0.06, 0.09, 0.14)
	_style_active.border_color = Color(0.4, 0.85, 1.0)
	_style_active.set_border_width_all(2)

	for i in 4:
		var slot := VBoxContainer.new()
		slot.custom_minimum_size = Vector2(panel_w, slot_height)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.visible = false
		slot.add_theme_constant_override("separation", int(4 * ui_scale))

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

		# K.I.A. overlay — hidden until marine dies; ready for static effect later
		var dead_overlay := ColorRect.new()
		dead_overlay.color = Color(0.04, 0.06, 0.10, 1.0)
		dead_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dead_overlay.visible = false
		var dead_lbl := Label.new()
		dead_lbl.text = "K.I.A."
		dead_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dead_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dead_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dead_lbl.add_theme_color_override("font_color", Color(0.9, 0.15, 0.1))
		dead_lbl.add_theme_font_size_override("font_size", font_sz_overlay)
		dead_overlay.add_child(dead_lbl)
		panel.add_child(dead_overlay)

		# Active overlay — covers viewport when this marine is the current active one
		var active_overlay := ColorRect.new()
		active_overlay.color = Color(0.04, 0.06, 0.10, 1.0)
		active_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		active_overlay.visible = false
		var active_lbl := Label.new()
		active_lbl.text = "ACTIVE"
		active_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		active_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		active_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		active_lbl.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0, 0.5))
		active_lbl.add_theme_font_size_override("font_size", font_sz_overlay)
		active_overlay.add_child(active_lbl)
		panel.add_child(active_overlay)

		slot.add_child(panel)

		var name_label := Label.new()
		name_label.text = "MARINE"
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
		name_label.add_theme_font_size_override("font_size", font_sz_label)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(name_label)

		var hp_bar := _make_hp_bar(panel_w, hp_bar_h)
		slot.add_child(hp_bar)
		hbox.add_child(slot)

		_panels.append({
			"slot": slot,
			"panel": panel,
			"viewport": viewport,
			"camera": cam,
			"name_label": name_label,
			"hp_bar": hp_bar,
			"dead_overlay": dead_overlay,
			"active_overlay": active_overlay,
			"member": null,
			"squad_number": 0
		})

	_build_map_overlay(root)

func _build_map_overlay(root: Control) -> void:
	var screen := get_viewport().get_visible_rect().size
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
	_map_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_overlay.add_child(_map_canvas)

	var hint := Label.new()
	hint.text = "[ M ] CLOSE MAP"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.anchor_left = 0.0
	hint.anchor_top = 1.0
	hint.anchor_right = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -28
	hint.offset_bottom = -8
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0, 0.7))
	_map_overlay.add_child(hint)

	root.add_child(_map_overlay)

func _make_hp_bar(width: int, height: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, height)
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
	# Sync marine panel cameras and HP bars (skip active — same as main view)
	for entry in _panels:
		if entry.member == null or not is_instance_valid(entry.member):
			continue
		if entry.member != _active_member:
			var marine_cam := entry.member.get_node_or_null("Camera3D") as Camera3D
			if marine_cam:
				entry.camera.global_transform = marine_cam.global_transform
				entry.camera.fov = marine_cam.fov
		entry.hp_bar.max_value = entry.member.max_hp
		entry.hp_bar.value = entry.member.hp

	# Active member sync handled via panels

func _on_active_changed(_active: Node) -> void:
	_active_member = SquadManager.active_member

	# Fixed panel assignment: panel i always shows all_members[i]
	for i in _panels.size():
		var entry = _panels[i]
		if i < SquadManager.all_members.size():
			var m = SquadManager.all_members[i]
			var is_active: bool = is_instance_valid(m) and m == SquadManager.active_member
			var alive: bool = is_instance_valid(m) and m.hp > 0
			if is_instance_valid(m):
				entry["squad_number"] = m.squad_number
			var snum: int = entry["squad_number"]
			entry.name_label.text = "MARINE %d" % snum
			entry.member = m if is_instance_valid(m) else null
			if alive:
				entry.hp_bar.max_value = m.max_hp
				entry.hp_bar.value = m.hp
			else:
				entry.hp_bar.value = 0
			entry.dead_overlay.visible = not alive
			entry.active_overlay.visible = is_active
			entry.panel.add_theme_stylebox_override("panel", _style_active if is_active else _style_normal)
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
	vbox.grow_horizontal = Control.GROW_DIRECTION_BOTH
	vbox.grow_vertical = Control.GROW_DIRECTION_BOTH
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
