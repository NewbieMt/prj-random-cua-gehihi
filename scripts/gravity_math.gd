class_name GravityMath
extends RefCounted

const DEFAULT_OUTER_RADIUS: float = 18.0
const DEFAULT_EVENT_HORIZON_RADIUS: float = 2.6
const DEFAULT_GRAVITY_STRENGTH: float = 160.0
const DEFAULT_TIME_DILATION_MIN: float = 0.35
const EPSILON_LEN_SQ: float = 1e-4


static func _get_val(a: Variant, key: String, default_val: Variant) -> Variant:
	if a is Dictionary:
		return a.get(key, default_val)
	if a is Object:
		var v: Variant = a.get(key)
		if v != null:
			return v
	return default_val


static func _anomaly_center(a: Variant) -> Vector3:
	if a is Dictionary:
		var c: Vector3 = a.get("center", Vector3.ZERO)
		return Vector3(c.x, 0.0, c.z)
	if a is Node3D:
		var p: Vector3 = a.global_position
		return Vector3(p.x, 0.0, p.z)
	if a is Object:
		var c: Variant = a.get("center")
		if c is Vector3:
			return Vector3(c.x, 0.0, c.z)
	return Vector3.ZERO


static func dist_xz(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


static func get_time_dilation(pos: Vector3, anomalies: Array) -> float:
	var slow_min: float = 1.0
	var has_slow: bool = false
	var haste_max: float = 1.0
	var has_haste: bool = false
	for a in anomalies:
		var center: Vector3 = _anomaly_center(a)
		var outer_r: float = float(_get_val(a, "outer_radius", DEFAULT_OUTER_RADIUS))
		var eh_r: float = float(_get_val(a, "event_horizon_radius", DEFAULT_EVENT_HORIZON_RADIUS))
		var td_min: float = float(_get_val(a, "time_dilation_min", DEFAULT_TIME_DILATION_MIN))
		var d: float = dist_xz(pos, center)
		if d < outer_r:
			var t: float = clampf((d - eh_r) / maxf(outer_r - eh_r, 0.01), 0.0, 1.0)
			var factor: float = lerpf(td_min, 1.0, t)
			if factor < 1.0:
				has_slow = true
				slow_min = minf(slow_min, factor)
			elif factor > 1.0:
				has_haste = true
				haste_max = maxf(haste_max, factor)
	if has_slow and has_haste:
		return slow_min * haste_max
	if has_slow:
		return slow_min
	if has_haste:
		return haste_max
	return 1.0


static func should_absorb_projectile(pos: Vector3, anomalies: Array) -> bool:
	for a in anomalies:
		var eh_r: float = float(_get_val(a, "event_horizon_radius", DEFAULT_EVENT_HORIZON_RADIUS))
		var g_str: float = float(_get_val(a, "gravity_strength", DEFAULT_GRAVITY_STRENGTH))
		if eh_r <= 0.0 or g_str <= 0.0:
			continue
		var center: Vector3 = _anomaly_center(a)
		if dist_xz(pos, center) <= eh_r:
			return true
	return false


static func step_projectile_velocity(pos: Vector3, vel: Vector3, dt_local: float, anomalies: Array) -> Vector3:
	var out_vel := Vector3(vel.x, 0.0, vel.z)
	for a in anomalies:
		var g_str: float = float(_get_val(a, "gravity_strength", DEFAULT_GRAVITY_STRENGTH))
		if g_str <= 0.0:
			continue
		var center: Vector3 = _anomaly_center(a)
		var outer_r: float = float(_get_val(a, "outer_radius", DEFAULT_OUTER_RADIUS))
		var eh_r: float = float(_get_val(a, "event_horizon_radius", DEFAULT_EVENT_HORIZON_RADIUS))
		var r_vec := Vector3(center.x - pos.x, 0.0, center.z - pos.z)
		var len_sq: float = r_vec.length_squared()
		if len_sq < EPSILON_LEN_SQ:
			continue
		var dist_raw: float = sqrt(len_sq)
		if dist_raw < outer_r:
			var d: float = maxf(dist_raw, eh_r)
			var accel: Vector3 = r_vec.normalized() * (g_str * 2.2 / (d * d * 0.12 + 1.0))
			out_vel += accel * dt_local
	return out_vel


static func step_ship_gravity(pos: Vector3, vel: Vector3, dt_local: float, anomalies: Array) -> Dictionary:
	var out_vel := Vector3(vel.x, 0.0, vel.z)
	var total_damage: float = 0.0
	var repulsed: bool = false
	for a in anomalies:
		var g_str: float = float(_get_val(a, "gravity_strength", DEFAULT_GRAVITY_STRENGTH))
		if g_str <= 0.0:
			continue
		var center: Vector3 = _anomaly_center(a)
		var outer_r: float = float(_get_val(a, "outer_radius", DEFAULT_OUTER_RADIUS))
		var eh_r: float = float(_get_val(a, "event_horizon_radius", DEFAULT_EVENT_HORIZON_RADIUS))
		var r_vec := Vector3(center.x - pos.x, 0.0, center.z - pos.z)
		var len_sq: float = r_vec.length_squared()
		var d: float = sqrt(len_sq)
		if d < outer_r:
			if len_sq >= EPSILON_LEN_SQ:
				var r_dir: Vector3 = r_vec.normalized()
				var d_eff: float = maxf(d, eh_r)
				var g_accel: Vector3 = r_dir * (g_str / (d_eff * d_eff * 0.15 + 1.5))
				out_vel += g_accel * dt_local
				if out_vel.length_squared() >= EPSILON_LEN_SQ and d < outer_r * 0.85 and d > eh_r * 1.15:
					var tang: float = absf(r_dir.cross(out_vel).y)
					if tang > 1.5:
						out_vel += out_vel.normalized() * (g_str * 0.16 / maxf(d, 3.0)) * dt_local
			if eh_r > 0.0 and d <= eh_r:
				var away := Vector3.FORWARD
				if len_sq >= EPSILON_LEN_SQ:
					away = (-r_vec).normalized()
				var bounce_speed: float = maxf(out_vel.length(), 8.0)
				out_vel = away * bounce_speed
				total_damage += 12.0 * dt_local
				repulsed = true
	return {
		"vel": out_vel,
		"damage": total_damage,
		"repulsed": repulsed,
	}


static func compute_pulsar_pulse_impulse(pos: Vector3, pulse_center: Vector3, pulse_radius: float, strength: float) -> Vector3:
	if pulse_radius <= 0.0 or strength <= 0.0:
		return Vector3.ZERO
	var diff := Vector3(pos.x - pulse_center.x, 0.0, pos.z - pulse_center.z)
	var len_sq: float = diff.length_squared()
	if len_sq >= pulse_radius * pulse_radius:
		return Vector3.ZERO
	var dir := Vector3.FORWARD
	if len_sq >= EPSILON_LEN_SQ:
		dir = diff.normalized()
	var d: float = sqrt(len_sq)
	var falloff: float = clampf(1.0 - d / pulse_radius, 0.15, 1.0)
	return dir * (strength * falloff)


static func try_wormhole_teleport(pos: Vector3, vel: Vector3, portals: Array, cooldown_left: float) -> Dictionary:
	var flat_pos := Vector3(pos.x, 0.0, pos.z)
	var flat_vel := Vector3(vel.x, 0.0, vel.z)
	if cooldown_left > 0.0:
		return {"teleported": false, "new_pos": flat_pos, "new_vel": flat_vel}
	for p in portals:
		var linked: Variant = _get_val(p, "linked_portal", null)
		if linked == null:
			continue
		if linked is Object and not is_instance_valid(linked):
			continue
		if linked is Dictionary and not (linked as Dictionary).has("center"):
			continue
		var center: Vector3 = _anomaly_center(p)
		var portal_r: float = float(_get_val(p, "portal_radius", _get_val(p, "event_horizon_radius", 3.0)))
		if portal_r <= 0.0:
			continue
		if dist_xz(flat_pos, center) <= portal_r:
			var dest_center: Vector3 = Vector3(linked.x, 0.0, linked.z) if linked is Vector3 else _anomaly_center(linked)
			var dest_r: float = float(_get_val(linked, "portal_radius", _get_val(linked, "event_horizon_radius", portal_r))) if not (linked is Vector3) else portal_r
			var exit_dir := Vector3.FORWARD
			if flat_vel.length_squared() >= EPSILON_LEN_SQ:
				exit_dir = flat_vel.normalized()
			var exit_offset: float = maxf(dest_r + 1.0, 2.0)
			return {
				"teleported": true,
				"new_pos": dest_center + exit_dir * exit_offset,
				"new_vel": flat_vel,
			}
	return {"teleported": false, "new_pos": flat_pos, "new_vel": flat_vel}
