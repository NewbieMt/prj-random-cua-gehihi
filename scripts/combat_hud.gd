class_name CombatHUD
extends Control

signal abort_requested()
signal return_hangar_requested()
signal return_galaxy_requested()
signal touch_mode_changed(enabled: bool)

const JOY_RADIUS: float = 56.0
const JOY_KNOB_RADIUS: float = 22.0

var _built: bool = false
var touch_controls_enabled: bool = false

var _top_bar: PanelContainer = null
var _hp_label: Label = null
var _shield_label: Label = null
var _energy_label: Label = null
var _dilation_label: Label = null
var _credits_label: Label = null
var _combos_label: Label = null
var _wave_label: Label = null
var _boss_label: Label = null
var _touch_btn: Button = null
var _abort_btn: Button = null

var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0

var _result_backdrop: ColorRect = null
var _result_overlay: PanelContainer = null
var _result_title: Label = null
var _result_detail: Label = null
var _result_hangar_btn: Button = null
var _result_galaxy_btn: Button = null

var _touch_layer: Control = null
var _joy_zone: Control = null
var _fire_pad: Control = null
var _tractor_pad: Control = null

var _joy_finger_id: int = -1
var _fire_finger_id: int = -1
var _tractor_finger_id: int = -1
var _mouse_joy_active: bool = false
var _mouse_fire_active: bool = false
var _mouse_tractor_active: bool = false

var _joy_vec: Vector2 = Vector2.ZERO
var _touch_fire_held: bool = false
var _touch_tractor_held: bool = false


func _ready() -> void:
	touch_controls_enabled = DisplayServer.is_touchscreen_available()
	_build_ui()
	_sync_touch_visibility()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false


func _input(event: InputEvent) -> void:
	if not visible or not touch_controls_enabled:
		return
	if _result_overlay != null and _result_overlay.visible:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _joy_finger_id == -1 and _is_point_in_control(_joy_zone, st.position):
				_joy_finger_id = st.index
				_update_joy_from_point(st.position)
			elif _fire_finger_id == -1 and _is_point_in_control(_fire_pad, st.position):
				_fire_finger_id = st.index
				_touch_fire_held = true
				_redraw_touch_pads()
			elif _tractor_finger_id == -1 and _is_point_in_control(_tractor_pad, st.position):
				_tractor_finger_id = st.index
				_touch_tractor_held = true
				_redraw_touch_pads()
		else:
			if st.index == _joy_finger_id:
				_joy_finger_id = -1
				_joy_vec = Vector2.ZERO
				_redraw_touch_pads()
			elif st.index == _fire_finger_id:
				_fire_finger_id = -1
				_touch_fire_held = false
				_redraw_touch_pads()
			elif st.index == _tractor_finger_id:
				_tractor_finger_id = -1
				_touch_tractor_held = false
				_redraw_touch_pads()

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_finger_id:
			_update_joy_from_point(sd.position)

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var handled: bool = false
			if mb.pressed:
				if _is_point_in_control(_joy_zone, mb.position):
					_mouse_joy_active = true
					_update_joy_from_point(mb.position)
					handled = true
				elif _is_point_in_control(_fire_pad, mb.position):
					_mouse_fire_active = true
					_touch_fire_held = true
					_redraw_touch_pads()
					handled = true
				elif _is_point_in_control(_tractor_pad, mb.position):
					_mouse_tractor_active = true
					_touch_tractor_held = true
					_redraw_touch_pads()
					handled = true
			else:
				if _mouse_joy_active:
					_mouse_joy_active = false
					_joy_vec = Vector2.ZERO
					handled = true
				if _mouse_fire_active:
					_mouse_fire_active = false
					_touch_fire_held = false
					handled = true
				if _mouse_tractor_active:
					_mouse_tractor_active = false
					_touch_tractor_held = false
					handled = true
				if handled:
					_redraw_touch_pads()
			if handled and is_inside_tree():
				get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _mouse_joy_active:
			_update_joy_from_point(mm.position)
			if is_inside_tree():
				get_viewport().set_input_as_handled()


func _build_ui() -> void:
	if _built:
		return
	_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Top Bar
	_top_bar = PanelContainer.new()
	_top_bar.name = "TopBar"
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.custom_minimum_size = Vector2(0, 44)
	_top_bar.offset_bottom = 44
	_top_bar.clip_contents = true
	_top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_panel_style(_top_bar, Color(0.04, 0.07, 0.13, 0.86), Color(0.22, 0.55, 0.85, 0.65))
	add_child(_top_bar)

	var bar_hbox := HBoxContainer.new()
	bar_hbox.add_theme_constant_override("separation", 10)
	_top_bar.add_child(bar_hbox)

	_hp_label = _make_bar_label(bar_hbox, "HP 120/120", Color(0.40, 0.95, 0.62))
	_shield_label = _make_bar_label(bar_hbox, "SH 0/0", Color(0.32, 0.78, 1.0))
	_shield_label.visible = false
	_energy_label = _make_bar_label(bar_hbox, "EN 40/40", Color(0.35, 0.88, 1.0))
	_dilation_label = _make_bar_label(bar_hbox, "TD x1.00", Color(0.65, 0.80, 1.0))
	_dilation_label.visible = false
	_credits_label = _make_bar_label(bar_hbox, "CR 100", Color(1.0, 0.85, 0.35))
	_combos_label = _make_bar_label(bar_hbox, "CMB 0/0/0", Color(0.85, 0.72, 1.0))
	_wave_label = _make_bar_label(bar_hbox, "W 1/3", Color(0.95, 0.97, 1.0))
	_boss_label = _make_bar_label(bar_hbox, "BOSS 0/0", Color(1.0, 0.35, 0.42))
	_boss_label.visible = false

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_hbox.add_child(spacer)

	_touch_btn = Button.new()
	_touch_btn.name = "TouchToggleButton"
	_touch_btn.text = "TOUCH"
	_touch_btn.toggle_mode = true
	_touch_btn.button_pressed = touch_controls_enabled
	_touch_btn.custom_minimum_size = Vector2(72, 30)
	_touch_btn.focus_mode = Control.FOCUS_NONE
	_touch_btn.add_theme_font_size_override("font_size", 12)
	_touch_btn.toggled.connect(func(pressed: bool) -> void:
		set_touch_controls_enabled(pressed)
	)
	bar_hbox.add_child(_touch_btn)

	_abort_btn = Button.new()
	_abort_btn.name = "AbortButton"
	_abort_btn.text = "ABORT"
	_abort_btn.custom_minimum_size = Vector2(72, 30)
	_abort_btn.focus_mode = Control.FOCUS_NONE
	_abort_btn.add_theme_font_size_override("font_size", 12)
	_abort_btn.pressed.connect(func() -> void:
		abort_requested.emit()
	)
	bar_hbox.add_child(_abort_btn)

	# Toast Banner
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -160
	_toast_panel.offset_right = 160
	_toast_panel.offset_top = 52
	_toast_panel.offset_bottom = 84
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_apply_panel_style(_toast_panel, Color(0.06, 0.12, 0.22, 0.88), Color(0.32, 0.88, 1.0, 0.85))
	add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 13)
	_toast_label.add_theme_color_override("font_color", Color(0.85, 0.98, 1.0))
	_toast_panel.add_child(_toast_label)

	# Multi-touch Layer
	_touch_layer = Control.new()
	_touch_layer.name = "TouchControlsLayer"
	_touch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_touch_layer)

	_joy_zone = Control.new()
	_joy_zone.name = "VirtualJoystick"
	_joy_zone.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_zone.offset_left = 18
	_joy_zone.offset_right = 158
	_joy_zone.offset_top = -158
	_joy_zone.offset_bottom = -18
	_joy_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_zone.draw.connect(_on_joy_draw)
	_touch_layer.add_child(_joy_zone)

	_tractor_pad = Control.new()
	_tractor_pad.name = "TouchTractorPad"
	_tractor_pad.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_tractor_pad.offset_left = -222
	_tractor_pad.offset_right = -126
	_tractor_pad.offset_top = -94
	_tractor_pad.offset_bottom = -18
	_tractor_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tractor_pad.draw.connect(func() -> void:
		_draw_action_pad(_tractor_pad, "TRACTOR", Color(0.22, 0.92, 0.80), _touch_tractor_held)
	)
	_touch_layer.add_child(_tractor_pad)

	_fire_pad = Control.new()
	_fire_pad.name = "TouchFirePad"
	_fire_pad.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_fire_pad.offset_left = -114
	_fire_pad.offset_right = -18
	_fire_pad.offset_top = -94
	_fire_pad.offset_bottom = -18
	_fire_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fire_pad.draw.connect(func() -> void:
		_draw_action_pad(_fire_pad, "FIRE", Color(1.0, 0.45, 0.25), _touch_fire_held)
	)
	_touch_layer.add_child(_fire_pad)

	# Post-battle Result Overlay + input-blocking backdrop
	_result_backdrop = ColorRect.new()
	_result_backdrop.name = "ResultBackdrop"
	_result_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_backdrop.color = Color(0.02, 0.03, 0.07, 0.55)
	_result_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_backdrop.visible = false
	add_child(_result_backdrop)

	_result_overlay = PanelContainer.new()
	_result_overlay.name = "ResultOverlay"
	_result_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_result_overlay.offset_left = -180
	_result_overlay.offset_right = 180
	_result_overlay.offset_top = -95
	_result_overlay.offset_bottom = 95
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.visible = false
	_apply_panel_style(_result_overlay, Color(0.05, 0.08, 0.15, 0.95), Color(0.35, 0.85, 1.0, 0.90))
	add_child(_result_overlay)

	var res_vbox := VBoxContainer.new()
	res_vbox.add_theme_constant_override("separation", 10)
	_result_overlay.add_child(res_vbox)

	_result_title = Label.new()
	_result_title.text = "SECTOR CLEARED"
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.add_theme_font_size_override("font_size", 22)
	res_vbox.add_child(_result_title)

	_result_detail = Label.new()
	_result_detail.text = ""
	_result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_detail.add_theme_font_size_override("font_size", 14)
	_result_detail.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0))
	res_vbox.add_child(_result_detail)

	var res_spacer := Control.new()
	res_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	res_vbox.add_child(res_spacer)

	var btn_hbox := HBoxContainer.new()
	btn_hbox.add_theme_constant_override("separation", 10)
	res_vbox.add_child(btn_hbox)

	_result_hangar_btn = Button.new()
	_result_hangar_btn.name = "ResultHangarButton"
	_result_hangar_btn.text = "HANGAR"
	_result_hangar_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_hangar_btn.custom_minimum_size = Vector2(0, 42)
	_result_hangar_btn.focus_mode = Control.FOCUS_NONE
	_result_hangar_btn.pressed.connect(func() -> void:
		return_hangar_requested.emit()
	)
	btn_hbox.add_child(_result_hangar_btn)

	_result_galaxy_btn = Button.new()
	_result_galaxy_btn.name = "ResultGalaxyButton"
	_result_galaxy_btn.text = "GALAXY"
	_result_galaxy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_galaxy_btn.custom_minimum_size = Vector2(0, 42)
	_result_galaxy_btn.focus_mode = Control.FOCUS_NONE
	_result_galaxy_btn.pressed.connect(func() -> void:
		return_galaxy_requested.emit()
	)
	btn_hbox.add_child(_result_galaxy_btn)


func _make_bar_label(parent: Control, initial_text: String, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = initial_text
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", col)
	parent.add_child(lbl)
	return lbl


func set_touch_controls_enabled(enabled: bool) -> void:
	touch_controls_enabled = enabled
	if _touch_btn != null:
		_touch_btn.set_pressed_no_signal(enabled)
	if not enabled:
		reset_touch_state()
	_sync_touch_visibility()
	touch_mode_changed.emit(enabled)


func is_touch_enabled() -> bool:
	return touch_controls_enabled


func reset_touch_state() -> void:
	_joy_finger_id = -1
	_fire_finger_id = -1
	_tractor_finger_id = -1
	_mouse_joy_active = false
	_mouse_fire_active = false
	_mouse_tractor_active = false
	_joy_vec = Vector2.ZERO
	_touch_fire_held = false
	_touch_tractor_held = false
	_redraw_touch_pads()


func _sync_touch_visibility() -> void:
	if _touch_layer != null:
		_touch_layer.visible = touch_controls_enabled
	_redraw_touch_pads()


func _is_point_in_control(ctrl: Control, pt: Vector2) -> bool:
	if ctrl == null or not ctrl.visible:
		return false
	return ctrl.get_global_rect().has_point(pt)


func _update_joy_from_point(pt: Vector2) -> void:
	if _joy_zone == null:
		return
	var r: Rect2 = _joy_zone.get_global_rect()
	var center: Vector2 = r.position + r.size * 0.5
	var delta: Vector2 = pt - center
	var len_val: float = delta.length()
	if len_val > JOY_RADIUS:
		delta = (delta / len_val) * JOY_RADIUS
	_joy_vec = delta / JOY_RADIUS
	if _joy_vec.length() < 0.08:
		_joy_vec = Vector2.ZERO
	_redraw_touch_pads()


func _redraw_touch_pads() -> void:
	if _joy_zone != null:
		_joy_zone.queue_redraw()
	if _fire_pad != null:
		_fire_pad.queue_redraw()
	if _tractor_pad != null:
		_tractor_pad.queue_redraw()


func _on_joy_draw() -> void:
	if _joy_zone == null:
		return
	var center: Vector2 = _joy_zone.size * 0.5
	_joy_zone.draw_circle(center, JOY_RADIUS, Color(0.08, 0.16, 0.28, 0.42))
	_joy_zone.draw_arc(center, JOY_RADIUS, 0.0, TAU, 36, Color(0.32, 0.85, 1.0, 0.78), 2.0, true)
	var knob_pos: Vector2 = center + _joy_vec * JOY_RADIUS
	_joy_zone.draw_circle(knob_pos, JOY_KNOB_RADIUS, Color(0.35, 0.90, 1.0, 0.72))


func _draw_action_pad(ctrl: Control, text: String, col: Color, held: bool) -> void:
	if ctrl == null:
		return
	var rect := Rect2(Vector2.ZERO, ctrl.size)
	var fill := col * (0.55 if held else 0.24)
	fill.a = 0.78 if held else 0.55
	ctrl.draw_rect(rect, fill, true)
	ctrl.draw_rect(rect, col.lightened(0.25) if held else col, false, 2.0)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var t_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
		var pos := Vector2((ctrl.size.x - t_size.x) * 0.5, ctrl.size.y * 0.5 + 5.0)
		ctrl.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.98, 1.0))


func get_control_state(ship_pos: Vector3, combat_world: CombatWorld) -> Dictionary:
	if not visible or (_result_overlay != null and _result_overlay.visible):
		return {
			"move_vec": Vector2.ZERO,
			"aim_world": ship_pos,
			"has_aim_world": false,
			"fire_held": false,
			"tractor_held": false,
			"touch_mode": touch_controls_enabled,
		}

	var key_move := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		key_move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		key_move.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		key_move.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		key_move.y += 1.0
	if key_move.length_squared() > 1.0:
		key_move = key_move.normalized()

	if touch_controls_enabled:
		var move_v: Vector2 = _joy_vec if _joy_vec.length_squared() > 0.001 else key_move
		return {
			"move_vec": move_v,
			"aim_world": ship_pos,
			"has_aim_world": false,
			"fire_held": _touch_fire_held or Input.is_key_pressed(KEY_SPACE),
			"tractor_held": _touch_tractor_held or Input.is_key_pressed(KEY_E),
			"touch_mode": true,
		}

	var aim_world: Vector3 = ship_pos
	var has_aim: bool = false
	var hovered_ui: Control = null
	if is_inside_tree():
		hovered_ui = get_viewport().gui_get_hovered_control()
		if combat_world != null:
			var ray_res: Dictionary = combat_world.screen_to_world_xz(get_viewport().get_mouse_position())
			if bool(ray_res.get("ok", false)):
				aim_world = ray_res["pos"]
				has_aim = true

	var mouse_free: bool = (hovered_ui == null)
	var fire_held: bool = (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and mouse_free) or Input.is_key_pressed(KEY_SPACE)
	var tractor_held: bool = (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and mouse_free) or Input.is_key_pressed(KEY_E)

	return {
		"move_vec": key_move,
		"aim_world": aim_world,
		"has_aim_world": has_aim,
		"fire_held": fire_held,
		"tractor_held": tractor_held,
		"touch_mode": false,
	}


func update_hud(combat_world: CombatWorld, credits: int, shield_hp: float = -1.0, shield_max: float = -1.0) -> void:
	if not _built or combat_world == null:
		return
	_credits_label.text = "CR %d" % credits
	_wave_label.text = "W %d/%d" % [maxi(1, combat_world.current_wave), maxi(1, combat_world.total_waves)]

	var p: ShipActor = combat_world.get_player_ship()
	if p != null and p.grid != null:
		var hp_cur: int = int(round(p.get_core_hp()))
		var hp_max: int = int(round(p.get_core_max_hp()))
		var en_cur: int = int(round(p.energy))
		var en_max: int = int(round(float(p.grid.stats.get("energy_max", 40.0))))
		_hp_label.text = "HP %d/%d" % [hp_cur, hp_max]
		_energy_label.text = "EN %d/%d" % [en_cur, en_max]

		var sh_max_val: float = shield_max
		var sh_cur_val: float = shield_hp
		if sh_max_val < 0.0:
			if p.has_method("get_shield_max"):
				sh_max_val = float(p.call("get_shield_max"))
			else:
				sh_max_val = float(p.grid.stats.get("shield_max", 0.0))
		if sh_cur_val < 0.0:
			if p.has_method("get_shield_hp"):
				sh_cur_val = float(p.call("get_shield_hp"))
			elif p.get("shield_hp") != null:
				sh_cur_val = float(p.get("shield_hp"))
			else:
				sh_cur_val = sh_max_val
		if sh_max_val > 0.0:
			_shield_label.visible = true
			_shield_label.text = "SH %d/%d" % [int(round(maxf(0.0, sh_cur_val))), int(round(sh_max_val))]
		else:
			_shield_label.visible = false

		var ovr: int = int(p.grid.stats.get("combo_overcharge_count", 0))
		var ht: int = int(p.grid.stats.get("combo_heat_engine_count", 0))
		var res: int = int(p.grid.stats.get("combo_resonance_count", 0))
		_combos_label.text = "CMB %d/%d/%d" % [ovr, ht, res]

		var td: float = float(p.last_dilation)
		if absf(td - 1.0) > 0.02:
			_dilation_label.visible = true
			_dilation_label.text = "TD x%.2f" % td
			_dilation_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.32) if td > 1.0 else Color(0.58, 0.80, 1.0))
		else:
			_dilation_label.visible = false
	else:
		_hp_label.text = "HP 0/0"
		_shield_label.visible = false
		_energy_label.text = "EN 0/0"
		_dilation_label.visible = false
		_combos_label.text = "CMB 0/0/0"

	var boss: ShipActor = combat_world.get_boss_ship()
	if boss != null and is_instance_valid(boss) and not boss.destroyed:
		_boss_label.visible = true
		var phase_val: Variant = boss.get("boss_phase")
		var p_tag: String = " [P2]" if (phase_val != null and int(phase_val) >= 2) else ""
		_boss_label.text = "BOSS %d/%d%s" % [int(round(boss.get_core_hp())), int(round(boss.get_core_max_hp())), p_tag]
	else:
		_boss_label.visible = false


func show_toast(msg: String, duration: float = 2.2) -> void:
	_build_ui()
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_timer = duration


func show_result(cleared: bool, sector_id: String, detail: String) -> void:
	_build_ui()
	reset_touch_state()
	_result_title.text = "SECTOR CLEARED" if cleared else "DEFEATED"
	_result_title.add_theme_color_override("font_color", Color(0.40, 0.96, 0.65) if cleared else Color(1.0, 0.40, 0.40))
	_result_detail.text = "%s | %s" % [sector_id, detail]
	if _result_backdrop != null:
		_result_backdrop.visible = true
	_result_overlay.visible = true
	if _abort_btn != null:
		_abort_btn.disabled = true
		_abort_btn.visible = false


func hide_result() -> void:
	if _result_backdrop != null:
		_result_backdrop.visible = false
	if _result_overlay != null:
		_result_overlay.visible = false
	if _abort_btn != null:
		_abort_btn.disabled = false
		_abort_btn.visible = true


func get_touch_button() -> Button:
	return _touch_btn


func get_abort_button() -> Button:
	return _abort_btn


func get_touch_layer() -> Control:
	return _touch_layer


func get_virtual_joystick() -> Control:
	return _joy_zone


func get_fire_pad() -> Control:
	return _fire_pad


func get_tractor_pad() -> Control:
	return _tractor_pad


func get_result_overlay() -> PanelContainer:
	return _result_overlay


static func _apply_panel_style(panel: PanelContainer, bg: Color, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
