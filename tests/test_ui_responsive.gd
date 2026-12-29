extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	print("=== Event Horizon 2.5D Responsive UI Test Suite (7 Resolutions) ===")
	await _run_all_resolutions()
	print("=== UI Responsive Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		var msg := "[FAIL] %s" % label
		if not detail.is_empty():
			msg += " -> " + detail
		printerr(msg)


func _rect_inside(inner: Rect2, outer: Rect2, tol: float = 1.5) -> bool:
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return false
	return (
		inner.position.x >= outer.position.x - tol
		and inner.position.y >= outer.position.y - tol
		and inner.end.x <= outer.end.x + tol
		and inner.end.y <= outer.end.y + tol
	)


func _rects_overlap(a: Rect2, b: Rect2, tol: float = 1.0) -> bool:
	var a_shrunk := Rect2(a.position + Vector2(tol, tol), a.size - Vector2(tol * 2.0, tol * 2.0))
	if a_shrunk.size.x <= 0.0 or a_shrunk.size.y <= 0.0:
		return false
	return a_shrunk.intersects(b)


func _compute_expand_virtual_size(phys_res: Vector2i) -> Vector2i:
	var scale: float = minf(float(phys_res.x) / 1280.0, float(phys_res.y) / 720.0)
	return Vector2i(int(round(float(phys_res.x) / scale)), int(round(float(phys_res.y) / scale)))


func _run_all_resolutions() -> void:
	var main_scene: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(main_scene != null, "scenes/main.tscn loads cleanly")
	if main_scene == null:
		return

	var configs: Array[Dictionary] = [
		{"name": "Desktop 16:9 (1280x720)", "res": Vector2i(1280, 720), "safe": Rect2i(0, 0, 1280, 720)},
		{"name": "Desktop/Android 16:9 (1920x1080)", "res": Vector2i(1920, 1080), "safe": Rect2i(0, 0, 1920, 1080)},
		{"name": "Android 19.5:9 Cutout (2340x1080)", "res": Vector2i(2340, 1080), "safe": Rect2i(90, 0, 2160, 1040)},
		{"name": "Android 20:9 Cutout (2400x1080)", "res": Vector2i(2400, 1080), "safe": Rect2i(96, 0, 2208, 1040)},
		{"name": "Android 21:9 Cutout (2520x1080)", "res": Vector2i(2520, 1080), "safe": Rect2i(108, 0, 2304, 1040)},
		{"name": "Tablet 16:10 (1600x1000)", "res": Vector2i(1600, 1000), "safe": Rect2i(0, 0, 1600, 1000)},
		{"name": "Tablet 4:3 (1024x768)", "res": Vector2i(1024, 768), "safe": Rect2i(0, 0, 1024, 768)},
	]

	for cfg in configs:
		var label: String = String(cfg["name"])
		var phys_res: Vector2i = cfg["res"]
		var safe_rect_px: Rect2i = cfg["safe"]
		var virtual_size: Vector2i = _compute_expand_virtual_size(phys_res)

		var sv := SubViewport.new()
		sv.size = phys_res
		sv.size_2d_override = virtual_size
		sv.size_2d_override_stretch = true
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		get_root().add_child(sv)

		var main_node: Main = main_scene.instantiate() as Main
		sv.add_child(main_node)
		await process_frame
		await process_frame

		var vis_rect: Rect2 = sv.get_visible_rect()
		_check(vis_rect.size.distance_to(Vector2(virtual_size)) < 1.5,
			"%s: SubViewport visible_rect matches expanded virtual size %s" % [label, str(virtual_size)],
			"got %s" % str(vis_rect.size))

		# Apply safe area and settle layout
		main_node.update_safe_area(safe_rect_px, phys_res)
		await process_frame
		await process_frame

		var scale_x: float = vis_rect.size.x / float(phys_res.x)
		var scale_y: float = vis_rect.size.y / float(phys_res.y)
		var exp_ml: int = int(ceil(float(safe_rect_px.position.x) * scale_x))
		var exp_mt: int = int(ceil(float(safe_rect_px.position.y) * scale_y))
		var exp_mr: int = int(ceil(float(phys_res.x - (safe_rect_px.position.x + safe_rect_px.size.x)) * scale_x))
		var exp_mb: int = int(ceil(float(phys_res.y - (safe_rect_px.position.y + safe_rect_px.size.y)) * scale_y))

		var sm: MarginContainer = main_node.safe_margin
		_check(
			sm.get_theme_constant("margin_left") == exp_ml
			and sm.get_theme_constant("margin_top") == exp_mt
			and sm.get_theme_constant("margin_right") == exp_mr
			and sm.get_theme_constant("margin_bottom") == exp_mb,
			"%s: SafeMargin insets match scaled cutout" % label,
			"expected (%d,%d,%d,%d) got (%d,%d,%d,%d)" % [
				exp_ml, exp_mt, exp_mr, exp_mb,
				sm.get_theme_constant("margin_left"),
				sm.get_theme_constant("margin_top"),
				sm.get_theme_constant("margin_right"),
				sm.get_theme_constant("margin_bottom"),
			])

		var vp_bounds := Rect2(Vector2.ZERO, vis_rect.size)
		var safe_bounds: Rect2 = main_node.galaxy_ui.get_global_rect()
		_check(_rect_inside(safe_bounds, vp_bounds),
			"%s: SafeMargin content rect sits inside viewport" % label,
			"safe=%s vp=%s" % [safe_bounds, vp_bounds])

		# 1. GalaxyUI checks
		main_node.enter_galaxy()
		await process_frame
		await process_frame
		_verify_galaxy_ui(label, main_node.galaxy_ui, main_node.galaxy_ui.get_global_rect())

		# 2. HangarUI checks
		main_node.enter_hangar()
		await process_frame
		await process_frame
		_verify_hangar_ui(label, main_node.hangar_ui, main_node.hangar_ui.get_global_rect())

		# 3. CombatHUD checks (with touch_controls_enabled = true)
		main_node.start_combat("SEC-01")
		main_node.combat_hud.set_touch_controls_enabled(true)
		await process_frame
		await process_frame
		_verify_combat_hud(label, main_node.combat_hud, main_node.combat_hud.get_global_rect())

		main_node.combat_world.clear_world()
		sv.queue_free()
		await process_frame


func _verify_galaxy_ui(label: String, gui: GalaxyUI, safe_bounds: Rect2) -> void:
	_check(gui.visible, "%s [GalaxyUI]: visible" % label)
	var map_panel := gui.get_node("RootVBox/BodyHBox/MapPanel") as Control
	var detail_panel := gui.get_node("RootVBox/BodyHBox/DetailPanel") as Control
	var map_r: Rect2 = map_panel.get_global_rect()
	var det_r: Rect2 = detail_panel.get_global_rect()
	_check(map_r.size.x >= 200.0 and det_r.size.x >= 200.0 and not _rects_overlap(map_r, det_r),
		"%s [GalaxyUI]: MapPanel and DetailPanel sized cleanly without overlap" % label,
		"map=%s det=%s" % [map_r, det_r])

	var sec_rects: Array[Rect2] = []
	var all_sec_ok: bool = true
	var bad_sec_detail: String = ""
	for sec in GameData.SECTORS:
		var sid: String = String(sec["id"])
		var btn: Button = gui.get_sector_button(sid)
		var r: Rect2 = btn.get_global_rect() if btn != null else Rect2()
		if btn == null or r.size.x < 20.0 or r.size.y < 20.0 or not _rect_inside(r, safe_bounds) or not _rect_inside(r, map_r):
			all_sec_ok = false
			bad_sec_detail = "%s rect=%s map=%s" % [sid, r, map_r]
		sec_rects.append(r)
	var sec_overlap: bool = false
	for i in range(sec_rects.size()):
		for j in range(i + 1, sec_rects.size()):
			if _rects_overlap(sec_rects[i], sec_rects[j]):
				sec_overlap = true
				bad_sec_detail = "overlap %d vs %d (%s vs %s)" % [i, j, sec_rects[i], sec_rects[j]]
	_check(sec_rects.size() == 12 and all_sec_ok and not sec_overlap,
		"%s [GalaxyUI]: %d sector nodes >= 20px, inside safe area, zero overlap" % [label, GameData.SECTORS.size()],
		bad_sec_detail)

	var hangar_btn: Button = gui.get_hangar_button()
	var launch_btn: Button = gui.get_launch_button()
	var hr: Rect2 = hangar_btn.get_global_rect()
	var lr: Rect2 = launch_btn.get_global_rect()
	_check(
		hr.size.x >= 20.0 and hr.size.y >= 20.0
		and lr.size.x >= 20.0 and lr.size.y >= 20.0
		and _rect_inside(hr, safe_bounds) and _rect_inside(lr, safe_bounds)
		and not _rects_overlap(hr, lr),
		"%s [GalaxyUI]: HANGAR and LAUNCH buttons inside safe area, zero overlap" % label)


func _verify_hangar_ui(label: String, hui: HangarUI, safe_bounds: Rect2) -> void:
	_check(hui.visible, "%s [HangarUI]: visible" % label)
	var left_p := hui.get_node("MainHBox/LeftPanel") as Control
	var center_p := hui.get_node("MainHBox/CenterPanel") as Control
	var right_p := hui.get_node("MainHBox/RightPanel") as Control
	var lr: Rect2 = left_p.get_global_rect()
	var cr: Rect2 = center_p.get_global_rect()
	var rr: Rect2 = right_p.get_global_rect()
	_check(
		lr.size.x >= 180.0 and cr.size.x >= 200.0 and rr.size.x >= 180.0
		and _rect_inside(lr, safe_bounds) and _rect_inside(cr, safe_bounds) and _rect_inside(rr, safe_bounds)
		and not _rects_overlap(lr, cr) and not _rects_overlap(cr, rr) and not _rects_overlap(lr, rr),
		"%s [HangarUI]: Left/Center/Right panels inside safe area with zero overlap" % label,
		"L=%s C=%s R=%s" % [lr, cr, rr])

	var c00: Rect2 = hui.get_cell_button(Vector2i(0, 0)).get_global_rect()
	var c10: Rect2 = hui.get_cell_button(Vector2i(1, 0)).get_global_rect()
	var c33: Rect2 = hui.get_cell_button(Vector2i(3, 3)).get_global_rect()
	var c66: Rect2 = hui.get_cell_button(Vector2i(6, 6)).get_global_rect()
	_check(
		c00.size.x >= 20.0 and c00.size.y >= 20.0
		and _rect_inside(c00, cr) and _rect_inside(c33, cr) and _rect_inside(c66, cr)
		and _rect_inside(c00, safe_bounds) and _rect_inside(c66, safe_bounds)
		and not _rects_overlap(c00, c10),
		"%s [HangarUI]: 7x7 grid cells >= 20px, inside CenterPanel & safe area, non-overlapping" % label)

	var g_btn: Rect2 = hui.get_galaxy_button().get_global_rect()
	var l_btn: Rect2 = hui.get_launch_button().get_global_rect()
	_check(
		g_btn.size.x >= 20.0 and g_btn.size.y >= 20.0
		and l_btn.size.x >= 20.0 and l_btn.size.y >= 20.0
		and _rect_inside(g_btn, safe_bounds) and _rect_inside(l_btn, safe_bounds)
		and not _rects_overlap(g_btn, l_btn),
		"%s [HangarUI]: GALAXY and LAUNCH SECTOR buttons inside safe area, zero overlap" % label)


func _verify_combat_hud(label: String, chud: CombatHUD, safe_bounds: Rect2) -> void:
	_check(chud.visible and chud.is_touch_enabled(), "%s [CombatHUD]: visible with touch enabled" % label)
	var top_bar := chud.get_node("TopBar") as Control
	var joy := chud.get_virtual_joystick()
	var tractor := chud.get_tractor_pad()
	var fire := chud.get_fire_pad()
	var touch_btn := chud.get_touch_button()
	var abort_btn := chud.get_abort_button()

	var tr: Rect2 = top_bar.get_global_rect()
	var jr: Rect2 = joy.get_global_rect()
	var tpr: Rect2 = tractor.get_global_rect()
	var fpr: Rect2 = fire.get_global_rect()
	var tbr: Rect2 = touch_btn.get_global_rect()
	var abr: Rect2 = abort_btn.get_global_rect()

	var rects_valid: bool = (
		tr.size.x >= 200.0 and tr.size.y >= 20.0
		and jr.size.x >= 20.0 and jr.size.y >= 20.0
		and tpr.size.x >= 20.0 and tpr.size.y >= 20.0
		and fpr.size.x >= 20.0 and fpr.size.y >= 20.0
		and tbr.size.x >= 20.0 and tbr.size.y >= 20.0
		and abr.size.x >= 20.0 and abr.size.y >= 20.0
	)
	var inside_safe: bool = (
		_rect_inside(tr, safe_bounds)
		and _rect_inside(jr, safe_bounds)
		and _rect_inside(tpr, safe_bounds)
		and _rect_inside(fpr, safe_bounds)
		and _rect_inside(tbr, safe_bounds)
		and _rect_inside(abr, safe_bounds)
	)
	var no_overlap: bool = (
		not _rects_overlap(tr, jr)
		and not _rects_overlap(tr, tpr)
		and not _rects_overlap(tr, fpr)
		and not _rects_overlap(jr, tpr)
		and not _rects_overlap(jr, fpr)
		and not _rects_overlap(tpr, fpr)
		and not _rects_overlap(tbr, abr)
	)
	_check(rects_valid and inside_safe and no_overlap,
		"%s [CombatHUD]: TopBar + VirtualJoystick + TouchTractorPad + TouchFirePad valid, inside safe area, zero overlap" % label,
		"top=%s joy=%s trac=%s fire=%s safe=%s" % [tr, jr, tpr, fpr, safe_bounds])
