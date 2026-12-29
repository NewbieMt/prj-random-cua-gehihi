class_name GalaxyUI
extends Control

signal sector_selected(sector_id: String)
signal open_hangar_requested()
signal launch_sector_requested(sector_id: String)

const NODE_SIZE: Vector2 = Vector2(76.0, 38.0)

var _built: bool = false
var _selected_sector_id: String = "SEC-01"
var _cleared_sectors: Dictionary = {}
var _credits: int = 0

var _credits_label: Label = null
var _cleared_label: Label = null
var _map_area: Control = null
var _sector_buttons: Dictionary = {}

var _detail_title: Label = null
var _tier_val: Label = null
var _waves_val: Label = null
var _anomalies_val: Label = null
var _anomaly_type_val: Label = null
var _boss_val: Label = null
var _reward_val: Label = null
var _cleared_val: Label = null
var _hangar_btn: Button = null
var _launch_btn: Button = null


func _ready() -> void:
	_build_ui()
	_refresh()


func _build_ui() -> void:
	if _built:
		return
	_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true

	var bg_tex := TextureRect.new()
	bg_tex.name = "Backdrop"
	bg_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_tex.modulate = Color(0.80, 0.88, 1.0, 0.92)
	var tex := ResourceLoader.load("res://assets/textures/galaxy_bg.png") as Texture2D
	if tex != null:
		bg_tex.texture = tex
	add_child(bg_tex)

	var tint := ColorRect.new()
	tint.name = "BackdropTint"
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.03, 0.05, 0.10, 0.35)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 8)
	add_child(root_vbox)

	# Header bar
	var header_panel := PanelContainer.new()
	header_panel.name = "HeaderPanel"
	header_panel.custom_minimum_size = Vector2(0, 42)
	_apply_panel_style(header_panel, Color(0.05, 0.08, 0.15, 0.88), Color(0.22, 0.55, 0.85, 0.65))
	root_vbox.add_child(header_panel)

	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 16)
	header_panel.add_child(header_hbox)

	var title_lbl := Label.new()
	title_lbl.text = "SECTOR CHART"
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", Color(0.45, 0.90, 1.0))
	header_hbox.add_child(title_lbl)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(header_spacer)

	_cleared_label = Label.new()
	_cleared_label.text = "CLEARED: 0/%d" % GameData.SECTORS.size()
	_cleared_label.add_theme_font_size_override("font_size", 15)
	_cleared_label.add_theme_color_override("font_color", Color(0.75, 0.95, 0.78))
	header_hbox.add_child(_cleared_label)

	_credits_label = Label.new()
	_credits_label.text = "CREDITS: 100"
	_credits_label.add_theme_font_size_override("font_size", 15)
	_credits_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	header_hbox.add_child(_credits_label)

	# Body split: Map on left, Sector Details on right
	var body_hbox := HBoxContainer.new()
	body_hbox.name = "BodyHBox"
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 10)
	root_vbox.add_child(body_hbox)

	var map_panel := PanelContainer.new()
	map_panel.name = "MapPanel"
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_panel.clip_contents = true
	_apply_panel_style(map_panel, Color(0.03, 0.05, 0.11, 0.55), Color(0.18, 0.42, 0.70, 0.6))
	body_hbox.add_child(map_panel)

	_map_area = Control.new()
	_map_area.name = "MapArea"
	_map_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_area.clip_contents = true
	_map_area.draw.connect(_on_map_area_draw)
	_map_area.resized.connect(_layout_sector_nodes)
	map_panel.add_child(_map_area)

	for sec in GameData.SECTORS:
		var sid: String = String(sec["id"])
		var btn := Button.new()
		btn.name = "Node_" + sid
		btn.size = NODE_SIZE
		btn.custom_minimum_size = Vector2(54.0, 26.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func() -> void:
			_on_sector_clicked(sid)
		)
		_map_area.add_child(btn)
		_sector_buttons[sid] = btn

	# Detail panel
	var detail_panel := PanelContainer.new()
	detail_panel.name = "DetailPanel"
	detail_panel.custom_minimum_size = Vector2(270, 0)
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.clip_contents = true
	_apply_panel_style(detail_panel, Color(0.05, 0.08, 0.15, 0.90), Color(0.22, 0.55, 0.85, 0.65))
	body_hbox.add_child(detail_panel)

	var detail_scroll := ScrollContainer.new()
	detail_scroll.name = "DetailScroll"
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_panel.add_child(detail_scroll)

	var detail_vbox := VBoxContainer.new()
	detail_vbox.name = "DetailVBox"
	detail_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_vbox.add_theme_constant_override("separation", 8)
	detail_scroll.add_child(detail_vbox)

	_detail_title = Label.new()
	_detail_title.text = "SEC-01"
	_detail_title.add_theme_font_size_override("font_size", 20)
	_detail_title.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
	detail_vbox.add_child(_detail_title)

	var sep := HSeparator.new()
	detail_vbox.add_child(sep)

	_tier_val = _add_stat_row(detail_vbox, "TIER")
	_waves_val = _add_stat_row(detail_vbox, "WAVES")
	_anomalies_val = _add_stat_row(detail_vbox, "ANOMALIES")
	_anomaly_type_val = _add_stat_row(detail_vbox, "ANOMALY")
	_boss_val = _add_stat_row(detail_vbox, "BOSS")
	_reward_val = _add_stat_row(detail_vbox, "REWARD")
	_cleared_val = _add_stat_row(detail_vbox, "CLEARED")

	var detail_spacer := Control.new()
	detail_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_vbox.add_child(detail_spacer)

	_hangar_btn = Button.new()
	_hangar_btn.name = "HangarButton"
	_hangar_btn.text = "HANGAR"
	_hangar_btn.custom_minimum_size = Vector2(0, 42)
	_hangar_btn.focus_mode = Control.FOCUS_NONE
	_hangar_btn.add_theme_font_size_override("font_size", 15)
	_hangar_btn.pressed.connect(func() -> void:
		open_hangar_requested.emit()
	)
	detail_vbox.add_child(_hangar_btn)

	_launch_btn = Button.new()
	_launch_btn.name = "LaunchButton"
	_launch_btn.text = "LAUNCH"
	_launch_btn.custom_minimum_size = Vector2(0, 46)
	_launch_btn.focus_mode = Control.FOCUS_NONE
	_launch_btn.add_theme_font_size_override("font_size", 16)
	_launch_btn.add_theme_color_override("font_color", Color(0.85, 1.0, 0.92))
	_launch_btn.pressed.connect(func() -> void:
		launch_sector_requested.emit(_selected_sector_id)
	)
	detail_vbox.add_child(_launch_btn)


func _add_stat_row(parent: Control, key_text: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var k_lbl := Label.new()
	k_lbl.text = key_text
	k_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k_lbl.add_theme_font_size_override("font_size", 13)
	k_lbl.add_theme_color_override("font_color", Color(0.65, 0.76, 0.88))
	row.add_child(k_lbl)

	var v_lbl := Label.new()
	v_lbl.text = "-"
	v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v_lbl.add_theme_font_size_override("font_size", 13)
	v_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	row.add_child(v_lbl)
	return v_lbl


func set_state(selected_id: String, cleared_sectors: Dictionary, credits: int) -> void:
	_build_ui()
	if not GameData.get_sector(selected_id).is_empty():
		_selected_sector_id = selected_id
	_cleared_sectors = cleared_sectors.duplicate()
	_credits = credits
	_refresh()


func _on_sector_clicked(sector_id: String) -> void:
	_selected_sector_id = sector_id
	_refresh()
	sector_selected.emit(sector_id)


func _refresh() -> void:
	if not _built:
		return
	_credits_label.text = "CREDITS: %d" % _credits
	var cleared_count: int = 0
	for sec in GameData.SECTORS:
		var sid: String = String(sec["id"])
		var is_cleared: bool = bool(_cleared_sectors.get(sid, false))
		if is_cleared:
			cleared_count += 1
		var btn: Button = _sector_buttons.get(sid)
		if btn != null:
			var tier: int = int(sec.get("tier", 1))
			var tier_col: Color = _get_tier_color(tier)
			var is_sel: bool = (sid == _selected_sector_id)
			var status_tag: String = "CLR" if is_cleared else ("T%d" % tier)
			btn.text = "%s\n[%s]" % [sid, status_tag]
			var bg: Color
			var border: Color
			if is_sel:
				bg = tier_col * 0.42
				bg.a = 0.96
				border = Color(0.92, 0.98, 1.0, 1.0)
			elif is_cleared:
				bg = Color(0.06, 0.16, 0.14, 0.90)
				border = tier_col
				border.a = 0.90
			else:
				bg = Color(0.05, 0.09, 0.16, 0.90)
				border = tier_col
				border.a = 0.78
			btn.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0) if is_sel else tier_col.lightened(0.35))
			_apply_button_style(btn, bg, border)

	_cleared_label.text = "CLEARED: %d/%d" % [cleared_count, GameData.SECTORS.size()]

	var sel_sec: Dictionary = GameData.get_sector(_selected_sector_id)
	if sel_sec.is_empty():
		sel_sec = GameData.SECTORS[0]
		_selected_sector_id = String(sel_sec["id"])

	var sel_tier: int = int(sel_sec.get("tier", 1))
	var sel_tier_col: Color = _get_tier_color(sel_tier)
	var sel_cleared: bool = bool(_cleared_sectors.get(_selected_sector_id, false))
	_detail_title.text = _selected_sector_id
	_detail_title.add_theme_color_override("font_color", sel_tier_col.lightened(0.25))
	_tier_val.text = str(sel_tier)
	_tier_val.add_theme_color_override("font_color", sel_tier_col.lightened(0.2))
	_waves_val.text = "%d + BOSS" % int(sel_sec.get("waves", 2))
	_anomalies_val.text = str(int(sel_sec.get("anomaly_count", 1)))
	_anomaly_type_val.text = _format_anomaly_type(String(sel_sec.get("anomaly_type", "black_hole")))
	_boss_val.text = _format_boss_name(String(sel_sec.get("boss_preset", "cruiser")))
	var mod_count: int = (sel_sec.get("reward_modules", []) as Array).size()
	_reward_val.text = "%d CR +%d MOD" % [int(sel_sec.get("reward_credits", 0)), mod_count]
	_cleared_val.text = "YES" if sel_cleared else "NO"
	_cleared_val.add_theme_color_override("font_color", Color(0.35, 0.95, 0.55) if sel_cleared else Color(0.95, 0.70, 0.40))

	_layout_sector_nodes()


func _get_tier_color(tier: int) -> Color:
	match tier:
		1:
			return Color(0.25, 0.86, 1.0)
		2:
			return Color(1.0, 0.72, 0.24)
		_:
			return Color(0.95, 0.34, 0.88)


func _format_anomaly_type(anomaly_type: String) -> String:
	match anomaly_type:
		"black_hole":
			return "BLACK HOLE"
		"binary_black_hole":
			return "BINARY WELL"
		"pulsar":
			return "PULSAR"
		"time_vortex":
			return "TIME VORTEX"
		"wormhole_pair":
			return "WORMHOLE"
		"mixed":
			return "MIXED"
		_:
			return anomaly_type.replace("_", " ").to_upper()


func _format_boss_name(preset: String) -> String:
	match preset:
		"boss_carrier":
			return "CARRIER"
		"boss_dreadnought":
			return "DREADNOUGHT"
		"boss_singularity":
			return "SINGULARITY"
		"boss_leviathan":
			return "LEVIATHAN"
		_:
			return preset.replace("boss_", "").replace("_", " ").to_upper()


func _layout_sector_nodes() -> void:
	if _map_area == null:
		return
	var area_size: Vector2 = _map_area.size
	if area_size.x < 10.0 or area_size.y < 10.0:
		return
	for sec in GameData.SECTORS:
		var sid: String = String(sec["id"])
		var btn: Button = _sector_buttons.get(sid)
		if btn == null:
			continue
		var mp: Vector2 = sec["map_pos"]
		var cx: float = mp.x * area_size.x
		var cy: float = mp.y * area_size.y
		var bx: float = clampf(cx - NODE_SIZE.x * 0.5, 8.0, maxf(8.0, area_size.x - NODE_SIZE.x - 8.0))
		var by: float = clampf(cy - NODE_SIZE.y * 0.5, 8.0, maxf(8.0, area_size.y - NODE_SIZE.y - 8.0))
		btn.position = Vector2(bx, by)
		btn.size = NODE_SIZE
	_map_area.queue_redraw()


func _on_map_area_draw() -> void:
	if _map_area == null:
		return
	var prev_center := Vector2.ZERO
	var has_prev: bool = false
	for sec in GameData.SECTORS:
		var sid: String = String(sec["id"])
		var btn: Button = _sector_buttons.get(sid)
		if btn == null:
			continue
		var center: Vector2 = btn.position + btn.size * 0.5
		if has_prev:
			var seg_col: Color = _get_tier_color(int(sec.get("tier", 1)))
			seg_col.a = 0.45
			_map_area.draw_line(prev_center, center, seg_col, 2.0, true)
		prev_center = center
		has_prev = true


func get_sector_button(sector_id: String) -> Button:
	return _sector_buttons.get(sector_id) as Button


func get_hangar_button() -> Button:
	return _hangar_btn


func get_launch_button() -> Button:
	return _launch_btn


static func _apply_panel_style(panel: PanelContainer, bg: Color, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)


static func _apply_button_style(btn: Button, bg: Color, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	btn.add_theme_stylebox_override("hover", hover)
	var pressed := sb.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.12)
	btn.add_theme_stylebox_override("pressed", pressed)
