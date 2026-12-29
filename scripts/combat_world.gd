class_name CombatWorld
extends Node3D

signal wave_changed(current_wave: int, total_waves: int, is_boss_wave: bool)
signal sector_cleared(sector_id: String, reward_credits: int, reward_modules: Array)
signal player_defeated(sector_id: String)
signal salvage_attached(module_id: String)
signal credits_earned(amount: int)
signal sfx_event(event_name: String)

const ARENA_LEASH_RADIUS: float = 68.0
const TRACTOR_ATTACH_DISTANCE: float = 2.4
const FULL_GRID_SALVAGE_CREDITS: int = 15
const WAVE_SPAWN_DELAY: float = 0.8

var active: bool = false
var current_sector_id: String = ""
var current_sector_data: Dictionary = {}
var current_wave: int = 0
var total_waves: int = 0

var player_grid_ref: ShipGrid = null
var player_snapshot: ShipGrid = null
var player_ship: ShipActor = null
var boss_ship: ShipActor = null
var enemy_ships: Array[ShipActor] = []
var anomalies: Array = []
var pickups: Array = []
var projectiles: Array[Dictionary] = []

var _wave_pending: bool = false
var _wave_timer: float = 0.0

var _camera: Camera3D = null
var _space_backdrop: MeshInstance3D = null
var _anomalies_root: Node3D = null
var _ships_root: Node3D = null
var _projectiles_root: Node3D = null
var _pickups_root: Node3D = null

var _proj_meshes: Dictionary = {}
var _proj_mats: Dictionary = {}
var _splash_fx: Array[Dictionary] = []


func _ready() -> void:
	_ensure_nodes()


func _ensure_nodes() -> void:
	if _camera == null:
		_camera = get_node_or_null("Camera3D") as Camera3D
	if _space_backdrop == null:
		_space_backdrop = get_node_or_null("SpaceBackdrop") as MeshInstance3D
	if _anomalies_root == null:
		_anomalies_root = get_node_or_null("Anomalies") as Node3D
		if _anomalies_root == null:
			_anomalies_root = Node3D.new()
			_anomalies_root.name = "Anomalies"
			add_child(_anomalies_root)
	if _ships_root == null:
		_ships_root = get_node_or_null("Ships") as Node3D
		if _ships_root == null:
			_ships_root = Node3D.new()
			_ships_root.name = "Ships"
			add_child(_ships_root)
	if _projectiles_root == null:
		_projectiles_root = get_node_or_null("Projectiles") as Node3D
		if _projectiles_root == null:
			_projectiles_root = Node3D.new()
			_projectiles_root.name = "Projectiles"
			add_child(_projectiles_root)
	if _pickups_root == null:
		_pickups_root = get_node_or_null("Pickups") as Node3D
		if _pickups_root == null:
			_pickups_root = Node3D.new()
			_pickups_root.name = "Pickups"
			add_child(_pickups_root)


func _physics_process(delta: float) -> void:
	if active:
		step_simulation(delta)


func clear_world() -> void:
	_ensure_nodes()
	active = false
	_wave_pending = false
	_wave_timer = 0.0
	current_wave = 0
	total_waves = 0
	boss_ship = null

	for p in projectiles:
		var n: Node = p.get("node")
		if n != null and is_instance_valid(n):
			n.queue_free()
	projectiles.clear()

	for fx in _splash_fx:
		var fn: Node = fx.get("node")
		if fn != null and is_instance_valid(fn):
			fn.queue_free()
	_splash_fx.clear()

	for e in enemy_ships:
		if e != null and is_instance_valid(e):
			e.queue_free()
	enemy_ships.clear()

	if player_ship != null and is_instance_valid(player_ship):
		player_ship.queue_free()
	player_ship = null

	for a in anomalies:
		if a != null and is_instance_valid(a):
			a.queue_free()
	anomalies.clear()

	for pk in pickups:
		if pk != null and is_instance_valid(pk):
			pk.queue_free()
	pickups.clear()

	for container in [_anomalies_root, _ships_root, _projectiles_root, _pickups_root]:
		if container != null:
			for c in container.get_children():
				container.remove_child(c)
				c.queue_free()


func start_sector(sector_id: String, player_grid: ShipGrid) -> void:
	clear_world()
	var sector: Dictionary = GameData.get_sector(sector_id)
	if sector.is_empty():
		sector = GameData.SECTORS[0]
	current_sector_id = String(sector["id"])
	current_sector_data = sector

	player_grid_ref = player_grid
	if player_grid_ref == null:
		player_grid_ref = GameData.create_player_starter_grid()
	player_snapshot = player_grid_ref.clone_snapshot()
	for uid_key in player_grid_ref.modules:
		var m: Dictionary = player_grid_ref.modules[uid_key]
		m["hp"] = float(m["max_hp"])
	player_grid_ref.recompute_stats()

	player_ship = ShipActor.new()
	player_ship.setup(player_grid_ref, true, Vector3(0.0, 0.0, 12.0), false, "player")
	_connect_ship_signals(player_ship)
	_ships_root.add_child(player_ship)

	if _camera != null:
		_camera.position = Vector3(player_ship.position.x, 42.0, player_ship.position.z + 5.9)
		_update_backdrop_position()

	var anomaly_count: int = int(sector.get("anomaly_count", 1))
	var anom_type: String = String(sector.get("anomaly_type", "black_hole"))
	var anomaly_offsets: Array[Vector3] = [
		Vector3(24.0, 0.0, -14.0),
		Vector3(-25.0, 0.0, -16.0),
		Vector3(0.0, 0.0, -34.0),
	]

	match anom_type:
		"binary_black_hole":
			var bin_center := Vector3(0.0, 0.0, -18.0)
			var bin_count: int = maxi(anomaly_count, 2)
			var bin_radius: float = 11.0
			for i in range(bin_count):
				var ang: float = TAU * float(i) / float(bin_count)
				var pos := Vector3(bin_center.x + cos(ang) * bin_radius, 0.0, bin_center.z + sin(ang) * bin_radius)
				var bhole: PickupAnomaly.GravityAnomaly = spawn_anomaly_typed("binary_black_hole", pos)
				bhole.orbit_center = bin_center
				bhole.orbit_radius = bin_radius
				bhole.orbit_angle = ang
				bhole.orbit_speed = 0.55
		"wormhole_pair":
			var pair_count: int = maxi(1, int(ceil(float(anomaly_count) * 0.5)))
			for p_i in range(pair_count):
				var z_off: float = -14.0 - float(p_i) * 18.0
				var pa: PickupAnomaly.GravityAnomaly = spawn_anomaly_typed("wormhole_pair", Vector3(-22.0, 0.0, z_off))
				var pb: PickupAnomaly.GravityAnomaly = spawn_anomaly_typed("wormhole_pair", Vector3(22.0, 0.0, z_off))
				pa.linked_portal = pb
				pb.linked_portal = pa
		"mixed":
			var mix_types: Array[String] = ["black_hole", "time_vortex", "pulsar"]
			for i in range(maxi(anomaly_count, 3)):
				var t_name: String = mix_types[i % mix_types.size()]
				var pos: Vector3 = anomaly_offsets[i % anomaly_offsets.size()]
				if i >= anomaly_offsets.size():
					var ang: float = float(i) * 2.1
					pos = Vector3(cos(ang) * 28.0, 0.0, sin(ang) * 28.0 - 12.0)
				spawn_anomaly_typed(t_name, pos)
		_:
			for i in range(anomaly_count):
				var pos: Vector3 = anomaly_offsets[i % anomaly_offsets.size()]
				if i >= anomaly_offsets.size():
					var ang: float = float(i) * 2.1
					pos = Vector3(cos(ang) * 28.0, 0.0, sin(ang) * 28.0 - 12.0)
				spawn_anomaly_typed(anom_type, pos)

	total_waves = int(sector.get("waves", 2)) + 1
	active = true
	_spawn_wave(1)


func _connect_ship_signals(ship: ShipActor) -> void:
	ship.fired_projectile.connect(_on_ship_fired_projectile)
	ship.module_destroyed.connect(_on_ship_module_destroyed)
	ship.ship_destroyed.connect(_on_ship_destroyed)
	ship.module_hot_attached.connect(_on_ship_module_hot_attached)
	ship.boss_phase_changed.connect(_on_boss_phase_changed)


func spawn_anomaly(
	center: Vector3,
	outer_radius: float = GravityMath.DEFAULT_OUTER_RADIUS,
	eh_radius: float = GravityMath.DEFAULT_EVENT_HORIZON_RADIUS,
	strength: float = GravityMath.DEFAULT_GRAVITY_STRENGTH,
	td_min: float = GravityMath.DEFAULT_TIME_DILATION_MIN,
	anomaly_type: String = "black_hole"
) -> PickupAnomaly.GravityAnomaly:
	_ensure_nodes()
	var anomaly := PickupAnomaly.GravityAnomaly.new()
	anomaly.setup(center, outer_radius, eh_radius, strength, td_min, anomaly_type)
	_anomalies_root.add_child(anomaly)
	anomalies.append(anomaly)
	return anomaly


func spawn_anomaly_typed(anomaly_type: String, center: Vector3) -> PickupAnomaly.GravityAnomaly:
	match anomaly_type:
		"binary_black_hole":
			return spawn_anomaly(center, 15.0, 2.2, 140.0, 0.40, "binary_black_hole")
		"pulsar":
			return spawn_anomaly(center, 18.0, 2.4, 40.0, 0.85, "pulsar")
		"time_vortex":
			return spawn_anomaly(center, 17.0, 2.5, 0.0, 1.65, "time_vortex")
		"wormhole_pair":
			var wp := spawn_anomaly(center, 12.0, 0.0, 0.0, 1.0, "wormhole_pair")
			wp.portal_radius = 3.0
			return wp
		_:
			return spawn_anomaly(center, 18.0, 2.6, 160.0, 0.35, "black_hole")


func spawn_salvage(module_id: String, pos: Vector3, vel: Vector3 = Vector3.ZERO) -> PickupAnomaly.SalvagePickup:
	_ensure_nodes()
	var pk := PickupAnomaly.SalvagePickup.new()
	pk.setup(module_id, pos, vel)
	_pickups_root.add_child(pk)
	pickups.append(pk)
	return pk


func spawn_enemy(preset_id: String, pos: Vector3, is_boss: bool = false) -> ShipActor:
	_ensure_nodes()
	var e_grid: ShipGrid = GameData.create_enemy_grid(preset_id)
	var enemy := ShipActor.new()
	enemy.setup(e_grid, false, pos, is_boss, preset_id)
	_connect_ship_signals(enemy)
	_ships_root.add_child(enemy)
	enemy_ships.append(enemy)
	if is_boss:
		boss_ship = enemy
	return enemy


func _spawn_wave(wave_idx: int) -> void:
	current_wave = wave_idx
	var tier: int = int(current_sector_data.get("tier", 1))
	var is_boss_wave: bool = (wave_idx >= total_waves)
	var base_center := Vector3(0.0, 0.0, -24.0)
	if player_ship != null and not player_ship.destroyed:
		base_center = Vector3(player_ship.position.x, 0.0, player_ship.position.z - 28.0)

	if is_boss_wave:
		var boss_preset: String = String(current_sector_data.get("boss_preset", "cruiser"))
		var b_pos: Vector3 = _clamp_spawn_pos(base_center)
		spawn_enemy(boss_preset, b_pos, true)
		if tier >= 3:
			spawn_enemy("scout", _clamp_spawn_pos(b_pos + Vector3(-9.0, 0.0, 4.0)), false)
			spawn_enemy("scout", _clamp_spawn_pos(b_pos + Vector3(9.0, 0.0, 4.0)), false)
		sfx_event.emit("boss_spawn")
	else:
		var presets: Array = GameData.get_wave_enemy_presets(current_sector_id, wave_idx)
		var count: int = presets.size()
		for i in range(count):
			var spread: float = (float(i) - float(count - 1) * 0.5) * 10.0
			var e_pos: Vector3 = _clamp_spawn_pos(base_center + Vector3(spread, 0.0, -float(i % 2) * 5.0))
			spawn_enemy(String(presets[i]), e_pos, false)

	wave_changed.emit(current_wave, total_waves, is_boss_wave)


func _clamp_spawn_pos(pos: Vector3) -> Vector3:
	var flat := Vector3(pos.x, 0.0, pos.z)
	if flat.length() > ARENA_LEASH_RADIUS - 10.0:
		flat = flat.normalized() * (ARENA_LEASH_RADIUS - 10.0)
	for a in anomalies:
		var d: float = GravityMath.dist_xz(flat, a.center)
		if d < a.event_horizon_radius + 6.0:
			var a_center: Vector3 = a.center
			var push_dir: Vector3 = flat - a_center
			push_dir.y = 0.0
			if push_dir.length_squared() < 1e-4:
				push_dir = Vector3.BACK
			else:
				push_dir = push_dir.normalized()
			flat = a.center + push_dir * (a.event_horizon_radius + 7.5)
	return flat


func set_player_input(
	move_vec: Vector2,
	aim_world: Vector3,
	has_aim_world: bool,
	fire_held: bool,
	tractor_held: bool,
	touch_mode: bool
) -> void:
	if player_ship != null and not player_ship.destroyed:
		player_ship.set_control_input(move_vec, aim_world, has_aim_world, fire_held, tractor_held, touch_mode)


func screen_to_world_xz(screen_pos: Vector2) -> Dictionary:
	if _camera == null:
		return {"ok": false, "pos": Vector3.ZERO}
	var ray_origin: Vector3 = _camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = _camera.project_ray_normal(screen_pos)
	var plane := Plane(Vector3.UP, 0.0)
	var hit: Variant = plane.intersects_ray(ray_origin, ray_dir)
	if hit is Vector3:
		return {"ok": true, "pos": Vector3(hit.x, 0.0, hit.z)}
	return {"ok": false, "pos": Vector3.ZERO}


func _to_portal_specs() -> Array:
	var out: Array = []
	for a in anomalies:
		if a == null or not is_instance_valid(a):
			continue
		if a.linked_portal == null or not is_instance_valid(a.linked_portal):
			continue
		if a.is_inside_tree() and a.linked_portal.is_inside_tree():
			out.append(a)
		else:
			out.append({
				"center": Vector3(a.center.x, 0.0, a.center.z),
				"portal_radius": float(a.portal_radius),
				"event_horizon_radius": float(a.event_horizon_radius),
				"linked_portal": {
					"center": Vector3(a.linked_portal.center.x, 0.0, a.linked_portal.center.z),
					"portal_radius": float(a.linked_portal.portal_radius),
					"event_horizon_radius": float(a.linked_portal.event_horizon_radius),
				},
			})
	return out


func _apply_wormhole_to_ship(ship: ShipActor, portal_specs: Array) -> void:
	if ship == null or not is_instance_valid(ship) or ship.destroyed or portal_specs.is_empty():
		return
	var wp_res: Dictionary = GravityMath.try_wormhole_teleport(ship.position, ship.vel, portal_specs, ship.wormhole_cooldown)
	if bool(wp_res.get("teleported", false)):
		ship.position = wp_res["new_pos"]
		ship.vel = wp_res["new_vel"]
		ship.wormhole_cooldown = 1.2
		sfx_event.emit("tractor_attach")


func step_simulation(dt: float) -> void:
	if not active or dt <= 0.0:
		return

	var pulsed_anomalies: Array = []
	for a in anomalies:
		if a != null and is_instance_valid(a):
			var pulsed: bool = a.step(dt)
			if pulsed:
				pulsed_anomalies.append(a)

	for pa in pulsed_anomalies:
		if player_ship != null and not player_ship.destroyed:
			var p_imp: Vector3 = GravityMath.compute_pulsar_pulse_impulse(player_ship.position, pa.center, pa.pulse_radius, pa.pulse_strength)
			if p_imp.length_squared() > 1e-4:
				player_ship.apply_pulsar_disruption(p_imp, 6.0)
		for e in enemy_ships:
			if e == null or not is_instance_valid(e) or e.destroyed:
				continue
			var e_imp: Vector3 = GravityMath.compute_pulsar_pulse_impulse(e.position, pa.center, pa.pulse_radius, pa.pulse_strength)
			if e_imp.length_squared() > 1e-4:
				e.apply_pulsar_disruption(e_imp, 6.0)
		for p in projectiles:
			var pr_imp: Vector3 = GravityMath.compute_pulsar_pulse_impulse(p["pos"], pa.center, pa.pulse_radius, pa.pulse_strength)
			if pr_imp.length_squared() > 1e-4:
				p["vel"] += pr_imp
		sfx_event.emit("hit_module")

	var portal_specs: Array = _to_portal_specs()

	if player_ship != null and not player_ship.destroyed:
		player_ship.step_physics(dt, anomalies, enemy_ships, pickups)
		_apply_wormhole_to_ship(player_ship, portal_specs)
		_apply_arena_leash(player_ship, dt)

	var alive_enemies: Array[ShipActor] = []
	for e in enemy_ships.duplicate():
		if e == null or not is_instance_valid(e) or e.destroyed:
			continue
		_update_enemy_ai(e, dt)
		var targets: Array = [player_ship] if (player_ship != null and not player_ship.destroyed) else []
		e.step_physics(dt, anomalies, targets, [])
		if not e.destroyed and is_instance_valid(e):
			_apply_wormhole_to_ship(e, portal_specs)
			_apply_arena_leash(e, dt)
			alive_enemies.append(e)
	for extra in enemy_ships:
		if extra != null and is_instance_valid(extra) and not extra.destroyed and not alive_enemies.has(extra):
			alive_enemies.append(extra)
	enemy_ships = alive_enemies

	_step_projectiles(dt, portal_specs)
	_step_splash_fx(dt)
	_step_pickups(dt)

	if not active:
		return

	if enemy_ships.is_empty():
		if current_wave < total_waves:
			if not _wave_pending:
				_wave_pending = true
				_wave_timer = WAVE_SPAWN_DELAY
				if player_grid_ref != null:
					for uid_key in player_grid_ref.modules:
						var m: Dictionary = player_grid_ref.modules[uid_key]
						if String(m["module_id"]) != "core":
							m["hp"] = minf(float(m["max_hp"]), float(m["hp"]) + float(m["max_hp"]) * 0.30)
					player_grid_ref.recompute_stats()
				sfx_event.emit("wave_clear")
			else:
				_wave_timer -= dt
				if _wave_timer <= 0.0:
					_wave_pending = false
					_spawn_wave(current_wave + 1)
		else:
			_complete_sector()

	_update_camera(dt)


func _apply_arena_leash(ship: ShipActor, dt: float) -> void:
	var flat := Vector3(ship.position.x, 0.0, ship.position.z)
	var dist: float = flat.length()
	if dist > ARENA_LEASH_RADIUS:
		var inward: Vector3 = -flat / dist
		var excess: float = dist - ARENA_LEASH_RADIUS
		ship.vel += inward * excess * 3.0 * dt
		if dist > ARENA_LEASH_RADIUS + 8.0:
			ship.position = -inward * (ARENA_LEASH_RADIUS + 8.0)


func _update_enemy_ai(enemy: ShipActor, dt: float) -> void:
	if player_ship == null or player_ship.destroyed:
		enemy.set_control_input(Vector2.ZERO, Vector3.ZERO, false, false, false, false)
		return

	enemy.ai_strafe_timer -= dt
	if enemy.ai_strafe_timer <= 0.0:
		enemy.ai_strafe_dir = -enemy.ai_strafe_dir
		enemy.ai_strafe_timer = randf_range(2.2, 4.2)

	var to_player := Vector3(player_ship.position.x - enemy.position.x, 0.0, player_ship.position.z - enemy.position.z)
	var dist: float = to_player.length()
	var dir_to_p: Vector3 = to_player / maxf(dist, 0.001)
	var strafe := Vector3(-dir_to_p.z, 0.0, dir_to_p.x) * enemy.ai_strafe_dir

	var preferred: float = 23.0 if enemy.is_boss else 17.0
	var move_3d := Vector3.ZERO
	if dist > preferred + 5.0:
		move_3d = dir_to_p + strafe * 0.4
	elif dist < preferred - 5.0:
		move_3d = -dir_to_p * 0.65 + strafe * 0.75
	else:
		move_3d = strafe

	# Anomaly core avoidance
	for a in anomalies:
		if float(a.gravity_strength) <= 0.0:
			continue
		var from_a := Vector3(enemy.position.x - a.center.x, 0.0, enemy.position.z - a.center.z)
		var d_a: float = from_a.length()
		var safe_r: float = float(a.event_horizon_radius) + 7.5
		if d_a < safe_r:
			var away: Vector3 = (from_a / d_a) if d_a > 0.05 else Vector3.BACK
			move_3d += away * 1.8

	if move_3d.length_squared() > 1e-4:
		var ai_throttle: float = 0.32 if enemy.is_boss else 0.30
		move_3d = move_3d.normalized() * ai_throttle

	var facing_dot: float = enemy.get_forward_dir().dot(dir_to_p)
	var should_fire: bool = dist <= 38.0 and facing_dot >= 0.65
	enemy.set_control_input(
		Vector2(move_3d.x, move_3d.z),
		player_ship.position,
		true,
		should_fire,
		false,
		false
	)


func _on_ship_fired_projectile(shooter: ShipActor, weapon_cfg: Dictionary, spawn_pos: Vector3, dir: Vector3) -> void:
	_ensure_nodes()
	var mod_id: String = String(weapon_cfg.get("module_id", "cannon"))
	var speed: float = float(weapon_cfg.get("proj_speed", 34.0))
	var dmg: float = float(weapon_cfg.get("dmg", 18.0))
	var splash_radius: float = float(weapon_cfg.get("splash_radius", 0.0))
	var pierce_count: int = maxi(int(weapon_cfg.get("pierce_count", 1)), 1)
	var siphon_on_hit: bool = bool(weapon_cfg.get("siphon_on_hit", false))
	var from_player: bool = shooter.is_player

	var node := _create_projectile_mesh(mod_id, from_player)
	node.position = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	var p_vel := Vector3(dir.x, 0.0, dir.z).normalized() * speed
	if p_vel.length_squared() > 1e-4:
		node.rotation.y = atan2(-p_vel.x, -p_vel.z)
	_projectiles_root.add_child(node)

	projectiles.append({
		"node": node,
		"shooter": shooter,
		"pos": Vector3(spawn_pos.x, 0.0, spawn_pos.z),
		"vel": p_vel,
		"dmg": dmg,
		"from_player": from_player,
		"module_id": mod_id,
		"splash_radius": splash_radius,
		"remaining_pierce": pierce_count,
		"hit_keys": {},
		"siphon_on_hit": siphon_on_hit,
		"wormhole_cooldown": 0.0,
		"age": 0.0,
		"max_age": 3.2,
	})

	if from_player:
		sfx_event.emit("shoot_laser" if (mod_id == "laser" or mod_id == "railgun") else "shoot_cannon")


func _create_projectile_mesh(mod_id: String, from_player: bool) -> MeshInstance3D:
	var key := "%s_%s" % [mod_id, "p" if from_player else "e"]
	if not _proj_meshes.has(mod_id):
		if mod_id == "plasma_mortar":
			var sph := SphereMesh.new()
			sph.radius = 0.36
			sph.height = 0.72
			sph.radial_segments = 12
			sph.rings = 6
			_proj_meshes[mod_id] = sph
		else:
			var box := BoxMesh.new()
			if mod_id == "railgun":
				box.size = Vector3(0.14, 0.14, 2.2)
			elif mod_id == "laser":
				box.size = Vector3(0.16, 0.16, 1.35)
			else:
				box.size = Vector3(0.24, 0.24, 0.72)
			_proj_meshes[mod_id] = box
	if not _proj_mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var col: Color
		if from_player:
			if mod_id == "railgun":
				col = Color(0.25, 0.98, 1.0)
			elif mod_id == "plasma_mortar":
				col = Color(0.90, 0.32, 1.0)
			elif mod_id == "laser":
				col = Color(0.25, 0.95, 1.0)
			else:
				col = Color(1.0, 0.72, 0.22)
		else:
			if mod_id == "plasma_mortar":
				col = Color(1.0, 0.28, 0.75)
			elif mod_id == "laser" or mod_id == "railgun":
				col = Color(1.0, 0.22, 0.45)
			else:
				col = Color(1.0, 0.35, 0.20)
		mat.albedo_color = col
		_proj_mats[key] = mat
	var mi := MeshInstance3D.new()
	mi.mesh = _proj_meshes[mod_id]
	mi.material_override = _proj_mats[key]
	return mi


func _step_projectiles(dt: float, portal_specs: Array = []) -> void:
	var grav_anomalies: Array = ShipActor._to_gravity_specs(anomalies)
	var surviving: Array[Dictionary] = []
	for p in projectiles:
		if not active:
			break
		var node: MeshInstance3D = p["node"]
		var age: float = float(p["age"]) + dt
		if age >= float(p["max_age"]):
			if node != null and is_instance_valid(node):
				node.queue_free()
			continue

		var wp_cd: float = maxf(0.0, float(p.get("wormhole_cooldown", 0.0)) - dt)
		var prev_pos: Vector3 = p["pos"]
		var dilation: float = GravityMath.get_time_dilation(prev_pos, grav_anomalies)
		var dt_local: float = dt * dilation
		var next_vel: Vector3 = GravityMath.step_projectile_velocity(prev_pos, p["vel"], dt_local, grav_anomalies)
		var next_pos: Vector3 = prev_pos + next_vel * dt_local
		next_pos.y = 0.0

		if not portal_specs.is_empty():
			var wp_res: Dictionary = GravityMath.try_wormhole_teleport(next_pos, next_vel, portal_specs, wp_cd)
			if bool(wp_res.get("teleported", false)):
				var tp_pos: Vector3 = wp_res["new_pos"]
				next_pos = tp_pos
				prev_pos = tp_pos
				next_vel = wp_res["new_vel"]
				wp_cd = 0.35

		if GravityMath.should_absorb_projectile(next_pos, grav_anomalies):
			if node != null and is_instance_valid(node):
				node.queue_free()
			continue

		var targets: Array = enemy_ships if bool(p["from_player"]) else ([player_ship] if player_ship != null else [])
		var hit_keys: Dictionary = p.get("hit_keys", {})
		var candidate_hits: Array[Dictionary] = []

		for s in targets:
			if s == null or not is_instance_valid(s) or s.destroyed:
				continue
			var ship_hits: Array[Dictionary] = s.test_swept_hits(prev_pos, next_pos)
			for h in ship_hits:
				var h_uid: int = int(h["uid"])
				var h_key: String = "%d_%d" % [s.get_instance_id(), h_uid]
				if hit_keys.has(h_key):
					continue
				var entry: Dictionary = h.duplicate()
				entry["ship"] = s
				entry["key"] = h_key
				candidate_hits.append(entry)

		if not candidate_hits.is_empty():
			candidate_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a["t"]) < float(b["t"])
			)

		var remaining_pierce: int = int(p.get("remaining_pierce", 1))
		var splash_radius: float = float(p.get("splash_radius", 0.0))
		var siphon_on_hit: bool = bool(p.get("siphon_on_hit", false))
		var dmg: float = float(p["dmg"])
		var shooter: Variant = p.get("shooter", null)

		for ch in candidate_hits:
			if remaining_pierce <= 0 or not active:
				break
			var hit_ship: ShipActor = ch["ship"]
			var hit_uid: int = int(ch["uid"])
			var h_key: String = String(ch["key"])
			if hit_ship == null or not is_instance_valid(hit_ship) or hit_ship.destroyed:
				continue
			if hit_ship.grid == null or not hit_ship.grid.modules.has(hit_uid):
				continue

			hit_keys[h_key] = true
			remaining_pierce -= 1
			hit_ship.apply_hit(hit_uid, dmg)
			sfx_event.emit("hit_module")

			if siphon_on_hit and shooter != null and is_instance_valid(shooter) and shooter is ShipActor and not (shooter as ShipActor).destroyed:
				(shooter as ShipActor).restore_energy(1.5)

			if splash_radius > 0.0 and active:
				_apply_plasma_splash(ch["hit_pos"], splash_radius, dmg * 0.60, targets, hit_ship, hit_uid)

			if not active:
				break

		if not active:
			if node != null and is_instance_valid(node) and remaining_pierce <= 0:
				node.queue_free()
			break

		if remaining_pierce <= 0:
			if node != null and is_instance_valid(node):
				node.queue_free()
			continue

		p["age"] = age
		p["pos"] = next_pos
		p["vel"] = next_vel
		p["remaining_pierce"] = remaining_pierce
		p["hit_keys"] = hit_keys
		p["wormhole_cooldown"] = wp_cd
		if node != null and is_instance_valid(node):
			node.position = next_pos
			if next_vel.length_squared() > 1e-4:
				node.rotation.y = atan2(-next_vel.x, -next_vel.z)
		surviving.append(p)

	if active:
		projectiles = surviving


func _apply_plasma_splash(
	impact_pos: Vector3,
	splash_radius: float,
	splash_dmg: float,
	targets: Array,
	primary_ship: ShipActor,
	primary_uid: int
) -> void:
	_spawn_splash_fx(impact_pos, splash_radius)
	if splash_dmg <= 0.0 or splash_radius <= 0.0:
		return
	for s in targets.duplicate():
		if not active:
			break
		if s == null or not is_instance_valid(s) or s.destroyed or s.grid == null:
			continue
		for uid_key in s.grid.modules.keys():
			if not active or s.destroyed:
				break
			var mod_uid: int = int(uid_key)
			if s == primary_ship and mod_uid == primary_uid:
				continue
			if not s.grid.modules.has(mod_uid):
				continue
			var mod: Dictionary = s.grid.modules[mod_uid]
			var min_dist: float = INF
			for cell in mod["cells"]:
				var cw_pos: Vector3 = s.get_cell_world_pos(cell)
				var d: float = GravityMath.dist_xz(impact_pos, cw_pos)
				if d < min_dist:
					min_dist = d
			if min_dist <= splash_radius:
				s.apply_hit(mod_uid, splash_dmg)


func _spawn_splash_fx(pos: Vector3, radius: float) -> void:
	_ensure_nodes()
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(radius * 0.85, 0.2)
	torus.outer_radius = radius
	torus.rings = 24
	torus.ring_segments = 6
	mi.mesh = torus
	mi.position = Vector3(pos.x, 0.15, pos.z)
	mi.scale = Vector3.ONE * 0.2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.85, 0.35, 1.0, 0.70)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mi.material_override = mat
	_projectiles_root.add_child(mi)
	_splash_fx.append({"node": mi, "mat": mat, "age": 0.0, "duration": 0.24})


func _step_splash_fx(dt: float) -> void:
	var kept: Array[Dictionary] = []
	for fx in _splash_fx:
		var node: MeshInstance3D = fx["node"]
		var age: float = float(fx["age"]) + dt
		var dur: float = float(fx["duration"])
		if age >= dur or node == null or not is_instance_valid(node):
			if node != null and is_instance_valid(node):
				node.queue_free()
			continue
		var t: float = clampf(age / dur, 0.0, 1.0)
		var sc: float = lerpf(0.25, 1.0, t)
		node.scale = Vector3(sc, 1.0, sc)
		var mat: StandardMaterial3D = fx["mat"]
		if mat != null:
			mat.albedo_color.a = lerpf(0.70, 0.0, t)
		fx["age"] = age
		kept.append(fx)
	_splash_fx = kept


func _step_pickups(dt: float) -> void:
	var pull_speed: float = 22.0
	if player_ship != null and player_ship.grid != null:
		pull_speed += float(player_ship.grid.stats.get("tractor_count", 0)) * 6.0

	var remaining: Array = []
	for pk in pickups:
		if pk == null or not is_instance_valid(pk):
			continue
		var consumed: bool = false
		if player_ship != null and not player_ship.destroyed and player_ship.is_pickup_in_tractor_zone(pk.position, pickups):
			pk.being_tractored = true
			var to_player := Vector3(player_ship.position.x - pk.position.x, 0.0, player_ship.position.z - pk.position.z)
			var dist: float = to_player.length()
			if dist <= TRACTOR_ATTACH_DISTANCE:
				var attach_res: Dictionary = player_ship.hot_attach_module(pk.module_id)
				if bool(attach_res.get("ok", false)):
					salvage_attached.emit(pk.module_id)
					sfx_event.emit("tractor_attach")
				else:
					credits_earned.emit(FULL_GRID_SALVAGE_CREDITS)
					sfx_event.emit("credits")
				pk.queue_free()
				consumed = true
			else:
				var pull_dir: Vector3 = to_player / maxf(dist, 0.001)
				pk.vel = pk.vel.lerp(pull_dir * pull_speed, clampf(8.0 * dt, 0.0, 1.0))
		else:
			pk.being_tractored = false

		if not consumed:
			pk.step(dt)
			if pk.age >= pk.lifetime:
				pk.queue_free()
			else:
				remaining.append(pk)

	pickups = remaining


func _on_ship_module_destroyed(ship: ShipActor, detached_modules: Array[Dictionary], world_pos: Vector3) -> void:
	if not ship.is_player:
		var idx: int = 0
		for d in detached_modules:
			var mid: String = String(d.get("module_id", ""))
			if mid.is_empty() or mid == "core":
				continue
			var ang: float = float(idx) * 2.3 + randf_range(-0.4, 0.4)
			var scatter_vel := Vector3(cos(ang), 0.0, sin(ang)) * randf_range(4.5, 7.5)
			spawn_salvage(mid, world_pos, scatter_vel)
			idx += 1
	sfx_event.emit("part_break")


func _on_ship_destroyed(ship: ShipActor, drop_module_id: String) -> void:
	if ship.is_player:
		active = false
		if player_grid_ref != null and player_snapshot != null:
			player_grid_ref.restore_from(player_snapshot)
		sfx_event.emit("defeat")
		player_defeated.emit(current_sector_id)
		return

	if ship == boss_ship:
		boss_ship = null
	enemy_ships.erase(ship)

	var bounty: int = 12
	match ship.preset_id:
		"fighter":
			bounty = 18
		"interceptor":
			bounty = 22
		"bomber_wing":
			bounty = 26
		"sniper_frigate", "shield_barge":
			bounty = 28
		"cruiser":
			bounty = 30
		"boss_carrier":
			bounty = 60
		"boss_dreadnought":
			bounty = 100
		"boss_singularity":
			bounty = 130
		"boss_leviathan":
			bounty = 180
	credits_earned.emit(bounty)

	if not drop_module_id.is_empty():
		var ang: float = randf() * TAU
		var scatter_vel := Vector3(cos(ang), 0.0, sin(ang)) * 5.0
		spawn_salvage(drop_module_id, ship.position, scatter_vel)

	sfx_event.emit("ship_explode")
	ship.queue_free()


func _on_ship_module_hot_attached(_ship: ShipActor, _module_id: String, _origin: Vector2i, _rotation: int) -> void:
	pass


func _on_boss_phase_changed(ship: ShipActor, new_phase: int) -> void:
	if new_phase != 2 or ship == null or not is_instance_valid(ship) or ship.destroyed:
		return
	if ship.preset_id == "boss_singularity":
		var anom_pos: Vector3 = _clamp_spawn_pos(ship.position + Vector3(14.0, 0.0, 0.0))
		spawn_anomaly_typed("black_hole", anom_pos)
		sfx_event.emit("boss_spawn")
	elif ship.preset_id == "boss_leviathan":
		spawn_enemy("interceptor", _clamp_spawn_pos(ship.position + Vector3(-10.0, 0.0, 4.0)), false)
		spawn_enemy("interceptor", _clamp_spawn_pos(ship.position + Vector3(10.0, 0.0, 4.0)), false)
		sfx_event.emit("boss_spawn")


func _complete_sector() -> void:
	active = false
	if player_grid_ref != null:
		for uid_key in player_grid_ref.modules:
			var m: Dictionary = player_grid_ref.modules[uid_key]
			m["hp"] = float(m["max_hp"])
		player_grid_ref.recompute_stats()
	var reward_credits: int = int(current_sector_data.get("reward_credits", 80))
	var reward_modules: Array = current_sector_data.get("reward_modules", []).duplicate()
	sfx_event.emit("sector_clear")
	sector_cleared.emit(current_sector_id, reward_credits, reward_modules)


func _update_camera(dt: float) -> void:
	if _camera == null or player_ship == null:
		return
	var target := Vector3(player_ship.position.x, 42.0, player_ship.position.z + 5.9)
	_camera.position = _camera.position.lerp(target, clampf(6.0 * dt, 0.0, 1.0))
	_update_backdrop_position()


func _update_backdrop_position() -> void:
	if _space_backdrop != null and _camera != null:
		_space_backdrop.position = Vector3(_camera.position.x, -8.0, _camera.position.z)
		var mat := _space_backdrop.material_override as StandardMaterial3D
		if mat != null:
			mat.uv1_offset = Vector3(_camera.position.x * 0.004, _camera.position.z * 0.004, 0.0)


func get_player_ship() -> ShipActor:
	return player_ship


func get_boss_ship() -> ShipActor:
	return boss_ship


func get_enemy_ships() -> Array[ShipActor]:
	return enemy_ships


func get_anomalies() -> Array:
	return anomalies


func get_pickups() -> Array:
	return pickups


func get_projectiles() -> Array[Dictionary]:
	return projectiles
