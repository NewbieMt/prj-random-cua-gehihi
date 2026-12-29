class_name GameData
extends RefCounted

const GRID_SIZE: int = 7
const CORE_POS: Vector2i = Vector2i(3, 3)
const CELL_SIZE: float = 1.0
const BLACK_HOLE_MODEL_PATH: String = "res://assets/models/black_hole.glb"
const PULSAR_MODEL_PATH: String = "res://assets/models/pulsar_core.glb"
const TIME_VORTEX_MODEL_PATH: String = "res://assets/models/time_vortex.glb"
const WORMHOLE_MODEL_PATH: String = "res://assets/models/wormhole_ring.glb"

static func _make_inner_5x5_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(1, 6):
		for y in range(1, 6):
			cells.append(Vector2i(x, y))
	return cells


static func _make_cells_with_extras(extras: Array[Vector2i]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = _make_inner_5x5_cells()
	for c in extras:
		if not cells.has(c):
			cells.append(c)
	return cells


static func _make_full_7x7_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(GRID_SIZE):
		for y in range(GRID_SIZE):
			cells.append(Vector2i(x, y))
	return cells


static var HULLS: Dictionary = {
	"viper": {
		"id": "viper",
		"label": "VIPER",
		"cost": 0,
		"model": "res://assets/models/mod_core.glb",
		"core_hp": 160.0,
		"energy_max": 40.0,
		"energy_regen": 10.0,
		"thrust": 14.0,
		"turn": 3.2,
		"shield_bonus": 0.0,
		"unlocked_cells": _make_inner_5x5_cells(),
	},
	"bastion": {
		"id": "bastion",
		"label": "BASTION",
		"cost": 150,
		"model": "res://assets/models/hull_bastion.glb",
		"core_hp": 210.0,
		"energy_max": 50.0,
		"energy_regen": 11.0,
		"thrust": 13.0,
		"turn": 2.6,
		"shield_bonus": 25.0,
		"unlocked_cells": _make_cells_with_extras([
			Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(0, 3), Vector2i(6, 3),
		]),
	},
	"spectre": {
		"id": "spectre",
		"label": "SPECTRE",
		"cost": 180,
		"model": "res://assets/models/hull_spectre.glb",
		"core_hp": 150.0,
		"energy_max": 55.0,
		"energy_regen": 13.0,
		"thrust": 20.0,
		"turn": 4.0,
		"shield_bonus": 10.0,
		"unlocked_cells": _make_cells_with_extras([
			Vector2i(0, 2), Vector2i(0, 3), Vector2i(0, 4),
			Vector2i(6, 2), Vector2i(6, 3), Vector2i(6, 4),
		]),
	},
	"titan": {
		"id": "titan",
		"label": "TITAN",
		"cost": 280,
		"model": "res://assets/models/hull_titan.glb",
		"core_hp": 260.0,
		"energy_max": 75.0,
		"energy_regen": 15.0,
		"thrust": 16.0,
		"turn": 2.3,
		"shield_bonus": 40.0,
		"unlocked_cells": _make_full_7x7_cells(),
	},
}

const HULL_ORDER: Array[String] = ["viper", "bastion", "spectre", "titan"]

const MODULES: Dictionary = {
	"core": {
		"id": "core",
		"label": "CORE",
		"category": "CORE",
		"cells": [Vector2i(0, 0)],
		"cost": 0,
		"color": Color(0.20, 0.88, 1.00),
		"model_path": "res://assets/models/mod_core.glb",
		"stats": {
			"hp": 160.0,
			"mass": 12.0,
			"energy_max": 40.0,
			"energy_regen": 10.0,
			"thrust": 14.0,
			"turn": 3.2,
		},
	},
	"cannon": {
		"id": "cannon",
		"label": "CANNON",
		"category": "WEAPON",
		"cells": [Vector2i(0, 0), Vector2i(0, -1)],
		"cost": 35,
		"color": Color(1.00, 0.62, 0.22),
		"model_path": "res://assets/models/mod_cannon.glb",
		"stats": {
			"hp": 55.0,
			"mass": 6.0,
			"dmg": 18.0,
			"cooldown": 0.45,
			"proj_speed": 48.0,
			"energy_cost": 2.5,
		},
	},
	"laser": {
		"id": "laser",
		"label": "LASER",
		"category": "WEAPON",
		"cells": [Vector2i(0, 0), Vector2i(0, -1)],
		"cost": 55,
		"color": Color(1.00, 0.30, 0.45),
		"model_path": "res://assets/models/mod_laser.glb",
		"stats": {
			"hp": 30.0,
			"mass": 5.0,
			"dmg": 26.0,
			"cooldown": 0.70,
			"proj_speed": 56.0,
			"energy_cost": 7.0,
		},
	},
	"reactor": {
		"id": "reactor",
		"label": "REACTOR",
		"category": "REACTOR",
		"cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
		"cost": 65,
		"color": Color(1.00, 0.85, 0.25),
		"model_path": "res://assets/models/mod_reactor.glb",
		"stats": {
			"hp": 50.0,
			"mass": 10.0,
			"energy_max": 50.0,
			"energy_regen": 14.0,
		},
	},
	"engine": {
		"id": "engine",
		"label": "ENGINE",
		"category": "ENGINE",
		"cells": [Vector2i(0, 0), Vector2i(0, 1)],
		"cost": 40,
		"color": Color(0.28, 0.65, 1.00),
		"model_path": "res://assets/models/mod_engine.glb",
		"stats": {
			"hp": 35.0,
			"mass": 6.0,
			"thrust": 24.0,
			"turn": 1.1,
		},
	},
	"heat_conduit": {
		"id": "heat_conduit",
		"label": "CONDUIT",
		"category": "CONDUIT",
		"cells": [Vector2i(0, 0), Vector2i(1, 0)],
		"cost": 35,
		"color": Color(0.95, 0.45, 0.20),
		"model_path": "res://assets/models/mod_heat_conduit.glb",
		"stats": {
			"hp": 30.0,
			"mass": 4.0,
			"cooling": 0.20,
		},
	},
	"capacitor": {
		"id": "capacitor",
		"label": "CAPACITOR",
		"category": "CAPACITOR",
		"cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],
		"cost": 50,
		"color": Color(0.72, 0.38, 1.00),
		"model_path": "res://assets/models/mod_capacitor.glb",
		"stats": {
			"hp": 35.0,
			"mass": 5.0,
			"energy_max": 25.0,
		},
	},
	"armor": {
		"id": "armor",
		"label": "ARMOR",
		"category": "ARMOR",
		"cells": [Vector2i(0, 0)],
		"cost": 20,
		"color": Color(0.62, 0.68, 0.74),
		"model_path": "res://assets/models/mod_armor.glb",
		"stats": {
			"hp": 95.0,
			"mass": 7.0,
		},
	},
	"tractor": {
		"id": "tractor",
		"label": "TRACTOR",
		"category": "UTILITY",
		"cells": [Vector2i(0, 0), Vector2i(1, 0)],
		"cost": 45,
		"color": Color(0.25, 0.95, 0.75),
		"model_path": "res://assets/models/mod_tractor.glb",
		"stats": {
			"hp": 35.0,
			"mass": 5.0,
			"tractor_range_bonus": 6.0,
			"tractor_force": 38.0,
		},
	},
	"plasma_mortar": {
		"id": "plasma_mortar",
		"label": "PLASMA",
		"category": "WEAPON",
		"cells": [Vector2i(0, 0), Vector2i(0, -1)],
		"cost": 75,
		"color": Color(0.35, 1.00, 0.55),
		"model_path": "res://assets/models/mod_plasma.glb",
		"stats": {
			"hp": 45.0,
			"mass": 8.0,
			"dmg": 34.0,
			"cooldown": 1.05,
			"proj_speed": 30.0,
			"energy_cost": 6.0,
			"splash_radius": 4.2,
			"pierce_count": 1,
		},
	},
	"railgun": {
		"id": "railgun",
		"label": "RAILGUN",
		"category": "WEAPON",
		"cells": [Vector2i(0, 0), Vector2i(0, -1), Vector2i(0, -2)],
		"cost": 95,
		"color": Color(0.35, 0.85, 1.00),
		"model_path": "res://assets/models/mod_railgun.glb",
		"stats": {
			"hp": 50.0,
			"mass": 10.0,
			"dmg": 44.0,
			"cooldown": 1.35,
			"proj_speed": 88.0,
			"energy_cost": 9.0,
			"splash_radius": 0.0,
			"pierce_count": 2,
		},
	},
	"shield_gen": {
		"id": "shield_gen",
		"label": "SHIELD",
		"category": "SHIELD",
		"cells": [Vector2i(0, 0), Vector2i(1, 0)],
		"cost": 70,
		"color": Color(0.25, 0.72, 1.00),
		"model_path": "res://assets/models/mod_shield.glb",
		"stats": {
			"hp": 45.0,
			"mass": 7.0,
			"shield_max": 80.0,
			"shield_regen": 8.0,
		},
	},
	"flux_coil": {
		"id": "flux_coil",
		"label": "FLUX",
		"category": "CONDUIT",
		"cells": [Vector2i(0, 0)],
		"cost": 55,
		"color": Color(0.85, 0.35, 1.00),
		"model_path": "res://assets/models/mod_flux_coil.glb",
		"stats": {
			"hp": 35.0,
			"mass": 4.0,
			"cooling": 0.15,
		},
	},
}

const BUYABLE_MODULE_IDS: Array[String] = [
	"cannon",
	"laser",
	"plasma_mortar",
	"railgun",
	"reactor",
	"engine",
	"heat_conduit",
	"flux_coil",
	"capacitor",
	"shield_gen",
	"armor",
	"tractor",
]

const SECTORS: Array[Dictionary] = [
	{
		"id": "SEC-01",
		"tier": 1,
		"waves": 2,
		"anomaly_count": 1,
		"anomaly_type": "black_hole",
		"boss_preset": "cruiser",
		"reward_credits": 80,
		"reward_modules": ["armor", "cannon"],
		"map_pos": Vector2(0.13, 0.78),
	},
	{
		"id": "SEC-02",
		"tier": 1,
		"waves": 2,
		"anomaly_count": 1,
		"anomaly_type": "time_vortex",
		"boss_preset": "cruiser",
		"reward_credits": 110,
		"reward_modules": ["engine", "heat_conduit"],
		"map_pos": Vector2(0.15, 0.48),
	},
	{
		"id": "SEC-03",
		"tier": 1,
		"waves": 2,
		"anomaly_count": 1,
		"anomaly_type": "pulsar",
		"boss_preset": "boss_carrier",
		"reward_credits": 140,
		"reward_modules": ["reactor", "laser"],
		"map_pos": Vector2(0.13, 0.18),
	},
	{
		"id": "SEC-04",
		"tier": 1,
		"waves": 2,
		"anomaly_count": 2,
		"anomaly_type": "wormhole_pair",
		"boss_preset": "boss_carrier",
		"reward_credits": 170,
		"reward_modules": ["capacitor", "tractor"],
		"map_pos": Vector2(0.37, 0.24),
	},
	{
		"id": "SEC-05",
		"tier": 2,
		"waves": 3,
		"anomaly_count": 2,
		"anomaly_type": "binary_black_hole",
		"boss_preset": "boss_carrier",
		"reward_credits": 200,
		"reward_modules": ["shield_gen", "flux_coil"],
		"map_pos": Vector2(0.39, 0.54),
	},
	{
		"id": "SEC-06",
		"tier": 2,
		"waves": 3,
		"anomaly_count": 2,
		"anomaly_type": "pulsar",
		"boss_preset": "boss_dreadnought",
		"reward_credits": 230,
		"reward_modules": ["plasma_mortar", "reactor"],
		"map_pos": Vector2(0.37, 0.82),
	},
	{
		"id": "SEC-07",
		"tier": 2,
		"waves": 3,
		"anomaly_count": 2,
		"anomaly_type": "time_vortex",
		"boss_preset": "boss_singularity",
		"reward_credits": 260,
		"reward_modules": ["railgun", "flux_coil"],
		"map_pos": Vector2(0.61, 0.76),
	},
	{
		"id": "SEC-08",
		"tier": 2,
		"waves": 3,
		"anomaly_count": 2,
		"anomaly_type": "wormhole_pair",
		"boss_preset": "boss_singularity",
		"reward_credits": 290,
		"reward_modules": ["shield_gen", "plasma_mortar"],
		"map_pos": Vector2(0.63, 0.44),
	},
	{
		"id": "SEC-09",
		"tier": 3,
		"waves": 3,
		"anomaly_count": 2,
		"anomaly_type": "binary_black_hole",
		"boss_preset": "boss_singularity",
		"reward_credits": 330,
		"reward_modules": ["railgun", "capacitor"],
		"map_pos": Vector2(0.61, 0.16),
	},
	{
		"id": "SEC-10",
		"tier": 3,
		"waves": 3,
		"anomaly_count": 2,
		"anomaly_type": "pulsar",
		"boss_preset": "boss_leviathan",
		"reward_credits": 370,
		"reward_modules": ["shield_gen", "railgun"],
		"map_pos": Vector2(0.85, 0.22),
	},
	{
		"id": "SEC-11",
		"tier": 3,
		"waves": 3,
		"anomaly_count": 2,
		"anomaly_type": "wormhole_pair",
		"boss_preset": "boss_leviathan",
		"reward_credits": 410,
		"reward_modules": ["plasma_mortar", "reactor", "flux_coil"],
		"map_pos": Vector2(0.87, 0.52),
	},
	{
		"id": "SEC-12",
		"tier": 3,
		"waves": 4,
		"anomaly_count": 3,
		"anomaly_type": "mixed",
		"boss_preset": "boss_leviathan",
		"reward_credits": 500,
		"reward_modules": ["railgun", "shield_gen", "capacitor"],
		"map_pos": Vector2(0.85, 0.82),
	},
]


static func get_module(module_id: String) -> Dictionary:
	return MODULES.get(module_id, {})


static func get_hull(hull_id: String) -> Dictionary:
	return HULLS.get(hull_id, {})


static func get_hull_ids() -> Array[String]:
	return HULL_ORDER.duplicate()


static func get_sector(sector_id: String) -> Dictionary:
	for s in SECTORS:
		if s.get("id", "") == sector_id:
			return s
	return {}


static func create_hull_grid(hull_id: String) -> ShipGrid:
	var resolved_id: String = hull_id if HULLS.has(hull_id) else "viper"
	var hull_def: Dictionary = HULLS[resolved_id]
	var g := ShipGrid.new()
	g.apply_hull_mask(resolved_id)
	var core_uid: int = g.place_module("core", CORE_POS, 0, false)
	if core_uid > 0:
		var chp: float = float(hull_def.get("core_hp", 160.0))
		g.modules[core_uid]["hp"] = chp
		g.modules[core_uid]["max_hp"] = chp
	g.recompute_stats()
	return g


static func create_player_starter_grid() -> ShipGrid:
	var g := create_hull_grid("viper")
	var cannon_uid: int = g.place_module("cannon", Vector2i(3, 2), 0, true)
	if cannon_uid > 0:
		g.modules[cannon_uid]["hp"] = 140.0
		g.modules[cannon_uid]["max_hp"] = 140.0
	g.place_module("engine", Vector2i(3, 4), 0, true)
	g.place_module("armor", Vector2i(2, 3), 0, true)
	g.place_module("armor", Vector2i(4, 3), 0, true)
	g.recompute_stats()
	return g


static func create_enemy_grid(preset_id: String) -> ShipGrid:
	var g := ShipGrid.new()
	match preset_id:
		"scout":
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 70.0
			g.modules[c_uid]["max_hp"] = 70.0
			g.place_module("cannon", Vector2i(3, 2), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
		"fighter":
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 95.0
			g.modules[c_uid]["max_hp"] = 95.0
			g.place_module("armor", Vector2i(3, 2), 0, true)
			g.place_module("cannon", Vector2i(2, 3), 0, true)
			g.place_module("cannon", Vector2i(4, 3), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
		"cruiser":
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 120.0
			g.modules[c_uid]["max_hp"] = 120.0
			g.place_module("armor", Vector2i(3, 2), 0, true)
			g.place_module("armor", Vector2i(2, 3), 0, true)
			g.place_module("armor", Vector2i(4, 3), 0, true)
			g.place_module("cannon", Vector2i(2, 2), 0, true)
			g.place_module("cannon", Vector2i(4, 2), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
			g.place_module("heat_conduit", Vector2i(1, 4), 0, true)
		"interceptor":
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 90.0
			g.modules[c_uid]["max_hp"] = 90.0
			g.place_module("armor", Vector2i(3, 2), 0, true)
			g.place_module("laser", Vector2i(2, 3), 0, true)
			g.place_module("laser", Vector2i(4, 3), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
			g.place_module("heat_conduit", Vector2i(1, 4), 0, true)
		"sniper_frigate":
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 115.0
			g.modules[c_uid]["max_hp"] = 115.0
			g.place_module("railgun", Vector2i(2, 3), 0, true)
			g.place_module("armor", Vector2i(3, 2), 0, true)
			g.place_module("armor", Vector2i(1, 3), 0, true)
			g.place_module("reactor", Vector2i(4, 2), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
		"shield_barge":
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 125.0
			g.modules[c_uid]["max_hp"] = 125.0
			g.place_module("shield_gen", Vector2i(2, 2), 0, true)
			g.place_module("flux_coil", Vector2i(2, 3), 0, true)
			g.place_module("cannon", Vector2i(4, 3), 0, true)
			g.place_module("armor", Vector2i(3, 1), 0, true)
			g.place_module("armor", Vector2i(2, 1), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
		"bomber_wing":
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 110.0
			g.modules[c_uid]["max_hp"] = 110.0
			g.place_module("capacitor", Vector2i(2, 2), 0, true)
			g.place_module("plasma_mortar", Vector2i(1, 2), 0, true)
			g.place_module("cannon", Vector2i(4, 2), 0, true)
			g.place_module("armor", Vector2i(4, 3), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
		"boss_carrier":
			g.unlock_outer_ring()
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 180.0
			g.modules[c_uid]["max_hp"] = 180.0
			g.place_module("armor", Vector2i(3, 2), 0, true)
			g.place_module("armor", Vector2i(3, 1), 0, true)
			g.place_module("armor", Vector2i(3, 4), 0, true)
			g.place_module("reactor", Vector2i(1, 2), 0, true)
			g.place_module("reactor", Vector2i(4, 2), 0, true)
			g.place_module("laser", Vector2i(2, 1), 0, true)
			g.place_module("laser", Vector2i(4, 1), 0, true)
			g.place_module("cannon", Vector2i(1, 1), 0, true)
			g.place_module("cannon", Vector2i(5, 1), 0, true)
			g.place_module("engine", Vector2i(2, 4), 0, true)
			g.place_module("engine", Vector2i(4, 4), 0, true)
		"boss_dreadnought":
			g.unlock_outer_ring()
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 240.0
			g.modules[c_uid]["max_hp"] = 240.0
			g.place_module("armor", Vector2i(3, 2), 0, true)
			g.place_module("armor", Vector2i(3, 1), 0, true)
			g.place_module("reactor", Vector2i(1, 2), 0, true)
			g.place_module("reactor", Vector2i(4, 2), 0, true)
			g.place_module("laser", Vector2i(2, 1), 0, true)
			g.place_module("laser", Vector2i(4, 1), 0, true)
			g.place_module("cannon", Vector2i(1, 1), 0, true)
			g.place_module("cannon", Vector2i(5, 1), 0, true)
			g.place_module("cannon", Vector2i(0, 3), 0, true)
			g.place_module("cannon", Vector2i(6, 3), 0, true)
			g.place_module("capacitor", Vector2i(1, 4), 0, true)
			g.place_module("heat_conduit", Vector2i(3, 4), 0, true)
			g.place_module("engine", Vector2i(3, 5), 0, true)
			g.place_module("engine", Vector2i(4, 5), 0, true)
			g.place_module("armor", Vector2i(0, 4), 0, true)
			g.place_module("armor", Vector2i(6, 4), 0, true)
		"boss_singularity":
			g.unlock_outer_ring()
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 300.0
			g.modules[c_uid]["max_hp"] = 300.0
			g.place_module("railgun", Vector2i(3, 2), 0, true)
			g.place_module("flux_coil", Vector2i(2, 3), 0, true)
			g.place_module("flux_coil", Vector2i(4, 3), 0, true)
			g.place_module("shield_gen", Vector2i(1, 2), 0, true)
			g.place_module("shield_gen", Vector2i(4, 2), 0, true)
			g.place_module("reactor", Vector2i(1, 4), 0, true)
			g.place_module("reactor", Vector2i(4, 4), 0, true)
			g.place_module("plasma_mortar", Vector2i(1, 1), 0, true)
			g.place_module("plasma_mortar", Vector2i(5, 1), 0, true)
			g.place_module("armor", Vector2i(2, 1), 0, true)
			g.place_module("armor", Vector2i(4, 1), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
			g.place_module("engine", Vector2i(0, 4), 0, true)
			g.place_module("engine", Vector2i(6, 4), 0, true)
			g.place_module("armor", Vector2i(0, 3), 0, true)
			g.place_module("armor", Vector2i(6, 3), 0, true)
		"boss_leviathan":
			g.unlock_outer_ring()
			var c_uid: int = g.place_module("core", CORE_POS, 0, false)
			g.modules[c_uid]["hp"] = 380.0
			g.modules[c_uid]["max_hp"] = 380.0
			g.place_module("railgun", Vector2i(3, 2), 0, true)
			g.place_module("shield_gen", Vector2i(1, 2), 0, true)
			g.place_module("shield_gen", Vector2i(4, 2), 0, true)
			g.place_module("plasma_mortar", Vector2i(2, 1), 0, true)
			g.place_module("plasma_mortar", Vector2i(4, 1), 0, true)
			g.place_module("laser", Vector2i(1, 1), 0, true)
			g.place_module("laser", Vector2i(5, 1), 0, true)
			g.place_module("flux_coil", Vector2i(1, 3), 0, true)
			g.place_module("flux_coil", Vector2i(4, 3), 0, true)
			g.place_module("laser", Vector2i(2, 4), 0, true)
			g.place_module("laser", Vector2i(5, 4), 0, true)
			g.place_module("capacitor", Vector2i(3, 4), 0, true)
			g.place_module("reactor", Vector2i(0, 4), 0, true)
			g.place_module("reactor", Vector2i(5, 5), 0, true)
			g.place_module("engine", Vector2i(2, 5), 0, true)
			g.place_module("engine", Vector2i(4, 5), 0, true)
			g.place_module("armor", Vector2i(0, 2), 0, true)
			g.place_module("armor", Vector2i(0, 3), 0, true)
			g.place_module("armor", Vector2i(6, 2), 0, true)
			g.place_module("armor", Vector2i(6, 3), 0, true)
			g.place_module("armor", Vector2i(3, 6), 0, true)
		_:
			g.place_module("core", CORE_POS, 0, false)
			g.place_module("cannon", Vector2i(3, 2), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
	g.recompute_stats()
	return g


static func get_wave_enemy_presets(sector_id: String, wave_num: int) -> Array[String]:
	if sector_id == "SEC-01":
		return ["scout", "scout"] if wave_num <= 1 else ["scout", "fighter"]
	var sec: Dictionary = get_sector(sector_id)
	var tier: int = int(sec.get("tier", 1))
	if tier <= 1:
		match sector_id:
			"SEC-02":
				return ["scout", "fighter"] if wave_num <= 1 else ["fighter", "interceptor"]
			"SEC-03":
				return ["scout", "interceptor"] if wave_num <= 1 else ["fighter", "shield_barge"]
			_:
				return ["fighter", "interceptor"] if wave_num <= 1 else ["bomber_wing", "fighter"]
	elif tier == 2:
		if wave_num <= 1:
			return ["fighter", "interceptor", "scout"]
		elif wave_num == 2:
			return ["interceptor", "shield_barge", "bomber_wing"]
		else:
			return ["sniper_frigate", "cruiser", "interceptor"]
	else:
		if wave_num <= 1:
			return ["interceptor", "shield_barge", "bomber_wing"]
		elif wave_num == 2:
			return ["sniper_frigate", "cruiser", "shield_barge"]
		else:
			return ["sniper_frigate", "bomber_wing", "cruiser", "interceptor"]
