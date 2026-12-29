class_name ShipGrid
extends RefCounted

const GRID_SIZE: int = 7
const CORE_POS: Vector2i = Vector2i(3, 3)
const ORTHO_DIRS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

var unlocked_mask: Array = []
var modules: Dictionary = {}
var occupancy: Dictionary = {}
var next_uid: int = 1
var stats: Dictionary = {}
var active_combo_links: Array[Dictionary] = []


func _init() -> void:
	unlocked_mask.clear()
	for x in range(GRID_SIZE):
		var col: Array[bool] = []
		for y in range(GRID_SIZE):
			col.append(x >= 1 and x <= 5 and y >= 1 and y <= 5)
		unlocked_mask.append(col)
	recompute_stats()


static func rotate_cells(base_cells: Array, rot: int) -> Array[Vector2i]:
	var steps: int = posmod(rot, 4)
	var out: Array[Vector2i] = []
	for raw_cell in base_cells:
		var c: Vector2i = raw_cell
		for _i in range(steps):
			c = Vector2i(-c.y, c.x)
		out.append(c)
	return out


func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID_SIZE and cell.y >= 0 and cell.y < GRID_SIZE


func is_cell_unlocked(cell: Vector2i) -> bool:
	if not is_in_bounds(cell):
		return false
	return bool(unlocked_mask[cell.x][cell.y])


func set_cell_unlocked(cell: Vector2i, unlocked: bool) -> void:
	if is_in_bounds(cell):
		unlocked_mask[cell.x][cell.y] = unlocked


func unlock_outer_ring() -> void:
	for x in range(GRID_SIZE):
		for y in range(GRID_SIZE):
			unlocked_mask[x][y] = true


func get_world_cells(module_id: String, origin: Vector2i, rot: int) -> Array[Vector2i]:
	var def: Dictionary = GameData.get_module(module_id)
	if def.is_empty():
		return []
	var rotated: Array[Vector2i] = rotate_cells(def["cells"], rot)
	var out: Array[Vector2i] = []
	for offset in rotated:
		out.append(origin + offset)
	return out


func can_place(module_id: String, origin: Vector2i, rot: int, require_adjacent_to_existing: bool = true) -> bool:
	var cells: Array[Vector2i] = get_world_cells(module_id, origin, rot)
	if cells.is_empty():
		return false
	var touches_existing: bool = false
	for c in cells:
		if not is_cell_unlocked(c):
			return false
		if occupancy.has(c):
			return false
		if require_adjacent_to_existing:
			for d in ORTHO_DIRS:
				if occupancy.has(c + d):
					touches_existing = true
					break
	if require_adjacent_to_existing and not modules.is_empty() and module_id != "core":
		return touches_existing
	return true


func place_module(module_id: String, origin: Vector2i, rot: int, require_adjacent_to_existing: bool = true) -> int:
	if not can_place(module_id, origin, rot, require_adjacent_to_existing):
		return -1
	var def: Dictionary = GameData.get_module(module_id)
	var mod_stats: Dictionary = def["stats"]
	var max_hp: float = float(mod_stats.get("hp", 30.0))
	var cells: Array[Vector2i] = get_world_cells(module_id, origin, rot)
	var uid: int = next_uid
	next_uid += 1
	var mod_data: Dictionary = {
		"uid": uid,
		"module_id": module_id,
		"origin": origin,
		"rotation": posmod(rot, 4),
		"cells": cells,
		"hp": max_hp,
		"max_hp": max_hp,
	}
	modules[uid] = mod_data
	for c in cells:
		occupancy[c] = uid
	recompute_stats()
	return uid


func get_core_uid() -> int:
	for uid in modules:
		if modules[uid]["module_id"] == "core":
			return int(uid)
	return -1


func _get_adjacent_uids(uid: int) -> Array[int]:
	var seen: Dictionary = {}
	var out: Array[int] = []
	if not modules.has(uid):
		return out
	var cells: Array = modules[uid]["cells"]
	for c in cells:
		for d in ORTHO_DIRS:
			var n: Vector2i = c + d
			if occupancy.has(n):
				var other_uid: int = int(occupancy[n])
				if other_uid != uid and not seen.has(other_uid):
					seen[other_uid] = true
					out.append(other_uid)
	return out


func _bfs_connected_uids(excluded_uid: int = -1) -> Dictionary:
	var visited: Dictionary = {}
	var core_uid: int = get_core_uid()
	if core_uid == -1 or core_uid == excluded_uid:
		return visited
	var queue: Array[int] = [core_uid]
	visited[core_uid] = true
	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		for n_uid in _get_adjacent_uids(cur):
			if n_uid == excluded_uid or visited.has(n_uid):
				continue
			visited[n_uid] = true
			queue.append(n_uid)
	return visited


func hangar_remove_module(uid: int) -> Dictionary:
	if not modules.has(uid):
		return {"ok": false, "reason": "not_found", "disconnected": [], "removed": null}
	if modules[uid]["module_id"] == "core":
		return {"ok": false, "reason": "core", "disconnected": [], "removed": null}
	var connected: Dictionary = _bfs_connected_uids(uid)
	var disconnected: Array[int] = []
	for other_uid in modules:
		var oid: int = int(other_uid)
		if oid != uid and not connected.has(oid):
			disconnected.append(oid)
	if not disconnected.is_empty():
		return {"ok": false, "reason": "disconnected", "disconnected": disconnected, "removed": null}
	var removed: Dictionary = modules[uid].duplicate(true)
	for c in modules[uid]["cells"]:
		occupancy.erase(c)
	modules.erase(uid)
	recompute_stats()
	return {"ok": true, "reason": "", "disconnected": [], "removed": removed}


func combat_detach_module(uid: int) -> Array[Dictionary]:
	var detached: Array[Dictionary] = []
	if not modules.has(uid):
		return detached
	if modules[uid]["module_id"] == "core":
		return detached
	var connected: Dictionary = _bfs_connected_uids(uid)
	var to_remove: Array[int] = [uid]
	for other_uid in modules:
		var oid: int = int(other_uid)
		if oid != uid and not connected.has(oid):
			to_remove.append(oid)
	for rem_uid in to_remove:
		if modules.has(rem_uid):
			var mod_copy: Dictionary = modules[rem_uid].duplicate(true)
			for c in modules[rem_uid]["cells"]:
				occupancy.erase(c)
			modules.erase(rem_uid)
			detached.append(mod_copy)
	recompute_stats()
	return detached


func find_first_valid_slot(module_id: String) -> Dictionary:
	var candidates: Array[Vector2i] = []
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			candidates.append(Vector2i(x, y))
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = (a.x - CORE_POS.x) * (a.x - CORE_POS.x) + (a.y - CORE_POS.y) * (a.y - CORE_POS.y)
		var db: int = (b.x - CORE_POS.x) * (b.x - CORE_POS.x) + (b.y - CORE_POS.y) * (b.y - CORE_POS.y)
		if da != db:
			return da < db
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	var rot_order: Array[int] = [0, 1, 3, 2]
	for origin in candidates:
		for rot in rot_order:
			if can_place(module_id, origin, rot, true):
				return {"ok": true, "origin": origin, "rotation": rot}
	return {"ok": false}


func clone_snapshot() -> ShipGrid:
	var copy := ShipGrid.new()
	copy.restore_from(self)
	return copy


func restore_from(other: ShipGrid) -> void:
	unlocked_mask.clear()
	for x in range(GRID_SIZE):
		var col: Array[bool] = []
		for y in range(GRID_SIZE):
			col.append(bool(other.unlocked_mask[x][y]))
		unlocked_mask.append(col)
	modules.clear()
	occupancy.clear()
	next_uid = other.next_uid
	for uid in other.modules:
		var src: Dictionary = other.modules[uid]
		var cells_copy: Array[Vector2i] = []
		for c in src["cells"]:
			cells_copy.append(c)
		var dst: Dictionary = {
			"uid": int(src["uid"]),
			"module_id": String(src["module_id"]),
			"origin": Vector2i(src["origin"]),
			"rotation": int(src["rotation"]),
			"cells": cells_copy,
			"hp": float(src["hp"]),
			"max_hp": float(src["max_hp"]),
		}
		modules[int(uid)] = dst
		for c in cells_copy:
			occupancy[c] = int(uid)
	recompute_stats()


func recompute_stats() -> Dictionary:
	var total_mass: float = 0.0
	var total_hp: float = 0.0
	var total_max_hp: float = 0.0
	var base_thrust: float = 0.0
	var firing_thrust_bonus: float = 0.0
	var turn_rate: float = 0.0
	var energy_max: float = 0.0
	var energy_regen: float = 0.0
	var total_dps: float = 0.0
	var tractor_count: int = 0

	var combo_overcharge_count: int = 0
	var combo_heat_engine_count: int = 0
	var combo_resonance_count: int = 0
	active_combo_links.clear()

	var weapon_uids: Array[int] = []
	var engine_uids: Array[int] = []
	var capacitor_uids: Array[int] = []

	for uid_key in modules:
		var uid: int = int(uid_key)
		var mod: Dictionary = modules[uid]
		var def: Dictionary = GameData.get_module(mod["module_id"])
		var ms: Dictionary = def["stats"]
		var cat: String = def["category"]
		total_mass += float(ms.get("mass", 0.0))
		total_hp += float(mod["hp"])
		total_max_hp += float(mod["max_hp"])
		base_thrust += float(ms.get("thrust", 0.0))
		turn_rate += float(ms.get("turn", 0.0))
		energy_max += float(ms.get("energy_max", 0.0))
		energy_regen += float(ms.get("energy_regen", 0.0))
		if mod["module_id"] == "tractor":
			tractor_count += 1
		if cat == "WEAPON":
			weapon_uids.append(uid)
		elif cat == "ENGINE":
			engine_uids.append(uid)
		elif cat == "CAPACITOR":
			capacitor_uids.append(uid)

	var weapon_dmg_mult: Dictionary = {}
	var weapon_cd_mult: Dictionary = {}
	var weapon_speed_mult: Dictionary = {}
	var weapon_overcharge_stacks: Dictionary = {}
	var weapon_resonance_applied: Dictionary = {}

	for w_uid in weapon_uids:
		var dmg_m: float = 1.0
		var cd_m: float = 1.0
		var adj_reactors: int = 0
		for n_uid in _get_adjacent_uids(w_uid):
			var n_def: Dictionary = GameData.get_module(modules[n_uid]["module_id"])
			if n_def["category"] == "REACTOR":
				adj_reactors += 1
				dmg_m += 0.25
				cd_m *= 0.90
				active_combo_links.append({
					"type": "overcharge",
					"from_uid": n_uid,
					"to_uid": w_uid,
					"from_origin": modules[n_uid]["origin"],
					"to_origin": modules[w_uid]["origin"],
					"boosted": true,
				})
		if adj_reactors > 0:
			combo_overcharge_count += adj_reactors
		weapon_dmg_mult[w_uid] = dmg_m
		weapon_cd_mult[w_uid] = cd_m
		weapon_speed_mult[w_uid] = 1.0
		weapon_overcharge_stacks[w_uid] = adj_reactors

	for e_uid in engine_uids:
		var e_def: Dictionary = GameData.get_module(modules[e_uid]["module_id"])
		var e_thrust: float = float(e_def["stats"].get("thrust", 0.0))
		var linked_conduits: Array[int] = []
		var conduit_touches_weapon: bool = false
		for n_uid in _get_adjacent_uids(e_uid):
			var n_def: Dictionary = GameData.get_module(modules[n_uid]["module_id"])
			if n_def["category"] == "CONDUIT":
				linked_conduits.append(n_uid)
				for c_adj in _get_adjacent_uids(n_uid):
					var c_def: Dictionary = GameData.get_module(modules[c_adj]["module_id"])
					if c_def["category"] == "WEAPON":
						conduit_touches_weapon = true
						break
		if not linked_conduits.is_empty():
			combo_heat_engine_count += 1
			var heat_bonus: float = 0.60 if conduit_touches_weapon else 0.35
			firing_thrust_bonus += e_thrust * heat_bonus
			for c_uid in linked_conduits:
				active_combo_links.append({
					"type": "heat_boost",
					"from_uid": c_uid,
					"to_uid": e_uid,
					"from_origin": modules[c_uid]["origin"],
					"to_origin": modules[e_uid]["origin"],
					"boosted": conduit_touches_weapon,
				})

	for cap_uid in capacitor_uids:
		var linked_weapons: Array[int] = []
		for n_uid in _get_adjacent_uids(cap_uid):
			var n_def: Dictionary = GameData.get_module(modules[n_uid]["module_id"])
			if n_def["category"] == "WEAPON":
				linked_weapons.append(n_uid)
		if linked_weapons.size() >= 2:
			combo_resonance_count += 1
			for w_uid in linked_weapons:
				active_combo_links.append({
					"type": "resonance",
					"from_uid": cap_uid,
					"to_uid": w_uid,
					"from_origin": modules[cap_uid]["origin"],
					"to_origin": modules[w_uid]["origin"],
					"boosted": true,
				})
				if not weapon_resonance_applied.has(w_uid):
					weapon_resonance_applied[w_uid] = true
					weapon_cd_mult[w_uid] = float(weapon_cd_mult[w_uid]) * 0.80
					weapon_speed_mult[w_uid] = float(weapon_speed_mult[w_uid]) + 0.15

	var weapon_configs: Array[Dictionary] = []
	for w_uid in weapon_uids:
		var mod: Dictionary = modules[w_uid]
		var w_stats: Dictionary = GameData.get_module(mod["module_id"])["stats"]
		var dmg_m: float = float(weapon_dmg_mult[w_uid])
		var cd_m: float = float(weapon_cd_mult[w_uid])
		var spd_m: float = float(weapon_speed_mult[w_uid])
		var eff_dmg: float = float(w_stats["dmg"]) * dmg_m
		var eff_cd: float = float(w_stats["cooldown"]) * cd_m
		var eff_spd: float = float(w_stats["proj_speed"]) * spd_m
		total_dps += eff_dmg / maxf(eff_cd, 0.05)
		weapon_configs.append({
			"uid": w_uid,
			"module_id": mod["module_id"],
			"origin": mod["origin"],
			"rotation": mod["rotation"],
			"dmg": eff_dmg,
			"cooldown": eff_cd,
			"proj_speed": eff_spd,
			"energy_cost": float(w_stats.get("energy_cost", 0.0)),
			"damage_mult": dmg_m,
			"cooldown_mult": cd_m,
			"speed_mult": spd_m,
			"overcharge_stacks": int(weapon_overcharge_stacks.get(w_uid, 0)),
			"resonance_active": weapon_resonance_applied.has(w_uid),
		})

	stats = {
		"total_mass": total_mass,
		"total_hp": total_hp,
		"total_max_hp": total_max_hp,
		"base_thrust": base_thrust,
		"firing_thrust_bonus": firing_thrust_bonus,
		"turn_rate": turn_rate,
		"energy_max": energy_max,
		"energy_regen": energy_regen,
		"total_dps": total_dps,
		"tractor_count": tractor_count,
		"tractor_range": 12.0 + 6.0 * float(tractor_count),
		"combo_overcharge_count": combo_overcharge_count,
		"combo_heat_engine_count": combo_heat_engine_count,
		"combo_resonance_count": combo_resonance_count,
		"weapon_configs": weapon_configs,
	}
	return stats


func get_active_combo_links() -> Array[Dictionary]:
	return active_combo_links.duplicate(true)
