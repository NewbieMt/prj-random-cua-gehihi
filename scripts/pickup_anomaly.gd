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
	static var _bh_scene_cache: PackedScene = null

	var center: Vector3 = Vector3.ZERO
	var outer_radius: float = GravityMath.DEFAULT_OUTER_RADIUS
	var event_horizon_radius: float = GravityMath.DEFAULT_EVENT_HORIZON_RADIUS
	var gravity_strength: float = GravityMath.DEFAULT_GRAVITY_STRENGTH
	var time_dilation_min: float = GravityMath.DEFAULT_TIME_DILATION_MIN
	var visual_root: Node3D = null


	static func _load_black_hole() -> PackedScene:
		if _bh_scene_cache != null:
			return _bh_scene_cache
		if ResourceLoader.exists(GameData.BLACK_HOLE_MODEL_PATH):
			var res: Resource = ResourceLoader.load(GameData.BLACK_HOLE_MODEL_PATH)
			if res is PackedScene:
				_bh_scene_cache = res
				return res
		return null


	func setup(
		p_center: Vector3,
		p_outer_radius: float = GravityMath.DEFAULT_OUTER_RADIUS,
		p_eh_radius: float = GravityMath.DEFAULT_EVENT_HORIZON_RADIUS,
		p_strength: float = GravityMath.DEFAULT_GRAVITY_STRENGTH,
		p_td_min: float = GravityMath.DEFAULT_TIME_DILATION_MIN
	) -> void:
		center = Vector3(p_center.x, 0.0, p_center.z)
		position = center
		outer_radius = p_outer_radius
		event_horizon_radius = p_eh_radius
		gravity_strength = p_strength
		time_dilation_min = p_td_min
		name = "GravityAnomaly"

		for child in get_children():
			remove_child(child)
			child.queue_free()

		var col := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = event_horizon_radius
		col.shape = sphere
		add_child(col)

		visual_root = Node3D.new()
		visual_root.name = "Visual"
		add_child(visual_root)

		var packed: PackedScene = _load_black_hole()
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				var scale_factor: float = event_horizon_radius / 1.5
				inst.scale = Vector3.ONE * scale_factor
			visual_root.add_child(inst)
		else:
			var core_mesh := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = event_horizon_radius * 0.85
			sph.height = event_horizon_radius * 1.7
			core_mesh.mesh = sph
			var black_mat := StandardMaterial3D.new()
			black_mat.albedo_color = Color.BLACK
			black_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			core_mesh.material_override = black_mat
			visual_root.add_child(core_mesh)

			var disk := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = event_horizon_radius * 1.05
			torus.outer_radius = event_horizon_radius * 1.8
			disk.mesh = torus
			disk.rotation_degrees = Vector3(12.0, 0.0, 8.0)
			var disk_mat := StandardMaterial3D.new()
			disk_mat.albedo_color = Color(1.0, 0.55, 0.15)
			disk_mat.emission_enabled = true
			disk_mat.emission = Color(1.0, 0.50, 0.15)
			disk_mat.emission_energy_multiplier = 2.5
			disk.material_override = disk_mat
			visual_root.add_child(disk)

		var boundary := MeshInstance3D.new()
		boundary.name = "GravityBoundaryRing"
		var b_torus := TorusMesh.new()
		b_torus.inner_radius = maxf(outer_radius - 0.14, 0.5)
		b_torus.outer_radius = outer_radius
		b_torus.rings = 48
		b_torus.ring_segments = 6
		boundary.mesh = b_torus
		boundary.position = Vector3(0.0, -0.15, 0.0)
		var b_mat := StandardMaterial3D.new()
		b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b_mat.albedo_color = Color(0.40, 0.60, 1.00, 0.25)
		b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		boundary.material_override = b_mat
		add_child(boundary)


	func step(dt: float) -> void:
		center = Vector3(position.x, 0.0, position.z)
		if visual_root != null:
			visual_root.rotation.y += 0.45 * dt
