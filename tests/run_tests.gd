extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	print("=== Event Horizon 2.5D M2 Headless Test Suite ===")
	_test_polyomino_rotation_and_placement()
	_test_removal_detach_slots_and_snapshot()
	_test_living_grid_combos()
	_test_gravity_math()
	_test_game_data_and_mesh_builder()
	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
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
