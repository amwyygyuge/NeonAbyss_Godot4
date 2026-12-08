extends Node

## Root game controller for NEON ABYSS (Hades-style Room-Flow Roguelite):
## Global CJK theme, post-process shader, game states, targeted room-reward upgrade pools,
## Build Inspector [B], DevTools [F1] & persistent SaveManager integration.

enum GameState { TITLE, PLAYING, LEVEL_UP, SHOP, PAUSED, GAME_OVER }

var state: GameState = GameState.TITLE
var arena: CombatArena = null
var hud: GameHUD = null
var overlay: RoomOverlayUI = null
var _shader_mat: ShaderMaterial = null
var _hit_flash: float = 0.0
var _impact_flash: float = 0.0
var _injury_smooth: float = 0.0
var _shader_time: float = 0.0
var _pending_reward_pools: Array[String] = []
var _unlock_doors_after_modal: bool = false
var _current_choices: Array[Dictionary] = []
var _levelup_lock_timer: float = 0.0
var _upgrade_focus_idx: int = 1
var reroll_charges: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_global_cjk_theme()

	arena = CombatArena.new()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)

	_setup_post_process_layer()

	hud = GameHUD.new()
	add_child(hud)

	overlay = RoomOverlayUI.new()
	add_child(overlay)

	_connect_signals()
	var init_stage: String = SaveManager.last_selected_stage
	arena.preview_stage(init_stage)
	overlay.set_selected_stage(init_stage)
	overlay.set_stage_selector_visible(true)
	hud.show_title()
	AudioSfx.start_title_bgm()


func _apply_global_cjk_theme() -> void:
	var theme := Theme.new()
	theme.default_font = FontLibrary.ui_font()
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
	hud.reroll_pressed.connect(_reroll_upgrades)
	hud.shop_modal.offer_buy_requested.connect(_on_shop_buy_offer)
	hud.shop_modal.refresh_requested.connect(_on_shop_refresh)
	hud.shop_modal.san_preset_selected.connect(_on_shop_san_preset)
	hud.shop_modal.closed.connect(_on_shop_closed)
	arena.player.synergy_changed.connect(hud.update_synergies)
	arena.shop_requested.connect(_open_black_market_shop)
	arena.credits_updated.connect(hud.update_credits)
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
	arena.player.level_up_requested.connect(_on_neural_sync_level_up)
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
	arena.radar_layout_updated.connect(hud.update_radar_layout)
	arena.room_reward_triggered.connect(_on_room_reward_triggered)
	arena.interact_prompt_changed.connect(overlay.update_interact_prompt)
	arena.room_transition_updated.connect(overlay.set_transition_alpha)

	overlay.dev_action_requested.connect(_on_dev_action)
	overlay.stage_selected.connect(_on_stage_selected)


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
	if hud.relic_modal.is_open():
		return
	if state == GameState.SHOP or (hud.shop_modal != null and hud.shop_modal.is_open()):
		return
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
		elif key_ev.keycode == KEY_F1 and state != GameState.TITLE:
			overlay.toggle_dev_panel()
		elif key_ev.keycode == KEY_B and (state == GameState.PLAYING or state == GameState.PAUSED):
			_toggle_build_inspector()
		elif key_ev.keycode == KEY_F9 and state == GameState.PLAYING:
			arena.force_spawn_boss()
		elif state == GameState.TITLE:
			if key_ev.keycode == KEY_G:
				hud.relic_modal.open()
				return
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
			elif key_ev.keycode == KEY_R:
				_reroll_upgrades()
			elif key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER or key_ev.keycode == KEY_SPACE:
				var chosen_i: int = clampi(_upgrade_focus_idx, 0, n_c - 1)
				_on_upgrade_chosen(_current_choices[chosen_i])

	if event.is_action_pressed("pause_game"):
		if overlay.is_build_inspector_visible():
			_toggle_build_inspector()
		elif state == GameState.PLAYING or state == GameState.PAUSED:
			_toggle_pause()


func _toggle_build_inspector() -> void:
	if overlay.is_build_inspector_visible():
		overlay.hide_build_inspector()
		if state == GameState.PAUSED:
			state = GameState.PLAYING
			get_tree().paused = false
			AudioSfx.set_menu_duck(false)
	else:
		var summary: Dictionary = arena.player.get_build_summary()
		summary["abyss_credits"] = arena.shop_mgr.abyss_credits
		overlay.show_build_inspector(summary)
		if state == GameState.PLAYING:
			state = GameState.PAUSED
			get_tree().paused = true
			AudioSfx.set_menu_duck(true)


func _on_stage_selected(stage_id: String) -> void:
	SaveManager.set_selected_stage(stage_id)
	arena.preview_stage(stage_id)


func _on_dev_action(action: String, arg: Variant) -> void:
	if state == GameState.TITLE or state == GameState.GAME_OVER:
		return
	if state == GameState.PAUSED:
		_toggle_pause()
	match action:
		"clear_wave":
			arena.dev_clear_wave()
		"next_wave":
			arena.dev_skip_next_wave()
		"jump_boss":
			arena.force_spawn_boss()
		"refill":
			arena.dev_refill_all()
		"toggle_god":
			var enabled: bool = arena.dev_toggle_god_mode()
			overlay.set_dev_god_label(enabled)
		"toggle_web":
			var web_on: bool = arena.dev_toggle_web_preview()
			overlay.set_dev_web_label(web_on)
		"toggle_san_floor":
			var sf_on: bool = arena.dev_toggle_floor_san()
			overlay.set_dev_san_floor_label(sf_on)
		"set_san":
			arena.dev_set_san(float(arg))
		"switch_stage":
			reset_chapter_rerolls()
			var sid: String = str(arg)
			SaveManager.set_selected_stage(sid)
			overlay.set_selected_stage(sid)
			arena.dev_switch_stage(sid)


func _start_run() -> void:
	if hud.shop_modal != null and hud.shop_modal.is_open():
		hud.shop_modal.close()
	AudioSfx.play("ui_click", 0.04)
	_pending_reward_pools.clear()
	_unlock_doors_after_modal = false
	_current_choices.clear()
	_injury_smooth = 0.0
	_hit_flash = 0.0
	overlay.hide_build_inspector()
	overlay.set_stage_selector_visible(false)
	get_tree().paused = false
	state = GameState.PLAYING
	hud.show_gameplay()
	arena.start_new_run(SaveManager.last_selected_stage)
	reset_chapter_rerolls()
	hud.update_credits(arena.shop_mgr.abyss_credits)
	hud.update_weapons(arena.player.weapon_levels)


func _toggle_pause() -> void:
	if state == GameState.PLAYING:
		state = GameState.PAUSED
		get_tree().paused = true
		var pause_summary: Dictionary = arena.player.get_build_summary()
		pause_summary["abyss_credits"] = arena.shop_mgr.abyss_credits
		hud.set_pause_build_summary(pause_summary)
		hud.set_pause_visible(true)
		AudioSfx.play_ui("ui_click", 0.04)
		AudioSfx.set_menu_duck(true)
	elif state == GameState.PAUSED:
		overlay.hide_build_inspector()
		state = GameState.PLAYING
		get_tree().paused = false
		hud.set_pause_visible(false)
		AudioSfx.play_ui("ui_click", 0.04)
		AudioSfx.set_menu_duck(false)


func _on_neural_sync_level_up(lvl: int) -> void:
	if arena != null and arena.vfx != null:
		arena.vfx.spawn_ring(arena.player.pos2d, 10.0, 96.0, GameData.COLOR_CYBER_CYAN, 0.30, 3.5)
		arena.vfx.spawn_text(arena.player.pos2d + Vector2(0, -40), "SYNC LV.%d! (+6 MAX HP / +3%% 伤害)" % lvl, GameData.COLOR_CYBER_CYAN, true)


func _on_room_reward_triggered(_reward_type: String, pool_mode: String) -> void:
	_unlock_doors_after_modal = (arena.director.state == RunDirector.StageState.TERMINAL_CHOICE)
	if pool_mode == "mixed_double":
		_pending_reward_pools.append("mixed")
		_pending_reward_pools.append("mixed")
	elif pool_mode == "eldritch_double":
		_pending_reward_pools.append("eldritch")
		_pending_reward_pools.append("eldritch")
	elif pool_mode == "supply":
		_pending_reward_pools.append("mixed")
	else:
		_pending_reward_pools.append(pool_mode)
	if state == GameState.PLAYING:
		_open_next_upgrade_modal()


func _open_next_upgrade_modal() -> void:
	var pool_mode: String = _pending_reward_pools[0] if not _pending_reward_pools.is_empty() else "mixed"
	var pool: Array[Dictionary] = []
	for u in GameData.UPGRADES:
		var uid: String = str(u["id"])
		var stacks: int = int(arena.player.upgrade_stacks.get(uid, 0))
		if stacks < int(u["max_stacks"]):
			pool.append(u)
	if pool.is_empty():
		_pending_reward_pools.clear()
		if _unlock_doors_after_modal:
			_unlock_doors_after_modal = false
			arena.advance_after_terminal_reward()
		return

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
	if pool_mode == "cyber":
		while _current_choices.size() < 3 and not cyber_pool.is_empty():
			_current_choices.append(cyber_pool.pop_back())
		while _current_choices.size() < 3 and not eldritch_pool.is_empty():
			_current_choices.append(eldritch_pool.pop_back())
	elif pool_mode == "eldritch":
		while _current_choices.size() < 3 and not eldritch_pool.is_empty():
			_current_choices.append(eldritch_pool.pop_back())
		while _current_choices.size() < 3 and not cyber_pool.is_empty():
			_current_choices.append(cyber_pool.pop_back())
	else:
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
	hud.show_upgrade_choices(_current_choices, arena.player.synergy_mgr.counts, reroll_charges)
	hud.set_upgrade_lock_progress(0.0, _upgrade_focus_idx)


func _on_upgrade_chosen(upg: Dictionary) -> void:
	if state != GameState.LEVEL_UP or _levelup_lock_timer > 0.0:
		return
	var is_cyber: bool = str(upg.get("faction", "cyber")) == "cyber"
	AudioSfx.play_ui("pick_cyber" if is_cyber else "pick_eldritch", 0.04)
	arena.player.apply_upgrade(upg)
	hud.update_weapons(arena.player.weapon_levels)
	if not _pending_reward_pools.is_empty():
		_pending_reward_pools.pop_front()
	if not _pending_reward_pools.is_empty():
		_open_next_upgrade_modal()
	else:
		hud.hide_upgrade_choices()
		state = GameState.PLAYING
		get_tree().paused = false
		AudioSfx.set_menu_duck(false)
		if _unlock_doors_after_modal:
			_unlock_doors_after_modal = false
			arena.advance_after_terminal_reward()


func _end_run(victory: bool) -> void:
	if state == GameState.GAME_OVER:
		return
	state = GameState.GAME_OVER
	arena.stop_run()
	overlay.hide_build_inspector()
	var wave_reached: int = arena.director.wave_number
	var total_waves: int = arena.director.total_waves
	var run_summary: Dictionary = SaveManager.record_run_end(
		arena.selected_stage_id,
		victory,
		wave_reached,
		arena.score,
		arena.kills,
		arena.parries,
		arena.executions,
		arena.shop_mgr.credits_earned,
		arena.shop_mgr.credits_spent
	)
	overlay.set_stage_selector_visible(true)
	AudioSfx.set_menu_duck(false)
	AudioSfx.play_ui("victory" if victory else "defeat", 0.01, 0.0)
	get_tree().paused = true
	hud.show_result(
		victory,
		arena.elapsed,
		arena.kills,
		int(run_summary.get("final_score", arena.score)),
		arena.player.level,
		arena.grazes,
		arena.player.san,
		arena.parries,
		arena.executions,
		wave_reached,
		total_waves,
		run_summary
	)


## Future chapter transitions call this once on chapter entry, never on card opening.
func reset_chapter_rerolls() -> void:
	reroll_charges = 1 + arena.player.get_chassis_level("reroll_charges")


func add_reroll_charges(amount: int) -> void:
	reroll_charges = maxi(0, reroll_charges + amount)


func _open_black_market_shop() -> void:
	if state != GameState.PLAYING:
		return
	state = GameState.SHOP
	get_tree().paused = true
	AudioSfx.set_menu_duck(true)
	AudioSfx.play_ui("ui_click", 0.04)
	hud.shop_modal.open(arena.shop_mgr, arena.player)


func _on_shop_buy_offer(index: int) -> void:
	if state != GameState.SHOP:
		return
	var res: Dictionary = arena.shop_mgr.buy_offer(index, arena.player, add_reroll_charges)
	if bool(res.get("ok", false)):
		var offer: Dictionary = res["offer"]
		AudioSfx.play_ui("level_up", 0.04)
		hud.shop_modal.set_feedback("✓ 已购入 %s · 本局立即生效！" % str(offer.get("name", "")), true)
	else:
		AudioSfx.play_ui("ui_hover", 0.03)
		hud.shop_modal.set_feedback("× 无法购买：深渊币不足或已售罄", false)


func _on_shop_refresh() -> void:
	if state != GameState.SHOP:
		return
	if arena.shop_mgr.refresh_stock(arena.player):
		AudioSfx.play_ui("ui_click", 0.04)
		hud.shop_modal.set_feedback("↻ 货架已刷新！本波下次刷新费用 ¢%d" % arena.shop_mgr.refresh_cost, false)
	else:
		hud.shop_modal.set_feedback("× 深渊币不足，无法刷新货架", false)


func _on_shop_san_preset(value: float) -> void:
	if state != GameState.SHOP:
		return
	if arena.player.apply_san_calibration(value):
		AudioSfx.play_ui("ui_click", 0.04)
		hud.shop_modal.set_feedback("✓ 理智已实时校准至 %d SAN" % int(value), true)
		hud.shop_modal._schedule_refresh()


func _on_shop_closed() -> void:
	if state == GameState.SHOP:
		state = GameState.PLAYING
		get_tree().paused = false
		AudioSfx.set_menu_duck(false)


func _reroll_upgrades() -> void:
	if state != GameState.LEVEL_UP or _levelup_lock_timer > 0.0 or reroll_charges <= 0:
		return
	var old_ids: Array[String] = []
	for choice in _current_choices:
		old_ids.append(str(choice.id))
	reroll_charges -= 1
	_open_next_upgrade_modal()
	# Guarantee a changed offer when an eligible alternative exists, preserving faction pool.
	var identical: bool = true
	for choice in _current_choices:
		if str(choice.id) not in old_ids:
			identical = false
	if identical:
		var mode: String = _pending_reward_pools[0] if not _pending_reward_pools.is_empty() else "mixed"
		for upgrade in GameData.UPGRADES:
			if str(upgrade.id) in old_ids or int(arena.player.upgrade_stacks.get(upgrade.id, 0)) >= int(upgrade.max_stacks):
				continue
			if mode in ["cyber", "eldritch"] and upgrade.faction != mode:
				continue
			_current_choices[0] = upgrade
			break
	hud.show_upgrade_choices(_current_choices, arena.player.synergy_mgr.counts, reroll_charges)
	hud.set_upgrade_lock_progress(0.0, _upgrade_focus_idx)
	AudioSfx.play_ui("ui_click", 0.04)
