extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	print("=== Event Horizon 2.5D Full Headless Test Suite (M2 + M3 + M4 + Exp1 + Exp2) ===")
	_test_polyomino_rotation_and_placement()
	_test_removal_detach_slots_and_snapshot()
	_test_living_grid_combos()
	_test_gravity_math()
	_test_game_data_and_mesh_builder()
	await _run_m3_integration_tests()
	await _run_m4_e2e_tests()
	await _run_gate2_regression_tests()
	await _run_exp1_acceptance_tests()
	await _run_exp2_acceptance_tests()
	print("=== Summary: %d passed, 0 failed ===" % _passed if _failed == 0 else "=== Summary: %d passed, %d failed ===" % [_passed, _failed])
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


func _check_near(actual: float, expected: float, tol: float, label: String) -> void:
	_check(absf(actual - expected) <= tol, label, "expected %.4f, got %.4f" % [expected, actual])


func _test_polyomino_rotation_and_placement() -> void:
	# Rotation 0..3 without min-bounds normalization, matching rotation.y = -rot * PI / 2.0
	var rot_cases: Array[Dictionary] = [
		{
			"id": "cannon",
			"base": [Vector2i(0, 0), Vector2i(0, -1)],
			"expected": [
				[Vector2i(0, 0), Vector2i(0, -1)],
				[Vector2i(0, 0), Vector2i(1, 0)],
				[Vector2i(0, 0), Vector2i(0, 1)],
				[Vector2i(0, 0), Vector2i(-1, 0)],
			],
		},
		{
			"id": "capacitor",
			"base": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],
			"expected": [
				[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],
				[Vector2i(0, 0), Vector2i(0, 1), Vector2i(-1, 0)],
				[Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1)],
				[Vector2i(0, 0), Vector2i(0, -1), Vector2i(1, 0)],
			],
		},
	]
	for rc in rot_cases:
		var base: Array = rc["base"]
		var exp_by_rot: Array = rc["expected"]
		for rot in range(4):
			var actual: Array[Vector2i] = ShipGrid.rotate_cells(base, rot)
			var expected: Array = exp_by_rot[rot]
			var match_cells: bool = actual.size() == expected.size()
			var match_3d: bool = match_cells
			var basis := Basis(Vector3.UP, -float(rot) * PI * 0.5)
			for i in range(mini(actual.size(), expected.size())):
				if actual[i] != expected[i]:
					match_cells = false
				var p3: Vector3 = basis * Vector3(float(base[i].x), 0.0, float(base[i].y))
				var exp3 := Vector3(float(actual[i].x), 0.0, float(actual[i].y))
				if p3.distance_to(exp3) > 1e-4:
					match_3d = false
			_check(match_cells, "rotate_cells %s rot=%d (no min-bounds norm)" % [rc["id"], rot], str(actual))
			_check(match_3d, "rotate_cells %s rot=%d matches 3D -rot*PI/2" % [rc["id"], rot])

	# Placement rules
	var g := ShipGrid.new()
	var core_uid: int = g.place_module("core", ShipGrid.CORE_POS, 0, false)
	_check(core_uid > 0, "place core at (3,3)")

	# Out-of-bounds
	_check(not g.can_place("armor", Vector2i(-1, 3), 0), "can_place rejects negative OOB")
	_check(not g.can_place("cannon", Vector2i(3, 0), 0), "can_place rejects cannon OOB at y=0")
	_check(g.place_module("armor", Vector2i(7, 3), 0) == -1, "place_module rejects >= GRID_SIZE OOB")

	# Overlap
	_check(not g.can_place("armor", Vector2i(3, 3), 0), "can_place rejects overlap on core")
	_check(not g.can_place("cannon", Vector2i(3, 4), 0), "can_place rejects multi-cell overlap onto core")

	# Non-adjacent floating
	_check(not g.can_place("armor", Vector2i(1, 1), 0, true), "can_place rejects non-adjacent floating module")
	_check(g.place_module("armor", Vector2i(1, 1), 0, true) == -1, "place_module rejects floating module")

	# Valid adjacent placements + locked outer ring until unlocked
	var b1: int = g.place_module("armor", Vector2i(3, 2), 0, true)
	var b2: int = g.place_module("armor", Vector2i(3, 1), 0, true)
	_check(b1 > 0 and b2 > 0, "place_module accepts valid adjacent inner-ring chain")
	_check(not g.can_place("armor", Vector2i(3, 0), 0, true), "can_place rejects locked outer ring")
	_check(g.place_module("armor", Vector2i(3, 0), 0, true) == -1, "place_module rejects locked outer ring")
	g.unlock_outer_ring()
	_check(g.can_place("armor", Vector2i(3, 0), 0, true), "can_place accepts outer ring after unlock")
	_check(g.place_module("armor", Vector2i(3, 0), 0, true) > 0, "place_module succeeds on unlocked outer ring")


func _test_removal_detach_slots_and_snapshot() -> void:
	# hangar_remove_module: refuses core, refuses bridge leaving islands, allows leaf
	var g := ShipGrid.new()
	var core_uid: int = g.place_module("core", ShipGrid.CORE_POS, 0, false)
	var bridge_uid: int = g.place_module("armor", Vector2i(3, 2), 0, true)
	var leaf_uid: int = g.place_module("armor", Vector2i(3, 1), 0, true)

	var rem_core: Dictionary = g.hangar_remove_module(core_uid)
	_check(not rem_core["ok"] and g.modules.has(core_uid), "hangar_remove_module refuses core")

	var pre_count: int = g.modules.size()
	var pre_hp: float = g.stats["total_hp"]
	var rem_bridge: Dictionary = g.hangar_remove_module(bridge_uid)
	_check(not rem_bridge["ok"], "hangar_remove_module refuses bridge leaving island")
	_check(rem_bridge["disconnected"].has(leaf_uid), "hangar_remove_module reports disconnected island uid")
	_check(g.modules.size() == pre_count and g.modules.has(bridge_uid) and g.modules.has(leaf_uid),
		"hangar_remove_module preserves state on bridge rejection")
	_check_near(g.stats["total_hp"], pre_hp, 1e-4, "hangar_remove_module preserves stats on rejection")

	var rem_leaf: Dictionary = g.hangar_remove_module(leaf_uid)
	_check(rem_leaf["ok"] and not g.modules.has(leaf_uid) and g.modules.has(bridge_uid),
		"hangar_remove_module allows leaf removal")

	# combat_detach_module: removes bridge + cascade-detaches outer modules + updates stats
	var g_det := ShipGrid.new()
	var det_core: int = g_det.place_module("core", ShipGrid.CORE_POS, 0, false)
	var det_bridge: int = g_det.place_module("armor", Vector2i(4, 3), 0, true)
	var det_cannon: int = g_det.place_module("cannon", Vector2i(5, 3), 0, true)
	_check(g_det.stats["total_dps"] > 0.0, "pre-detach grid has positive weapon DPS")
	var detached: Array[Dictionary] = g_det.combat_detach_module(det_bridge)
	var det_uids: Array[int] = []
	for d in detached:
		det_uids.append(int(d["uid"]))
	_check(detached.size() == 2 and det_uids.has(det_bridge) and det_uids.has(det_cannon),
		"combat_detach_module returns bridge and cascade-detached cannon")
	_check(g_det.modules.size() == 1 and g_det.modules.has(det_core),
		"combat_detach_module leaves only core connected")
	_check(not g_det.occupancy.has(Vector2i(4, 3)) and not g_det.occupancy.has(Vector2i(5, 3)) and not g_det.occupancy.has(Vector2i(5, 2)),
		"combat_detach_module clears occupancy cells")
	_check_near(g_det.stats["total_dps"], 0.0, 1e-4, "combat_detach_module updates total_dps to 0")

	# find_first_valid_slot: outward from (3,3), prefers [0, 1, 3, 2]
	var g_slot0 := ShipGrid.new()
	g_slot0.place_module("core", ShipGrid.CORE_POS, 0, false)
	var slot0: Dictionary = g_slot0.find_first_valid_slot("cannon")
	_check(slot0["ok"] and slot0["origin"] == Vector2i(3, 2) and int(slot0["rotation"]) == 0,
		"find_first_valid_slot picks nearest cell (3,2) with rot 0")

	# Force (4,3) as nearest open cell with rot 0 blocked, rot 1 & rot 2 valid -> prefers rot 1
	var g_slot1 := ShipGrid.new()
	g_slot1.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_slot1.place_module("armor", Vector2i(3, 2), 0, true)
	g_slot1.place_module("armor", Vector2i(2, 3), 0, true)
	g_slot1.place_module("armor", Vector2i(3, 4), 0, true)
	g_slot1.place_module("armor", Vector2i(4, 2), 0, true) # blocks rot 0 at (4,3)
	var slot1: Dictionary = g_slot1.find_first_valid_slot("cannon")
	_check(slot1["ok"] and slot1["origin"] == Vector2i(4, 3) and int(slot1["rotation"]) == 1,
		"find_first_valid_slot prefers rot 1 over rot 2 when rot 0 blocked")

	# Force (2,3) as nearest open cell with rot 0 & rot 1 blocked, rot 3 & rot 2 valid -> prefers rot 3 over rot 2
	var g_slot3 := ShipGrid.new()
	g_slot3.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_slot3.place_module("armor", Vector2i(3, 2), 0, true)
	g_slot3.place_module("armor", Vector2i(4, 3), 0, true)
	g_slot3.place_module("armor", Vector2i(3, 4), 0, true)
	g_slot3.place_module("armor", Vector2i(2, 2), 0, true) # blocks rot 0 at (2,3); core blocks rot 1
	var slot3: Dictionary = g_slot3.find_first_valid_slot("cannon")
	_check(slot3["ok"] and slot3["origin"] == Vector2i(2, 3) and int(slot3["rotation"]) == 3,
		"find_first_valid_slot prefers rot 3 over rot 2 when rot 0,1 blocked")

	# clone_snapshot + restore_from
	var g_snap_orig := GameData.create_player_starter_grid()
	var snap: ShipGrid = g_snap_orig.clone_snapshot()
	var orig_count: int = g_snap_orig.modules.size()
	var orig_dps: float = g_snap_orig.stats["total_dps"]
	var orig_hp: float = g_snap_orig.stats["total_hp"]
	g_snap_orig.unlock_outer_ring()
	g_snap_orig.place_module("armor", Vector2i(2, 2), 0, true)
	g_snap_orig.place_module("armor", Vector2i(4, 2), 0, true)
	for uid in g_snap_orig.modules.keys():
		if g_snap_orig.modules[uid]["module_id"] == "cannon":
			g_snap_orig.combat_detach_module(int(uid))
			break
	_check(g_snap_orig.modules.size() != orig_count and g_snap_orig.stats["total_dps"] == 0.0 and g_snap_orig.is_cell_unlocked(Vector2i(0, 0)),
		"modified grid diverges from snapshot")
	g_snap_orig.restore_from(snap)
	_check(g_snap_orig.modules.size() == orig_count, "restore_from restores module count")
	_check(not g_snap_orig.is_cell_unlocked(Vector2i(0, 0)), "restore_from restores locked outer ring")
	_check_near(g_snap_orig.stats["total_dps"], orig_dps, 1e-4, "restore_from restores total_dps")
	_check_near(g_snap_orig.stats["total_hp"], orig_hp, 1e-4, "restore_from restores total_hp")


func _test_living_grid_combos() -> void:
	# 1. Reactor -> Weapon Overcharge
	var g_iso := ShipGrid.new()
	g_iso.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_iso.place_module("cannon", Vector2i(3, 2), 0, true)
	var w_iso: Dictionary = g_iso.stats["weapon_configs"][0]
	_check_near(w_iso["damage_mult"], 1.0, 1e-4, "isolated cannon damage_mult == 1.0")
	_check_near(w_iso["cooldown_mult"], 1.0, 1e-4, "isolated cannon cooldown_mult == 1.0")

	var g_r1 := ShipGrid.new()
	g_r1.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_r1.place_module("cannon", Vector2i(3, 2), 0, true)
	g_r1.place_module("reactor", Vector2i(4, 1), 0, true)
	var w_r1: Dictionary = g_r1.stats["weapon_configs"][0]
	_check_near(w_r1["damage_mult"], 1.25, 1e-4, "1 adjacent reactor gives +0.25 damage_mult")
	_check_near(w_r1["cooldown_mult"], 0.90, 1e-4, "1 adjacent reactor gives *0.90 cooldown_mult")
	_check(int(g_r1.stats["combo_overcharge_count"]) == 1, "combo_overcharge_count == 1")

	var g_r2 := ShipGrid.new()
	g_r2.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_r2.place_module("cannon", Vector2i(3, 2), 0, true)
	g_r2.place_module("reactor", Vector2i(4, 1), 0, true)
	g_r2.place_module("reactor", Vector2i(1, 1), 0, true)
	var w_r2: Dictionary = g_r2.stats["weapon_configs"][0]
	_check_near(w_r2["damage_mult"], 1.50, 1e-4, "2 adjacent reactors stack +0.50 damage_mult")
	_check_near(w_r2["cooldown_mult"], 0.81, 1e-4, "2 adjacent reactors stack *0.81 cooldown_mult")

	# 2. Heat Conduit -> Engine Thrust Boost
	var engine_thrust: float = float(GameData.get_module("engine")["stats"]["thrust"])
	var g_eng_only := ShipGrid.new()
	g_eng_only.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_eng_only.place_module("engine", Vector2i(3, 4), 0, true)
	_check_near(g_eng_only.stats["firing_thrust_bonus"], 0.0, 1e-4, "engine without conduit has 0 firing_thrust_bonus")

	var g_hc_eng := ShipGrid.new()
	g_hc_eng.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_hc_eng.place_module("engine", Vector2i(3, 4), 0, true)
	g_hc_eng.place_module("heat_conduit", Vector2i(4, 4), 0, true)
	_check_near(g_hc_eng.stats["firing_thrust_bonus"], engine_thrust * 0.35, 1e-4,
		"conduit->engine gives +0.35 thrust bonus")
	_check(int(g_hc_eng.stats["combo_heat_engine_count"]) == 1, "combo_heat_engine_count == 1")

	var g_hc_wep := ShipGrid.new()
	g_hc_wep.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_hc_wep.place_module("engine", Vector2i(3, 4), 0, true)
	g_hc_wep.place_module("heat_conduit", Vector2i(4, 4), 0, true)
	g_hc_wep.place_module("cannon", Vector2i(4, 3), 0, true)
	_check_near(g_hc_wep.stats["firing_thrust_bonus"], engine_thrust * 0.60, 1e-4,
		"conduit touching weapon+engine gives +0.60 thrust bonus")

	# 3. Resonance Capacitor
	var g_cap1 := ShipGrid.new()
	g_cap1.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_cap1.place_module("capacitor", Vector2i(2, 2), 0, true)
	g_cap1.place_module("cannon", Vector2i(1, 2), 0, true)
	var w_cap1: Dictionary = g_cap1.stats["weapon_configs"][0]
	_check(int(g_cap1.stats["combo_resonance_count"]) == 0 and not w_cap1["resonance_active"],
		"capacitor with 1 weapon grants no resonance bonus")
	_check_near(w_cap1["cooldown_mult"], 1.0, 1e-4, "1-weapon capacitor cooldown_mult == 1.0")
	_check_near(w_cap1["speed_mult"], 1.0, 1e-4, "1-weapon capacitor speed_mult == 1.0")

	var g_cap2 := ShipGrid.new()
	g_cap2.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_cap2.place_module("capacitor", Vector2i(2, 2), 0, true)
	g_cap2.place_module("cannon", Vector2i(1, 2), 0, true)
	g_cap2.place_module("cannon", Vector2i(4, 2), 0, true)
	_check(int(g_cap2.stats["combo_resonance_count"]) == 1, "capacitor linking 2 weapons activates resonance")
	for w in g_cap2.stats["weapon_configs"]:
		_check(w["resonance_active"], "linked weapon has resonance_active")
		_check_near(w["cooldown_mult"], 0.80, 1e-4, "resonance gives *0.80 cooldown_mult (+20% fire rate)")
		_check_near(w["speed_mult"], 1.15, 1e-4, "resonance gives +0.15 speed_mult (+15% proj speed)")

	# 2 capacitors touching same 2 weapons: capped at 1 resonance buff per weapon
	var g_cap_dup := ShipGrid.new()
	g_cap_dup.unlock_outer_ring()
	g_cap_dup.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_cap_dup.place_module("cannon", Vector2i(2, 2), 1, true) # (2,2),(3,2)
	g_cap_dup.place_module("cannon", Vector2i(2, 1), 1, true) # (2,1),(3,1)
	g_cap_dup.place_module("capacitor", Vector2i(1, 1), 1, true) # (1,1),(1,2),(0,1)
	g_cap_dup.place_module("capacitor", Vector2i(4, 1), 0, true) # (4,1),(5,1),(4,2)
	_check(int(g_cap_dup.stats["combo_resonance_count"]) == 2, "both capacitors report active resonance")
	for w in g_cap_dup.stats["weapon_configs"]:
		_check_near(w["cooldown_mult"], 0.80, 1e-4, "dual capacitors strictly capped at 1x cooldown_mult=0.80")
		_check_near(w["speed_mult"], 1.15, 1e-4, "dual capacitors strictly capped at 1x speed_mult=1.15")


func _test_gravity_math() -> void:
	var a1: Dictionary = {
		"center": Vector3(0.0, 0.0, 0.0),
		"outer_radius": 18.0,
		"event_horizon_radius": 2.6,
		"gravity_strength": 160.0,
		"time_dilation_min": 0.35,
	}
	var a2: Dictionary = {
		"center": Vector3(12.0, 0.0, 0.0),
		"outer_radius": 18.0,
		"event_horizon_radius": 2.6,
		"gravity_strength": 160.0,
		"time_dilation_min": 0.20,
	}

	# Time dilation
	_check_near(GravityMath.get_time_dilation(Vector3(18.0, 0.0, 0.0), [a1]), 1.0, 1e-4,
		"time dilation == 1.0 at outer_radius boundary")
	_check_near(GravityMath.get_time_dilation(Vector3(25.0, 0.0, 0.0), [a1]), 1.0, 1e-4,
		"time dilation == 1.0 outside outer_radius")
	var td_mid: float = GravityMath.get_time_dilation(Vector3(10.0, 0.0, 0.0), [a1])
	_check(td_mid > 0.35 and td_mid < 1.0, "time dilation strictly in (min, 1.0) inside anomaly", str(td_mid))
	_check_near(GravityMath.get_time_dilation(Vector3(2.0, 0.0, 0.0), [a1]), 0.35, 1e-4,
		"time dilation == time_dilation_min inside event horizon")
	var td_overlap: float = GravityMath.get_time_dilation(Vector3(11.0, 0.0, 0.0), [a1, a2])
	var td_a2_only: float = GravityMath.get_time_dilation(Vector3(11.0, 0.0, 0.0), [a2])
	_check_near(td_overlap, td_a2_only, 1e-4, "time dilation takes minimum across overlapping anomalies")

	# Projectile bending & absorption
	var p_pos := Vector3(8.0, 0.0, -10.0)
	var p_vel := Vector3(0.0, 0.0, 30.0)
	for _step in range(20):
		p_vel = GravityMath.step_projectile_velocity(p_pos, p_vel, 0.02, [a1])
		p_pos += p_vel * 0.02
	_check(p_vel.x < -0.5 and p_pos.x < 8.0,
		"perpendicular projectile bends measurably toward anomaly center", "vel=%s pos=%s" % [p_vel, p_pos])
	_check(not GravityMath.should_absorb_projectile(Vector3(3.0, 0.0, 0.0), [a1]),
		"should_absorb_projectile false outside event_horizon_radius")
	_check(GravityMath.should_absorb_projectile(Vector3(2.5, 0.0, 0.0), [a1]),
		"should_absorb_projectile true inside event_horizon_radius")

	# Gravity slingshot (tangential flyby)
	var s_pos := Vector3(6.0, 0.0, -18.0)
	var s_vel := Vector3(0.0, 0.0, 14.0)
	var entry_speed: float = s_vel.length()
	var entered_core_zone: bool = false
	var exited: bool = false
	for _step in range(300):
		var dt_local: float = 0.02 * GravityMath.get_time_dilation(s_pos, [a1])
		var res: Dictionary = GravityMath.step_ship_gravity(s_pos, s_vel, dt_local, [a1])
		s_vel = res["vel"]
		s_pos += s_vel * dt_local
		var d: float = GravityMath.dist_xz(s_pos, a1["center"])
		if d < a1["outer_radius"] * 0.85:
			entered_core_zone = true
		if entered_core_zone and d >= a1["outer_radius"]:
			exited = true
			break
	var exit_speed: float = s_vel.length()
	_check(entered_core_zone and exited and exit_speed > entry_speed,
		"tangential slingshot flyby yields exit_speed > entry_speed",
		"entry=%.3f exit=%.3f exited=%s" % [entry_speed, exit_speed, str(exited)])

	# Near-center zero-vector guard (r_vec ~ 0)
	var near_pos := Vector3(0.001, 0.0, 0.001)
	var near_pv: Vector3 = GravityMath.step_projectile_velocity(near_pos, Vector3(5.0, 0.0, 0.0), 0.02, [a1])
	_check(near_pv.is_finite(), "projectile zero-vector guard produces finite velocity")
	var near_ship: Dictionary = GravityMath.step_ship_gravity(near_pos, Vector3(5.0, 0.0, 0.0), 0.02, [a1])
	_check(near_ship["vel"].is_finite() and not is_nan(near_ship["damage"]) and near_ship["repulsed"] and near_ship["damage"] > 0.0,
		"ship zero-vector guard produces finite repulsed velocity and damage")
	var zero_ship: Dictionary = GravityMath.step_ship_gravity(Vector3.ZERO, Vector3.ZERO, 0.02, [a1])
	_check(zero_ship["vel"].is_finite() and zero_ship["repulsed"] and zero_ship["vel"].length() >= 8.0,
		"ship exact-zero pos+vel guard produces finite fallback repulsion")


func _test_game_data_and_mesh_builder() -> void:
	var presets: Array[String] = ["scout", "fighter", "cruiser", "boss_carrier", "boss_dreadnought"]
	for preset in presets:
		var grid: ShipGrid = GameData.create_enemy_grid(preset)
		_check(grid != null and grid.get_core_uid() != -1, "preset '%s' has valid core" % preset)
		_check(grid.stats["total_hp"] > 0.0 and grid.stats["weapon_configs"].size() > 0,
			"preset '%s' has positive HP and weapons" % preset)
		var visual: Node3D = ShipMeshBuilder.build_ship_visual(grid, false)
		_check(visual != null and visual is Node3D, "ShipMeshBuilder builds Node3D for '%s'" % preset)
		_check(visual.get_meta("is_player") == false, "ShipMeshBuilder sets is_player=false for '%s'" % preset)
		_check(visual.get_child_count() == grid.modules.size(),
			"ShipMeshBuilder child count matches module count for '%s'" % preset)
		var seen_uids: Dictionary = {}
		var meta_ok: bool = true
		var has_core_accent: bool = false
		for child in visual.get_children():
			var uid: int = int(child.get_meta("uid", -1))
			var mid: String = String(child.get_meta("module_id", ""))
			if not grid.modules.has(uid) or grid.modules[uid]["module_id"] != mid:
				meta_ok = false
			seen_uids[uid] = true
			if mid == "core" and child.get_node_or_null("TeamAccent") != null:
				has_core_accent = true
		_check(meta_ok and seen_uids.size() == grid.modules.size() and has_core_accent,
			"ShipMeshBuilder metadata & TeamAccent match modules for '%s'" % preset)
		visual.free()

	var player_grid: ShipGrid = GameData.create_player_starter_grid()
	var player_vis: Node3D = ShipMeshBuilder.build_ship_visual(player_grid, true)
	_check(player_vis != null and player_vis.get_meta("is_player") == true and player_vis.get_child_count() == player_grid.modules.size(),
		"ShipMeshBuilder builds valid player starter visual")
	player_vis.free()


func _make_combat_world() -> CombatWorld:
	var scene: PackedScene = ResourceLoader.load("res://scenes/combat_world.tscn") as PackedScene
	var world: CombatWorld = scene.instantiate() as CombatWorld
	world.set_physics_process(false)
	get_root().add_child(world)
	return world


func _run_m3_integration_tests() -> void:
	print("--- M3 Integration Tests ---")
	var world: CombatWorld = _make_combat_world()
	_check(world != null, "combat_world.tscn instantiates CombatWorld")

	_test_m3_inertia_and_heat_boost(world)
	_test_m3_swept_hit_and_ltriomino(world)
	_test_m3_breakable_parts_and_tractor(world)
	_test_m3_live_anomaly_physics(world)
	_test_m3_waves_boss_clear_and_defeat_revert(world)

	world.clear_world()
	await process_frame
	world.queue_free()
	await process_frame


func _make_heat_boost_grid() -> ShipGrid:
	var g := ShipGrid.new()
	g.place_module("core", ShipGrid.CORE_POS, 0, false)
	g.place_module("engine", Vector2i(3, 4), 0, true)
	g.place_module("heat_conduit", Vector2i(4, 4), 0, true)
	g.place_module("cannon", Vector2i(4, 3), 0, true)
	return g


func _test_m3_inertia_and_heat_boost(world: CombatWorld) -> void:
	var g_no_fire: ShipGrid = _make_heat_boost_grid()
	_check(g_no_fire.stats["firing_thrust_bonus"] > 0.0, "heat-boost player grid has firing_thrust_bonus > 0")
	world.start_sector("SEC-01", g_no_fire)
	var p_no: ShipActor = world.get_player_ship()
	for _i in range(10):
		world.set_player_input(Vector2(0.0, -1.0), p_no.position + Vector3(0.0, 0.0, -40.0), true, false, false, false)
		world.step_simulation(0.05)
	var speed_no_fire: float = p_no.vel.length()
	_check(speed_no_fire > 0.5 and p_no.firing_heat_timer == 0.0,
		"M3 non-firing thrust builds inertia without firing_heat_timer", "speed=%.3f" % speed_no_fire)

	var g_fire: ShipGrid = _make_heat_boost_grid()
	world.start_sector("SEC-01", g_fire)
	var p_yes: ShipActor = world.get_player_ship()
	for _i in range(10):
		world.set_player_input(Vector2(0.0, -1.0), p_yes.position + Vector3(0.0, 0.0, -40.0), true, true, false, false)
		world.step_simulation(0.05)
	var speed_fire: float = p_yes.vel.length()
	_check(p_yes.firing_heat_timer > 0.0, "M3 firing sets firing_heat_timer > 0", "timer=%.3f" % p_yes.firing_heat_timer)
	_check(speed_fire > speed_no_fire + 0.5,
		"M3 heat conduit boost yields measurably higher velocity when firing",
		"no_fire=%.3f fire=%.3f" % [speed_no_fire, speed_fire])


func _test_m3_swept_hit_and_ltriomino(world: CombatWorld) -> void:
	# 1. High-speed laser (56+ m/s) does not tunnel through 1x1 armor in CombatWorld
	world.start_sector("SEC-01", GameData.create_player_starter_grid())
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()

	var target_grid := ShipGrid.new()
	target_grid.place_module("core", ShipGrid.CORE_POS, 0, false)
	var armor_uid: int = target_grid.place_module("armor", Vector2i(3, 2), 0, true) # local (0, 0, -1)
	var dummy := ShipActor.new()
	dummy.setup(target_grid, false, Vector3(0.0, 0.0, -10.0), false, "scout")
	world.get_node("Ships").add_child(dummy)
	world.get_enemy_ships().append(dummy)

	var pre_armor_hp: float = float(dummy.grid.modules[armor_uid]["hp"])
	# Swept segment at 56 m/s over dt=0.05 -> 2.8m step completely spanning z=-11 (armor center)
	var swept: Dictionary = dummy.test_swept_hit(Vector3(0.0, 0.0, -12.4), Vector3(0.0, 0.0, -9.6))
	_check(swept["hit"] and int(swept["uid"]) == armor_uid and swept["module_id"] == "armor",
		"M3 swept hit detects 56+ m/s segment without tunneling 1x1 armor")

	# Also fire a real 56 m/s laser projectile inside CombatWorld and step 0.05s (2.8m step)
	var laser_cfg: Dictionary = {
		"module_id": "laser",
		"proj_speed": 56.0,
		"dmg": 26.0,
	}
	world._on_ship_fired_projectile(world.get_player_ship(), laser_cfg, Vector3(0.0, 0.0, -12.4), Vector3(0.0, 0.0, 1.0))
	world.step_simulation(0.05)
	var post_armor_hp: float = float(dummy.grid.modules[armor_uid]["hp"])
	_check(post_armor_hp < pre_armor_hp and world.get_projectiles().is_empty(),
		"M3 CombatWorld steps 56 m/s laser without tunneling and consumes projectile",
		"hp %.1f -> %.1f" % [pre_armor_hp, post_armor_hp])

	# 2. L-triomino capacitor precision: hits (0,0),(1,0),(0,1), misses empty (1,1) corner
	var cap_grid := ShipGrid.new()
	cap_grid.place_module("core", ShipGrid.CORE_POS, 0, false)
	var cap_uid: int = cap_grid.place_module("capacitor", Vector2i(4, 3), 0, true) # cells (4,3),(5,3),(4,4); empty corner (5,4) -> local (2,0,1)
	var cap_ship := ShipActor.new()
	cap_ship.setup(cap_grid, false, Vector3.ZERO, false, "scout")

	var hit_empty_corner: Dictionary = cap_ship.test_swept_hit(Vector3(2.0, 0.0, 2.2), Vector3(2.0, 0.0, 0.6))
	_check(not hit_empty_corner["hit"], "M3 L-triomino ignores empty (1,1) corner cell")
	var hit_00: Dictionary = cap_ship.test_swept_hit(Vector3(1.0, 0.0, -0.8), Vector3(1.0, 0.0, 0.2))
	var hit_10: Dictionary = cap_ship.test_swept_hit(Vector3(2.0, 0.0, -0.8), Vector3(2.0, 0.0, 0.2))
	var hit_01: Dictionary = cap_ship.test_swept_hit(Vector3(1.0, 0.0, 2.2), Vector3(1.0, 0.0, 0.6))
	_check(hit_00["hit"] and int(hit_00["uid"]) == cap_uid, "M3 L-triomino hits cell (0,0)")
	_check(hit_10["hit"] and int(hit_10["uid"]) == cap_uid, "M3 L-triomino hits cell (1,0)")
	_check(hit_01["hit"] and int(hit_01["uid"]) == cap_uid, "M3 L-triomino hits cell (0,1)")
	cap_ship.free()


func _test_m3_breakable_parts_and_tractor(world: CombatWorld) -> void:
	world.start_sector("SEC-01", GameData.create_player_starter_grid())
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()

	# Spawn boss_dreadnought: breaking heat_conduit (3,4) cascade-detaches both outer engines (3,5) and (4,5) -> 3 salvage pickups
	var enemy: ShipActor = world.spawn_enemy("boss_dreadnought", Vector3(0.0, 0.0, -14.0), true)
	var pre_mods: int = enemy.grid.modules.size()
	var pre_dps: float = float(enemy.grid.stats["total_dps"])
	var conduit_uid: int = -1
	var cannon_uid: int = -1
	for uid_key in enemy.grid.modules:
		var m: Dictionary = enemy.grid.modules[uid_key]
		if m["module_id"] == "heat_conduit":
			conduit_uid = int(uid_key)
		elif m["module_id"] == "cannon" and cannon_uid == -1:
			cannon_uid = int(uid_key)

	enemy.apply_hit(conduit_uid, 999.0)
	_check(enemy.grid.modules.size() == pre_mods - 3,
		"M3 breaking interior bridge module cascade-detaches 2 outer engines (3 modules total)",
		"%d -> %d" % [pre_mods, enemy.grid.modules.size()])
	_check(enemy.visual_root.get_child_count() == enemy.grid.modules.size(),
		"M3 enemy visual_root rebuilt to match remaining modules")
	_check(world.get_pickups().size() == 3,
		"M3 CombatWorld spawns 3 SalvagePickups for bridge + cascade-detached modules",
		"pickups=%d" % world.get_pickups().size())

	enemy.apply_hit(cannon_uid, 999.0)
	_check(float(enemy.grid.stats["total_dps"]) < pre_dps,
		"M3 breaking enemy weapon lowers enemy DPS", "%.1f -> %.1f" % [pre_dps, float(enemy.grid.stats["total_dps"])])

	# Clear spawned pickups for deterministic tractor cone vs touch tests
	for pk in world.get_pickups():
		pk.queue_free()
	world.get_pickups().clear()

	var player: ShipActor = world.get_player_ship()
	var pre_p_mods: int = player.grid.modules.size()
	var pre_p_hp: float = float(player.grid.stats["total_max_hp"])
	var attached_ids: Array[String] = []
	var attach_cb := func(mid: String) -> void:
		attached_ids.append(mid)
	world.salvage_attached.connect(attach_cb)

	# Desktop cone test: front pickup inside cone, side pickup outside cone (90 deg)
	var front_pk := world.spawn_salvage("armor", player.position + Vector3(0.0, 0.0, -7.0), Vector3.ZERO)
	var side_pk := world.spawn_salvage("armor", player.position + Vector3(8.0, 0.0, 0.0), Vector3.ZERO)
	world.set_player_input(Vector2.ZERO, player.position + Vector3(0.0, 0.0, -20.0), true, false, true, false)
	_check(player.is_pickup_in_tractor_zone(front_pk.position, world.get_pickups()),
		"M3 desktop tractor cone accepts pickup in front cone")
	_check(not player.is_pickup_in_tractor_zone(side_pk.position, world.get_pickups()),
		"M3 desktop tractor cone rejects pickup outside cone")

	for _i in range(40):
		world.set_player_input(Vector2.ZERO, player.position + Vector3(0.0, 0.0, -20.0), true, false, true, false)
		world.step_simulation(0.05)
		if attached_ids.size() >= 1:
			break

	_check(attached_ids.size() == 1 and attached_ids[0] == "armor",
		"M3 desktop tractor pulls front salvage within 2.4m and hot-attaches")
	_check(player.grid.modules.size() == pre_p_mods + 1,
		"M3 hot-attach increases player.grid.modules count")
	_check(float(player.grid.stats["total_max_hp"]) > pre_p_hp,
		"M3 hot-attach updates player.grid.stats total_max_hp")
	_check(player.visual_root.get_child_count() == player.grid.modules.size(),
		"M3 hot-attach immediately rebuilds ShipMeshBuilder visual children")

	# Touch mode 360 test: side pickup now inside 360 tractor zone and hot-attaches
	world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, true, true)
	_check(player.is_pickup_in_tractor_zone(side_pk.position, world.get_pickups()),
		"M3 touch_mode tractor accepts 360-degree pickup within tractor_range")
	for _i in range(40):
		world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, true, true)
		world.step_simulation(0.05)
		if attached_ids.size() >= 2:
			break
	_check(attached_ids.size() == 2 and player.grid.modules.size() == pre_p_mods + 2,
		"M3 touch_mode 360 tractor pulls and hot-attaches side salvage")
	world.salvage_attached.disconnect(attach_cb)

	# Full-grid salvage converts to +15 credits
	while true:
		var slot: Dictionary = player.grid.find_first_valid_slot("armor")
		if not bool(slot.get("ok", false)):
			break
		player.grid.place_module("armor", slot["origin"], int(slot["rotation"]), true)
	player.rebuild_visual()
	var full_mods: int = player.grid.modules.size()

	var credits_got: Array[int] = []
	var cred_cb := func(amt: int) -> void:
		credits_got.append(amt)
	world.credits_earned.connect(cred_cb)
	world.spawn_salvage("armor", player.position + Vector3(0.0, 0.0, -1.5), Vector3.ZERO)
	world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, true, true)
	world.step_simulation(0.05)
	world.credits_earned.disconnect(cred_cb)
	_check(credits_got.has(CombatWorld.FULL_GRID_SALVAGE_CREDITS) and player.grid.modules.size() == full_mods,
		"M3 full-grid salvage converts to +15 credits without modifying grid", str(credits_got))


func _test_m3_live_anomaly_physics(world: CombatWorld) -> void:
	world.start_sector("SEC-01", GameData.create_player_starter_grid())
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()
	# Spawn a distant passive scout so sector doesn't complete while testing anomaly
	var anchor := world.spawn_enemy("scout", Vector3(-60.0, 0.0, -60.0), false)
	anchor.set_control_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)

	for a in world.get_anomalies():
		a.queue_free()
	world.get_anomalies().clear()
	var anomaly: PickupAnomaly.GravityAnomaly = world.spawn_anomaly(Vector3(0.0, 0.0, -20.0))

	# 1. Projectile bending in CombatWorld
	world._on_ship_fired_projectile(world.get_player_ship(), {"module_id": "cannon", "proj_speed": 30.0, "dmg": 18.0},
		Vector3(8.0, 0.0, -30.0), Vector3(0.0, 0.0, 1.0))
	for _i in range(20):
		world.step_simulation(0.02)
	var bent_ok: bool = false
	var bent_vx: float = 0.0
	if not world.get_projectiles().is_empty():
		var p: Dictionary = world.get_projectiles()[0]
		bent_vx = float(p["vel"].x)
		bent_ok = bent_vx < -0.5 and float(p["pos"].x) < 8.0
	_check(bent_ok, "M3 live GravityAnomaly bends projectile toward center", "vel.x=%.3f" % bent_vx)

	# 2. Ship time dilation + slingshot speed gain in CombatWorld
	var player: ShipActor = world.get_player_ship()
	player.position = Vector3(6.0, 0.0, -37.0)
	player.vel = Vector3(0.0, 0.0, 20.0)
	var entry_speed: float = player.vel.length()
	var peak_speed: float = entry_speed
	var min_dilation: float = 1.0
	var entered_inner: bool = false
	var exited: bool = false
	var ticks: int = 0
	for _i in range(400):
		world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)
		world.step_simulation(0.02)
		ticks += 1
		min_dilation = minf(min_dilation, player.last_dilation)
		peak_speed = maxf(peak_speed, player.vel.length())
		var d: float = GravityMath.dist_xz(player.position, anomaly.center)
		if d < anomaly.outer_radius * 0.85:
			entered_inner = true
		if entered_inner and d >= anomaly.outer_radius:
			exited = true
			break
	var exit_speed: float = player.vel.length()

	# Compare against identical coast without anomaly
	for a in world.get_anomalies():
		a.queue_free()
	world.get_anomalies().clear()
	player.position = Vector3(6.0, 0.0, -37.0)
	player.vel = Vector3(0.0, 0.0, 20.0)
	for _i in range(ticks):
		world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)
		world.step_simulation(0.02)
	var no_anomaly_speed: float = player.vel.length()

	_check(min_dilation < 0.85, "M3 ship inside GravityAnomaly experiences time dilation (dt_local < dt)",
		"min_dilation=%.3f" % min_dilation)
	_check(entered_inner and exited and peak_speed > entry_speed and exit_speed > no_anomaly_speed,
		"M3 live GravityAnomaly slingshot yields peak > entry and exit > no-anomaly baseline",
		"entered=%s exited=%s ticks=%d entry=%.3f peak=%.3f exit=%.3f no_anom=%.3f" % [
			str(entered_inner), str(exited), ticks, entry_speed, peak_speed, exit_speed, no_anomaly_speed
		])


func _test_m3_waves_boss_clear_and_defeat_revert(world: CombatWorld) -> void:
	# 1. Waves -> Multi-Part Boss -> Sector Clear (hot-attached module persists)
	var player_grid: ShipGrid = GameData.create_player_starter_grid()
	var pre_count: int = player_grid.modules.size()
	world.start_sector("SEC-01", player_grid)

	var wave_log: Array[Dictionary] = []
	var clear_log: Array[Dictionary] = []
	var wave_cb := func(cur: int, tot: int, is_b: bool) -> void:
		wave_log.append({"wave": cur, "total": tot, "boss": is_b})
	var clear_cb := func(sid: String, cred: int, mods: Array) -> void:
		clear_log.append({"id": sid, "credits": cred, "modules": mods})
	world.wave_changed.connect(wave_cb)
	world.sector_cleared.connect(clear_cb)

	# Hot-attach a module mid-combat
	world.spawn_salvage("armor", world.get_player_ship().position + Vector3(0.0, 0.0, -1.2), Vector3.ZERO)
	world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, true, true)
	world.step_simulation(0.05)
	_check(player_grid.modules.size() == pre_count + 1, "M3 hot-attached module before wave clear")

	# Clear Wave 1 -> wait WAVE_SPAWN_DELAY -> Wave 2 -> clear Wave 2 -> Boss Wave
	for _wave_idx in range(2):
		for e in world.get_enemy_ships().duplicate():
			e.apply_core_damage(9999.0)
		for _t in range(10):
			world.step_simulation(0.1)

	var boss: ShipActor = world.get_boss_ship()
	_check(boss != null and boss.is_boss and boss.grid.modules.size() > 3,
		"M3 final wave spawns Multi-Part Boss", "boss_mods=%d" % (boss.grid.modules.size() if boss != null else 0))

	for e in world.get_enemy_ships().duplicate():
		e.apply_core_damage(9999.0)
	world.step_simulation(0.05)

	world.wave_changed.disconnect(wave_cb)
	world.sector_cleared.disconnect(clear_cb)

	_check(wave_log.size() == 2 and bool(wave_log[1]["boss"]),
		"M3 wave_changed progressed through wave 2 and final boss wave", str(wave_log))
	_check(clear_log.size() == 1 and clear_log[0]["id"] == "SEC-01" and int(clear_log[0]["credits"]) == 80,
		"M3 sector_cleared emitted with expected sector and reward credits", str(clear_log))
	_check(player_grid.modules.size() == pre_count + 1,
		"M3 mid-combat hot-attached module persists in player_grid after sector_cleared")

	# 2. Player Defeat -> player_defeated emitted & hot-attached module reverted to pre-combat snapshot
	var revert_grid: ShipGrid = GameData.create_player_starter_grid()
	var snap_count: int = revert_grid.modules.size()
	world.start_sector("SEC-01", revert_grid)

	var defeated_sectors: Array[String] = []
	var def_cb := func(sid: String) -> void:
		defeated_sectors.append(sid)
	world.player_defeated.connect(def_cb)

	world.spawn_salvage("heat_conduit", world.get_player_ship().position + Vector3(0.0, 0.0, -1.2), Vector3.ZERO)
	world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, true, true)
	world.step_simulation(0.05)
	_check(revert_grid.modules.size() == snap_count + 1,
		"M3 mid-combat hot-attach modifies grid prior to defeat")

	world.get_player_ship().apply_core_damage(9999.0)
	world.player_defeated.disconnect(def_cb)

	_check(defeated_sectors == ["SEC-01"] and world.get_player_ship().destroyed,
		"M3 player_defeated emitted on core HP <= 0", str(defeated_sectors))
	_check(revert_grid.modules.size() == snap_count,
		"M3 player defeat reverts mid-combat hot-attached module to pre-combat snapshot",
		"expected %d, got %d" % [snap_count, revert_grid.modules.size()])


func _run_m4_e2e_tests() -> void:
	print("--- M4 End-to-End Loop & Multi-Touch Tests ---")
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(sv)

	var main_scene: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_node: Main = main_scene.instantiate() as Main
	sv.add_child(main_node)
	await process_frame

	# 1. Initial Galaxy mode + Hangar BGM looping
	_check(main_node.mode == Main.Mode.GALAXY and main_node.galaxy_ui.visible,
		"M4 main starts in GALAXY mode")
	var bgm_hangar := main_node.bgm_player.stream
	_check(bgm_hangar != null and bgm_hangar.resource_path == Main.BGM_HANGAR_PATH and bgm_hangar is AudioStreamMP3 and (bgm_hangar as AudioStreamMP3).loop,
		"M4 Galaxy loads bgm_hangar.mp3 with loop == true")

	# 2. Galaxy -> Hangar -> Buy & Place module -> Live stats & combo update
	main_node.galaxy_ui.get_sector_button("SEC-01").pressed.emit()
	main_node.galaxy_ui.get_hangar_button().pressed.emit()
	await process_frame
	_check(main_node.mode == Main.Mode.HANGAR and main_node.hangar_ui.visible and not main_node.galaxy_ui.visible,
		"M4 transitions GALAXY -> HANGAR")
	_check(main_node.bgm_player.stream != null and main_node.bgm_player.stream.resource_path == Main.BGM_HANGAR_PATH and (main_node.bgm_player.stream as AudioStreamMP3).loop,
		"M4 Hangar preserves looping bgm_hangar.mp3")

	var pre_credits: int = main_node.credits
	var pre_dps: float = float(main_node.player_grid.stats["total_dps"])
	main_node.hangar_ui.get_buy_button("heat_conduit").pressed.emit()
	_check(main_node.credits == pre_credits - 35 and int(main_node.inventory.get("heat_conduit", 0)) == 1,
		"M4 Hangar shop buys heat_conduit and deducts 35 credits")
	_check(main_node.hangar_ui.selected_module_id == "heat_conduit",
		"M4 Hangar auto-selects newly bought heat_conduit")

	var placed_hc: bool = main_node.hangar_ui.try_place_at(Vector2i(4, 4))
	_check(placed_hc and int(main_node.inventory.get("heat_conduit", 0)) == 0,
		"M4 Hangar places heat_conduit adjacent to engine and decrements inventory")
	_check(int(main_node.player_grid.stats["combo_heat_engine_count"]) == 1 and float(main_node.player_grid.stats["firing_thrust_bonus"]) > 0.0,
		"M4 Hangar placement updates live Heat-Boost combo & firing_thrust_bonus")

	main_node.hangar_ui.select_module("cannon")
	var placed_can: bool = main_node.hangar_ui.try_place_at(Vector2i(4, 2))
	_check(placed_can and float(main_node.player_grid.stats["total_dps"]) > pre_dps,
		"M4 Hangar placing inventory cannon increases live total_dps")

	# 2b. Regression: Hangar drag-and-drop + ignore DEVICE_ID_EMULATION mouse event after touch
	main_node.hangar_ui.get_buy_button("armor").pressed.emit()
	var drag_data: Variant = main_node.hangar_ui._get_inventory_drag_data("armor", Vector2.ZERO)
	_check(drag_data is Dictionary and drag_data.get("module_id", "") == "armor",
		"M4 regression: _get_inventory_drag_data returns payload for owned armor")
	_check(main_node.hangar_ui._get_inventory_drag_data("laser", Vector2.ZERO) == null,
		"M4 regression: _get_inventory_drag_data returns null for unowned module")
	_check(not main_node.hangar_ui._can_drop_on_cell(Vector2i(3, 3), drag_data),
		"M4 regression: _can_drop_on_cell rejects occupied core")
	_check(main_node.hangar_ui._can_drop_on_cell(Vector2i(2, 2), drag_data),
		"M4 regression: _can_drop_on_cell accepts valid adjacent cell (2,2)")
	var pre_drop_mods: int = main_node.player_grid.modules.size()
	var pre_drop_armor: int = int(main_node.inventory.get("armor", 0))
	main_node.hangar_ui._drop_on_cell(Vector2i(2, 2), drag_data)
	_check(main_node.player_grid.modules.size() == pre_drop_mods + 1 and int(main_node.inventory.get("armor", 0)) == pre_drop_armor - 1,
		"M4 regression: _drop_on_cell places armor at (2,2) and decrements inventory")

	# Single tap + emulated mouse event on Cell(2,4) must NOT double-place or double-error
	main_node.hangar_ui.select_module("armor")
	var cell_2_4: Button = main_node.hangar_ui.get_cell_button(Vector2i(2, 4))
	var tap_ev := InputEventScreenTouch.new()
	tap_ev.index = 0
	tap_ev.pressed = true
	tap_ev.position = Vector2(10.0, 10.0)
	cell_2_4.gui_input.emit(tap_ev)
	var emu_mb := InputEventMouseButton.new()
	emu_mb.button_index = MOUSE_BUTTON_LEFT
	emu_mb.pressed = true
	emu_mb.device = InputEvent.DEVICE_ID_EMULATION
	emu_mb.position = Vector2(10.0, 10.0)
	cell_2_4.gui_input.emit(emu_mb)
	var feedback_text: String = main_node.hangar_ui._feedback_label.text
	_check(main_node.player_grid.modules.size() == pre_drop_mods + 2 and int(main_node.inventory.get("armor", 0)) == pre_drop_armor - 2 and feedback_text == "PLACED ARMOR",
		"M4 regression: Hangar ignores DEVICE_ID_EMULATION mouse event after touch (no double-place/error)",
		"mods=%d inv=%d fb=%s" % [main_node.player_grid.modules.size(), int(main_node.inventory.get("armor", 0)), feedback_text])

	# 3. Launch Combat -> BGM switches to bgm_combat.mp3 with loop == true
	main_node.hangar_ui.get_launch_button().pressed.emit()
	await process_frame
	_check(main_node.mode == Main.Mode.COMBAT and main_node.combat_hud.visible and main_node.combat_world.active,
		"M4 Hangar LAUNCH transitions into active COMBAT")
	var bgm_combat := main_node.bgm_player.stream
	_check(bgm_combat != null and bgm_combat.resource_path == Main.BGM_COMBAT_PATH and bgm_combat is AudioStreamMP3 and (bgm_combat as AudioStreamMP3).loop,
		"M4 Combat loads bgm_combat.mp3 with loop == true")

	# 4. Multi-touch simultaneous joystick (0), fire (1), tractor (2)
	main_node.combat_world.set_physics_process(false)
	main_node.combat_hud.set_touch_controls_enabled(true)
	await process_frame

	var joy_rect: Rect2 = main_node.combat_hud.get_virtual_joystick().get_global_rect()
	var fire_rect: Rect2 = main_node.combat_hud.get_fire_pad().get_global_rect()
	var tractor_rect: Rect2 = main_node.combat_hud.get_tractor_pad().get_global_rect()
	var joy_center: Vector2 = joy_rect.position + joy_rect.size * 0.5
	var fire_center: Vector2 = fire_rect.position + fire_rect.size * 0.5
	var tractor_center: Vector2 = tractor_rect.position + tractor_rect.size * 0.5

	var ev_j_down := InputEventScreenTouch.new()
	ev_j_down.index = 0
	ev_j_down.pressed = true
	ev_j_down.position = joy_center
	sv.push_input(ev_j_down)

	var ev_j_drag := InputEventScreenDrag.new()
	ev_j_drag.index = 0
	ev_j_drag.position = joy_center + Vector2(36.0, -24.0)
	sv.push_input(ev_j_drag)

	var ev_f_down := InputEventScreenTouch.new()
	ev_f_down.index = 1
	ev_f_down.pressed = true
	ev_f_down.position = fire_center
	sv.push_input(ev_f_down)

	var ev_t_down := InputEventScreenTouch.new()
	ev_t_down.index = 2
	ev_t_down.pressed = true
	ev_t_down.position = tractor_center
	sv.push_input(ev_t_down)

	await process_frame
	var ctrl: Dictionary = main_node.combat_hud.get_control_state(main_node.combat_world.player_ship.position, main_node.combat_world)
	_check(ctrl["touch_mode"] == true, "M4 CombatHUD control_state reports touch_mode == true")
	_check(ctrl["move_vec"].x > 0.2 and ctrl["move_vec"].y < -0.1,
		"M4 multi-touch index=0 joystick drag produces valid move_vec", str(ctrl["move_vec"]))
	_check(ctrl["fire_held"] == true and ctrl["tractor_held"] == true,
		"M4 multi-touch index=1 fire + index=2 tractor active simultaneously")

	# Release only fire (index=1); joystick + tractor remain held
	var ev_f_up := InputEventScreenTouch.new()
	ev_f_up.index = 1
	ev_f_up.pressed = false
	ev_f_up.position = fire_center
	sv.push_input(ev_f_up)
	await process_frame
	var ctrl2: Dictionary = main_node.combat_hud.get_control_state(main_node.combat_world.player_ship.position, main_node.combat_world)
	_check(not ctrl2["fire_held"] and ctrl2["tractor_held"] and ctrl2["move_vec"].length() > 0.3,
		"M4 releasing index=1 fire preserves index=0 joystick and index=2 tractor")

	for rel_idx in [0, 2]:
		var ev_up := InputEventScreenTouch.new()
		ev_up.index = rel_idx
		ev_up.pressed = false
		ev_up.position = joy_center if rel_idx == 0 else tractor_center
		sv.push_input(ev_up)
	await process_frame

	# 4b. Regression: CombatHUD ignores InputEventMouseButton/Motion with DEVICE_ID_EMULATION
	var emu_fire_mb := InputEventMouseButton.new()
	emu_fire_mb.button_index = MOUSE_BUTTON_LEFT
	emu_fire_mb.pressed = true
	emu_fire_mb.device = InputEvent.DEVICE_ID_EMULATION
	emu_fire_mb.position = fire_center
	sv.push_input(emu_fire_mb)
	var emu_joy_mb := InputEventMouseButton.new()
	emu_joy_mb.button_index = MOUSE_BUTTON_LEFT
	emu_joy_mb.pressed = true
	emu_joy_mb.device = InputEvent.DEVICE_ID_EMULATION
	emu_joy_mb.position = joy_center
	sv.push_input(emu_joy_mb)
	var emu_joy_mm := InputEventMouseMotion.new()
	emu_joy_mm.device = InputEvent.DEVICE_ID_EMULATION
	emu_joy_mm.position = joy_center + Vector2(36.0, 0.0)
	sv.push_input(emu_joy_mm)
	await process_frame
	var ctrl_emu: Dictionary = main_node.combat_hud.get_control_state(main_node.combat_world.player_ship.position, main_node.combat_world)
	_check(not ctrl_emu["fire_held"] and ctrl_emu["move_vec"] == Vector2.ZERO,
		"M4 regression: CombatHUD ignores DEVICE_ID_EMULATION mouse button/motion")

	# 5. Hot-attach mid-combat, clear sector, verify ResultOverlay locks Abort & _on_combat_abort preserves hot-attach
	var pre_hot_mods: int = main_node.player_grid.modules.size()
	main_node.combat_world.spawn_salvage("armor", main_node.combat_world.player_ship.position + Vector3(0.0, 0.0, -1.2), Vector3.ZERO)
	main_node.combat_world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, true, true)
	main_node.combat_world.step_simulation(0.05)
	_check(main_node.player_grid.modules.size() == pre_hot_mods + 1,
		"M4 hot-attached mid-combat salvage before sector clear")

	var pre_clear_credits: int = main_node.credits
	var pre_armor: int = int(main_node.inventory.get("armor", 0))
	var pre_cannon: int = int(main_node.inventory.get("cannon", 0))

	for _wave in range(2):
		for e in main_node.combat_world.get_enemy_ships().duplicate():
			e.apply_core_damage(9999.0)
		for _t in range(10):
			main_node.combat_world.step_simulation(0.1)
	for e in main_node.combat_world.get_enemy_ships().duplicate():
		e.apply_core_damage(9999.0)
	main_node.combat_world.step_simulation(0.05)

	_check(bool(main_node.cleared_sectors.get("SEC-01", false)),
		"M4 sector_cleared marks SEC-01 cleared")
	_check(main_node.credits >= pre_clear_credits + 80,
		"M4 sector_cleared awards reward credits", "before=%d after=%d" % [pre_clear_credits, main_node.credits])
	_check(int(main_node.inventory.get("armor", 0)) >= pre_armor + 1 and int(main_node.inventory.get("cannon", 0)) >= pre_cannon + 1,
		"M4 sector_cleared adds reward modules (armor, cannon) into inventory")
	_check(main_node.combat_hud.get_result_overlay().visible,
		"M4 CombatHUD displays result overlay on sector clear")

	var res_backdrop: Control = main_node.combat_hud.get_node_or_null("ResultBackdrop") as Control
	var abort_btn: Button = main_node.combat_hud.get_abort_button()
	_check(res_backdrop != null and res_backdrop.visible and res_backdrop.mouse_filter == Control.MOUSE_FILTER_STOP,
		"M4 regression: ResultBackdrop is visible and blocks clicks behind ResultOverlay")
	_check(abort_btn.disabled and not abort_btn.visible,
		"M4 regression: ResultOverlay disables and hides AbortButton")

	var post_clear_mods: int = main_node.player_grid.modules.size()
	main_node._on_combat_abort()
	_check(main_node.player_grid.modules.size() == post_clear_mods,
		"M4 regression: _on_combat_abort() after sector_cleared preserves mid-combat hot-attached modules",
		"expected %d, got %d" % [post_clear_mods, main_node.player_grid.modules.size()])
	_check(main_node.mode == Main.Mode.GALAXY and not abort_btn.disabled and abort_btn.visible,
		"M4 regression: returning to GALAXY resets ResultOverlay and re-enables AbortButton")

	main_node.combat_world.clear_world()
	await process_frame
	sv.queue_free()
	await process_frame


func _run_gate2_regression_tests() -> void:
	print("--- Gate 2 Regression Tests ---")
	seed(42)
	var world: CombatWorld = _make_combat_world()

	# 1. Array-mutation Event Horizon test:
	# Enemy 0 inside Event Horizon dies synchronously during step_simulation; Enemy 1 must remain alive and in enemy_ships!
	world.start_sector("SEC-01", GameData.create_player_starter_grid())
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()

	var anomaly = world.get_anomalies()[0]
	var e0: ShipActor = world.spawn_enemy("scout", anomaly.center + Vector3(0.5, 0.0, 0.0), false)
	var e1: ShipActor = world.spawn_enemy("scout", Vector3(-40.0, 0.0, -40.0), false)
	var e0_core: int = e0.grid.get_core_uid()
	e0.grid.modules[e0_core]["hp"] = 0.05
	e0.grid.recompute_stats()
	world.get_player_ship().position = Vector3(0.0, 0.0, 35.0)
	world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)

	world.step_simulation(0.05)
	_check(e0.destroyed and world.get_enemy_ships().size() == 1 and world.get_enemy_ships()[0] == e1 and not e1.destroyed,
		"Gate2 regression: Event Horizon killing enemy[0] preserves enemy[1] in enemy_ships",
		"e0_destroyed=%s remaining=%d" % [str(e0.destroyed), world.get_enemy_ships().size()])

	# 2. Touch 360° kiting auto-aim + velocity lead test
	world.start_sector("SEC-01", GameData.create_player_starter_grid())
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()
	for a in world.get_anomalies():
		a.queue_free()
	world.get_anomalies().clear()

	var player: ShipActor = world.get_player_ship()
	player.position = Vector3.ZERO
	player.rotation = Vector3.ZERO # forward is -Z
	var e_behind: ShipActor = world.spawn_enemy("scout", Vector3(0.0, 0.0, 22.0), false)
	e_behind.grid.modules[e_behind.grid.get_core_uid()]["hp"] = 9999.0
	e_behind.vel = Vector3(12.0, 0.0, 0.0)

	var lead_samples: Array[Dictionary] = []
	var fire_cb := func(_shooter: ShipActor, _w: Dictionary, spawn_pos: Vector3, dir: Vector3) -> void:
		lead_samples.append({
			"spawn_pos": spawn_pos,
			"dir": dir,
			"enemy_pos": e_behind.position,
		})
	player.fired_projectile.connect(fire_cb)

	for _t in range(30):
		e_behind.vel = Vector3(12.0, 0.0, 0.0)
		world.set_player_input(Vector2(0.0, -1.0), Vector3.ZERO, false, true, false, true)
		world.step_simulation(0.05)
		e_behind.vel = Vector3(12.0, 0.0, 0.0)

	player.fired_projectile.disconnect(fire_cb)
	_check(player.get_forward_dir().z > 0.5,
		"Gate2 regression: touch_mode 360 auto-aim rotates player toward enemy behind while kiting away",
		"fwd=%s" % player.get_forward_dir())

	var found_lead_shot: bool = false
	for sample in lead_samples:
		var s_pos: Vector3 = sample["spawn_pos"]
		var s_dir: Vector3 = sample["dir"]
		var e_pos: Vector3 = sample["enemy_pos"]
		var to_present := Vector3(e_pos.x - s_pos.x, 0.0, e_pos.z - s_pos.z).normalized()
		if s_dir.dot(to_present) > 0.85 and s_dir.x > to_present.x + 0.05:
			found_lead_shot = true
			break
	_check(found_lead_shot,
		"Gate2 regression: touch_mode fires projectiles with velocity lead ahead of moving enemy",
		"shots=%d" % lead_samples.size())

	# 3. Starter Ship SEC-01 End-to-End Playability test (<= 120s sim time)
	var starter_grid: ShipGrid = GameData.create_player_starter_grid()
	world.start_sector("SEC-01", starter_grid)
	var sim_state: Dictionary = {"cleared": false, "defeated": false, "clear_time": -1.0}
	var sim_time: float = 0.0
	var on_clear := func(sid: String, _cr: int, _mods: Array) -> void:
		if sid == "SEC-01":
			sim_state["cleared"] = true
			sim_state["clear_time"] = sim_time
	var on_defeat := func(_sid: String) -> void:
		sim_state["defeated"] = true
	world.sector_cleared.connect(on_clear)
	world.player_defeated.connect(on_defeat)

	var dt: float = 0.05
	var strafe_sign: float = 1.0
	var step_idx: int = 0
	while sim_time < 120.0 and not bool(sim_state["cleared"]) and not bool(sim_state["defeated"]):
		step_idx += 1
		if step_idx % 80 == 0:
			strafe_sign = -strafe_sign
		var p_ship: ShipActor = world.get_player_ship()
		var move_3d := Vector3.ZERO
		if p_ship != null and not p_ship.destroyed:
			var nearest: ShipActor = null
			var best_d: float = INF
			for en in world.get_enemy_ships():
				if en != null and not en.destroyed:
					var d_en: float = p_ship.position.distance_to(en.position)
					if d_en < best_d:
						best_d = d_en
						nearest = en
			if nearest != null:
				var to_en := Vector3(nearest.position.x - p_ship.position.x, 0.0, nearest.position.z - p_ship.position.z)
				var dir_en: Vector3 = to_en / maxf(best_d, 0.01)
				var tang := Vector3(-dir_en.z, 0.0, dir_en.x) * strafe_sign
				if best_d < 16.0:
					move_3d = -dir_en * 0.75 + tang * 0.65
				elif best_d > 26.0:
					move_3d = dir_en * 0.65 + tang * 0.65
				else:
					move_3d = tang
			for anom in world.get_anomalies():
				var from_a := Vector3(p_ship.position.x - anom.center.x, 0.0, p_ship.position.z - anom.center.z)
				var d_a: float = from_a.length()
				if d_a < anom.event_horizon_radius + 9.0:
					move_3d += (from_a / maxf(d_a, 0.1)) * 2.0
			if p_ship.position.length() > 45.0:
				move_3d += (-p_ship.position.normalized()) * 1.5
			if move_3d.length_squared() > 1e-4:
				move_3d = move_3d.normalized()

		world.set_player_input(Vector2(move_3d.x, move_3d.z), Vector3.ZERO, false, true, false, true)
		world.step_simulation(dt)
		sim_time += dt

	world.sector_cleared.disconnect(on_clear)
	world.player_defeated.disconnect(on_defeat)
	var rem_p := world.get_player_ship()
	var p_weps: int = rem_p.grid.stats["weapon_configs"].size() if (rem_p != null and rem_p.grid != null) else 0
	_check(bool(sim_state["cleared"]) and not bool(sim_state["defeated"]) and sim_time <= 120.0,
		"Gate2 regression: Starter ship clears SEC-01 end-to-end in touch-kite mode (<= 120s)",
		"cleared=%s defeated=%s sim_time=%.2fs wave=%d/%d enemies=%d p_weps=%d p_hp=%.1f" % [
			str(sim_state["cleared"]), str(sim_state["defeated"]), sim_time, world.current_wave, world.total_waves,
			world.get_enemy_ships().size(), p_weps, rem_p.get_core_hp() if rem_p != null else 0.0
		])

	world.clear_world()
	await process_frame
	world.queue_free()
	await process_frame


func _run_exp1_acceptance_tests() -> void:
	print("--- Expansion Wave 1 Acceptance Tests ---")
	_test_exp1_hulls_and_mesh()
	_test_exp1_modules_and_flux_combos()
	await _test_exp1_hangar_hull_switching_and_hud_boss_bgm()
	await _test_exp1_combat_mechanics()


func _test_exp1_hulls_and_mesh() -> void:
	var expected_hulls: Dictionary = {
		"viper": {"core_hp": 160.0, "shield_bonus": 0.0, "count": 25, "model": "res://assets/models/mod_core.glb"},
		"bastion": {"core_hp": 210.0, "shield_bonus": 25.0, "count": 30, "model": "res://assets/models/hull_bastion.glb"},
		"spectre": {"core_hp": 150.0, "shield_bonus": 10.0, "count": 31, "model": "res://assets/models/hull_spectre.glb"},
		"titan": {"core_hp": 260.0, "shield_bonus": 40.0, "count": 49, "model": "res://assets/models/hull_titan.glb"},
	}
	_check(GameData.get_hull_ids() == ["viper", "bastion", "spectre", "titan"],
		"Exp1 HULL_ORDER contains all 4 hulls")

	for hid in expected_hulls:
		var exp: Dictionary = expected_hulls[hid]
		var hdef: Dictionary = GameData.get_hull(hid)
		_check(not hdef.is_empty() and String(hdef["model"]) == String(exp["model"]),
			"Exp1 hull '%s' defines expected model %s" % [hid, exp["model"]])

		var hg: ShipGrid = GameData.create_hull_grid(hid)
		_check(hg.hull_id == hid, "Exp1 create_hull_grid sets hull_id='%s'" % hid)
		var core_uid: int = hg.get_core_uid()
		_check_near(float(hg.modules[core_uid]["max_hp"]), float(exp["core_hp"]), 1e-4,
			"Exp1 hull '%s' core_hp == %.1f" % [hid, exp["core_hp"]])
		_check_near(float(hg.stats["shield_max"]), float(exp["shield_bonus"]), 1e-4,
			"Exp1 hull '%s' shield_bonus == %.1f" % [hid, exp["shield_bonus"]])

		var unlocked_cnt: int = 0
		for x in range(ShipGrid.GRID_SIZE):
			for y in range(ShipGrid.GRID_SIZE):
				if hg.is_cell_unlocked(Vector2i(x, y)):
					unlocked_cnt += 1
		_check(unlocked_cnt == int(exp["count"]),
			"Exp1 hull '%s' unlocked cell count == %d" % [hid, exp["count"]], "got %d" % unlocked_cnt)

		var vis: Node3D = ShipMeshBuilder.build_ship_visual(hg, true)
		var core_mod: Node = vis.get_node_or_null("Mod_%d_core" % core_uid)
		var loaded_model_ok: bool = false
		if core_mod != null:
			for c in core_mod.get_children():
				if c.scene_file_path == String(exp["model"]):
					loaded_model_ok = true
					break
		_check(loaded_model_ok, "Exp1 ShipMeshBuilder loads distinct GLB '%s' for hull '%s'" % [exp["model"], hid])
		vis.free()

	var g_bas := GameData.create_hull_grid("bastion")
	_check(g_bas.is_cell_unlocked(Vector2i(3, 0)) and not g_bas.is_cell_unlocked(Vector2i(0, 2)),
		"Exp1 bastion unlocks top nose (3,0) and keeps (0,2) locked")
	var g_spec := GameData.create_hull_grid("spectre")
	_check(g_spec.is_cell_unlocked(Vector2i(0, 2)) and not g_spec.is_cell_unlocked(Vector2i(3, 0)),
		"Exp1 spectre unlocks wing (0,2) and keeps (3,0) locked")


func _test_exp1_modules_and_flux_combos() -> void:
	# 1. 1x3 railgun rotation 0..3 & placement
	var rail_def: Dictionary = GameData.get_module("railgun")
	var rail_base: Array = rail_def["cells"]
	var rail_exp: Array = [
		[Vector2i(0, 0), Vector2i(0, -1), Vector2i(0, -2)],
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
		[Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)],
		[Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-2, 0)],
	]
	for r in range(4):
		_check(ShipGrid.rotate_cells(rail_base, r) == rail_exp[r],
			"Exp1 1x3 railgun rotate_cells rot=%d" % r)

	var g_mods := ShipGrid.new()
	g_mods.place_module("core", ShipGrid.CORE_POS, 0, false)
	var r_uid: int = g_mods.place_module("railgun", Vector2i(4, 3), 0, true) # (4,3),(4,2),(4,1)
	var p_uid: int = g_mods.place_module("plasma_mortar", Vector2i(2, 3), 0, true) # (2,3),(2,2)
	var s_uid: int = g_mods.place_module("shield_gen", Vector2i(3, 4), 0, true) # (3,4),(4,4)
	var f_uid: int = g_mods.place_module("flux_coil", Vector2i(5, 4), 0, true) # (5,4)
	_check(r_uid > 0 and p_uid > 0 and s_uid > 0 and f_uid > 0,
		"Exp1 places railgun, plasma_mortar, shield_gen, flux_coil")
	_check_near(float(g_mods.stats["shield_max"]), 96.0, 1e-4,
		"Exp1 flux_coil + shield_gen gives +20% shield_max (96.0)")

	# 2. Flux Shield Relay: standalone (+20%), without reactor, and with reactor (+40% max, +50% regen)
	var g_sh_base := ShipGrid.new()
	g_sh_base.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_sh_base.place_module("shield_gen", Vector2i(4, 3), 0, true) # (4,3),(5,3)
	_check_near(float(g_sh_base.stats["shield_max"]), 80.0, 1e-4, "Exp1 shield_gen alone shield_max == 80.0")
	_check_near(float(g_sh_base.stats["shield_regen"]), 8.0, 1e-4, "Exp1 shield_gen alone shield_regen == 8.0")
	_check(int(g_sh_base.stats["combo_flux_shield_count"]) == 0, "Exp1 shield_gen alone combo_flux_shield_count == 0")

	g_sh_base.place_module("flux_coil", Vector2i(4, 4), 0, true) # touches shield_gen (4,3)
	_check_near(float(g_sh_base.stats["shield_max"]), 96.0, 1e-4, "Exp1 flux_coil + shield_gen gives +20% shield_max (96.0)")
	_check_near(float(g_sh_base.stats["shield_regen"]), 9.6, 1e-4, "Exp1 flux_coil + shield_gen gives +20% shield_regen (9.6)")
	_check(int(g_sh_base.stats["combo_flux_shield_count"]) == 1, "Exp1 combo_flux_shield_count == 1")
	var links_no_rea: Array[Dictionary] = g_sh_base.get_active_combo_links()
	var has_fs_unboosted: bool = false
	for lk in links_no_rea:
		if String(lk["type"]) == "FLUX_SHIELD" and not bool(lk["boosted"]):
			has_fs_unboosted = true
	_check(has_fs_unboosted, "Exp1 get_active_combo_links records unboosted FLUX_SHIELD")

	g_sh_base.place_module("reactor", Vector2i(2, 4), 0, true) # (2,4),(3,4),(2,5),(3,5) -> (3,4) touches flux_coil (4,4)
	_check_near(float(g_sh_base.stats["shield_max"]), 112.0, 1e-4, "Exp1 flux_coil+reactor+shield_gen gives +40% shield_max (112.0)")
	_check_near(float(g_sh_base.stats["shield_regen"]), 12.0, 1e-4, "Exp1 flux_coil+reactor+shield_gen gives +50% shield_regen (12.0)")
	var links_rea: Array[Dictionary] = g_sh_base.get_active_combo_links()
	var has_fs_boosted: bool = false
	for lk in links_rea:
		if String(lk["type"]) == "FLUX_SHIELD" and bool(lk["boosted"]):
			has_fs_boosted = true
	_check(has_fs_boosted, "Exp1 get_active_combo_links records reactor-boosted FLUX_SHIELD")

	# 3. Flux Weapon Siphon: flux_coil + weapon -> -20% energy_cost & siphon_on_hit == true
	var g_sip := ShipGrid.new()
	g_sip.place_module("core", ShipGrid.CORE_POS, 0, false)
	g_sip.place_module("cannon", Vector2i(3, 2), 0, true)
	var w_pre: Dictionary = g_sip.stats["weapon_configs"][0]
	_check_near(float(w_pre["energy_cost"]), 2.5, 1e-4, "Exp1 isolated cannon energy_cost == 2.5")
	_check(not bool(w_pre["siphon_on_hit"]) and int(g_sip.stats["combo_flux_siphon_count"]) == 0,
		"Exp1 isolated cannon has siphon_on_hit == false")

	g_sip.place_module("flux_coil", Vector2i(4, 2), 0, true)
	var w_post: Dictionary = g_sip.stats["weapon_configs"][0]
	_check_near(float(w_post["energy_cost"]), 2.0, 1e-4, "Exp1 flux_coil reduces weapon energy_cost by 20% (2.0)")
	_check(bool(w_post["siphon_on_hit"]) and int(g_sip.stats["combo_flux_siphon_count"]) == 1,
		"Exp1 flux_coil enables siphon_on_hit and combo_flux_siphon_count == 1")
	var has_sip_link: bool = false
	for lk in g_sip.get_active_combo_links():
		if String(lk["type"]) == "FLUX_SIPHON" and bool(lk["boosted"]):
			has_sip_link = true
	_check(has_sip_link, "Exp1 get_active_combo_links records FLUX_SIPHON")


func _test_exp1_hangar_hull_switching_and_hud_boss_bgm() -> void:
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(sv)

	var main_scene: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_node: Main = main_scene.instantiate() as Main
	sv.add_child(main_node)
	await process_frame

	main_node.credits = 300
	main_node.enter_hangar()
	await process_frame

	var pre_armor: int = int(main_node.inventory.get("armor", 0))
	var pre_cannon: int = int(main_node.inventory.get("cannon", 0))
	var pre_engine: int = int(main_node.inventory.get("engine", 0))

	# Buy & switch to bastion (cost 150)
	main_node.hangar_ui.get_hull_button("bastion").pressed.emit()
	_check(main_node.credits == 150 and main_node.owned_hulls.has("bastion") and main_node.player_grid.hull_id == "bastion",
		"Exp1 Hangar hull purchase deducts 150 CR, owns & equips bastion")
	_check(main_node.player_grid.modules.size() == 1,
		"Exp1 new hull grid starts with core only")
	_check(
		int(main_node.inventory.get("armor", 0)) == pre_armor + 2
		and int(main_node.inventory.get("cannon", 0)) == pre_cannon + 1
		and int(main_node.inventory.get("engine", 0)) == pre_engine + 1,
		"Exp1 switching hull returns mounted non-core modules to inventory")

	# Free switch back to viper and back to bastion
	main_node.hangar_ui.get_hull_button("viper").pressed.emit()
	_check(main_node.credits == 150 and main_node.player_grid.hull_id == "viper",
		"Exp1 switching back to owned viper is free")
	main_node.hangar_ui.get_hull_button("bastion").pressed.emit()
	_check(main_node.credits == 150 and main_node.player_grid.hull_id == "bastion",
		"Exp1 switching back to previously bought bastion is free")

	# Equip shield_gen on bastion & launch combat -> verify CombatHUD SH readout + Boss BGM switch
	main_node.inventory["shield_gen"] = 1
	main_node.hangar_ui.set_state(main_node.player_grid, main_node.inventory, main_node.credits, main_node.selected_sector_id, main_node.outer_ring_unlocked, main_node.owned_hulls)
	main_node.hangar_ui.select_module("shield_gen")
	main_node.hangar_ui.try_place_at(Vector2i(3, 4))
	main_node.hangar_ui.get_launch_button().pressed.emit()
	await process_frame

	var hud_shield_lbl: Label = main_node.combat_hud._shield_label
	_check(hud_shield_lbl.visible and hud_shield_lbl.text == "SH 105/105",
		"Exp1 CombatHUD displays SH 105/105 for bastion + shield_gen", hud_shield_lbl.text)

	main_node.combat_world.player_ship.apply_core_damage(105.0)
	main_node._update_combat_hud_now()
	_check(hud_shield_lbl.text == "SH 0/105",
		"Exp1 CombatHUD updates SH 0/105 when shield breaks", hud_shield_lbl.text)

	# Boss BGM switch when boss wave fires
	_check(main_node.bgm_player.stream != null and main_node.bgm_player.stream.resource_path == Main.BGM_COMBAT_PATH,
		"Exp1 standard wave plays bgm_combat.mp3")
	main_node._on_combat_wave_changed(3, 3, true)
	var boss_bgm := main_node.bgm_player.stream
	_check(boss_bgm != null and boss_bgm.resource_path == Main.BGM_BOSS_PATH and boss_bgm is AudioStreamMP3 and (boss_bgm as AudioStreamMP3).loop,
		"Exp1 boss wave switches BgmPlayer to bgm_boss.mp3 with loop == true")

	main_node.combat_world.clear_world()
	await process_frame
	sv.queue_free()
	await process_frame


func _test_exp1_combat_mechanics() -> void:
	var world: CombatWorld = _make_combat_world()

	# 1. Shield absorption, overflow, 1.5s regen delay, and ShieldBubble visibility
	var sh_grid := GameData.create_hull_grid("bastion") # core_hp=210, shield_bonus=25
	sh_grid.place_module("shield_gen", Vector2i(3, 4), 0, true) # +80 max, +8/s regen -> 105 max
	world.start_sector("SEC-01", sh_grid)
	for a in world.get_anomalies():
		a.queue_free()
	world.get_anomalies().clear()
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()
	var anchor := world.spawn_enemy("scout", Vector3(-50.0, 0.0, -50.0), false)
	anchor.set_control_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)

	var p: ShipActor = world.get_player_ship()
	var bubble: Node3D = p.get_node_or_null("ShieldBubble") as Node3D
	_check(bubble != null and bubble.visible and absf(p.get_shield_hp() - 105.0) < 0.01,
		"Exp1 ShieldBubble visible at full shield (105.0)")

	p.apply_core_damage(60.0)
	_check_near(p.get_shield_hp(), 45.0, 1e-3, "Exp1 shield absorbs 60.0 damage (105 -> 45)")
	_check_near(p.get_core_hp(), 210.0, 1e-3, "Exp1 core_hp unharmed while shield absorbs")

	for _t in range(16): # 0.8s < 1.5s delay
		world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)
		world.step_simulation(0.05)
	_check_near(p.get_shield_hp(), 45.0, 1e-3, "Exp1 shield does NOT regen before 1.5s delay")

	for _t in range(20): # +1.0s -> past 1.5s delay
		world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)
		world.step_simulation(0.05)
	_check(p.get_shield_hp() > 45.0, "Exp1 shield regenerates after 1.5s delay", "sh=%.2f" % p.get_shield_hp())

	var pre_break_sh: float = p.get_shield_hp()
	var overflow_dmg: float = pre_break_sh + 25.0
	p.apply_core_damage(overflow_dmg)
	_check_near(p.get_shield_hp(), 0.0, 1e-3, "Exp1 shield drops to 0.0 on break")
	_check(not bubble.visible, "Exp1 ShieldBubble hides when shield_hp == 0")
	_check_near(p.get_core_hp(), 210.0 - 25.0, 0.05, "Exp1 shield break passes exact overflow damage to core")

	# 2. Railgun (88 m/s, pierce_count=2) hits 2 distinct modules and stops before 3rd (and no double-hit)
	var line_grid := ShipGrid.new()
	line_grid.place_module("core", ShipGrid.CORE_POS, 0, false) # (3,3) -> z=-10
	var arm1_uid: int = line_grid.place_module("armor", Vector2i(3, 2), 0, true) # z=-11
	var arm2_uid: int = line_grid.place_module("armor", Vector2i(3, 1), 0, true) # z=-12
	var target_line := ShipActor.new()
	target_line.setup(line_grid, false, Vector3(0.0, 0.0, -10.0), false, "scout")
	world.get_node("Ships").add_child(target_line)
	world.get_enemy_ships().append(target_line)

	world._on_ship_fired_projectile(p, {
		"module_id": "railgun",
		"dmg": 44.0,
		"proj_speed": 88.0,
		"pierce_count": 2,
		"splash_radius": 0.0,
		"siphon_on_hit": false,
	}, Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, 1.0))
	world.step_simulation(0.05) # 4.4m step spanning z=-14..-9.6 (covers arm2, arm1, core)
	_check_near(float(line_grid.modules[arm2_uid]["hp"]), 95.0 - 44.0, 0.05,
		"Exp1 railgun damages 1st pierced module (arm2)")
	_check_near(float(line_grid.modules[arm1_uid]["hp"]), 95.0 - 44.0, 0.05,
		"Exp1 railgun pierces and damages 2nd module (arm1)")
	_check_near(target_line.get_core_hp(), 160.0, 0.05,
		"Exp1 railgun stops after 2 hits without hitting 3rd module (core)")
	_check(world.get_projectiles().is_empty(), "Exp1 railgun projectile freed after exhausting pierce_count=2")

	# Multi-tick crossing of single module must not double-hit same module
	var single_grid := ShipGrid.new()
	var s_core_uid: int = single_grid.place_module("core", ShipGrid.CORE_POS, 0, false)
	var target_single := ShipActor.new()
	target_single.setup(single_grid, false, Vector3(20.0, 0.0, -10.0), false, "scout")
	world.get_node("Ships").add_child(target_single)
	world.get_enemy_ships().append(target_single)
	world._on_ship_fired_projectile(p, {
		"module_id": "railgun",
		"dmg": 44.0,
		"proj_speed": 20.0,
		"pierce_count": 2,
		"splash_radius": 0.0,
		"siphon_on_hit": false,
	}, Vector3(20.0, 0.0, -10.8), Vector3(0.0, 0.0, 1.0))
	world.step_simulation(0.02)
	world.step_simulation(0.02)
	_check_near(target_single.get_core_hp(), 160.0 - 44.0, 0.05,
		"Exp1 piercing projectile does NOT double-hit same module across multiple ticks")

	# 3. Plasma Mortar (splash_radius=4.2) deals 0.60x AoE splash to neighboring modules
	var splash_grid := ShipGrid.new()
	var sp_core_uid: int = splash_grid.place_module("core", ShipGrid.CORE_POS, 0, false)
	var sp_front_uid: int = splash_grid.place_module("armor", Vector2i(3, 2), 0, true)
	var sp_side_uid: int = splash_grid.place_module("armor", Vector2i(2, 3), 0, true)
	var target_splash := ShipActor.new()
	target_splash.setup(splash_grid, false, Vector3(-20.0, 0.0, -10.0), false, "scout")
	world.get_node("Ships").add_child(target_splash)
	world.get_enemy_ships().append(target_splash)

	world._on_ship_fired_projectile(p, {
		"module_id": "plasma_mortar",
		"dmg": 34.0,
		"proj_speed": 30.0,
		"pierce_count": 1,
		"splash_radius": 4.2,
		"siphon_on_hit": false,
	}, Vector3(-20.0, 0.0, -12.0), Vector3(0.0, 0.0, 1.0))
	world.step_simulation(0.05) # hits sp_front at z=-11
	_check_near(float(splash_grid.modules[sp_front_uid]["hp"]), 95.0 - 34.0, 0.05,
		"Exp1 plasma_mortar deals 1.0x direct dmg to primary module")
	_check_near(target_splash.get_core_hp(), 160.0 - 34.0 * 0.60, 0.05,
		"Exp1 plasma_mortar deals 0.60x AoE splash dmg to neighboring core")
	_check_near(float(splash_grid.modules[sp_side_uid]["hp"]), 95.0 - 34.0 * 0.60, 0.05,
		"Exp1 plasma_mortar deals 0.60x AoE splash dmg to neighboring side armor")

	# 4. Flux Weapon Siphon restores +1.5 energy on hit
	var sip_grid := ShipGrid.new()
	sip_grid.place_module("core", ShipGrid.CORE_POS, 0, false)
	sip_grid.place_module("cannon", Vector2i(3, 2), 0, true)
	sip_grid.place_module("flux_coil", Vector2i(4, 2), 0, true)
	world.start_sector("SEC-01", sip_grid)
	for a in world.get_anomalies():
		a.queue_free()
	world.get_anomalies().clear()
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()

	var sip_target := world.spawn_enemy("scout", Vector3(0.0, 0.0, -5.0), false)
	var p_sip: ShipActor = world.get_player_ship()
	p_sip.energy = 10.0
	var e_before: float = p_sip.energy
	world._on_ship_fired_projectile(p_sip, p_sip.grid.stats["weapon_configs"][0], Vector3(0.0, 0.0, -5.5), Vector3(0.0, 0.0, 1.0))
	world.step_simulation(0.02) # regen=10*0.02=0.20, siphon=+1.5 -> +1.70 total
	_check(p_sip.energy >= e_before + 1.4 and sip_target.get_core_hp() < 70.0,
		"Exp1 flux_coil siphon_on_hit restores +1.5 energy on hit",
		"energy %.2f -> %.2f" % [e_before, p_sip.energy])

	world.clear_world()
	await process_frame
	world.queue_free()
	await process_frame


func _run_exp2_acceptance_tests() -> void:
	print("--- Expansion Wave 2 Acceptance Tests ---")
	_test_exp2_sectors_and_presets()
	await _test_exp2_anomalies_and_boss_phases()
	await _test_exp2_galaxy_and_combat_hud()


func _test_exp2_sectors_and_presets() -> void:
	_check(GameData.SECTORS.size() == 12, "Exp2 SECTORS.size() == 12")
	for i in range(1, 13):
		var sid: String = "SEC-%02d" % i
		var sec: Dictionary = GameData.get_sector(sid)
		_check(
			not sec.is_empty()
			and not String(sec.get("anomaly_type", "")).is_empty()
			and not String(sec.get("boss_preset", "")).is_empty()
			and int(sec.get("reward_credits", 0)) > 0,
			"Exp2 sector '%s' valid with anomaly_type and boss_preset" % sid)

	for sid in ["SEC-01", "SEC-03", "SEC-06", "SEC-12"]:
		for w in [1, 2, 3]:
			var presets: Array = GameData.get_wave_enemy_presets(sid, w)
			_check(not presets.is_empty(), "Exp2 get_wave_enemy_presets(%s, %d) non-empty" % [sid, w])

	var new_presets: Array[String] = [
		"interceptor", "sniper_frigate", "shield_barge",
		"bomber_wing", "boss_singularity", "boss_leviathan",
	]
	for preset in new_presets:
		var grid: ShipGrid = GameData.create_enemy_grid(preset)
		var conn: Dictionary = grid._bfs_connected_uids()
		_check(
			grid != null and grid.get_core_uid() != -1
			and conn.size() == grid.modules.size()
			and float(grid.stats["total_hp"]) > 0.0
			and (grid.stats["weapon_configs"] as Array).size() > 0,
			"Exp2 preset '%s' builds 4-connected ShipGrid with weapons & HP" % preset)
		var vis: Node3D = ShipMeshBuilder.build_ship_visual(grid, false)
		_check(vis != null and vis.get_child_count() == grid.modules.size(),
			"Exp2 ShipMeshBuilder builds valid visual for '%s'" % preset)
		vis.free()


func _test_exp2_anomalies_and_boss_phases() -> void:
	# 1. GravityMath Time Vortex haste + slow*haste overlap + zero gravity pull/damage
	var vortex: Dictionary = {
		"center": Vector3.ZERO,
		"outer_radius": 17.0,
		"event_horizon_radius": 2.5,
		"gravity_strength": 0.0,
		"time_dilation_min": 1.65,
	}
	var bh: Dictionary = {
		"center": Vector3(8.0, 0.0, 0.0),
		"outer_radius": 18.0,
		"event_horizon_radius": 2.6,
		"gravity_strength": 160.0,
		"time_dilation_min": 0.35,
	}
	_check_near(GravityMath.get_time_dilation(Vector3(1.0, 0.0, 0.0), [vortex]), 1.65, 1e-4,
		"Exp2 Time Vortex dilation == 1.65 near center")
	var td_mid: float = GravityMath.get_time_dilation(Vector3(8.0, 0.0, 0.0), [vortex])
	_check(td_mid > 1.0 and td_mid < 1.65, "Exp2 Time Vortex dilation strictly in (1.0, 1.65) mid-zone", str(td_mid))
	var td_v_only: float = GravityMath.get_time_dilation(Vector3(4.0, 0.0, 0.0), [vortex])
	var td_bh_only: float = GravityMath.get_time_dilation(Vector3(4.0, 0.0, 0.0), [bh])
	var td_both: float = GravityMath.get_time_dilation(Vector3(4.0, 0.0, 0.0), [bh, vortex])
	_check_near(td_both, td_bh_only * td_v_only, 1e-4,
		"Exp2 overlapping black hole + time vortex multiplies slow * haste")
	var g_vortex_ship: Dictionary = GravityMath.step_ship_gravity(Vector3(1.5, 0.0, 0.0), Vector3(0.0, 0.0, 10.0), 0.05, [vortex])
	_check(g_vortex_ship["vel"] == Vector3(0.0, 0.0, 10.0) and float(g_vortex_ship["damage"]) == 0.0 and not bool(g_vortex_ship["repulsed"]),
		"Exp2 Time Vortex applies zero radial gravity pull or damage")
	_check(not GravityMath.should_absorb_projectile(Vector3.ZERO, [vortex]),
		"Exp2 Time Vortex does not absorb projectiles")

	# Live CombatWorld Time Vortex haste (higher speed & faster cooldown tick)
	var world: CombatWorld = _make_combat_world()
	world.start_sector("SEC-02", GameData.create_player_starter_grid()) # SEC-02 has time_vortex
	for a in world.get_anomalies():
		a.queue_free()
	world.get_anomalies().clear()
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()
	var anchor := world.spawn_enemy("scout", Vector3(-55.0, 0.0, -55.0), false)
	anchor.set_control_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)

	var tv := world.spawn_anomaly_typed("time_vortex", Vector3(0.0, 0.0, -10.0))
	var p: ShipActor = world.get_player_ship()
	p.position = tv.center
	p.vel = Vector3.ZERO
	var w_uid: int = int(p.grid.stats["weapon_configs"][0]["uid"])
	p.weapon_cooldowns[w_uid] = 0.45
	for _t in range(5):
		world.set_player_input(Vector2(0.0, -1.0), Vector3(0.0, 0.0, -50.0), true, false, false, false)
		world.step_simulation(0.05)
	var vortex_speed: float = p.vel.length()
	var vortex_cd_left: float = float(p.weapon_cooldowns[w_uid])
	_check(p.last_dilation > 1.5, "Exp2 live player inside time_vortex gets dilation > 1.5", str(p.last_dilation))

	# Compare outside anomaly
	for a in world.get_anomalies():
		a.queue_free()
	world.get_anomalies().clear()
	p.position = Vector3(0.0, 0.0, -10.0)
	p.vel = Vector3.ZERO
	p.weapon_cooldowns[w_uid] = 0.45
	for _t in range(5):
		world.set_player_input(Vector2(0.0, -1.0), Vector3(0.0, 0.0, -50.0), true, false, false, false)
		world.step_simulation(0.05)
	var normal_speed: float = p.vel.length()
	var normal_cd_left: float = float(p.weapon_cooldowns[w_uid])
	_check(vortex_speed > normal_speed + 0.5 and vortex_cd_left < normal_cd_left - 0.05,
		"Exp2 live time_vortex accelerates ship movement and weapon cooldown recovery",
		"spd %.2f vs %.2f, cd %.3f vs %.3f" % [vortex_speed, normal_speed, vortex_cd_left, normal_cd_left])

	# 2. Binary Black Hole: SEC-05 spawns 2 orbiting singularities that move over step(dt)
	world.start_sector("SEC-05", GameData.create_player_starter_grid())
	var anoms_bin: Array = world.get_anomalies()
	_check(anoms_bin.size() == 2 and anoms_bin[0].anomaly_type == "binary_black_hole" and anoms_bin[1].anomaly_type == "binary_black_hole",
		"Exp2 SEC-05 spawns 2 binary_black_hole anomalies")
	var b0_start: Vector3 = anoms_bin[0].center
	var b1_start: Vector3 = anoms_bin[1].center
	for _t in range(10):
		world.step_simulation(0.05)
	_check(anoms_bin[0].center.distance_to(b0_start) > 0.5 and anoms_bin[1].center.distance_to(b1_start) > 0.5,
		"Exp2 binary_black_hole singularities orbit over step_simulation")

	# 3. Pulsar Magnetar: fires at 4.5s, outward impulse + shield/energy drain + deflects projectiles
	var p_sh_grid := GameData.create_hull_grid("bastion")
	p_sh_grid.place_module("shield_gen", Vector2i(3, 4), 0, true)
	world.start_sector("SEC-03", p_sh_grid)
	for a in world.get_anomalies():
		a.queue_free()
	world.get_anomalies().clear()
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()
	var pul_anchor := world.spawn_enemy("scout", Vector3(-55.0, 0.0, -55.0), false)
	pul_anchor.set_control_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)

	var pulsar := world.spawn_anomaly_typed("pulsar", Vector3(0.0, 0.0, -10.0))
	var pp: ShipActor = world.get_player_ship()
	pp.position = Vector3(6.0, 0.0, -10.0)
	pp.vel = Vector3.ZERO
	world._on_ship_fired_projectile(pp, {"module_id": "cannon", "proj_speed": 10.0, "dmg": 10.0},
		Vector3(4.0, 0.0, -12.0), Vector3(0.0, 0.0, 1.0))

	for _t in range(88): # 4.4s < 4.5s pulse_interval
		pp.position = Vector3(6.0, 0.0, -10.0)
		pp.vel = Vector3.ZERO
		if not world.get_projectiles().is_empty():
			world.get_projectiles()[0]["pos"] = Vector3(4.0, 0.0, -10.0)
			world.get_projectiles()[0]["vel"] = Vector3(0.0, 0.0, 10.0)
			world.get_projectiles()[0]["age"] = 0.0
		world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)
		world.step_simulation(0.05)

	var pre_pulse_sh: float = pp.get_shield_hp()
	var pre_pulse_en: float = pp.energy
	for _t in range(4): # +0.2s -> crosses 4.5s pulse
		world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)
		world.step_simulation(0.05)

	_check(pp.vel.x > 5.0, "Exp2 pulsar pulse applies outward radial impulse", "vel=%s" % pp.vel)
	_check(pp.get_shield_hp() < pre_pulse_sh and pp.energy < pre_pulse_en,
		"Exp2 pulsar pulse drains nearby ship shield and energy",
		"sh %.1f->%.1f en %.1f->%.1f" % [pre_pulse_sh, pp.get_shield_hp(), pre_pulse_en, pp.energy])
	var proj_deflected: bool = (not world.get_projectiles().is_empty() and float(world.get_projectiles()[0]["vel"].x) > 2.0)
	_check(proj_deflected, "Exp2 pulsar pulse deflects nearby projectile outward")

	# 4. Wormhole Pair: SEC-04 teleports ships (1.2s cd) and projectiles (0.35s cd) without intermediate swept hit
	world.start_sector("SEC-04", GameData.create_player_starter_grid())
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()
	var wp_anoms: Array = world.get_anomalies()
	_check(wp_anoms.size() == 2 and wp_anoms[0].anomaly_type == "wormhole_pair" and wp_anoms[0].linked_portal == wp_anoms[1],
		"Exp2 SEC-04 spawns linked wormhole_pair")
	var pa = wp_anoms[0]
	var pb = wp_anoms[1]

	# Ship teleport + 1.2s cooldown
	var wp_ship: ShipActor = world.get_player_ship()
	wp_ship.position = pa.center + Vector3(0.5, 0.0, 0.0)
	wp_ship.vel = Vector3(10.0, 0.0, 0.0)
	world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)
	world.step_simulation(0.02)
	_check(GravityMath.dist_xz(wp_ship.position, pb.center) < 6.0 and wp_ship.wormhole_cooldown >= 1.1,
		"Exp2 wormhole_pair teleports ship to linked exit with 1.2s cooldown",
		"pos=%s cd=%.2f" % [wp_ship.position, wp_ship.wormhole_cooldown])
	wp_ship.position = pb.center
	world.step_simulation(0.02)
	_check(GravityMath.dist_xz(wp_ship.position, pb.center) < 2.0,
		"Exp2 wormhole_pair cooldown blocks immediate ship ping-pong")

	# Projectile teleport + 0.35s cooldown + NO intermediate swept hit across arena
	var mid_scout := world.spawn_enemy("scout", Vector3(0.0, 0.0, pa.center.z), false)
	var mid_pre_hp: float = mid_scout.get_core_hp()
	world._on_ship_fired_projectile(wp_ship, {"module_id": "cannon", "proj_speed": 30.0, "dmg": 25.0},
		pa.center - Vector3(0.2, 0.0, 0.0), Vector3(1.0, 0.0, 0.0))
	world.step_simulation(0.02)
	var wp_proj_ok: bool = false
	var wp_proj_cd: float = 0.0
	if not world.get_projectiles().is_empty():
		var pr: Dictionary = world.get_projectiles()[0]
		wp_proj_cd = float(pr["wormhole_cooldown"])
		wp_proj_ok = GravityMath.dist_xz(pr["pos"], pb.center) < 6.0 and wp_proj_cd > 0.25
	_check(wp_proj_ok, "Exp2 wormhole_pair teleports projectile with 0.35s cooldown", "cd=%.2f" % wp_proj_cd)
	_check_near(mid_scout.get_core_hp(), mid_pre_hp, 1e-4,
		"Exp2 wormhole teleport does NOT trigger intermediate swept hit across arena")

	# 5. Multi-Phase Bosses: boss_singularity & boss_leviathan
	world.start_sector("SEC-07", GameData.create_player_starter_grid())
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()

	var b_sing := world.spawn_enemy("boss_singularity", Vector3(0.0, 0.0, -20.0), true)
	var pre_sing_anoms: int = world.get_anomalies().size()
	var sing_break_dmg: float = b_sing.get_shield_hp() + b_sing.get_core_max_hp() * 0.50
	b_sing.apply_core_damage(sing_break_dmg)
	_check(b_sing.boss_phase == 2 and world.get_anomalies().size() == pre_sing_anoms + 1,
		"Exp2 boss_singularity enters Phase 2 at <= 55% HP and spawns extra black_hole",
		"phase=%d anoms=%d->%d" % [b_sing.boss_phase, pre_sing_anoms, world.get_anomalies().size()])

	var b_levi := world.spawn_enemy("boss_leviathan", Vector3(15.0, 0.0, -20.0), true)
	var pre_levi_enemies: int = world.get_enemy_ships().size()
	var levi_break_dmg: float = b_levi.get_shield_hp() + b_levi.get_core_max_hp() * 0.50
	b_levi.apply_core_damage(levi_break_dmg)
	_check(b_levi.boss_phase == 2 and world.get_enemy_ships().size() == pre_levi_enemies + 2,
		"Exp2 boss_leviathan enters Phase 2 at <= 55% HP and spawns 2 interceptor escorts",
		"phase=%d enemies=%d->%d" % [b_levi.boss_phase, pre_levi_enemies, world.get_enemy_ships().size()])

	# 6. Regression: boss_leviathan transitioning to Phase 2 inside black_hole EH during step_simulation retains all 3 ships
	world.start_sector("SEC-01", GameData.create_player_starter_grid())
	for e in world.get_enemy_ships().duplicate():
		e.queue_free()
	world.get_enemy_ships().clear()
	var bh_eh = world.get_anomalies()[0]
	var b_levi_eh := world.spawn_enemy("boss_leviathan", bh_eh.center + Vector3(0.5, 0.0, 0.0), true)
	b_levi_eh.apply_core_damage(b_levi_eh.get_shield_hp())
	var levi_core_uid: int = b_levi_eh.grid.get_core_uid()
	b_levi_eh.grid.modules[levi_core_uid]["hp"] = b_levi_eh.get_core_max_hp() * 0.55 + 0.05
	b_levi_eh.grid.recompute_stats()
	world.get_player_ship().position = Vector3(0.0, 0.0, 40.0)
	world.set_player_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)

	world.step_simulation(0.05)
	var escorts_count: int = 0
	for s in world.get_enemy_ships():
		if s != null and not s.destroyed and s.preset_id == "interceptor":
			escorts_count += 1
	_check(
		b_levi_eh.boss_phase == 2
		and world.get_enemy_ships().size() == 3
		and world.get_enemy_ships().has(b_levi_eh)
		and escorts_count == 2,
		"Exp2 regression: boss_leviathan Phase 2 inside EH during step_simulation retains boss + 2 interceptor escorts",
		"phase=%d total=%d escorts=%d" % [b_levi_eh.boss_phase, world.get_enemy_ships().size(), escorts_count])

	world.clear_world()
	await process_frame
	world.queue_free()
	await process_frame


func _test_exp2_galaxy_and_combat_hud() -> void:
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(sv)

	var main_scene: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_node: Main = main_scene.instantiate() as Main
	sv.add_child(main_node)
	await process_frame

	# GalaxyUI renders all 12 sector buttons + anomaly & boss tags
	var btn_count: int = 0
	for i in range(1, 13):
		if main_node.galaxy_ui.get_sector_button("SEC-%02d" % i) != null:
			btn_count += 1
	_check(btn_count == 12, "Exp2 GalaxyUI renders all 12 sector buttons")

	main_node.galaxy_ui.get_sector_button("SEC-07").pressed.emit()
	_check(
		main_node.galaxy_ui._anomaly_type_val.text == "TIME VORTEX"
		and main_node.galaxy_ui._boss_val.text == "SINGULARITY",
		"Exp2 GalaxyUI displays TIME VORTEX and SINGULARITY tags for SEC-07",
		"%s / %s" % [main_node.galaxy_ui._anomaly_type_val.text, main_node.galaxy_ui._boss_val.text])

	main_node.galaxy_ui.get_sector_button("SEC-12").pressed.emit()
	_check(
		main_node.galaxy_ui._anomaly_type_val.text == "MIXED"
		and main_node.galaxy_ui._boss_val.text == "LEVIATHAN",
		"Exp2 GalaxyUI displays MIXED and LEVIATHAN tags for SEC-12",
		"%s / %s" % [main_node.galaxy_ui._anomaly_type_val.text, main_node.galaxy_ui._boss_val.text])

	# CombatHUD TD x... and [P2]
	main_node.start_combat("SEC-07")
	await process_frame
	var cw: CombatWorld = main_node.combat_world
	for e in cw.get_enemy_ships().duplicate():
		e.queue_free()
	cw.get_enemy_ships().clear()
	var tv := cw.spawn_anomaly_typed("time_vortex", Vector3(0.0, 0.0, -10.0))
	cw.player_ship.position = tv.center
	cw.player_ship.step_physics(0.02, cw.get_anomalies(), [], [])
	var boss := cw.spawn_enemy("boss_singularity", Vector3(0.0, 0.0, -25.0), true)
	boss.apply_core_damage(boss.get_shield_hp() + boss.get_core_max_hp() * 0.50)
	main_node._update_combat_hud_now()

	_check(main_node.combat_hud._dilation_label.visible and main_node.combat_hud._dilation_label.text.begins_with("TD x"),
		"Exp2 CombatHUD displays TD x... when inside Time Vortex", main_node.combat_hud._dilation_label.text)
	_check(main_node.combat_hud._boss_label.visible and main_node.combat_hud._boss_label.text.ends_with("[P2]"),
		"Exp2 CombatHUD displays [P2] when multi-phase boss enters Phase 2", main_node.combat_hud._boss_label.text)

	cw.clear_world()
	await process_frame
	sv.queue_free()
	await process_frame
