class_name HangarUI
extends Control

signal galaxy_requested()
signal launch_requested()
signal buy_module_requested(module_id: String)
signal unlock_outer_ring_requested()
signal hull_switch_requested(hull_id: String)
signal grid_modified()

const OUTER_RING_COST: int = 100
const SHORT_TAGS: Dictionary = {
	"core": "CORE",
	"cannon": "CAN",
	"laser": "LAS",
	"plasma_mortar": "PLAS",
	"railgun": "RAIL",
	"reactor": "REA",
	"engine": "ENG",
	"heat_conduit": "CON",
	"flux_coil": "FLUX",
	"capacitor": "CAP",
	"shield_gen": "SHLD",
	"armor": "ARM",
	"tractor": "TRA",
}

var _built: bool = false
var _grid: ShipGrid = null
var _inventory: Dictionary = {}
var _credits: int = 0
var _sector_id: String = "SEC-01"
var _outer_ring_unlocked: bool = false
var _owned_hulls: Array[String] = ["viper"]

var selected_module_id: String = ""
var placement_rotation: int = 0
var remove_mode: bool = false
var hover_cell: Vector2i = Vector2i(-1, -1)

var _credits_label: Label = null
var _rotate_btn: Button = null
var _remove_btn: Button = null
var _unlock_btn: Button = null
var _inv_box: VBoxContainer = null
var _shop_box: VBoxContainer = null
var _inv_buttons: Dictionary = {}
var _shop_buy_buttons: Dictionary = {}

var _selected_status_label: Label = null
var _feedback_label: Label = null
var _hull_strip: HBoxContainer = null
var _hull_buttons: Dictionary = {}
var _grid_holder: Control = null
var _grid_board: Control = null
var _grid_overlay: Control = null
var _cell_buttons: Dictionary = {}
var _cell_size_px: float = 52.0

var _stat_hp: Label = null
var _stat_mass: Label = null
var _stat_thrust: Label = null
var _stat_boost: Label = null
var _stat_dps: Label = null
var _stat_energy: Label = null
var _stat_shield: Label = null
var _stat_tractor: Label = null
var _combo_overcharge: Label = null
var _combo_heat: Label = null
var _combo_resonance: Label = null
var _combo_flux_shield: Label = null
var _combo_flux_siphon: Label = null
var _galaxy_btn: Button = null
var _launch_btn: Button = null


func _ready() -> void:
	_build_ui()
	_refresh_all()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			rotate_selection()
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	if _built:
		return
	_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true

	var bg := ColorRect.new()
	bg.name = "HangarBackdrop"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.05, 0.09, 0.94)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var bg_tex := TextureRect.new()
	bg_tex.name = "HangarBgTexture"
	bg_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_tex.modulate = Color(0.55, 0.70, 0.90, 0.28)
	var h_tex := ResourceLoader.load("res://assets/textures/hangar_bg.png") as Texture2D
	if h_tex != null:
		bg_tex.texture = h_tex
	add_child(bg_tex)

	var main_hbox := HBoxContainer.new()
	main_hbox.name = "MainHBox"
	main_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_hbox.add_theme_constant_override("separation", 10)
	add_child(main_hbox)

	# LEFT COLUMN: Inventory + Shop
	var left_panel := PanelContainer.new()
	left_panel.name = "LeftPanel"
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.05
	left_panel.custom_minimum_size = Vector2(240, 0)
	left_panel.clip_contents = true
	_apply_panel_style(left_panel, Color(0.05, 0.08, 0.14, 0.92), Color(0.22, 0.50, 0.80, 0.65))
	main_hbox.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 6)
	left_panel.add_child(left_vbox)

	var left_hdr := HBoxContainer.new()
	left_vbox.add_child(left_hdr)

	var title_lbl := Label.new()
	title_lbl.text = "HANGAR"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", Color(0.45, 0.90, 1.0))
	left_hdr.add_child(title_lbl)

	_credits_label = Label.new()
	_credits_label.text = "CR: 100"
	_credits_label.add_theme_font_size_override("font_size", 15)
	_credits_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	left_hdr.add_child(_credits_label)

	var tools_hbox := HBoxContainer.new()
	tools_hbox.add_theme_constant_override("separation", 6)
	left_vbox.add_child(tools_hbox)

	_rotate_btn = Button.new()
	_rotate_btn.name = "RotateButton"
	_rotate_btn.text = "ROTATE (R)"
	_rotate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rotate_btn.custom_minimum_size = Vector2(0, 36)
	_rotate_btn.focus_mode = Control.FOCUS_NONE
	_rotate_btn.add_theme_font_size_override("font_size", 13)
	_rotate_btn.pressed.connect(rotate_selection)
	tools_hbox.add_child(_rotate_btn)

	_remove_btn = Button.new()
	_remove_btn.name = "RemoveModeButton"
	_remove_btn.text = "REMOVE"
	_remove_btn.toggle_mode = true
	_remove_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_remove_btn.custom_minimum_size = Vector2(0, 36)
	_remove_btn.focus_mode = Control.FOCUS_NONE
	_remove_btn.add_theme_font_size_override("font_size", 13)
	_remove_btn.toggled.connect(func(pressed: bool) -> void:
		set_remove_mode(pressed)
	)
	tools_hbox.add_child(_remove_btn)

	_unlock_btn = Button.new()
	_unlock_btn.name = "UnlockRingButton"
	_unlock_btn.text = "UNLOCK OUTER RING (%d CR)" % OUTER_RING_COST
	_unlock_btn.custom_minimum_size = Vector2(0, 34)
	_unlock_btn.focus_mode = Control.FOCUS_NONE
	_unlock_btn.add_theme_font_size_override("font_size", 12)
	_unlock_btn.pressed.connect(func() -> void:
		unlock_outer_ring_requested.emit()
	)
	left_vbox.add_child(_unlock_btn)

	var left_scroll := ScrollContainer.new()
	left_scroll.name = "PaletteScroll"
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_vbox.add_child(left_scroll)

	var scroll_content := VBoxContainer.new()
	scroll_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_content.add_theme_constant_override("separation", 6)
	left_scroll.add_child(scroll_content)

	var inv_hdr := Label.new()
	inv_hdr.text = "INVENTORY"
	inv_hdr.add_theme_font_size_override("font_size", 13)
	inv_hdr.add_theme_color_override("font_color", Color(0.65, 0.85, 1.0))
	scroll_content.add_child(inv_hdr)

	_inv_box = VBoxContainer.new()
	_inv_box.name = "InventoryList"
	_inv_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_box.add_theme_constant_override("separation", 4)
	scroll_content.add_child(_inv_box)

	scroll_content.add_child(HSeparator.new())

	var shop_hdr := Label.new()
	shop_hdr.text = "MODULE SHOP"
	shop_hdr.add_theme_font_size_override("font_size", 13)
	shop_hdr.add_theme_color_override("font_color", Color(1.0, 0.82, 0.40))
	scroll_content.add_child(shop_hdr)

	_shop_box = VBoxContainer.new()
	_shop_box.name = "ShopList"
	_shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_box.add_theme_constant_override("separation", 4)
	scroll_content.add_child(_shop_box)
	_build_shop_rows()

	# CENTER COLUMN: 7x7 Grid Board
	var center_panel := PanelContainer.new()
	center_panel.name = "CenterPanel"
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_stretch_ratio = 1.45
	center_panel.clip_contents = true
	_apply_panel_style(center_panel, Color(0.04, 0.07, 0.12, 0.92), Color(0.22, 0.50, 0.80, 0.65))
	main_hbox.add_child(center_panel)

	var center_vbox := VBoxContainer.new()
	center_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_vbox.add_theme_constant_override("separation", 6)
	center_panel.add_child(center_vbox)

	_hull_strip = HBoxContainer.new()
	_hull_strip.name = "HullSelectorStrip"
	_hull_strip.custom_minimum_size = Vector2(0, 32)
	_hull_strip.add_theme_constant_override("separation", 4)
	center_vbox.add_child(_hull_strip)
	for hid in GameData.get_hull_ids():
		var hull_def: Dictionary = GameData.get_hull(hid)
		var hbtn := Button.new()
		hbtn.name = "Hull_" + hid
		hbtn.text = String(hull_def.get("label", hid.to_upper()))
		hbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbtn.custom_minimum_size = Vector2(44, 30)
		hbtn.clip_text = true
		hbtn.focus_mode = Control.FOCUS_NONE
		hbtn.add_theme_font_size_override("font_size", 11)
		hbtn.pressed.connect(func() -> void:
			hull_switch_requested.emit(hid)
		)
		_hull_strip.add_child(hbtn)
		_hull_buttons[hid] = hbtn

	var grid_hdr := HBoxContainer.new()
	grid_hdr.add_theme_constant_override("separation", 8)
	center_vbox.add_child(grid_hdr)

	_selected_status_label = Label.new()
	_selected_status_label.text = "SELECT MODULE"
	_selected_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_status_label.add_theme_font_size_override("font_size", 14)
	_selected_status_label.add_theme_color_override("font_color", Color(0.85, 0.94, 1.0))
	grid_hdr.add_child(_selected_status_label)

	_feedback_label = Label.new()
	_feedback_label.text = "READY"
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feedback_label.add_theme_font_size_override("font_size", 13)
	_feedback_label.add_theme_color_override("font_color", Color(0.50, 0.92, 0.70))
	grid_hdr.add_child(_feedback_label)

	_grid_holder = Control.new()
	_grid_holder.name = "GridHolder"
	_grid_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid_holder.clip_contents = true
	_grid_holder.resized.connect(_layout_grid_cells)
	center_vbox.add_child(_grid_holder)

	_grid_board = Control.new()
	_grid_board.name = "GridBoard"
	_grid_holder.add_child(_grid_board)

	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			var cell := Vector2i(x, y)
			var cell_btn := Button.new()
			cell_btn.name = "Cell_%d_%d" % [x, y]
			cell_btn.focus_mode = Control.FOCUS_NONE
			cell_btn.clip_text = true
			cell_btn.add_theme_font_size_override("font_size", 11)
			cell_btn.mouse_entered.connect(func() -> void:
				hover_cell = cell
				if _grid_overlay != null:
					_grid_overlay.queue_redraw()
			)
			cell_btn.gui_input.connect(func(ev: InputEvent) -> void:
				_on_cell_gui_input(cell, ev)
			)
			cell_btn.set_drag_forwarding(
				Callable(),
				func(_at_pos: Vector2, data: Variant) -> bool:
					return _can_drop_on_cell(cell, data),
				func(_at_pos: Vector2, data: Variant) -> void:
					_drop_on_cell(cell, data)
			)
			_grid_board.add_child(cell_btn)
			_cell_buttons[cell] = cell_btn

	_grid_overlay = Control.new()
	_grid_overlay.name = "GridOverlay"
	_grid_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_overlay.draw.connect(_on_grid_overlay_draw)
	_grid_board.add_child(_grid_overlay)

	# RIGHT COLUMN: Live Stats + Combos + Nav
	var right_panel := PanelContainer.new()
	right_panel.name = "RightPanel"
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 0.95
	right_panel.custom_minimum_size = Vector2(220, 0)
	right_panel.clip_contents = true
	_apply_panel_style(right_panel, Color(0.05, 0.08, 0.14, 0.92), Color(0.22, 0.50, 0.80, 0.65))
	main_hbox.add_child(right_panel)

	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 6)
	right_panel.add_child(right_vbox)

	var stats_title := Label.new()
	stats_title.text = "SHIP STATS"
	stats_title.add_theme_font_size_override("font_size", 18)
	stats_title.add_theme_color_override("font_color", Color(0.45, 0.90, 1.0))
	right_vbox.add_child(stats_title)

	var right_scroll := ScrollContainer.new()
	right_scroll.name = "StatsScroll"
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_vbox.add_child(right_scroll)

	var stats_vbox := VBoxContainer.new()
	stats_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_vbox.add_theme_constant_override("separation", 5)
	right_scroll.add_child(stats_vbox)

	_stat_hp = _add_kv_row(stats_vbox, "HP")
	_stat_mass = _add_kv_row(stats_vbox, "MASS")
	_stat_thrust = _add_kv_row(stats_vbox, "THRUST")
	_stat_boost = _add_kv_row(stats_vbox, "HEAT BOOST")
	_stat_dps = _add_kv_row(stats_vbox, "DPS")
	_stat_energy = _add_kv_row(stats_vbox, "ENERGY")
	_stat_shield = _add_kv_row(stats_vbox, "SHIELD", Color(0.35, 0.80, 1.0))
	_stat_tractor = _add_kv_row(stats_vbox, "TRACTOR")

	stats_vbox.add_child(HSeparator.new())

	var combo_hdr := Label.new()
	combo_hdr.text = "LIVING COMBOS"
	combo_hdr.add_theme_font_size_override("font_size", 14)
	combo_hdr.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	stats_vbox.add_child(combo_hdr)

	_combo_overcharge = _add_kv_row(stats_vbox, "OVERCHARGE", Color(1.0, 0.80, 0.25))
	_combo_heat = _add_kv_row(stats_vbox, "HEAT-BOOST", Color(1.0, 0.52, 0.22))
	_combo_resonance = _add_kv_row(stats_vbox, "RESONANCE", Color(0.75, 0.45, 1.0))
	_combo_flux_shield = _add_kv_row(stats_vbox, "FLUX SHIELD", Color(0.35, 0.85, 1.0))
	_combo_flux_siphon = _add_kv_row(stats_vbox, "FLUX SIPHON", Color(0.90, 0.42, 1.0))

	_galaxy_btn = Button.new()
	_galaxy_btn.name = "GalaxyButton"
	_galaxy_btn.text = "GALAXY"
	_galaxy_btn.custom_minimum_size = Vector2(0, 40)
	_galaxy_btn.focus_mode = Control.FOCUS_NONE
	_galaxy_btn.add_theme_font_size_override("font_size", 14)
	_galaxy_btn.pressed.connect(func() -> void:
		galaxy_requested.emit()
	)
	right_vbox.add_child(_galaxy_btn)

	_launch_btn = Button.new()
	_launch_btn.name = "LaunchSectorButton"
	_launch_btn.text = "LAUNCH SECTOR"
	_launch_btn.custom_minimum_size = Vector2(0, 44)
	_launch_btn.focus_mode = Control.FOCUS_NONE
	_launch_btn.add_theme_font_size_override("font_size", 15)
	_launch_btn.add_theme_color_override("font_color", Color(0.85, 1.0, 0.92))
	_launch_btn.pressed.connect(func() -> void:
		launch_requested.emit()
	)
	right_vbox.add_child(_launch_btn)


func _build_shop_rows() -> void:
	for child in _shop_box.get_children():
		child.queue_free()
	_shop_buy_buttons.clear()

	for mod_id in GameData.BUYABLE_MODULE_IDS:
		var def: Dictionary = GameData.get_module(mod_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_shop_box.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s (%d)" % [String(def["label"]), int(def["cost"])]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", (def["color"] as Color).lightened(0.25))
		row.add_child(lbl)

		var buy_btn := Button.new()
		buy_btn.name = "Buy_" + mod_id
		buy_btn.text = "BUY"
		buy_btn.custom_minimum_size = Vector2(54, 30)
		buy_btn.focus_mode = Control.FOCUS_NONE
		buy_btn.add_theme_font_size_override("font_size", 12)
		buy_btn.pressed.connect(func() -> void:
			buy_module_requested.emit(mod_id)
		)
		row.add_child(buy_btn)
		_shop_buy_buttons[mod_id] = buy_btn


func _add_kv_row(parent: Control, key_text: String, key_color: Color = Color(0.65, 0.78, 0.90)) -> Label:
	var row := HBoxContainer.new()
	parent.add_child(row)

	var k := Label.new()
	k.text = key_text
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.add_theme_font_size_override("font_size", 12)
	k.add_theme_color_override("font_color", key_color)
	row.add_child(k)

	var v := Label.new()
	v.text = "0"
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 12)
	v.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	row.add_child(v)
	return v


func set_state(
	grid: ShipGrid,
	inventory: Dictionary,
	credits: int,
	sector_id: String,
	outer_ring_unlocked: bool,
	p_owned_hulls: Array = []
) -> void:
	_build_ui()
	_grid = grid
	_inventory = inventory
	_credits = credits
	_sector_id = sector_id
	_outer_ring_unlocked = outer_ring_unlocked
	if not p_owned_hulls.is_empty():
		_owned_hulls.clear()
		for h in p_owned_hulls:
			_owned_hulls.append(String(h))
	elif _owned_hulls.is_empty():
		_owned_hulls = ["viper"]

	if selected_module_id.is_empty() or int(_inventory.get(selected_module_id, 0)) <= 0:
		selected_module_id = ""
		for mid in GameData.BUYABLE_MODULE_IDS:
			if int(_inventory.get(mid, 0)) > 0:
				selected_module_id = mid
				break

	_refresh_all()


func select_module(module_id: String) -> void:
	selected_module_id = module_id
	remove_mode = false
	if _remove_btn != null:
		_remove_btn.set_pressed_no_signal(false)
	_refresh_selection_header()
	if _grid_overlay != null:
		_grid_overlay.queue_redraw()


func rotate_selection() -> void:
	placement_rotation = posmod(placement_rotation + 1, 4)
	_refresh_selection_header()
	if _grid_overlay != null:
		_grid_overlay.queue_redraw()


func set_remove_mode(enabled: bool) -> void:
	remove_mode = enabled
	if _remove_btn != null:
		_remove_btn.set_pressed_no_signal(enabled)
	_refresh_selection_header()
	if _grid_overlay != null:
		_grid_overlay.queue_redraw()


func _on_cell_gui_input(cell: Vector2i, ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if ev.pressed:
			hover_cell = cell
			if ev.button_index == MOUSE_BUTTON_RIGHT:
				try_remove_at(cell)
			elif ev.button_index == MOUSE_BUTTON_LEFT:
				if remove_mode:
					try_remove_at(cell)
				else:
					try_place_at(cell)
	elif ev is InputEventScreenTouch and ev.pressed:
		hover_cell = cell
		if remove_mode:
			try_remove_at(cell)
		else:
			try_place_at(cell)


func _get_inventory_drag_data(module_id: String, _at_pos: Vector2) -> Variant:
	if int(_inventory.get(module_id, 0)) <= 0:
		return null
	select_module(module_id)
	var vp := get_viewport()
	if vp != null and vp.gui_is_dragging():
		var def: Dictionary = GameData.get_module(module_id)
		var preview := PanelContainer.new()
		var mod_col: Color = def.get("color", Color(0.4, 0.8, 1.0))
		_apply_panel_style(preview, mod_col * 0.45, mod_col.lightened(0.25))
		var lbl := Label.new()
		lbl.text = "%s (R%d)" % [String(def.get("label", module_id)), placement_rotation]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
		preview.add_child(lbl)
		var inv_btn: Button = _inv_buttons.get(module_id) as Button
		if inv_btn != null:
			inv_btn.set_drag_preview(preview)
		else:
			set_drag_preview(preview)
	return {"module_id": module_id}


func _can_drop_on_cell(cell: Vector2i, data: Variant) -> bool:
	if _grid == null or not (data is Dictionary):
		return false
	var d: Dictionary = data
	if not d.has("module_id"):
		return false
	var mid: String = String(d["module_id"])
	if int(_inventory.get(mid, 0)) <= 0:
		return false
	hover_cell = cell
	if selected_module_id != mid or remove_mode:
		select_module(mid)
	if _grid_overlay != null:
		_grid_overlay.queue_redraw()
	return _grid.can_place(mid, cell, placement_rotation, true)


func _drop_on_cell(cell: Vector2i, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	if not d.has("module_id"):
		return
	var mid: String = String(d["module_id"])
	select_module(mid)
	hover_cell = cell
	try_place_at(cell)


func try_place_at(cell: Vector2i) -> bool:
	if _grid == null:
		return false
	if selected_module_id.is_empty() or int(_inventory.get(selected_module_id, 0)) <= 0:
		_set_feedback("NO MODULE SELECTED", Color(1.0, 0.72, 0.30))
		return false
	if not _grid.can_place(selected_module_id, cell, placement_rotation, true):
		_set_feedback("INVALID SLOT", Color(1.0, 0.40, 0.40))
		if _grid_overlay != null:
			_grid_overlay.queue_redraw()
		return false
	var uid: int = _grid.place_module(selected_module_id, cell, placement_rotation, true)
	if uid <= 0:
		_set_feedback("PLACE FAILED", Color(1.0, 0.40, 0.40))
		return false

	var rem: int = int(_inventory.get(selected_module_id, 0)) - 1
	if rem <= 0:
		_inventory.erase(selected_module_id)
		selected_module_id = ""
		for mid in GameData.BUYABLE_MODULE_IDS:
			if int(_inventory.get(mid, 0)) > 0:
				selected_module_id = mid
				break
	else:
		_inventory[selected_module_id] = rem

	_set_feedback("PLACED %s" % GameData.get_module(String(_grid.modules[uid]["module_id"]))["label"], Color(0.45, 0.95, 0.65))
	_refresh_all()
	grid_modified.emit()
	return true


func try_remove_at(cell: Vector2i) -> bool:
	if _grid == null:
		return false
	if not _grid.occupancy.has(cell):
		_set_feedback("EMPTY CELL", Color(0.75, 0.80, 0.90))
		return false
	var uid: int = int(_grid.occupancy[cell])
	var res: Dictionary = _grid.hangar_remove_module(uid)
	if not bool(res.get("ok", false)):
		var reason: String = String(res.get("reason", ""))
		if reason == "core":
			_set_feedback("CORE LOCKED", Color(1.0, 0.55, 0.35))
		elif reason == "disconnected":
			_set_feedback("WOULD DISCONNECT", Color(1.0, 0.40, 0.40))
		else:
			_set_feedback("REMOVE BLOCKED", Color(1.0, 0.40, 0.40))
		return false

	var removed: Dictionary = res["removed"]
	var mid: String = String(removed["module_id"])
	_inventory[mid] = int(_inventory.get(mid, 0)) + 1
	if selected_module_id.is_empty():
		selected_module_id = mid
	_set_feedback("STORED %s" % String(GameData.get_module(mid)["label"]), Color(0.45, 0.90, 1.0))
	_refresh_all()
	grid_modified.emit()
	return true


func _set_feedback(msg: String, col: Color) -> void:
	if _feedback_label != null:
		_feedback_label.text = msg
		_feedback_label.add_theme_color_override("font_color", col)


func _refresh_all() -> void:
	if not _built:
		return
	_credits_label.text = "CR: %d" % _credits
	_launch_btn.text = "LAUNCH %s" % _sector_id

	if _outer_ring_unlocked:
		_unlock_btn.text = "OUTER RING: UNLOCKED"
		_unlock_btn.disabled = true
	else:
		_unlock_btn.text = "UNLOCK OUTER RING (%d CR)" % OUTER_RING_COST
		_unlock_btn.disabled = (_credits < OUTER_RING_COST)

	_refresh_hull_buttons()
	_refresh_inventory_list()
	_refresh_shop_buttons()
	_refresh_selection_header()
	_refresh_grid_cells()
	_refresh_stats()
	_layout_grid_cells()


func _refresh_hull_buttons() -> void:
	var active_hull: String = _grid.hull_id if _grid != null else "viper"
	for hid in _hull_buttons:
		var btn: Button = _hull_buttons[hid] as Button
		if btn == null:
			continue
		var hull_def: Dictionary = GameData.get_hull(hid)
		var lbl: String = String(hull_def.get("label", hid.to_upper()))
		var cost: int = int(hull_def.get("cost", 0))
		var is_equipped: bool = (hid == active_hull)
		var is_owned: bool = is_equipped or _owned_hulls.has(hid)
		if is_equipped:
			btn.text = "%s [EQ]" % lbl
			btn.disabled = false
			btn.add_theme_color_override("font_color", Color(0.85, 0.98, 1.0))
			_apply_cell_style(btn, Color(0.10, 0.30, 0.45, 0.95), Color(0.32, 0.92, 1.0, 1.0))
		elif is_owned:
			btn.text = "%s [OWN]" % lbl
			btn.disabled = false
			btn.add_theme_color_override("font_color", Color(0.78, 0.96, 0.82))
			_apply_cell_style(btn, Color(0.08, 0.18, 0.16, 0.90), Color(0.32, 0.82, 0.55, 0.85))
		else:
			btn.text = "%s %dCR" % [lbl, cost]
			btn.disabled = (_credits < cost)
			var can_afford: bool = (_credits >= cost)
			btn.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42) if can_afford else Color(0.55, 0.60, 0.68))
			_apply_cell_style(btn, Color(0.08, 0.10, 0.16, 0.88), Color(0.85, 0.70, 0.25, 0.80) if can_afford else Color(0.24, 0.28, 0.36, 0.60))


func _refresh_inventory_list() -> void:
	for child in _inv_box.get_children():
		child.queue_free()
	_inv_buttons.clear()

	var any_items: bool = false
	for mid in GameData.BUYABLE_MODULE_IDS:
		var count: int = int(_inventory.get(mid, 0))
		if count <= 0:
			continue
		any_items = true
		var def: Dictionary = GameData.get_module(mid)
		var btn := Button.new()
		btn.name = "Inv_" + mid
		btn.text = "%s x%d" % [String(def["label"]), count]
		btn.custom_minimum_size = Vector2(0, 32)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		var is_sel: bool = (not remove_mode and selected_module_id == mid)
		var mod_col: Color = def["color"]
		_apply_cell_style(btn, mod_col * (0.45 if is_sel else 0.22), mod_col if is_sel else Color(0.28, 0.45, 0.65, 0.7))
		btn.pressed.connect(func() -> void:
			select_module(mid)
		)
		btn.set_drag_forwarding(
			func(at_pos: Vector2) -> Variant:
				return _get_inventory_drag_data(mid, at_pos),
			Callable(),
			Callable()
		)
		_inv_box.add_child(btn)
		_inv_buttons[mid] = btn

	if not any_items:
		var empty_lbl := Label.new()
		empty_lbl.text = "EMPTY (BUY OR REMOVE)"
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", Color(0.60, 0.68, 0.78))
		_inv_box.add_child(empty_lbl)


func _refresh_shop_buttons() -> void:
	for mid in _shop_buy_buttons:
		var btn: Button = _shop_buy_buttons[mid]
		var cost: int = int(GameData.get_module(mid)["cost"])
		btn.disabled = (_credits < cost)


func _refresh_selection_header() -> void:
	if _selected_status_label == null:
		return
	if remove_mode:
		_selected_status_label.text = "MODE: REMOVE MODULE"
	elif not selected_module_id.is_empty():
		var def: Dictionary = GameData.get_module(selected_module_id)
		_selected_status_label.text = "PLACE: %s | ROT %d" % [String(def.get("label", selected_module_id)), placement_rotation]
	else:
		_selected_status_label.text = "SELECT MODULE"


func _refresh_grid_cells() -> void:
	if _grid == null:
		return
	var rot_arrows: Array[String] = ["^", ">", "v", "<"]
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			var cell := Vector2i(x, y)
			var btn: Button = _cell_buttons.get(cell)
			if btn == null:
				continue
			var unlocked: bool = _grid.is_cell_unlocked(cell)
			if not unlocked:
				btn.text = "LOCK"
				btn.add_theme_color_override("font_color", Color(0.40, 0.45, 0.55, 0.6))
				_apply_cell_style(btn, Color(0.05, 0.06, 0.09, 0.75), Color(0.16, 0.20, 0.28, 0.5))
			elif _grid.occupancy.has(cell):
				var uid: int = int(_grid.occupancy[cell])
				var mod: Dictionary = _grid.modules[uid]
				var mid: String = String(mod["module_id"])
				var def: Dictionary = GameData.get_module(mid)
				var col: Color = def["color"]
				var tag: String = String(SHORT_TAGS.get(mid, mid.left(3).to_upper()))
				if Vector2i(mod["origin"]) == cell:
					if String(def["category"]) == "WEAPON":
						tag += " " + rot_arrows[posmod(int(mod["rotation"]), 4)]
					btn.text = tag
				else:
					btn.text = "+"
				btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
				_apply_cell_style(btn, col * 0.42, col.lightened(0.25))
			else:
				btn.text = ""
				_apply_cell_style(btn, Color(0.08, 0.12, 0.19, 0.90), Color(0.22, 0.34, 0.50, 0.75))


func _refresh_stats() -> void:
	if _grid == null:
		return
	var st: Dictionary = _grid.recompute_stats()
	_stat_hp.text = "%d" % int(round(float(st.get("total_max_hp", 0.0))))
	_stat_mass.text = "%.0f" % float(st.get("total_mass", 0.0))
	_stat_thrust.text = "%.0f" % float(st.get("base_thrust", 0.0))
	_stat_boost.text = "+%.0f" % float(st.get("firing_thrust_bonus", 0.0))
	_stat_dps.text = "%.1f" % float(st.get("total_dps", 0.0))
	_stat_energy.text = "%.0f (+%.0f/s)" % [float(st.get("energy_max", 0.0)), float(st.get("energy_regen", 0.0))]
	_stat_shield.text = "%.0f (+%.0f/s)" % [float(st.get("shield_max", 0.0)), float(st.get("shield_regen", 0.0))]
	_stat_tractor.text = "%.0fm" % float(st.get("tractor_range", 12.0))

	_combo_overcharge.text = "%d" % int(st.get("combo_overcharge_count", 0))
	_combo_heat.text = "%d" % int(st.get("combo_heat_engine_count", 0))
	_combo_resonance.text = "%d" % int(st.get("combo_resonance_count", 0))
	_combo_flux_shield.text = "%d" % int(st.get("combo_flux_shield_count", 0))
	_combo_flux_siphon.text = "%d" % int(st.get("combo_flux_siphon_count", 0))


func _layout_grid_cells() -> void:
	if _grid_holder == null or _grid_board == null:
		return
	var avail: Vector2 = _grid_holder.size
	if avail.x < 40.0 or avail.y < 40.0:
		return
	var gap: float = 3.0
	var max_side: float = minf(avail.x, avail.y) - 8.0
	_cell_size_px = clampf(floor((max_side - gap * float(GameData.GRID_SIZE - 1)) / float(GameData.GRID_SIZE)), 28.0, 74.0)
	var board_side: float = _cell_size_px * float(GameData.GRID_SIZE) + gap * float(GameData.GRID_SIZE - 1)
	_grid_board.size = Vector2(board_side, board_side)
	_grid_board.position = (avail - _grid_board.size) * 0.5

	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			var btn: Button = _cell_buttons.get(Vector2i(x, y))
			if btn != null:
				btn.position = Vector2(float(x) * (_cell_size_px + gap), float(y) * (_cell_size_px + gap))
				btn.size = Vector2(_cell_size_px, _cell_size_px)

	if _grid_overlay != null:
		_grid_overlay.size = _grid_board.size
		_grid_overlay.queue_redraw()


func _cell_center_local(cell: Vector2i) -> Vector2:
	var btn: Button = _cell_buttons.get(cell)
	if btn != null:
		return btn.position + btn.size * 0.5
	var gap: float = 3.0
	return Vector2(float(cell.x) * (_cell_size_px + gap), float(cell.y) * (_cell_size_px + gap)) + Vector2(_cell_size_px * 0.5, _cell_size_px * 0.5)


func _on_grid_overlay_draw() -> void:
	if _grid_overlay == null or _grid == null:
		return

	# 1. Placement preview (green / red)
	if not remove_mode and not selected_module_id.is_empty() and _grid.is_in_bounds(hover_cell):
		var preview_cells: Array[Vector2i] = _grid.get_world_cells(selected_module_id, hover_cell, placement_rotation)
		var valid: bool = _grid.can_place(selected_module_id, hover_cell, placement_rotation, true)
		var p_fill := Color(0.20, 0.95, 0.45, 0.35) if valid else Color(0.95, 0.25, 0.25, 0.38)
		var p_border := Color(0.30, 1.0, 0.55, 0.95) if valid else Color(1.0, 0.35, 0.35, 0.95)
		for pc in preview_cells:
			if _grid.is_in_bounds(pc):
				var btn: Button = _cell_buttons.get(pc)
				if btn != null:
					var r := Rect2(btn.position, btn.size)
					_grid_overlay.draw_rect(r, p_fill, true)
					_grid_overlay.draw_rect(r, p_border, false, 2.0)

	# 2. Living Grid combo links + badges
	var font: Font = ThemeDB.fallback_font
	for link in _grid.get_active_combo_links():
		var from_c: Vector2i = link["from_origin"]
		var to_c: Vector2i = link["to_origin"]
		var p0: Vector2 = _cell_center_local(from_c)
		var p1: Vector2 = _cell_center_local(to_c)
		var ltype: String = String(link["type"])
		var col := Color(1.0, 0.80, 0.20, 0.92)
		var badge := "OVR"
		if ltype == "heat_boost":
			col = Color(1.0, 0.50, 0.18, 0.95) if bool(link.get("boosted", false)) else Color(0.95, 0.65, 0.30, 0.85)
			badge = "HT+" if bool(link.get("boosted", false)) else "HT"
		elif ltype == "resonance":
			col = Color(0.76, 0.42, 1.0, 0.95)
			badge = "RES"
		elif ltype == "FLUX_SHIELD" or ltype == "flux_shield":
			col = Color(0.32, 0.86, 1.0, 0.95)
			badge = "FS+" if bool(link.get("boosted", false)) else "FS"
		elif ltype == "FLUX_SIPHON" or ltype == "flux_siphon":
			col = Color(0.92, 0.38, 1.0, 0.95)
			badge = "SIP"
		_grid_overlay.draw_line(p0, p1, col, 3.0, true)
		_grid_overlay.draw_circle(p0, 4.0, col)
		_grid_overlay.draw_circle(p1, 4.0, col)
		if font != null:
			var mid: Vector2 = (p0 + p1) * 0.5
			var bg_rect := Rect2(mid - Vector2(14, 8), Vector2(28, 16))
			_grid_overlay.draw_rect(bg_rect, Color(0.04, 0.06, 0.10, 0.88), true)
			_grid_overlay.draw_rect(bg_rect, col, false, 1.0)
			_grid_overlay.draw_string(font, mid + Vector2(-11, 4), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)


func get_cell_button(cell: Vector2i) -> Button:
	return _cell_buttons.get(cell) as Button


func get_buy_button(module_id: String) -> Button:
	return _shop_buy_buttons.get(module_id) as Button


func get_inventory_button(module_id: String) -> Button:
	return _inv_buttons.get(module_id) as Button


func get_galaxy_button() -> Button:
	return _galaxy_btn


func get_launch_button() -> Button:
	return _launch_btn


func get_unlock_ring_button() -> Button:
	return _unlock_btn


func get_hull_button(hull_id: String) -> Button:
	return _hull_buttons.get(hull_id) as Button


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


static func _apply_cell_style(btn: Button, bg: Color, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.14)
	btn.add_theme_stylebox_override("hover", hover)
	var pressed := sb.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.12)
	btn.add_theme_stylebox_override("pressed", pressed)
