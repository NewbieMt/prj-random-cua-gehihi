class_name Main
extends Node

enum Mode { GALAXY, HANGAR, COMBAT }

const BGM_HANGAR_PATH: String = "res://assets/audio/bgm_hangar.mp3"
const BGM_COMBAT_PATH: String = "res://assets/audio/bgm_combat.mp3"
const BGM_BOSS_PATH: String = "res://assets/audio/bgm_boss.mp3"
const SFX_MIX_RATE: int = 22050

var mode: Mode = Mode.GALAXY
var player_grid: ShipGrid = null
var owned_hulls: Array[String] = ["viper"]
var credits: int = 100
var inventory: Dictionary = {
	"armor": 1,
	"cannon": 1,
}
var cleared_sectors: Dictionary = {}
var selected_sector_id: String = "SEC-01"
var outer_ring_unlocked: bool = false

var combat_world: CombatWorld = null
var ui_layer: CanvasLayer = null
var safe_margin: MarginContainer = null
var galaxy_ui: GalaxyUI = null
var hangar_ui: HangarUI = null
var combat_hud: CombatHUD = null
var bgm_player: AudioStreamPlayer = null
var sfx_player: AudioStreamPlayer = null

var _current_bgm_path: String = ""
var _sfx_cache: Dictionary = {}
var _signals_wired: bool = false


func _ready() -> void:
	_ensure_nodes()
	if player_grid == null:
		player_grid = GameData.create_player_starter_grid()
	_wire_signals()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	update_safe_area()
	enter_galaxy()


func _exit_tree() -> void:
	if bgm_player != null:
		bgm_player.stop()
		bgm_player.stream = null
	if sfx_player != null:
		sfx_player.stop()
		sfx_player.stream = null


func _ensure_nodes() -> void:
	if combat_world == null:
		combat_world = get_node_or_null("CombatWorld") as CombatWorld
	if ui_layer == null:
		ui_layer = get_node_or_null("UILayer") as CanvasLayer
	if safe_margin == null and ui_layer != null:
		safe_margin = ui_layer.get_node_or_null("SafeMargin") as MarginContainer
	if safe_margin != null:
		if galaxy_ui == null:
			galaxy_ui = safe_margin.get_node_or_null("GalaxyUI") as GalaxyUI
		if hangar_ui == null:
			hangar_ui = safe_margin.get_node_or_null("HangarUI") as HangarUI
		if combat_hud == null:
			combat_hud = safe_margin.get_node_or_null("CombatHUD") as CombatHUD
	if bgm_player == null:
		bgm_player = get_node_or_null("BgmPlayer") as AudioStreamPlayer
	if sfx_player == null:
		sfx_player = get_node_or_null("SfxPlayer") as AudioStreamPlayer


func _wire_signals() -> void:
	if _signals_wired:
		return
	_signals_wired = true

	if galaxy_ui != null:
		galaxy_ui.sector_selected.connect(func(sid: String) -> void:
			selected_sector_id = sid
			_play_sfx("ui_click")
		)
		galaxy_ui.open_hangar_requested.connect(func() -> void:
			_play_sfx("ui_click")
			enter_hangar()
		)
		galaxy_ui.launch_sector_requested.connect(func(sid: String) -> void:
			_play_sfx("ui_click")
			start_combat(sid)
		)

	if hangar_ui != null:
		hangar_ui.galaxy_requested.connect(func() -> void:
			_play_sfx("ui_click")
			enter_galaxy()
		)
		hangar_ui.launch_requested.connect(func() -> void:
			_play_sfx("ui_click")
			start_combat(selected_sector_id)
		)
		hangar_ui.buy_module_requested.connect(_on_hangar_buy_module)
		hangar_ui.unlock_outer_ring_requested.connect(_on_hangar_unlock_outer_ring)
		hangar_ui.hull_switch_requested.connect(_on_hull_switch_requested)
		hangar_ui.grid_modified.connect(func() -> void:
			_play_sfx("ui_click")
		)

	if combat_hud != null:
		combat_hud.abort_requested.connect(_on_combat_abort)
		combat_hud.return_hangar_requested.connect(func() -> void:
			_play_sfx("ui_click")
			enter_hangar()
		)
		combat_hud.return_galaxy_requested.connect(func() -> void:
			_play_sfx("ui_click")
			enter_galaxy()
		)

	if combat_world != null:
		combat_world.wave_changed.connect(_on_combat_wave_changed)
		combat_world.sector_cleared.connect(_on_combat_sector_cleared)
		combat_world.player_defeated.connect(_on_combat_player_defeated)
		combat_world.salvage_attached.connect(_on_combat_salvage_attached)
		combat_world.credits_earned.connect(_on_combat_credits_earned)
		combat_world.sfx_event.connect(_play_sfx)


func _process(_delta: float) -> void:
	if mode != Mode.COMBAT or combat_world == null:
		return
	if combat_world.active and combat_world.player_ship != null and combat_hud != null:
		var ctrl: Dictionary = combat_hud.get_control_state(combat_world.player_ship.position, combat_world)
		combat_world.set_player_input(
			ctrl["move_vec"],
			ctrl["aim_world"],
			ctrl["has_aim_world"],
			ctrl["fire_held"],
			ctrl["tractor_held"],
			ctrl["touch_mode"]
		)
	_update_combat_hud_now()


func _update_combat_hud_now() -> void:
	if combat_hud == null or combat_world == null:
		return
	var sh_hp: float = -1.0
	var sh_max: float = -1.0
	if combat_world.has_method("get_shield_hp"):
		sh_hp = float(combat_world.call("get_shield_hp"))
	if combat_world.has_method("get_shield_max"):
		sh_max = float(combat_world.call("get_shield_max"))
	if (sh_hp < 0.0 or sh_max < 0.0) and combat_world.player_ship != null:
		var p: ShipActor = combat_world.player_ship
		if p.has_method("get_shield_hp"):
			sh_hp = float(p.call("get_shield_hp"))
		elif p.get("shield_hp") != null:
			sh_hp = float(p.get("shield_hp"))
		if p.has_method("get_shield_max"):
			sh_max = float(p.call("get_shield_max"))
		elif p.grid != null:
			sh_max = float(p.grid.stats.get("shield_max", 0.0))
	combat_hud.update_hud(combat_world, credits, sh_hp, sh_max)


func enter_galaxy() -> void:
	_ensure_nodes()
	mode = Mode.GALAXY
	if combat_world != null:
		combat_world.clear_world()
		combat_world.visible = false
	if galaxy_ui != null:
		galaxy_ui.visible = true
		galaxy_ui.set_state(selected_sector_id, cleared_sectors, credits)
	if hangar_ui != null:
		hangar_ui.visible = false
	if combat_hud != null:
		combat_hud.visible = false
		combat_hud.hide_result()
		combat_hud.reset_touch_state()
	_play_bgm(BGM_HANGAR_PATH)


func enter_hangar() -> void:
	_ensure_nodes()
	mode = Mode.HANGAR
	if combat_world != null:
		combat_world.clear_world()
		combat_world.visible = false
	if galaxy_ui != null:
		galaxy_ui.visible = false
	if hangar_ui != null:
		hangar_ui.visible = true
		hangar_ui.set_state(player_grid, inventory, credits, selected_sector_id, outer_ring_unlocked, owned_hulls)
	if combat_hud != null:
		combat_hud.visible = false
		combat_hud.hide_result()
		combat_hud.reset_touch_state()
	_play_bgm(BGM_HANGAR_PATH)


func start_combat(sector_id: String = "") -> void:
	_ensure_nodes()
	if not sector_id.is_empty():
		selected_sector_id = sector_id
	mode = Mode.COMBAT
	if galaxy_ui != null:
		galaxy_ui.visible = false
	if hangar_ui != null:
		hangar_ui.visible = false
	if combat_hud != null:
		combat_hud.visible = true
		combat_hud.hide_result()
		combat_hud.reset_touch_state()
	if combat_world != null:
		combat_world.visible = true
		combat_world.start_sector(selected_sector_id, player_grid)
	_update_combat_hud_now()
	_play_bgm(BGM_COMBAT_PATH)


func _on_hangar_buy_module(module_id: String) -> void:
	var def: Dictionary = GameData.get_module(module_id)
	if def.is_empty():
		return
	var cost: int = int(def.get("cost", 0))
	if credits < cost:
		return
	credits -= cost
	inventory[module_id] = int(inventory.get(module_id, 0)) + 1
	if hangar_ui != null:
		hangar_ui.select_module(module_id)
		hangar_ui.set_state(player_grid, inventory, credits, selected_sector_id, outer_ring_unlocked, owned_hulls)
	_play_sfx("credits")


func _on_hangar_unlock_outer_ring() -> void:
	if outer_ring_unlocked or credits < HangarUI.OUTER_RING_COST:
		return
	credits -= HangarUI.OUTER_RING_COST
	outer_ring_unlocked = true
	if player_grid != null:
		player_grid.unlock_outer_ring()
	if hangar_ui != null:
		hangar_ui.set_state(player_grid, inventory, credits, selected_sector_id, outer_ring_unlocked, owned_hulls)
	_play_sfx("tractor_attach")


func _on_hull_switch_requested(hull_id: String) -> void:
	var hull_def: Dictionary = GameData.get_hull(hull_id)
	if hull_def.is_empty():
		return
	if player_grid != null and player_grid.hull_id == hull_id:
		return
	var is_owned: bool = owned_hulls.has(hull_id)
	if not is_owned:
		var cost: int = int(hull_def.get("cost", 0))
		if credits < cost:
			return
		credits -= cost
		owned_hulls.append(hull_id)
	if player_grid != null:
		for uid_key in player_grid.modules:
			var mod: Dictionary = player_grid.modules[uid_key]
			var mid: String = String(mod["module_id"])
			if mid != "core":
				inventory[mid] = int(inventory.get(mid, 0)) + 1
	player_grid = GameData.create_hull_grid(hull_id)
	if outer_ring_unlocked:
		player_grid.unlock_outer_ring()
	if hangar_ui != null:
		hangar_ui.set_state(player_grid, inventory, credits, selected_sector_id, outer_ring_unlocked, owned_hulls)
	_play_sfx("ui_click" if is_owned else "tractor_attach")


func _on_combat_abort() -> void:
	if combat_world != null and combat_world.active and player_grid != null and combat_world.player_snapshot != null:
		player_grid.restore_from(combat_world.player_snapshot)
	_play_sfx("ui_click")
	enter_galaxy()


func _on_combat_wave_changed(current_wave: int, total_waves: int, is_boss_wave: bool) -> void:
	if is_boss_wave:
		_play_bgm(BGM_BOSS_PATH)
	if combat_hud != null:
		if is_boss_wave:
			combat_hud.show_toast("WAVE %d/%d - BOSS" % [current_wave, total_waves], 2.4)
		else:
			combat_hud.show_toast("WAVE %d/%d" % [current_wave, total_waves], 1.8)


func _on_combat_sector_cleared(sector_id: String, reward_credits: int, reward_modules: Array) -> void:
	cleared_sectors[sector_id] = true
	credits += reward_credits
	var mod_names: Array[String] = []
	for raw_id in reward_modules:
		var mid: String = String(raw_id)
		inventory[mid] = int(inventory.get(mid, 0)) + 1
		var def: Dictionary = GameData.get_module(mid)
		mod_names.append(String(def.get("label", mid.to_upper())))
	if combat_hud != null:
		var mod_str: String = ", ".join(mod_names) if not mod_names.is_empty() else "NONE"
		_update_combat_hud_now()
		combat_hud.show_result(true, sector_id, "+%d CR | +%s" % [reward_credits, mod_str])


func _on_combat_player_defeated(sector_id: String) -> void:
	if combat_hud != null:
		_update_combat_hud_now()
		combat_hud.show_result(false, sector_id, "GRID RESTORED")


func _on_combat_salvage_attached(module_id: String) -> void:
	if combat_hud != null:
		var def: Dictionary = GameData.get_module(module_id)
		combat_hud.show_toast("+ATTACHED: %s" % String(def.get("label", module_id.to_upper())), 1.8)


func _on_combat_credits_earned(amount: int) -> void:
	credits += amount
	if combat_hud != null and amount == CombatWorld.FULL_GRID_SALVAGE_CREDITS:
		combat_hud.show_toast("+%d CR (GRID FULL)" % amount, 1.5)


func _on_viewport_size_changed() -> void:
	update_safe_area()


func update_safe_area(synthetic_safe_rect: Rect2i = Rect2i(), synthetic_win_size: Vector2i = Vector2i()) -> void:
	_ensure_nodes()
	if safe_margin == null:
		return

	var use_synthetic: bool = (synthetic_safe_rect.size.x > 0 and synthetic_safe_rect.size.y > 0)
	var win_size: Vector2i = synthetic_win_size
	if win_size.x <= 0 or win_size.y <= 0:
		win_size = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		var vp_fallback := get_viewport()
		if vp_fallback != null:
			var vr: Vector2 = vp_fallback.get_visible_rect().size
			win_size = Vector2i(int(vr.x), int(vr.y))
	if win_size.x <= 0 or win_size.y <= 0:
		return

	var win_rect: Rect2i
	var safe_rect: Rect2i
	if use_synthetic:
		win_rect = Rect2i(Vector2i.ZERO, win_size)
		safe_rect = synthetic_safe_rect
	else:
		win_rect = Rect2i(DisplayServer.window_get_position(), win_size)
		safe_rect = DisplayServer.get_display_safe_area()
		if safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
			safe_rect = win_rect

	var clipped: Rect2i = safe_rect.intersection(win_rect)
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		clipped = win_rect

	var left_px: int = maxi(0, clipped.position.x - win_rect.position.x)
	var top_px: int = maxi(0, clipped.position.y - win_rect.position.y)
	var right_px: int = maxi(0, (win_rect.position.x + win_rect.size.x) - (clipped.position.x + clipped.size.x))
	var bottom_px: int = maxi(0, (win_rect.position.y + win_rect.size.y) - (clipped.position.y + clipped.size.y))

	var vp := get_viewport()
	var vp_size: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(win_size)
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(win_size)

	var scale_x: float = vp_size.x / float(win_size.x)
	var scale_y: float = vp_size.y / float(win_size.y)

	safe_margin.add_theme_constant_override("margin_left", int(ceil(float(left_px) * scale_x)))
	safe_margin.add_theme_constant_override("margin_top", int(ceil(float(top_px) * scale_y)))
	safe_margin.add_theme_constant_override("margin_right", int(ceil(float(right_px) * scale_x)))
	safe_margin.add_theme_constant_override("margin_bottom", int(ceil(float(bottom_px) * scale_y)))


func _play_bgm(path: String) -> void:
	if bgm_player == null or path == _current_bgm_path:
		return
	if not ResourceLoader.exists(path):
		return
	var stream := ResourceLoader.load(path) as AudioStream
	if stream == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
	_current_bgm_path = path
	bgm_player.stream = stream
	bgm_player.volume_db = -10.0
	if AudioServer.get_driver_name() != "Dummy":
		bgm_player.play()


func _play_sfx(event_name: String) -> void:
	if sfx_player == null:
		return
	var wav: AudioStreamWAV = _get_or_create_sfx(event_name)
	if wav == null:
		return
	sfx_player.stream = wav
	sfx_player.volume_db = -10.0
	if AudioServer.get_driver_name() != "Dummy":
		sfx_player.play()


func _get_or_create_sfx(event_name: String) -> AudioStreamWAV:
	if _sfx_cache.has(event_name):
		return _sfx_cache[event_name] as AudioStreamWAV

	var f0: float = 440.0
	var f1: float = 440.0
	var dur: float = 0.08
	var amp: float = 0.30
	match event_name:
		"shoot_cannon":
			f0 = 320.0; f1 = 110.0; dur = 0.08; amp = 0.28
		"shoot_laser":
			f0 = 880.0; f1 = 360.0; dur = 0.10; amp = 0.26
		"hit_module":
			f0 = 210.0; f1 = 95.0; dur = 0.06; amp = 0.25
		"part_break":
			f0 = 180.0; f1 = 60.0; dur = 0.16; amp = 0.35
		"ship_explode":
			f0 = 140.0; f1 = 42.0; dur = 0.24; amp = 0.40
		"tractor_attach":
			f0 = 480.0; f1 = 880.0; dur = 0.14; amp = 0.30
		"credits":
			f0 = 660.0; f1 = 990.0; dur = 0.11; amp = 0.26
		"wave_clear":
			f0 = 520.0; f1 = 780.0; dur = 0.18; amp = 0.30
		"boss_spawn":
			f0 = 160.0; f1 = 90.0; dur = 0.28; amp = 0.38
		"sector_clear":
			f0 = 523.0; f1 = 1046.0; dur = 0.26; amp = 0.34
		"defeat":
			f0 = 260.0; f1 = 85.0; dur = 0.28; amp = 0.36
		"ui_click":
			f0 = 620.0; f1 = 740.0; dur = 0.04; amp = 0.18

	var wav := _synth_wav_chirp(f0, f1, dur, amp)
	_sfx_cache[event_name] = wav
	return wav


func _synth_wav_chirp(freq_start: float, freq_end: float, duration: float, amplitude: float) -> AudioStreamWAV:
	var sample_count: int = maxi(64, int(round(duration * float(SFX_MIX_RATE))))
	var pcm := PackedByteArray()
	pcm.resize(sample_count * 2)
	var phase: float = 0.0
	for i in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var freq: float = lerpf(freq_start, freq_end, t)
		var env: float = (1.0 - t) * (1.0 - t)
		phase += TAU * freq / float(SFX_MIX_RATE)
		var val: int = clampi(int(round(sin(phase) * env * amplitude * 32767.0)), -32767, 32767)
		pcm.encode_s16(i * 2, val)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SFX_MIX_RATE
	wav.stereo = false
	wav.data = pcm
	return wav
