extends Node

## Root game controller for NEON ABYSS: global CJK theme, post-process shader, game states & upgrade queue.

enum GameState { TITLE, PLAYING, LEVEL_UP, PAUSED, GAME_OVER }

var state: GameState = GameState.TITLE
var arena: CombatArena = null
var hud: GameHUD = null
var _shader_mat: ShaderMaterial = null
var _hit_flash: float = 0.0
var _impact_flash: float = 0.0
var _injury_smooth: float = 0.0
var _shader_time: float = 0.0
var _pending_levelups: int = 0
var _current_choices: Array[Dictionary] = []
var _levelup_lock_timer: float = 0.0
var _upgrade_focus_idx: int = 1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_global_cjk_theme()

	arena = CombatArena.new()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)

	_setup_post_process_layer()

	hud = GameHUD.new()
	add_child(hud)

	_connect_signals()
	hud.show_title()
	AudioSfx.start_title_bgm()

func _apply_global_cjk_theme() -> void:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "STHeiti", "Microsoft YaHei", "Noto Sans CJK SC", "Sans-Serif"])
	var theme := Theme.new()
	theme.default_font = sf
	theme.default_font_size = 15
	get_tree().root.theme = theme

func _setup_post_process_layer() -> void:
	var pp_layer := CanvasLayer.new()
	pp_layer.layer = 10
	pp_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pp_layer)

	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := load("res://shaders/sanity_glitch.gdshader") as Shader
	if sh != null:
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = sh
		rect.material = _shader_mat
	pp_layer.add_child(rect)

func _connect_signals() -> void:
	hud.start_game_pressed.connect(_start_run)
	hud.restart_game_pressed.connect(_start_run)
	hud.resume_pressed.connect(_toggle_pause)
	hud.toggle_aim_pressed.connect(func() -> void:
		if state == GameState.PLAYING:
			arena.player.toggle_aim_mode()
	)
	hud.toggle_mute_pressed.connect(func() -> void:
		var muted_now: bool = AudioSfx.toggle_mute()
		hud.update_mute(muted_now)
	)
	hud.summon_boss_pressed.connect(func() -> void:
		if state == GameState.PAUSED:
			_toggle_pause()
		arena.force_spawn_boss()
	)
	hud.upgrade_chosen.connect(_on_upgrade_chosen)
	hud.upgrade_focus_changed.connect(func(idx: int) -> void: _upgrade_focus_idx = idx)
	hud.weapon_slot_clicked.connect(func(slot_idx: int) -> void:
		if state == GameState.PLAYING:
			arena.player.equip_primary_by_index(slot_idx, arena)
	)

	arena.player.hp_changed.connect(hud.update_hp)
	arena.player.san_changed.connect(hud.update_san)
	arena.player.xp_changed.connect(hud.update_xp)
	arena.player.aim_mode_changed.connect(hud.update_aim_mode)
	arena.player.primary_weapon_changed.connect(hud.update_primary_weapon)
	arena.player.combat_meters_changed.connect(hud.update_combat_meters)
	arena.player.level_up_requested.connect(_on_level_up_requested)
	arena.player.died.connect(func() -> void: _end_run(false))

	arena.wave_updated.connect(hud.update_wave)
	arena.boss_spawned.connect(hud.show_boss_bar)
	arena.boss_hp_updated.connect(hud.update_boss_bar)
	arena.boss_defeated.connect(func() -> void: _end_run(true))
	arena.banner_requested.connect(hud.show_banner)
	arena.hit_flash_requested.connect(func(v: float) -> void: _hit_flash = maxf(_hit_flash, v))
	arena.impact_flash_requested.connect(func(v: float) -> void: _impact_flash = maxf(_impact_flash, v))
	arena.chain_updated.connect(hud.update_chain)
	arena.style_updated.connect(hud.update_style_rank)
	arena.radar_updated.connect(hud.update_radar)

func _process(delta: float) -> void:
	_shader_time += delta
	_hit_flash = maxf(0.0, _hit_flash - delta * 2.6)
	_impact_flash = maxf(0.0, _impact_flash - delta * 15.0)
	if state == GameState.LEVEL_UP and _levelup_lock_timer > 0.0:
		_levelup_lock_timer = maxf(0.0, _levelup_lock_timer - delta)
		if hud != null and hud.has_method("set_upgrade_lock_progress"):
			hud.set_upgrade_lock_progress(1.0 - (_levelup_lock_timer / 0.45), _upgrade_focus_idx)
	var target_injury: float = 0.0
	if state != GameState.TITLE and arena != null and arena.player != null:
		var hp_ratio: float = clampf(arena.player.hp / maxf(arena.player.max_hp, 1.0), 0.0, 1.0)
		# Starts subtly below 65% HP, ramps smoothly toward 1.0 below 15% HP
		target_injury = clampf((0.65 - hp_ratio) / 0.50, 0.0, 1.0)
	_injury_smooth = lerpf(_injury_smooth, target_injury, minf(delta * 4.2, 1.0))

	if _shader_mat != null:
		var madness: float = arena.player.get_madness_ratio() if state != GameState.TITLE else 0.15
		_shader_mat.set_shader_parameter("madness", madness)
		_shader_mat.set_shader_parameter("injury", _injury_smooth)
		_shader_mat.set_shader_parameter("hit_flash", _hit_flash)
		_shader_mat.set_shader_parameter("impact_flash", _impact_flash)
		_shader_mat.set_shader_parameter("time_sec", _shader_time)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and state == GameState.PLAYING:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			arena.player.cycle_primary_weapon(-1, arena)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			arena.player.cycle_primary_weapon(1, arena)

	if event is InputEventKey and event.pressed and not event.echo:
		var key_ev := event as InputEventKey
		if key_ev.keycode == KEY_M:
			hud.update_mute(AudioSfx.toggle_mute())
		elif key_ev.keycode == KEY_F9 and state == GameState.PLAYING:
			arena.force_spawn_boss()
		elif state == GameState.TITLE:
			if key_ev.keycode == KEY_J or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_SPACE:
				_start_run()
		elif state == GameState.GAME_OVER:
			if key_ev.keycode == KEY_J or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_SPACE:
				_start_run()
		elif state == GameState.PLAYING:
			if key_ev.keycode == KEY_1:
				arena.player.equip_primary_by_index(0, arena)
			elif key_ev.keycode == KEY_2:
				arena.player.equip_primary_by_index(1, arena)
			elif key_ev.keycode == KEY_3:
				arena.player.equip_primary_by_index(2, arena)
			elif key_ev.keycode == KEY_Q:
				arena.player.cycle_primary_weapon(-1, arena)
			elif key_ev.keycode == KEY_E:
				arena.player.cycle_primary_weapon(1, arena)
		elif state == GameState.LEVEL_UP:
			# Anti-misclick lockout (0.45s) + NO J/K/L combat key binding!
			if _levelup_lock_timer > 0.0 or _current_choices.is_empty():
				return
			var n_c: int = _current_choices.size()
			if key_ev.keycode == KEY_A or key_ev.keycode == KEY_LEFT:
				_upgrade_focus_idx = posmod(_upgrade_focus_idx - 1, n_c)
				AudioSfx.play_ui("ui_hover", 0.04, -1.0)
				hud.set_upgrade_focus(_upgrade_focus_idx)
			elif key_ev.keycode == KEY_D or key_ev.keycode == KEY_RIGHT:
				_upgrade_focus_idx = posmod(_upgrade_focus_idx + 1, n_c)
				AudioSfx.play_ui("ui_hover", 0.04, -1.0)
				hud.set_upgrade_focus(_upgrade_focus_idx)
			elif key_ev.keycode == KEY_1 and n_c >= 1:
				if _upgrade_focus_idx == 0:
					_on_upgrade_chosen(_current_choices[0])
				else:
					_upgrade_focus_idx = 0
					AudioSfx.play_ui("ui_hover", 0.04, -1.0)
					hud.set_upgrade_focus(0)
			elif key_ev.keycode == KEY_2 and n_c >= 2:
				if _upgrade_focus_idx == 1:
					_on_upgrade_chosen(_current_choices[1])
				else:
					_upgrade_focus_idx = 1
					AudioSfx.play_ui("ui_hover", 0.04, -1.0)
					hud.set_upgrade_focus(1)
			elif key_ev.keycode == KEY_3 and n_c >= 3:
				if _upgrade_focus_idx == 2:
					_on_upgrade_chosen(_current_choices[2])
				else:
					_upgrade_focus_idx = 2
					AudioSfx.play_ui("ui_hover", 0.04, -1.0)
					hud.set_upgrade_focus(2)
			elif key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER or key_ev.keycode == KEY_SPACE:
				var chosen_i: int = clampi(_upgrade_focus_idx, 0, n_c - 1)
				_on_upgrade_chosen(_current_choices[chosen_i])

	if event.is_action_pressed("pause_game"):
		if state == GameState.PLAYING or state == GameState.PAUSED:
			_toggle_pause()

func _start_run() -> void:
	AudioSfx.play("ui_click", 0.04)
	_pending_levelups = 0
	_current_choices.clear()
	_injury_smooth = 0.0
	_hit_flash = 0.0
	get_tree().paused = false
	state = GameState.PLAYING
	hud.show_gameplay()
	arena.start_new_run()
	hud.update_weapons(arena.player.weapon_levels)

func _toggle_pause() -> void:
	if state == GameState.PLAYING:
		state = GameState.PAUSED
		get_tree().paused = true
		hud.set_pause_visible(true)
		AudioSfx.play_ui("ui_click", 0.04)
		AudioSfx.set_menu_duck(true)
	elif state == GameState.PAUSED:
		state = GameState.PLAYING
		get_tree().paused = false
		hud.set_pause_visible(false)
		AudioSfx.play_ui("ui_click", 0.04)
		AudioSfx.set_menu_duck(false)

func _on_level_up_requested(_lvl: int) -> void:
	_pending_levelups += 1
	if state == GameState.PLAYING:
		_open_next_upgrade_modal()

func _open_next_upgrade_modal() -> void:
	var pool: Array[Dictionary] = []
	for u in GameData.UPGRADES:
		var uid: String = str(u["id"])
		var stacks: int = int(arena.player.upgrade_stacks.get(uid, 0))
		if stacks < int(u["max_stacks"]):
			pool.append(u)
	if pool.is_empty():
		_pending_levelups = 0
		return

	# Ensure balanced Cyber + Eldritch variety when possible
	var cyber_pool: Array[Dictionary] = []
	var eldritch_pool: Array[Dictionary] = []
	for u in pool:
		if str(u["faction"]) == "cyber":
			cyber_pool.append(u)
		else:
			eldritch_pool.append(u)
	cyber_pool.shuffle()
	eldritch_pool.shuffle()

	_current_choices.clear()
	if not cyber_pool.is_empty():
		_current_choices.append(cyber_pool.pop_back())
	if not eldritch_pool.is_empty():
		_current_choices.append(eldritch_pool.pop_back())
	var remainder: Array[Dictionary] = cyber_pool + eldritch_pool
	remainder.shuffle()
	while _current_choices.size() < 3 and not remainder.is_empty():
		_current_choices.append(remainder.pop_back())
	_current_choices.shuffle()

	state = GameState.LEVEL_UP
	_levelup_lock_timer = 0.45
	_upgrade_focus_idx = 1 if _current_choices.size() >= 2 else 0
	get_tree().paused = true
	AudioSfx.set_menu_duck(true)
	hud.show_upgrade_choices(_current_choices)
	hud.set_upgrade_lock_progress(0.0, _upgrade_focus_idx)

func _on_upgrade_chosen(upg: Dictionary) -> void:
	if state != GameState.LEVEL_UP or _levelup_lock_timer > 0.0:
		return
	var is_cyber: bool = str(upg.get("faction", "cyber")) == "cyber"
	AudioSfx.play_ui("pick_cyber" if is_cyber else "pick_eldritch", 0.04)
	arena.player.apply_upgrade(upg)
	hud.update_weapons(arena.player.weapon_levels)
	_pending_levelups = maxi(0, _pending_levelups - 1)
	if _pending_levelups > 0:
		_open_next_upgrade_modal()
	else:
		hud.hide_upgrade_choices()
		state = GameState.PLAYING
		get_tree().paused = false
		AudioSfx.set_menu_duck(false)

func _end_run(victory: bool) -> void:
	if state == GameState.GAME_OVER:
		return
	state = GameState.GAME_OVER
	arena.stop_run()
	AudioSfx.set_menu_duck(false)
	AudioSfx.play_ui("victory" if victory else "defeat", 0.01, 0.0)
	get_tree().paused = true
	hud.show_result(
		victory,
		arena.elapsed,
		arena.kills,
		arena.score,
		arena.player.level,
		arena.grazes,
		arena.player.san,
		arena.parries,
		arena.executions
	)
