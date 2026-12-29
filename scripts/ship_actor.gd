class_name ShipActor
extends Node3D

signal fired_projectile(shooter: ShipActor, weapon_cfg: Dictionary, spawn_pos: Vector3, dir: Vector3)
signal module_destroyed(ship: ShipActor, detached_modules: Array[Dictionary], world_pos: Vector3)
signal ship_destroyed(ship: ShipActor, drop_module_id: String)
signal module_hot_attached(ship: ShipActor, module_id: String, origin: Vector2i, rotation: int)
signal boss_phase_changed(ship: ShipActor, new_phase: int)

const TRACTOR_CONE_HALF_ANGLE_DEG: float = 38.0
const FIRING_HEAT_DURATION: float = 0.60
const LINEAR_DRAG_RATE: float = 0.45
const THRUST_ACCEL_SCALE: float = 22.0
const SHIELD_REGEN_DELAY: float = 1.5

var is_player: bool = false
var is_boss: bool = false
var preset_id: String = ""
var grid: ShipGrid = null
var visual_root: Node3D = null

var vel: Vector3 = Vector3.ZERO
var energy: float = 40.0
var shield_hp: float = 0.0
var shield_max: float = 0.0
var shield_regen_delay_timer: float = 0.0
var firing_heat_timer: float = 0.0
var weapon_cooldowns: Dictionary = {}
var destroyed: bool = false
var last_dilation: float = 1.0
var wormhole_cooldown: float = 0.0
var boss_phase: int = 1

var tractor_active: bool = false
var is_touch_mode: bool = false

var _ctrl_move: Vector2 = Vector2.ZERO
var _ctrl_aim_world: Vector3 = Vector3.ZERO
var _ctrl_has_aim_world: bool = false
var _ctrl_fire_held: bool = false
var _ctrl_tractor_held: bool = false

var ai_strafe_dir: float = 1.0
var ai_strafe_timer: float = 0.0

var _tractor_mesh_instance: MeshInstance3D = null
var _tractor_imm_mesh: ImmediateMesh = null
var _tractor_mat: StandardMaterial3D = null

var _attach_glow_mesh: MeshInstance3D = null
var _shield_bubble_mesh: MeshInstance3D = null
var _attach_flash_timer: float = 0.0
var _hit_flash_timer: float = 0.0


func setup(
	p_grid: ShipGrid,
	p_is_player: bool,
	p_pos: Vector3 = Vector3.ZERO,
	p_is_boss: bool = false,
	p_preset_id: String = ""
) -> void:
	grid = p_grid
	is_player = p_is_player
	is_boss = p_is_boss
	preset_id = p_preset_id
	position = Vector3(p_pos.x, 0.0, p_pos.z)
	rotation = Vector3.ZERO
	vel = Vector3.ZERO
	destroyed = false
	firing_heat_timer = 0.0
	shield_regen_delay_timer = 0.0
	wormhole_cooldown = 0.0
	boss_phase = 1
	tractor_active = false
	_attach_flash_timer = 0.0
	_hit_flash_timer = 0.0
	ai_strafe_dir = 1.0 if (randf() >= 0.5) else -1.0
	ai_strafe_timer = randf_range(1.5, 3.5)

	if grid != null:
		grid.recompute_stats()
		energy = float(grid.stats.get("energy_max", 40.0))
		shield_max = maxf(0.0, float(grid.stats.get("shield_max", 0.0)))
		shield_hp = shield_max
	else:
		shield_max = 0.0
		shield_hp = 0.0
	name = "PlayerShip" if is_player else ("BossShip" if is_boss else "EnemyShip")
	rebuild_visual()
	_ensure_fx_nodes()


func _ensure_fx_nodes() -> void:
	if is_player and _tractor_mesh_instance == null:
		_tractor_imm_mesh = ImmediateMesh.new()
		_tractor_mat = StandardMaterial3D.new()
		_tractor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tractor_mat.albedo_color = Color(0.18, 0.92, 1.0, 0.28)
		_tractor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tractor_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_tractor_mesh_instance = MeshInstance3D.new()
		_tractor_mesh_instance.name = "TractorBeamVisual"
		_tractor_mesh_instance.mesh = _tractor_imm_mesh
		_tractor_mesh_instance.material_override = _tractor_mat
		_tractor_mesh_instance.visible = false
		add_child(_tractor_mesh_instance)

	if _attach_glow_mesh == null:
		_attach_glow_mesh = MeshInstance3D.new()
		_attach_glow_mesh.name = "AttachGlow"
		var torus := TorusMesh.new()
		torus.inner_radius = 1.6
		torus.outer_radius = 2.05
		_attach_glow_mesh.mesh = torus
		_attach_glow_mesh.position = Vector3(0.0, 0.15, 0.0)
		var g_mat := StandardMaterial3D.new()
		g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		g_mat.albedo_color = Color(0.25, 1.0, 0.55, 0.75)
		g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_attach_glow_mesh.material_override = g_mat
		_attach_glow_mesh.visible = false
		add_child(_attach_glow_mesh)

	if _shield_bubble_mesh == null:
		_shield_bubble_mesh = MeshInstance3D.new()
		_shield_bubble_mesh.name = "ShieldBubble"
		var sph := SphereMesh.new()
		sph.radius = 2.6
		sph.height = 5.2
		sph.radial_segments = 20
		sph.rings = 10
		_shield_bubble_mesh.mesh = sph
		_shield_bubble_mesh.scale = Vector3(1.0, 0.55, 1.0)
		var s_mat := StandardMaterial3D.new()
		s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s_mat.albedo_color = Color(0.20, 0.85, 1.0, 0.22)
		s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		s_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shield_bubble_mesh.material_override = s_mat
		_shield_bubble_mesh.visible = shield_hp > 0.0
		add_child(_shield_bubble_mesh)


func rebuild_visual() -> void:
	if visual_root != null:
		if visual_root.get_parent() == self:
			remove_child(visual_root)
		visual_root.queue_free()
		visual_root = null
	if grid == null:
		return
	grid.recompute_stats()
	shield_max = maxf(0.0, float(grid.stats.get("shield_max", 0.0)))
	shield_hp = clampf(shield_hp, 0.0, shield_max)
	visual_root = ShipMeshBuilder.build_ship_visual(grid, is_player)
	add_child(visual_root)
	_sync_shield_visual()

	var valid_weapons: Dictionary = {}
	for w in grid.stats.get("weapon_configs", []):
		var w_uid: int = int(w["uid"])
		valid_weapons[w_uid] = true
		if not weapon_cooldowns.has(w_uid):
			weapon_cooldowns[w_uid] = 0.0
	for existing_uid in weapon_cooldowns.keys():
		if not valid_weapons.has(existing_uid):
			weapon_cooldowns.erase(existing_uid)


func set_control_input(
	move_vec: Vector2,
	aim_world: Vector3,
	has_aim_world: bool,
	fire_held: bool,
	tractor_held: bool,
	touch_mode: bool
) -> void:
	_ctrl_move = move_vec
	_ctrl_aim_world = Vector3(aim_world.x, 0.0, aim_world.z)
	_ctrl_has_aim_world = has_aim_world
	_ctrl_fire_held = fire_held
	_ctrl_tractor_held = tractor_held
	is_touch_mode = touch_mode
	tractor_active = tractor_held and not destroyed


func get_forward_dir() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)).normalized()


func get_core_hp() -> float:
	if grid == null:
		return 0.0
	var core_uid: int = grid.get_core_uid()
	if core_uid == -1 or not grid.modules.has(core_uid):
		return 0.0
	return maxf(0.0, float(grid.modules[core_uid]["hp"]))


func get_core_max_hp() -> float:
	if grid == null:
		return 1.0
	var core_uid: int = grid.get_core_uid()
	if core_uid == -1 or not grid.modules.has(core_uid):
		return 1.0
	return maxf(1.0, float(grid.modules[core_uid]["max_hp"]))


func get_total_hp() -> float:
	if grid == null:
		return 0.0
	return maxf(0.0, float(grid.stats.get("total_hp", 0.0)))


func get_total_max_hp() -> float:
	if grid == null:
		return 1.0
	return maxf(1.0, float(grid.stats.get("total_max_hp", 1.0)))


func get_shield_hp() -> float:
	return maxf(0.0, shield_hp)


func get_shield_max() -> float:
	return maxf(0.0, shield_max)


func _sync_shield_visual() -> void:
	if _shield_bubble_mesh != null:
		_shield_bubble_mesh.visible = (not destroyed and shield_hp > 0.0)


func restore_energy(amount: float) -> void:
	if destroyed or grid == null or amount <= 0.0:
		return
	var e_max: float = float(grid.stats.get("energy_max", 40.0))
	energy = minf(e_max, energy + amount)


func get_tractor_range() -> float:
	if grid == null:
		return 12.0
	return float(grid.stats.get("tractor_range", 12.0))


func get_cell_world_pos(cell: Vector2i) -> Vector3:
	var local_offset := Vector3(
		(float(cell.x) - float(GameData.CORE_POS.x)) * GameData.CELL_SIZE,
		0.0,
		(float(cell.y) - float(GameData.CORE_POS.y)) * GameData.CELL_SIZE
	)
	return position + local_offset.rotated(Vector3.UP, rotation.y)


func get_module_world_pos(uid: int) -> Vector3:
	if grid == null or not grid.modules.has(uid):
		return position
	var origin: Vector2i = grid.modules[uid]["origin"]
	var local_offset := Vector3(
		(float(origin.x) - float(GameData.CORE_POS.x)) * GameData.CELL_SIZE,
		0.0,
		(float(origin.y) - float(GameData.CORE_POS.y)) * GameData.CELL_SIZE
	)
	return position + local_offset.rotated(Vector3.UP, rotation.y)


static func _to_gravity_specs(anomalies: Array) -> Array:
	var out: Array = []
	for a in anomalies:
		if a is Dictionary:
			out.append(a)
		elif a is Node3D:
			if a.is_inside_tree():
				out.append(a)
			else:
				var c: Variant = a.get("center")
				var pos: Vector3 = c if (c is Vector3) else a.position
				var outer_r: Variant = a.get("outer_radius")
				var eh_r: Variant = a.get("event_horizon_radius")
				var g_str: Variant = a.get("gravity_strength")
				var td_min: Variant = a.get("time_dilation_min")
				out.append({
					"center": Vector3(pos.x, 0.0, pos.z),
					"outer_radius": float(outer_r) if outer_r != null else GravityMath.DEFAULT_OUTER_RADIUS,
					"event_horizon_radius": float(eh_r) if eh_r != null else GravityMath.DEFAULT_EVENT_HORIZON_RADIUS,
					"gravity_strength": float(g_str) if g_str != null else GravityMath.DEFAULT_GRAVITY_STRENGTH,
					"time_dilation_min": float(td_min) if td_min != null else GravityMath.DEFAULT_TIME_DILATION_MIN,
				})
		else:
			out.append(a)
	return out


func step_physics(dt: float, anomalies: Array, opposing_ships: Array = [], pickups: Array = []) -> void:
	if destroyed or grid == null or dt <= 0.0:
		return

	var grav_anomalies: Array = _to_gravity_specs(anomalies)
	var dilation: float = GravityMath.get_time_dilation(position, grav_anomalies)
	last_dilation = dilation
	var dt_local: float = dt * dilation

	if firing_heat_timer > 0.0:
		firing_heat_timer = maxf(0.0, firing_heat_timer - dt_local)
	if _attach_flash_timer > 0.0:
		_attach_flash_timer = maxf(0.0, _attach_flash_timer - dt)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - dt)
	if shield_regen_delay_timer > 0.0:
		shield_regen_delay_timer = maxf(0.0, shield_regen_delay_timer - dt_local)
	if wormhole_cooldown > 0.0:
		wormhole_cooldown = maxf(0.0, wormhole_cooldown - dt)

	var stats: Dictionary = grid.stats
	var e_max: float = float(stats.get("energy_max", 40.0))
	var e_regen: float = float(stats.get("energy_regen", 6.0))
	energy = minf(e_max, energy + e_regen * dt_local)
	if shield_regen_delay_timer <= 0.0 and shield_hp < shield_max:
		var s_regen: float = float(stats.get("shield_regen", 0.0))
		if s_regen > 0.0:
			shield_hp = minf(shield_max, shield_hp + s_regen * dt_local)

	for w_uid in weapon_cooldowns.keys():
		weapon_cooldowns[w_uid] = maxf(0.0, float(weapon_cooldowns[w_uid]) - dt_local)

	# Determine target facing direction
	var turn_rate: float = maxf(float(stats.get("turn_rate", 3.0)), 1.2)
	var desired_dir: Vector3 = get_forward_dir()
	var has_desired: bool = false

	if not is_touch_mode and _ctrl_has_aim_world:
		var to_aim := Vector3(_ctrl_aim_world.x - position.x, 0.0, _ctrl_aim_world.z - position.z)
		if to_aim.length_squared() > 1e-4:
			desired_dir = to_aim.normalized()
			has_desired = true
	elif is_touch_mode:
		var auto_target: ShipActor = null
		if _ctrl_fire_held:
			auto_target = _find_touch_auto_target(opposing_ships)
		if auto_target != null:
			var lead_pos: Vector3 = _compute_lead_aim_pos(auto_target, position, _get_lead_proj_speed())
			var to_t := Vector3(lead_pos.x - position.x, 0.0, lead_pos.z - position.z)
			if to_t.length_squared() > 1e-4:
				desired_dir = to_t.normalized()
				has_desired = true
		elif _ctrl_move.length_squared() > 0.0064:
			desired_dir = Vector3(_ctrl_move.x, 0.0, _ctrl_move.y).normalized()
			has_desired = true
	elif _ctrl_move.length_squared() > 0.0064:
		desired_dir = Vector3(_ctrl_move.x, 0.0, _ctrl_move.y).normalized()
		has_desired = true

	if has_desired:
		var target_yaw: float = atan2(-desired_dir.x, -desired_dir.z)
		rotation.y = rotate_toward(rotation.y, target_yaw, turn_rate * dt_local)

	# Thrust & acceleration (with Firing Heat Boost)
	var eff_thrust: float = float(stats.get("base_thrust", 14.0))
	if firing_heat_timer > 0.0:
		eff_thrust += float(stats.get("firing_thrust_bonus", 0.0))
	var mass: float = maxf(float(stats.get("total_mass", 10.0)), 10.0)
	var move_len: float = clampf(_ctrl_move.length(), 0.0, 1.0)
	if move_len > 0.01:
		var wish_dir := Vector3(_ctrl_move.x, 0.0, _ctrl_move.y).normalized()
		var accel: float = (eff_thrust / mass) * THRUST_ACCEL_SCALE * move_len
		vel += wish_dir * accel * dt_local

	# Exponential space drag
	vel *= exp(-LINEAR_DRAG_RATE * dt_local)

	# Event Horizon gravity & slingshot
	var grav_res: Dictionary = GravityMath.step_ship_gravity(position, vel, dt_local, grav_anomalies)
	vel = grav_res["vel"]
	var eh_dmg: float = float(grav_res.get("damage", 0.0))
	if eh_dmg > 0.0:
		apply_core_damage(eh_dmg)
		if destroyed:
			return

	vel.y = 0.0
	position += vel * dt_local
	position.y = 0.0

	if _ctrl_fire_held:
		_try_fire_weapons(opposing_ships)

	_update_fx_visuals(pickups)


func _find_front_hemisphere_target(opposing_ships: Array) -> ShipActor:
	var fwd: Vector3 = get_forward_dir()
	var best: ShipActor = null
	var best_dist_sq: float = INF
	for s in opposing_ships:
		if s == null or not (s is ShipActor) or s.destroyed:
			continue
		var delta := Vector3(s.position.x - position.x, 0.0, s.position.z - position.z)
		var d_sq: float = delta.length_squared()
		if d_sq < 1e-4:
			continue
		var dir: Vector3 = delta / sqrt(d_sq)
		if fwd.dot(dir) >= 0.0 and d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best = s
	return best


func _find_touch_auto_target(opposing_ships: Array) -> ShipActor:
	var fwd: Vector3 = get_forward_dir()
	var best_front: ShipActor = null
	var best_front_d_sq: float = INF
	var best_any: ShipActor = null
	var best_any_d_sq: float = INF
	for s in opposing_ships:
		if s == null or not (s is ShipActor) or s.destroyed:
			continue
		var delta := Vector3(s.position.x - position.x, 0.0, s.position.z - position.z)
		var d_sq: float = delta.length_squared()
		if d_sq < 1e-4:
			continue
		if d_sq < best_any_d_sq:
			best_any_d_sq = d_sq
			best_any = s
		var dir: Vector3 = delta / sqrt(d_sq)
		if fwd.dot(dir) >= 0.0 and d_sq < best_front_d_sq:
			best_front_d_sq = d_sq
			best_front = s
	return best_front if best_front != null else best_any


func _get_lead_proj_speed() -> float:
	if grid == null:
		return 48.0
	var best_spd: float = 0.0
	for w in grid.stats.get("weapon_configs", []):
		best_spd = maxf(best_spd, float(w.get("proj_speed", 0.0)))
	return best_spd if best_spd > 1.0 else 48.0


func _compute_lead_aim_pos(target: ShipActor, from_pos: Vector3, proj_speed: float) -> Vector3:
	var delta := Vector3(target.position.x - from_pos.x, 0.0, target.position.z - from_pos.z)
	var dist: float = delta.length()
	var t_lead: float = clampf(dist / maxf(proj_speed, 1.0), 0.0, 1.5)
	return Vector3(
		target.position.x + target.vel.x * t_lead,
		0.0,
		target.position.z + target.vel.z * t_lead
	)


func _try_fire_weapons(opposing_ships: Array) -> void:
	if grid == null or destroyed:
		return
	var auto_target: ShipActor = null
	if is_touch_mode:
		auto_target = _find_touch_auto_target(opposing_ships)

	var enemy_cd_factor: float = 1.0
	if not is_player:
		enemy_cd_factor = 1.85 if is_boss else 2.00
		if is_boss and boss_phase >= 2:
			enemy_cd_factor *= 0.78

	var weapon_configs: Array = grid.stats.get("weapon_configs", [])
	for w in weapon_configs:
		var w_uid: int = int(w["uid"])
		var cd_left: float = float(weapon_cooldowns.get(w_uid, 0.0))
		if cd_left > 0.0:
			continue
		var cost: float = float(w.get("energy_cost", 0.0))
		if energy < cost:
			continue

		energy -= cost
		weapon_cooldowns[w_uid] = float(w["cooldown"]) * enemy_cd_factor
		firing_heat_timer = FIRING_HEAT_DURATION

		var w_rot: int = int(w.get("rotation", 0))
		var local_dir: Vector3 = Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, -float(w_rot) * PI * 0.5)
		var fire_dir: Vector3 = local_dir.rotated(Vector3.UP, rotation.y)
		fire_dir.y = 0.0
		if fire_dir.length_squared() > 1e-4:
			fire_dir = fire_dir.normalized()
		else:
			fire_dir = get_forward_dir()

		var spawn_pos: Vector3 = get_module_world_pos(w_uid) + fire_dir * 0.9

		if is_touch_mode and w_rot == 0 and auto_target != null:
			var lead_spd: float = float(w.get("proj_speed", _get_lead_proj_speed()))
			var lead_pos: Vector3 = _compute_lead_aim_pos(auto_target, spawn_pos, lead_spd)
			var to_t := Vector3(lead_pos.x - spawn_pos.x, 0.0, lead_pos.z - spawn_pos.z)
			if to_t.length_squared() > 1e-4:
				var aim_t: Vector3 = to_t.normalized()
				if get_forward_dir().dot(aim_t) >= 0.0:
					fire_dir = aim_t

		var payload: Dictionary = w.duplicate()
		payload["splash_radius"] = float(w.get("splash_radius", 0.0))
		payload["pierce_count"] = int(w.get("pierce_count", 1))
		payload["siphon_on_hit"] = bool(w.get("siphon_on_hit", false))
		fired_projectile.emit(self, payload, spawn_pos, fire_dir)


func test_swept_hits(prev_pos: Vector3, next_pos: Vector3) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	if destroyed or grid == null:
		return hits

	var inv_yaw: float = -rotation.y
	var p0_world := Vector3(prev_pos.x - position.x, 0.0, prev_pos.z - position.z)
	var p1_world := Vector3(next_pos.x - position.x, 0.0, next_pos.z - position.z)
	var p0: Vector3 = p0_world.rotated(Vector3.UP, inv_yaw)
	var p1: Vector3 = p1_world.rotated(Vector3.UP, inv_yaw)

	var dx: float = p1.x - p0.x
	var dz: float = p1.z - p0.z
	var half: float = 0.5 * GameData.CELL_SIZE

	for uid_key in grid.modules:
		var uid: int = int(uid_key)
		var mod: Dictionary = grid.modules[uid]
		var cells: Array = mod["cells"]
		var mod_best_t: float = INF
		for cell in cells:
			var cx: float = (float(cell.x) - float(GameData.CORE_POS.x)) * GameData.CELL_SIZE
			var cz: float = (float(cell.y) - float(GameData.CORE_POS.y)) * GameData.CELL_SIZE
			var min_x: float = cx - half
			var max_x: float = cx + half
			var min_z: float = cz - half
			var max_z: float = cz + half

			var t_min: float = 0.0
			var t_max: float = 1.0

			if absf(dx) < 1e-8:
				if p0.x < min_x or p0.x > max_x:
					continue
			else:
				var inv_x: float = 1.0 / dx
				var tx1: float = (min_x - p0.x) * inv_x
				var tx2: float = (max_x - p0.x) * inv_x
				if tx1 > tx2:
					var tmp_x: float = tx1
					tx1 = tx2
					tx2 = tmp_x
				t_min = maxf(t_min, tx1)
				t_max = minf(t_max, tx2)
				if t_min > t_max:
					continue

			if absf(dz) < 1e-8:
				if p0.z < min_z or p0.z > max_z:
					continue
			else:
				var inv_z: float = 1.0 / dz
				var tz1: float = (min_z - p0.z) * inv_z
				var tz2: float = (max_z - p0.z) * inv_z
				if tz1 > tz2:
					var tmp_z: float = tz1
					tz1 = tz2
					tz2 = tmp_z
				t_min = maxf(t_min, tz1)
				t_max = minf(t_max, tz2)
				if t_min > t_max:
					continue

			if t_min < mod_best_t:
				mod_best_t = t_min

		if mod_best_t < INF:
			var hit_world: Vector3 = prev_pos.lerp(next_pos, mod_best_t)
			hit_world.y = 0.0
			hits.append({
				"hit": true,
				"uid": uid,
				"module_id": String(mod["module_id"]),
				"hit_pos": hit_world,
				"t": mod_best_t,
			})

	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["t"]) < float(b["t"])
	)
	return hits


func test_swept_hit(prev_pos: Vector3, next_pos: Vector3) -> Dictionary:
	var hits: Array[Dictionary] = test_swept_hits(prev_pos, next_pos)
	if hits.is_empty():
		return {"hit": false}
	return hits[0]


func apply_core_damage(dmg: float) -> void:
	if destroyed or grid == null or dmg <= 0.0:
		return
	var core_uid: int = grid.get_core_uid()
	if core_uid == -1:
		var rem: float = dmg
		if shield_hp > 0.0:
			var absorbed: float = minf(rem, shield_hp)
			shield_hp -= absorbed
			rem -= absorbed
			shield_regen_delay_timer = SHIELD_REGEN_DELAY
			_sync_shield_visual()
		if rem > 0.0:
			_trigger_ship_destroyed()
		return
	apply_hit(core_uid, dmg)


func apply_hit(uid: int, dmg: float) -> Dictionary:
	if destroyed or grid == null or not grid.modules.has(uid) or dmg <= 0.0:
		return {"destroyed_ship": false, "detached": [], "shield_absorbed": 0.0}

	var eff_dmg: float = dmg
	var absorbed: float = 0.0
	if shield_hp > 0.0:
		absorbed = minf(eff_dmg, shield_hp)
		shield_hp -= absorbed
		eff_dmg -= absorbed
		shield_regen_delay_timer = SHIELD_REGEN_DELAY
	elif shield_max > 0.0:
		shield_regen_delay_timer = SHIELD_REGEN_DELAY
	_sync_shield_visual()

	_hit_flash_timer = 0.12
	if eff_dmg <= 0.0:
		return {"destroyed_ship": false, "detached": [], "shield_absorbed": absorbed}

	var mod: Dictionary = grid.modules[uid]
	mod["hp"] = float(mod["hp"]) - eff_dmg

	if String(mod["module_id"]) == "core":
		grid.recompute_stats()
		if float(mod["hp"]) <= 0.0:
			_trigger_ship_destroyed()
			return {"destroyed_ship": true, "detached": [], "shield_absorbed": absorbed}
		_check_boss_phase_transition()
		return {"destroyed_ship": false, "detached": [], "shield_absorbed": absorbed}

	if float(mod["hp"]) <= 0.0:
		var mod_pos: Vector3 = get_module_world_pos(uid)
		var detached: Array[Dictionary] = grid.combat_detach_module(uid)
		rebuild_visual()
		module_destroyed.emit(self, detached, mod_pos)
		return {"destroyed_ship": false, "detached": detached, "pos": mod_pos, "shield_absorbed": absorbed}

	grid.recompute_stats()
	return {"destroyed_ship": false, "detached": [], "shield_absorbed": absorbed}


func _check_boss_phase_transition() -> void:
	if destroyed or not is_boss or boss_phase != 1:
		return
	if preset_id != "boss_singularity" and preset_id != "boss_leviathan":
		return
	var core_hp: float = get_core_hp()
	var core_max: float = get_core_max_hp()
	if core_hp > 0.0 and core_hp <= 0.55 * core_max:
		boss_phase = 2
		boss_phase_changed.emit(self, 2)


func apply_pulsar_disruption(impulse: Vector3, drain: float) -> void:
	if destroyed:
		return
	vel += Vector3(impulse.x, 0.0, impulse.z)
	if drain > 0.0:
		if shield_hp > 0.0:
			shield_hp = maxf(0.0, shield_hp - drain)
			shield_regen_delay_timer = SHIELD_REGEN_DELAY
			_sync_shield_visual()
		energy = maxf(0.0, energy - drain)


func _trigger_ship_destroyed() -> void:
	if destroyed:
		return
	destroyed = true
	tractor_active = false
	if _tractor_mesh_instance != null:
		_tractor_mesh_instance.visible = false
	if _shield_bubble_mesh != null:
		_shield_bubble_mesh.visible = false

	var non_core_ids: Array[String] = []
	if grid != null:
		for uid_key in grid.modules:
			var mid: String = String(grid.modules[uid_key]["module_id"])
			if mid != "core":
				non_core_ids.append(mid)
	var drop_id: String = ""
	if not non_core_ids.is_empty():
		drop_id = non_core_ids[randi() % non_core_ids.size()]
	ship_destroyed.emit(self, drop_id)


func get_tractor_aim_dir(pickups: Array = []) -> Vector3:
	if not is_touch_mode and _ctrl_has_aim_world:
		var to_aim := Vector3(_ctrl_aim_world.x - position.x, 0.0, _ctrl_aim_world.z - position.z)
		if to_aim.length_squared() > 1e-4:
			return to_aim.normalized()
	if is_touch_mode and not pickups.is_empty():
		var range_m: float = get_tractor_range()
		var best_dir := get_forward_dir()
		var best_d_sq: float = range_m * range_m
		for p in pickups:
			if p == null or not (p is Node3D):
				continue
			var delta := Vector3(p.position.x - position.x, 0.0, p.position.z - position.z)
			var d_sq: float = delta.length_squared()
			if d_sq > 1e-4 and d_sq <= best_d_sq:
				best_d_sq = d_sq
				best_dir = delta / sqrt(d_sq)
		return best_dir
	return get_forward_dir()


func is_pickup_in_tractor_zone(pickup_pos: Vector3, pickups: Array = []) -> bool:
	if not tractor_active or destroyed:
		return false
	var to_p := Vector3(pickup_pos.x - position.x, 0.0, pickup_pos.z - position.z)
	to_p.y = 0.0
	var dist: float = to_p.length()
	if dist > get_tractor_range():
		return false
	if is_touch_mode:
		return true
	if dist < 1.5:
		return true
	var aim_dir: Vector3 = get_tractor_aim_dir(pickups)
	var angle_deg: float = rad_to_deg(aim_dir.angle_to(to_p.normalized()))
	return angle_deg <= TRACTOR_CONE_HALF_ANGLE_DEG


func hot_attach_module(module_id: String) -> Dictionary:
	if grid == null or destroyed:
		return {"ok": false, "attached": false}
	var slot: Dictionary = grid.find_first_valid_slot(module_id)
	if not bool(slot.get("ok", false)):
		return {"ok": false, "attached": false}
	var old_shield_max: float = shield_max
	var origin: Vector2i = slot["origin"]
	var rot: int = int(slot["rotation"])
	var uid: int = grid.place_module(module_id, origin, rot, true)
	if uid <= 0:
		return {"ok": false, "attached": false}
	rebuild_visual()
	if shield_max > old_shield_max:
		shield_hp = minf(shield_max, shield_hp + (shield_max - old_shield_max))
	_sync_shield_visual()
	_attach_flash_timer = 0.45
	module_hot_attached.emit(self, module_id, origin, rot)
	return {"ok": true, "attached": true, "uid": uid, "origin": origin, "rotation": rot}


func _update_fx_visuals(pickups: Array) -> void:
	if _attach_glow_mesh != null:
		_attach_glow_mesh.visible = _attach_flash_timer > 0.0
	if _shield_bubble_mesh != null:
		_shield_bubble_mesh.visible = (not destroyed and shield_hp > 0.0)

	if _tractor_mesh_instance == null or _tractor_imm_mesh == null:
		return

	if not tractor_active or destroyed:
		_tractor_mesh_instance.visible = false
		return

	_tractor_mesh_instance.visible = true
	_tractor_imm_mesh.clear_surfaces()

	var range_m: float = get_tractor_range()
	var y_h: float = 0.12
	_tractor_imm_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)

	if is_touch_mode:
		var segs: int = 24
		for i in range(segs):
			var a0: float = TAU * float(i) / float(segs)
			var a1: float = TAU * float(i + 1) / float(segs)
			var p0 := Vector3(cos(a0) * range_m, y_h, sin(a0) * range_m)
			var p1 := Vector3(cos(a1) * range_m, y_h, sin(a1) * range_m)
			_tractor_imm_mesh.surface_add_vertex(Vector3(0.0, y_h, 0.0))
			_tractor_imm_mesh.surface_add_vertex(p0)
			_tractor_imm_mesh.surface_add_vertex(p1)
	else:
		var world_dir: Vector3 = get_tractor_aim_dir(pickups)
		var local_dir: Vector3 = world_dir.rotated(Vector3.UP, -rotation.y).normalized()
		var base_ang: float = atan2(local_dir.z, local_dir.x)
		var half_rad: float = deg_to_rad(TRACTOR_CONE_HALF_ANGLE_DEG)
		var segs: int = 14
		for i in range(segs):
			var t0: float = float(i) / float(segs)
			var t1: float = float(i + 1) / float(segs)
			var a0: float = lerpf(base_ang - half_rad, base_ang + half_rad, t0)
			var a1: float = lerpf(base_ang - half_rad, base_ang + half_rad, t1)
			var p0 := Vector3(cos(a0) * range_m, y_h, sin(a0) * range_m)
			var p1 := Vector3(cos(a1) * range_m, y_h, sin(a1) * range_m)
			_tractor_imm_mesh.surface_add_vertex(Vector3(0.0, y_h, 0.0))
			_tractor_imm_mesh.surface_add_vertex(p0)
			_tractor_imm_mesh.surface_add_vertex(p1)

	_tractor_imm_mesh.surface_end()
