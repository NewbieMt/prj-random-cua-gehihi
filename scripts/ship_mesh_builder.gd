class_name ShipMeshBuilder
extends RefCounted

static var _scene_cache: Dictionary = {}


static func _load_module_scene(model_path: String) -> PackedScene:
	if _scene_cache.has(model_path):
		return _scene_cache[model_path]
	if ResourceLoader.exists(model_path):
		var res: Resource = ResourceLoader.load(model_path)
		if res is PackedScene:
			_scene_cache[model_path] = res
			return res
	return null


static func build_ship_visual(grid: ShipGrid, is_player: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "ShipVisual"
	root.set_meta("is_player", is_player)
	if grid == null:
		return root

	var team_color: Color = Color(0.15, 0.90, 1.00) if is_player else Color(1.00, 0.22, 0.25)

	for uid_key in grid.modules:
		var mod: Dictionary = grid.modules[uid_key]
		var module_id: String = String(mod["module_id"])
		var def: Dictionary = GameData.get_module(module_id)
		if def.is_empty():
			continue

		var mod_root := Node3D.new()
		mod_root.name = "Mod_%d_%s" % [int(mod["uid"]), module_id]
		var origin: Vector2i = mod["origin"]
		mod_root.position = Vector3(
			(float(origin.x) - float(GameData.CORE_POS.x)) * GameData.CELL_SIZE,
			0.0,
			(float(origin.y) - float(GameData.CORE_POS.y)) * GameData.CELL_SIZE
		)
		mod_root.rotation.y = -float(mod["rotation"]) * PI * 0.5
		mod_root.set_meta("uid", int(mod["uid"]))
		mod_root.set_meta("module_id", module_id)

		var model_path: String = String(def["model_path"])
		if module_id == "core" and is_player:
			var hull_def: Dictionary = GameData.get_hull(grid.hull_id)
			if not hull_def.is_empty() and hull_def.has("model"):
				model_path = String(hull_def["model"])
		var packed: PackedScene = _load_module_scene(model_path)
		if packed != null:
			var inst: Node = packed.instantiate()
			mod_root.add_child(inst)
		else:
			var fallback := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.85, 0.45, 0.85)
			fallback.mesh = box
			var mat := StandardMaterial3D.new()
			mat.albedo_color = def.get("color", Color.GRAY)
			fallback.material_override = mat
			mod_root.add_child(fallback)

		if module_id == "core":
			var marker := MeshInstance3D.new()
			marker.name = "TeamAccent"
			var ring := TorusMesh.new()
			ring.inner_radius = 0.42
			ring.outer_radius = 0.52
			marker.mesh = ring
			marker.position = Vector3(0.0, 0.36, 0.0)
			var accent_mat := StandardMaterial3D.new()
			accent_mat.albedo_color = team_color
			accent_mat.emission_enabled = true
			accent_mat.emission = team_color
			accent_mat.emission_energy_multiplier = 2.2
			marker.material_override = accent_mat
			mod_root.add_child(marker)

		root.add_child(mod_root)

	return root
