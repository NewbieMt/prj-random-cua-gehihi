class_name GameData
extends RefCounted

const GRID_SIZE: int = 7
const CORE_POS: Vector2i = Vector2i(3, 3)
const CELL_SIZE: float = 1.0
const BLACK_HOLE_MODEL_PATH: String = "res://assets/models/black_hole.glb"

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
}

const BUYABLE_MODULE_IDS: Array[String] = [
	"cannon",
	"laser",
	"reactor",
	"engine",
	"heat_conduit",
	"capacitor",
	"armor",
	"tractor",
]

const SECTORS: Array[Dictionary] = [
	{
		"id": "SEC-01",
		"tier": 1,
		"waves": 2,
		"anomaly_count": 1,
		"boss_preset": "cruiser",
		"reward_credits": 80,
		"reward_modules": ["armor", "cannon"],
		"map_pos": Vector2(0.18, 0.72),
	},
	{
		"id": "SEC-02",
		"tier": 2,
		"waves": 2,
		"anomaly_count": 1,
		"boss_preset": "cruiser",
		"reward_credits": 110,
		"reward_modules": ["engine", "heat_conduit"],
		"map_pos": Vector2(0.32, 0.34),
	},
	{
		"id": "SEC-03",
		"tier": 3,
		"waves": 2,
		"anomaly_count": 2,
		"boss_preset": "boss_carrier",
		"reward_credits": 150,
		"reward_modules": ["reactor", "laser"],
		"map_pos": Vector2(0.47, 0.66),
	},
	{
		"id": "SEC-04",
		"tier": 4,
		"waves": 3,
		"anomaly_count": 2,
		"boss_preset": "boss_carrier",
		"reward_credits": 190,
		"reward_modules": ["capacitor", "tractor"],
		"map_pos": Vector2(0.60, 0.28),
	},
	{
		"id": "SEC-05",
		"tier": 5,
		"waves": 3,
		"anomaly_count": 2,
		"boss_preset": "boss_carrier",
		"reward_credits": 240,
		"reward_modules": ["reactor", "laser"],
		"map_pos": Vector2(0.73, 0.62),
	},
	{
		"id": "SEC-06",
		"tier": 6,
		"waves": 3,
		"anomaly_count": 3,
		"boss_preset": "boss_dreadnought",
		"reward_credits": 350,
		"reward_modules": ["capacitor", "reactor", "laser"],
		"map_pos": Vector2(0.84, 0.36),
	},
]


static func get_module(module_id: String) -> Dictionary:
	return MODULES.get(module_id, {})


static func get_sector(sector_id: String) -> Dictionary:
	for s in SECTORS:
		if s.get("id", "") == sector_id:
			return s
	return {}


static func create_player_starter_grid() -> ShipGrid:
	var g := ShipGrid.new()
	g.place_module("core", CORE_POS, 0, false)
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
		_:
			g.place_module("core", CORE_POS, 0, false)
			g.place_module("cannon", Vector2i(3, 2), 0, true)
			g.place_module("engine", Vector2i(3, 4), 0, true)
	g.recompute_stats()
	return g
