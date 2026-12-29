class_name PickupAnomaly
extends RefCounted


class SalvagePickup extends Area3D:
	static var _scene_cache: Dictionary = {}

	var module_id: String = "armor"
	var vel: Vector3 = Vector3.ZERO
	var age: float = 0.0
	var lifetime: float = 40.0
	var spin_speed: float = 1.8
	var being_tractored: bool = false
	var visual_root: Node3D = null


	static func _load_model(path: String) -> PackedScene:
		if _scene_cache.has(path):
			return _scene_cache[path]
		if ResourceLoader.exists(path):
			var res: Resource = ResourceLoader.load(path)
			if res is PackedScene:
				_scene_cache[path] = res
				return res
		return null


	func setup(p_module_id: String, p_pos: Vector3, p_vel: Vector3 = Vector3.ZERO) -> void:
		module_id = p_module_id
		position = Vector3(p_pos.x, 0.0, p_pos.z)
		vel = Vector3(p_vel.x, 0.0, p_vel.z)
		age = 0.0
		being_tractored = false
		name = "Salvage_%s" % p_module_id

		for child in get_children():
			remove_child(child)
			child.queue_free()

		var col := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.85
		col.shape = sphere
		add_child(col)

		visual_root = Node3D.new()
		visual_root.name = "Visual"
		add_child(visual_root)

		var def: Dictionary = GameData.get_module(p_module_id)
		var model_path: String = String(def.get("model_path", ""))
		var packed: PackedScene = _load_model(model_path) if not model_path.is_empty() else null
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				inst.scale = Vector3.ONE * 0.72
			visual_root.add_child(inst)
		else:
			var fallback := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.65, 0.35, 0.65)
			fallback.mesh = box
			var mat := StandardMaterial3D.new()
			mat.albedo_color = def.get("color", Color(0.25, 0.95, 0.75))
			fallback.material_override = mat
			visual_root.add_child(fallback)

		var halo := MeshInstance3D.new()
		halo.name = "PickupHalo"
		var ring := TorusMesh.new()
		ring.inner_radius = 0.62
		ring.outer_radius = 0.76
		halo.mesh = ring
		halo.position = Vector3(0.0, -0.1, 0.0)
		var halo_mat := StandardMaterial3D.new()
		halo_mat.albedo_color = Color(0.20, 0.95, 0.82, 0.85)
		halo_mat.emission_enabled = true
		halo_mat.emission = Color(0.20, 0.95, 0.82)
		halo_mat.emission_energy_multiplier = 1.6
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo.material_override = halo_mat
		visual_root.add_child(halo)


	func step(dt: float) -> void:
		age += dt
		if not being_tractored:
			vel *= exp(-1.5 * dt)
		vel.y = 0.0
		position += vel * dt
		position.y = 0.0
		if visual_root != null:
			visual_root.rotation.y += spin_speed * dt


class GravityAnomaly extends Area3D:
	static var _model_cache: Dictionary = {}

	var anomaly_type: String = "black_hole"
	var center: Vector3 = Vector3.ZERO
	var outer_radius: float = GravityMath.DEFAULT_OUTER_RADIUS
	var event_horizon_radius: float = GravityMath.DEFAULT_EVENT_HORIZON_RADIUS
	var gravity_strength: float = GravityMath.DEFAULT_GRAVITY_STRENGTH
	var time_dilation_min: float = GravityMath.DEFAULT_TIME_DILATION_MIN
	var visual_root: Node3D = null

	# Binary Black Hole orbit parameters
	var orbit_center: Vector3 = Vector3.ZERO
	var orbit_radius: float = 0.0
	var orbit_angle: float = 0.0
	var orbit_speed: float = 0.0

	# Pulsar pulse parameters
	var pulse_timer: float = 0.0
	var pulse_interval: float = 4.5
	var pulse_radius: float = 20.0
	var pulse_strength: float = 18.0
	var _pulse_ring: MeshInstance3D = null
	var _pulse_ring_mat: StandardMaterial3D = null
	var _pulse_fx_timer: float = 0.0

	# Wormhole portal parameters
	var portal_radius: float = 3.0
	var linked_portal: GravityAnomaly = null


	static func _load_anomaly_model(path: String) -> PackedScene:
		if _model_cache.has(path):
			return _model_cache[path]
		if ResourceLoader.exists(path):
			var res: Resource = ResourceLoader.load(path)
			if res is PackedScene:
				_model_cache[path] = res
				return res
		return null


	static func _get_model_path_for_type(p_type: String) -> String:
		match p_type:
			"pulsar":
				return GameData.PULSAR_MODEL_PATH
			"time_vortex":
				return GameData.TIME_VORTEX_MODEL_PATH
			"wormhole_pair":
				return GameData.WORMHOLE_MODEL_PATH
			_:
				return GameData.BLACK_HOLE_MODEL_PATH


	static func _get_ring_color_for_type(p_type: String) -> Color:
		match p_type:
			"binary_black_hole":
				return Color(1.00, 0.55, 0.20, 0.28)
			"pulsar":
				return Color(0.25, 0.95, 1.00, 0.30)
			"time_vortex":
				return Color(0.30, 1.00, 0.55, 0.30)
			"wormhole_pair":
				return Color(0.85, 0.35, 1.00, 0.32)
			_:
				return Color(0.40, 0.60, 1.00, 0.25)


	func setup(
		p_center: Vector3,
		p_outer_radius: float = GravityMath.DEFAULT_OUTER_RADIUS,
		p_eh_radius: float = GravityMath.DEFAULT_EVENT_HORIZON_RADIUS,
		p_strength: float = GravityMath.DEFAULT_GRAVITY_STRENGTH,
		p_td_min: float = GravityMath.DEFAULT_TIME_DILATION_MIN,
		p_anomaly_type: String = "black_hole"
	) -> void:
		anomaly_type = p_anomaly_type
		center = Vector3(p_center.x, 0.0, p_center.z)
		position = center
		outer_radius = p_outer_radius
		event_horizon_radius = p_eh_radius
		gravity_strength = p_strength
		time_dilation_min = p_td_min

		orbit_center = center
		orbit_radius = 0.0
		orbit_angle = 0.0
		orbit_speed = 0.0
		pulse_timer = 0.0
		pulse_interval = 4.5
		pulse_radius = 20.0
		pulse_strength = 18.0
		_pulse_fx_timer = 0.0
		_pulse_ring = null
		_pulse_ring_mat = null
		portal_radius = 3.0
		linked_portal = null

		name = "GravityAnomaly_%s" % anomaly_type

		for child in get_children():
			remove_child(child)
			child.queue_free()

		var col := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = maxf(portal_radius if anomaly_type == "wormhole_pair" else event_horizon_radius, 0.5)
		col.shape = sphere
		add_child(col)

		visual_root = Node3D.new()
		visual_root.name = "Visual"
		add_child(visual_root)

		var model_path: String = _get_model_path_for_type(anomaly_type)
		var packed: PackedScene = _load_anomaly_model(model_path)
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				var ref_r: float = portal_radius if anomaly_type == "wormhole_pair" else maxf(event_horizon_radius, 2.0)
				var scale_factor: float = ref_r / 1.5
				inst.scale = Vector3.ONE * scale_factor
			visual_root.add_child(inst)
		else:
			var core_mesh := MeshInstance3D.new()
			var sph := SphereMesh.new()
			var vis_r: float = maxf(event_horizon_radius, 1.5)
			sph.radius = vis_r * 0.85
			sph.height = vis_r * 1.7
			core_mesh.mesh = sph
			var core_mat := StandardMaterial3D.new()
			core_mat.albedo_color = Color.BLACK if anomaly_type.find("black_hole") != -1 else _get_ring_color_for_type(anomaly_type)
			core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			core_mesh.material_override = core_mat
			visual_root.add_child(core_mesh)

		var boundary := MeshInstance3D.new()
		boundary.name = "GravityBoundaryRing"
		var b_torus := TorusMesh.new()
		b_torus.inner_radius = maxf(outer_radius - 0.16, 0.5)
		b_torus.outer_radius = maxf(outer_radius, 0.7)
		b_torus.rings = 48
		b_torus.ring_segments = 6
		boundary.mesh = b_torus
		boundary.position = Vector3(0.0, -0.15, 0.0)
		var b_mat := StandardMaterial3D.new()
		b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b_mat.albedo_color = _get_ring_color_for_type(anomaly_type)
		b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		boundary.material_override = b_mat
		add_child(boundary)

		if anomaly_type == "pulsar":
			_pulse_ring = MeshInstance3D.new()
			_pulse_ring.name = "PulsarPulseRing"
			var p_torus := TorusMesh.new()
			p_torus.inner_radius = maxf(pulse_radius - 0.35, 0.5)
			p_torus.outer_radius = pulse_radius
			p_torus.rings = 40
			p_torus.ring_segments = 6
			_pulse_ring.mesh = p_torus
			_pulse_ring.position = Vector3(0.0, 0.1, 0.0)
			_pulse_ring.scale = Vector3.ONE * 0.15
			_pulse_ring.visible = false
			_pulse_ring_mat = StandardMaterial3D.new()
			_pulse_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_pulse_ring_mat.albedo_color = Color(0.30, 0.95, 1.0, 0.75)
			_pulse_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_pulse_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_pulse_ring.material_override = _pulse_ring_mat
			add_child(_pulse_ring)


	func step(dt: float) -> bool:
		if anomaly_type == "binary_black_hole" and orbit_radius > 0.0 and absf(orbit_speed) > 1e-5:
			orbit_angle += orbit_speed * dt
			position = Vector3(
				orbit_center.x + cos(orbit_angle) * orbit_radius,
				0.0,
				orbit_center.z + sin(orbit_angle) * orbit_radius
			)
		center = Vector3(position.x, 0.0, position.z)
		if visual_root != null:
			var spin_rate: float = 1.2 if anomaly_type == "pulsar" else (0.85 if anomaly_type == "time_vortex" else 0.45)
			visual_root.rotation.y += spin_rate * dt

		if anomaly_type == "pulsar":
			if _pulse_fx_timer > 0.0 and _pulse_ring != null:
				_pulse_fx_timer = maxf(0.0, _pulse_fx_timer - dt)
				var t: float = clampf(1.0 - (_pulse_fx_timer / 0.55), 0.0, 1.0)
				var sc: float = lerpf(0.15, 1.0, t)
				_pulse_ring.scale = Vector3(sc, 1.0, sc)
				if _pulse_ring_mat != null:
					_pulse_ring_mat.albedo_color.a = lerpf(0.75, 0.0, t)
				if _pulse_fx_timer <= 0.0:
					_pulse_ring.visible = false
			pulse_timer += dt
			if pulse_timer >= pulse_interval:
				pulse_timer -= pulse_interval
				_pulse_fx_timer = 0.55
				if _pulse_ring != null:
					_pulse_ring.scale = Vector3(0.15, 1.0, 0.15)
					_pulse_ring.visible = true
				return true
		return false
