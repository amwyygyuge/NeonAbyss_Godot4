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
var _screen_fx: ScreenImpactFeedback = ScreenImpactFeedback.new()
var _injury_smooth: float = 0.0
var _shader_time: float = 0.0
var _san_route_pulse: float = 0.0
var _san_route_pulse_cyber: float = 0.0
var _pending_reward_pools: Array[String] = []
var _unlock_doors_after_modal: bool = false
var _current_choices: Array[Dictionary] = []
var _levelup_lock_timer: float = 0.0
var _upgrade_focus_idx: int = 1
var _upgrade_rerolls_left: int = 0
var _upgrade_reroll_cost: int = UpgradePoolPolicy.PAID_REROLL_BASE_COST
var _boot_ready: bool = false

const RUN_MODE_STANDARD: String = "standard"
const RUN_MODE_DAILY: String = "daily"
const RUN_MODE_BOSS: String = "boss"
const RUN_MODE_CONTINUE: String = "continue"
const RUN_MODE_TUTORIAL: String = "tutorial"
var _run_mode: String = RUN_MODE_STANDARD
var _tutorial_next_mode: String = RUN_MODE_STANDARD
var _telemetry: RunTelemetry = null

## 会改变战斗结果或跳过内容的调试动作：一旦使用，本局遥测整局标记 debug，
## 默认人类汇总会把它整局排除（纯视觉开关如网页光照预览 / 地板异变不算）。
const DEV_TELEMETRY_ACTIONS: Array[String] = [
	"clear_wave", "next_wave", "jump_boss", "refill", "toggle_god", "set_san",
]

## Web 启动进度（0..1）：这些阶段都在加载遮罩之下，用户看到的是进度条而不是卡死。
const WEB_PROGRESS_HUD: float = 0.06
const WEB_PROGRESS_OVERLAY: float = 0.16
const WEB_PROGRESS_POST: float = 0.22
const WEB_PROGRESS_AUDIO: float = 0.28
const WEB_PROGRESS_ARENA: float = 0.40
const WEB_PROGRESS_STAGE_START: float = 0.44
const WEB_PROGRESS_STAGE_END: float = 0.78
const WEB_PROGRESS_WARMUP_START: float = 0.80
const WEB_PROGRESS_WARMUP_END: float = 0.98
const JS_BRIDGE_SINGLETON: String = "JavaScriptBridge"
## 冲击帧从命中点发散；取胸腔高度而非地面，避免镜头俯角把 UV 压到脚下。
const IMPACT_FOCUS_HEIGHT: float = 0.62


## Web 首帧要摆的东西太多（GLB、字体、整场舞台、整曲解码），一次做完 Chrome 会判定页面无响应。
## 启动切成若干帧，全部压在加载遮罩下；桌面端仍走同步路径，测试依赖同步建好 arena。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_global_cjk_theme()
	if OS.has_feature("web"):
		# 必须在 `_ready`（startGame 内部）同步置位：shell 的 .then 在首帧前就可能执行，
		# 迟一帧会把加载遮罩提前撤掉。
		_web_loading_begin()
		_boot_web.call_deferred()
		return
	_build_hud()
	_build_overlay()
	_setup_post_process_layer()
	_build_arena()
	_finish_boot()


func _boot_web() -> void:
	_apply_web_quality()
	await _web_step("初始化战场", WEB_PROGRESS_HUD)
	_build_hud()
	hud.show_title()
	await _web_step("装载全息界面", WEB_PROGRESS_OVERLAY)
	_build_overlay()
	await _web_step("接入后处理", WEB_PROGRESS_POST)
	_setup_post_process_layer()
	await _web_step("解码战场音频", WEB_PROGRESS_AUDIO)
	AudioSfx.warmup_streams()
	await _web_step("构建战斗场景", WEB_PROGRESS_ARENA)
	_build_arena()
	await _warm_ui_surfaces()
	await _web_step("装配停机坪", WEB_PROGRESS_STAGE_START)
	await arena.prepare_preview_async(RoomLibrary.DEFAULT_STAGE_ID, _on_stage_prepare_progress)
	await _web_step("预热战斗内容", WEB_PROGRESS_WARMUP_START)
	await arena.warmup_content_async(_on_warmup_progress)
	_finish_boot(true)
	# 标题 BGM 在 Web 上是 call_deferred，等它跑完再撤遮罩，避免撤罩瞬间的 ~70ms 起播停顿。
	await get_tree().process_frame
	_web_loading_finish()


## 玩法 HUD 在标题阶段是隐藏的，中文字形与 UI 贴图会在进入游戏的第一帧同步栅格化
## （实测 ~200-300ms）。在加载遮罩下亮一帧，把这笔首用成本提前。
func _warm_ui_surfaces() -> void:
	hud.show_gameplay()
	await get_tree().process_frame
	# 升级三选一面板在战斗中首次弹出会建 3 张卡（字体/贴图/描边）；斩杀/连杀带来的
	# 升级正好压在战斗帧上，先在遮罩下建一次再隐藏。
	var sample: Array[Dictionary] = []
	for upgrade in GameData.UPGRADES:
		if sample.size() >= 3:
			break
		sample.append(upgrade)
	if not sample.is_empty():
		# 预热也走一遍理智预测排版，避免实战首开卡面时再付字体/换行成本。
		hud.show_upgrade_choices(sample, {}, arena.player)
		await get_tree().process_frame
		hud.hide_upgrade_choices()
	hud.show_title()


func _on_stage_prepare_progress(done: int, total: int) -> void:
	var ratio: float = WEB_PROGRESS_STAGE_START + (WEB_PROGRESS_STAGE_END - WEB_PROGRESS_STAGE_START) * float(done) / float(maxi(total, 1))
	_web_loading_progress("装配停机坪 %d/%d" % [done, total], ratio)


func _on_warmup_progress(label: String, fraction: float) -> void:
	var ratio: float = WEB_PROGRESS_WARMUP_START + (WEB_PROGRESS_WARMUP_END - WEB_PROGRESS_WARMUP_START) * clampf(fraction, 0.0, 1.0)
	_web_loading_progress(label, ratio)


func _web_step(text: String, ratio: float) -> void:
	_web_loading_progress(text, ratio)
	await get_tree().process_frame


func _web_loading_begin() -> void:
	_js_eval("window.__neonLoadingActive = true;")


func _web_loading_progress(text: String, ratio: float) -> void:
	_js_eval("window.__neonLoading && window.__neonLoading.setProgress(%s, %f);" % [JSON.stringify(text), clampf(ratio, 0.0, 1.0)])


func _web_loading_finish() -> void:
	_js_eval("window.__neonLoading && window.__neonLoading.finish();")


## 只有 Web 导出才有 JavaScriptBridge；桌面/无头用 `Engine.has_singleton` 判空后跳过。
func _js_eval(code: String) -> void:
	if not OS.has_feature("web"):
		return
	if not Engine.has_singleton(JS_BRIDGE_SINGLETON):
		return
	var bridge: Object = Engine.get_singleton(JS_BRIDGE_SINGLETON)
	if bridge != null:
		bridge.call("eval", code)


## Web（尤其是 M1 Air 这类核显/无风扇机器）：省掉多重采样与最贵的那级后处理。
func _apply_web_quality() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_DISABLED


func _build_hud() -> void:
	hud = GameHUD.new()
	add_child(hud)


func _build_overlay() -> void:
	overlay = RoomOverlayUI.new()
	add_child(overlay)


func _build_arena() -> void:
	arena = CombatArena.new()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)


func _finish_boot(stage_prepared: bool = false) -> void:
	_screen_fx.strong_frames_enabled = not SaveManager.reduce_flash
	_connect_signals()
	if not stage_prepared:
		arena.preview_stage(RoomLibrary.DEFAULT_STAGE_ID)
	_apply_window_settings()
	_apply_graphics_quality()
	hud.set_quality_level(SaveManager.graphics_quality)
	hud.set_assist_label(SaveManager.assist_mode)
	hud.set_fullscreen_label(SaveManager.fullscreen)
	hud.show_title()
	AudioSfx.start_title_bgm()
	_boot_ready = true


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
	hud.shop_modal.offer_buy_requested.connect(_on_shop_buy_offer)
	hud.shop_modal.refresh_requested.connect(_on_shop_refresh)
	hud.shop_modal.san_preset_selected.connect(_on_shop_san_preset)
	hud.shop_modal.closed.connect(_on_shop_closed)
	arena.shop_requested.connect(_open_black_market_shop)
	arena.credits_updated.connect(hud.update_credits)
	hud.start_game_pressed.connect(_start_run)
	hud.restart_game_pressed.connect(_start_run)
	hud.boss_challenge_pressed.connect(_on_boss_challenge)
	hud.daily_challenge_pressed.connect(_on_daily_challenge)
	hud.continue_run_pressed.connect(_on_continue_run)
	hud.controls_pressed.connect(_on_controls_pressed)
	hud.quality_cycle_pressed.connect(_on_quality_cycle)
	hud.assist_toggled.connect(_on_assist_toggled)
	hud.fullscreen_toggled.connect(_on_fullscreen_toggled)
	hud.resume_pressed.connect(_toggle_pause)
	hud.title_requested.connect(_return_to_title)
	hud.quit_requested.connect(_quit_game)
	hud.toggle_aim_pressed.connect(func() -> void:
		if state == GameState.PLAYING:
			arena.player.toggle_aim_mode()
	)
	hud.toggle_mute_pressed.connect(func() -> void:
		var muted_now: bool = AudioSfx.toggle_mute()
		hud.update_mute(muted_now)
	)
	hud.reduce_flash_toggled.connect(_on_reduce_flash_toggled)
	hud.upgrade_chosen.connect(_on_upgrade_chosen)
	hud.upgrade_focus_changed.connect(func(idx: int) -> void: _upgrade_focus_idx = idx)
	hud.upgrade_reroll_requested.connect(_on_upgrade_reroll)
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
	arena.player.resonance_changed.connect(hud.update_resonance)
	arena.player.level_up_requested.connect(_on_neural_sync_level_up)
	arena.player.died.connect(_on_player_died)

	arena.wave_updated.connect(hud.update_wave)
	arena.boss_spawned.connect(hud.show_boss_bar)
	arena.boss_hp_updated.connect(hud.update_boss_bar)
	arena.boss_defeated.connect(func() -> void: _end_run(true))
	arena.banner_requested.connect(hud.show_banner)
	arena.hit_flash_requested.connect(_screen_fx.request_hit_flash)
	arena.hit_dir_requested.connect(_screen_fx.set_hit_dir)
	arena.impact_flash_requested.connect(_screen_fx.request_impact_flash)
	arena.impact_frame_requested.connect(_on_impact_frame_requested)
	arena.chain_updated.connect(hud.update_chain)
	arena.style_updated.connect(hud.update_style_rank)
	arena.radar_updated.connect(hud.update_radar)
	arena.radar_layout_updated.connect(hud.update_radar_layout)
	arena.room_reward_triggered.connect(_on_room_reward_triggered)
	arena.coach_hint_requested.connect(hud.show_coach_hint)
	arena.tutorial_step_changed.connect(hud.show_tutorial_step)
	arena.tutorial_completed.connect(_on_tutorial_completed)
	arena.interact_prompt_changed.connect(overlay.update_interact_prompt)
	arena.room_transition_updated.connect(overlay.set_transition_alpha)
	arena.san_route_flashed.connect(_on_san_route_flash)

	overlay.dev_action_requested.connect(_on_dev_action)


func _process(delta: float) -> void:
	_shader_time += delta
	_screen_fx.step(delta)
	if state == GameState.LEVEL_UP and _levelup_lock_timer > 0.0:
		_levelup_lock_timer = maxf(0.0, _levelup_lock_timer - delta)
		if hud != null and hud.has_method("set_upgrade_lock_progress"):
			hud.set_upgrade_lock_progress(1.0 - (_levelup_lock_timer / 0.45), _upgrade_focus_idx)
	var target_injury: float = 0.0
	if state != GameState.TITLE and arena != null and arena.player != null:
		var hp_ratio: float = clampf(arena.player.hp / maxf(arena.player.max_hp, 1.0), 0.0, 1.0)
		target_injury = clampf((0.65 - hp_ratio) / 0.50, 0.0, 1.0)
	_injury_smooth = lerpf(_injury_smooth, target_injury, minf(delta * 4.2, 1.0))

	_san_route_pulse = maxf(0.0, _san_route_pulse - delta * 1.8)
	_san_route_pulse_cyber = maxf(0.0, _san_route_pulse_cyber - delta * 1.8)
	if _shader_mat != null:
		var base_madness: float = arena.player.get_madness_ratio() if state != GameState.TITLE else 0.15
		var madness: float = minf(1.0, base_madness + _san_route_pulse * 0.55)
		_shader_mat.set_shader_parameter("madness", madness)
		_shader_mat.set_shader_parameter("injury", _injury_smooth)
		_shader_mat.set_shader_parameter("hit_flash", _screen_fx.hit_flash)
		_shader_mat.set_shader_parameter("hit_dir", _screen_fx.hit_dir)
		_shader_mat.set_shader_parameter("impact_flash", _screen_fx.impact_flash)
		_shader_mat.set_shader_parameter("impact_frame", _screen_fx.impact_frame)
		_shader_mat.set_shader_parameter("impact_uv", _screen_fx.impact_uv)
		_shader_mat.set_shader_parameter("impact_color", _screen_fx.impact_color)
		_shader_mat.set_shader_parameter("time_sec", _shader_time)
		_shader_mat.set_shader_parameter("cyber_pulse", _san_route_pulse_cyber)


func _on_reduce_flash_toggled(enabled: bool) -> void:
	_screen_fx.strong_frames_enabled = not enabled
	SaveManager.reduce_flash = enabled
	SaveManager.save_profile()


func _on_san_route_flash(is_cyber: bool) -> void:
	_san_route_pulse = 1.0 if not is_cyber else 0.0
	_san_route_pulse_cyber = 1.0 if is_cyber else 0.0


func _on_impact_frame_requested(request: ImpactFrameRequest) -> void:
	_screen_fx.request_impact_frame(request, _impact_screen_uv(request.world_pos))


func _impact_screen_uv(world_pos2d: Vector2) -> Vector2:
	var stage: Arena3DStage = arena.stage if arena != null else null
	var cam: Camera3D = stage.camera if stage != null else null
	if cam == null:
		return ScreenImpactFeedback.DEFAULT_IMPACT_UV
	var world: Vector3 = Arena3DStage.to_world(world_pos2d, IMPACT_FOCUS_HEIGHT)
	if cam.is_position_behind(world):
		return ScreenImpactFeedback.DEFAULT_IMPACT_UV
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return ScreenImpactFeedback.DEFAULT_IMPACT_UV
	return (cam.unproject_position(world) / viewport_size).clamp(Vector2.ZERO, Vector2.ONE)


func _unhandled_input(event: InputEvent) -> void:
	if not _boot_ready:
		return
	if hud.controls_modal != null and hud.controls_modal.is_open():
		return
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
			if _telemetry != null:
				_telemetry.mark_debug("f9_boss")
			arena.force_spawn_boss()
		elif key_ev.keycode == KEY_H:
			if state == GameState.PLAYING:
				_toggle_pause()
			hud.controls_modal.open()
		elif state == GameState.TITLE:
			if key_ev.keycode == KEY_G:
				hud.relic_modal.open()
				return
			if key_ev.keycode == KEY_P:
				hud.protocol_modal.open()
				return
			if key_ev.keycode == KEY_T:
				_start_run(RUN_MODE_DAILY)
				return
			if key_ev.keycode == KEY_Y:
				_start_run(RUN_MODE_BOSS)
				return
			if key_ev.keycode == KEY_J or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_SPACE:
				_start_run()
		elif state == GameState.GAME_OVER:
			# Enter/Space belong to the focused result button; only J is a direct replay shortcut.
			if key_ev.keycode == KEY_J:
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
			if key_ev.keycode == KEY_R:
				_on_upgrade_reroll()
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
		if state == GameState.GAME_OVER:
			_return_to_title()
		elif overlay.is_build_inspector_visible():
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


func _on_dev_action(action: String, arg: Variant) -> void:
	if state == GameState.TITLE or state == GameState.GAME_OVER:
		return
	if state == GameState.PAUSED:
		_toggle_pause()
	if _telemetry != null and DEV_TELEMETRY_ACTIONS.has(action):
		_telemetry.mark_debug(action)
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
		"reset_tutorial":
			SaveManager.reset_tutorial_seen()
			arena.coach.bind_seen(SaveManager.tutorial_seen)
			hud.show_coach_hint("情境教学已重置：下次遇到会重新提示")


func _start_run(run_mode: String = RUN_MODE_STANDARD, skip_tutorial: bool = false) -> void:
	if run_mode != RUN_MODE_TUTORIAL and not skip_tutorial and not SaveManager.combat_tutorial_completed:
		_tutorial_next_mode = run_mode
		_start_tutorial()
		return
	if hud.shop_modal != null and hud.shop_modal.is_open():
		hud.shop_modal.close()
	AudioSfx.play("ui_click", 0.04)
	var checkpoint: Dictionary = {}
	if run_mode == RUN_MODE_CONTINUE:
		checkpoint = SaveManager.run_checkpoint.duplicate(true)
		if checkpoint.is_empty():
			run_mode = RUN_MODE_STANDARD
	_run_mode = run_mode
	var run_seed: int = 0
	if run_mode == RUN_MODE_DAILY:
		run_seed = _daily_seed()
		seed(run_seed)
	elif run_mode == RUN_MODE_CONTINUE and checkpoint.has("run_seed"):
		run_seed = int(checkpoint.get("run_seed", 0))
	elif run_mode != RUN_MODE_TUTORIAL:
		run_seed = absi(int(Time.get_unix_time_from_system()) ^ int(Time.get_ticks_msec() * 31)) % 2147483647
		if run_seed == 0:
			run_seed = 1
	_telemetry = null
	if run_mode != RUN_MODE_TUTORIAL:
		_telemetry = RunTelemetry.new()
		_telemetry.begin_run({
			"mode": run_mode,
			"seed": run_seed,
			"stage_id": RoomLibrary.DEFAULT_STAGE_ID,
			"protocols": SaveManager.active_protocols,
			"protocol_heat": SaveManager.get_protocol_heat(),
			"assist": SaveManager.assist_mode,
			"source": RunTelemetry.default_source(),
			"continuation": run_mode == RUN_MODE_CONTINUE,
		})
		_telemetry.clock = func() -> float: return arena.elapsed
		_telemetry.combat_clock = func() -> float: return arena.combat_seconds
	arena.telemetry = _telemetry
	arena.run_seed = run_seed
	_pending_reward_pools.clear()
	_unlock_doors_after_modal = false
	_upgrade_rerolls_left = 0
	_upgrade_reroll_cost = UpgradePoolPolicy.PAID_REROLL_BASE_COST
	_current_choices.clear()
	_injury_smooth = 0.0
	_screen_fx.reset()
	overlay.hide_build_inspector()
	get_tree().paused = false
	state = GameState.PLAYING
	hud.show_gameplay()
	if run_mode == RUN_MODE_TUTORIAL:
		arena.start_tutorial()
		hud.update_credits(arena.shop_mgr.abyss_credits)
		hud.update_weapons(arena.player.weapon_levels)
		return
	if run_mode == RUN_MODE_STANDARD:
		SaveManager.clear_run_checkpoint()
	arena.checkpoints_enabled = run_mode == RUN_MODE_STANDARD or run_mode == RUN_MODE_CONTINUE
	arena.start_new_run(RoomLibrary.DEFAULT_STAGE_ID, run_mode != RUN_MODE_CONTINUE)
	if run_mode == RUN_MODE_CONTINUE and not checkpoint.is_empty():
		arena.restore_checkpoint(checkpoint)
	elif run_mode == RUN_MODE_BOSS:
		arena.apply_demo_loadout()
		arena.force_spawn_boss()
	hud.update_credits(arena.shop_mgr.abyss_credits)
	hud.update_weapons(arena.player.weapon_levels)
	hud.update_resonance(arena.player.resonance_stacks)


func _start_tutorial() -> void:
	_start_run(RUN_MODE_TUTORIAL)


func _on_tutorial_completed() -> void:
	SaveManager.complete_combat_tutorial()
	hud.hide_tutorial_step()
	hud.show_banner("训练通过 · 进入零九收容井", GameData.COLOR_GOLD)
	AudioSfx.play("victory", 0.02, -4.0)
	await get_tree().create_timer(1.5).timeout
	if state != GameState.TITLE and _run_mode == RUN_MODE_TUTORIAL:
		_start_run(_tutorial_next_mode, true)
		if _tutorial_next_mode == RUN_MODE_STANDARD:
			arena.player.fill_overdrive()
			arena.player.emit_all_hud_signals()
			hud.show_coach_hint("超载已满 · 敌人靠近时按 [O] / 手柄 [B] 爆发")


func _daily_seed() -> int:
	return SaveManager.today_key().replace("-", "").to_int()


func _on_boss_challenge() -> void:
	_start_run(RUN_MODE_BOSS)


func _on_daily_challenge() -> void:
	_start_run(RUN_MODE_DAILY)


func _on_continue_run() -> void:
	_start_run(RUN_MODE_CONTINUE)


func _on_controls_pressed() -> void:
	hud.controls_modal.open()


func _on_quality_cycle() -> void:
	var next_level: int = GraphicsQuality.next_level(SaveManager.graphics_quality)
	SaveManager.set_graphics_quality(next_level)
	_apply_graphics_quality()
	hud.set_quality_level(next_level)
	AudioSfx.play_ui("ui_click", 0.04)


func _apply_graphics_quality() -> void:
	if arena != null and arena.stage != null:
		arena.stage.apply_graphics_quality(SaveManager.graphics_quality)


func _on_assist_toggled(enabled: bool) -> void:
	SaveManager.set_assist_mode(enabled)
	if arena != null and arena.player != null:
		arena.player.assist_mode = enabled
	hud.set_assist_label(enabled)


func _on_fullscreen_toggled(enabled: bool) -> void:
	SaveManager.set_fullscreen(enabled)
	_apply_window_settings()
	hud.set_fullscreen_label(enabled)


func _apply_window_settings() -> void:
	if OS.has_feature("web"):
		return
	var target_mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if SaveManager.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(target_mode)


## 结算/暂停回标题：清掉本局状态并复用已装配的停机坪，让首通解锁的
## 遗物与协议立刻可见可装，不必重启游戏。
func _return_to_title() -> void:
	if state == GameState.TITLE:
		return
	if _telemetry != null and state != GameState.GAME_OVER:
		_telemetry.record("abandon", {
			"wave": arena.director.wave_number,
			"elapsed": arena.elapsed,
			"score": arena.score,
			"hp": arena.player.hp,
			"san": arena.player.san,
			"route": arena.player.get_san_route_label(),
		})
		_telemetry.commit({
			"victory": false,
			"abandoned": true,
			"wave": arena.director.wave_number,
			"elapsed": arena.elapsed,
			"combat_sec": arena.combat_seconds,
			"survival_sec": arena.survived_seconds,
			"score": arena.score,
			"mode": _run_mode,
			"combat_analysis": arena.build_combat_analysis(),
		})
		_telemetry = null
		arena.telemetry = null
	get_tree().paused = false
	_pending_reward_pools.clear()
	_unlock_doors_after_modal = false
	_current_choices.clear()
	_upgrade_rerolls_left = 0
	_upgrade_reroll_cost = UpgradePoolPolicy.PAID_REROLL_BASE_COST
	_levelup_lock_timer = 0.0
	_injury_smooth = 0.0
	_san_route_pulse = 0.0
	_san_route_pulse_cyber = 0.0
	_screen_fx.reset()
	overlay.hide_build_inspector()
	if hud.shop_modal != null and hud.shop_modal.is_open():
		hud.shop_modal.close()
	if hud.controls_modal != null and hud.controls_modal.is_open():
		hud.controls_modal.close()
	hud.set_pause_visible(false)
	hud.hide_tutorial_step()
	arena.stop_run()
	arena.return_to_title()
	state = GameState.TITLE
	hud.show_title()
	AudioSfx.start_title_bgm()


func _quit_game() -> void:
	# Web 不能可靠关闭标签页；退回标题而不是假装退出。
	if OS.has_feature("web"):
		_return_to_title()
		return
	get_tree().paused = false
	SaveManager.save_profile()
	get_tree().quit()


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
		arena.vfx.spawn_text(arena.player.pos2d + Vector2(0, -40), "同步等级 %d！(+6 生命上限 / +3%% 伤害)" % lvl, GameData.COLOR_CYBER_CYAN, true)


func _on_room_reward_triggered(_reward_type: String, pool_mode: String, card_picks: int) -> void:
	if _telemetry != null:
		_telemetry.record("terminal", {
			"terminal": _reward_type,
			"pool_mode": pool_mode,
			"card_picks": card_picks,
			"wave": arena.director.wave_number,
			"credits": arena.shop_mgr.abyss_credits,
		})
	_unlock_doors_after_modal = (arena.director.state == RunDirector.StageState.TERMINAL_CHOICE)
	for _pick in range(maxi(card_picks, 1)):
		_pending_reward_pools.append(pool_mode)
	if state == GameState.PLAYING:
		_open_next_upgrade_modal()


func _open_next_upgrade_modal() -> void:
	_upgrade_rerolls_left = UpgradePoolPolicy.FREE_REROLLS_PER_OFFERING
	_upgrade_reroll_cost = UpgradePoolPolicy.PAID_REROLL_BASE_COST
	_refresh_upgrade_choices()


## 抽取/重选共用入口：混池先按当前芯片效率过滤 0% 阵营，再组成三选一。
func _refresh_upgrade_choices(avoid_ids: Array[String] = []) -> void:
	var pool_mode: String = _pending_reward_pools[0] if not _pending_reward_pools.is_empty() else "mixed"
	var pool: Array[Dictionary] = []
	for u in GameData.UPGRADES:
		var uid: String = str(u["id"])
		var stacks: int = int(arena.player.upgrade_stacks.get(uid, 0))
		if stacks < int(u["max_stacks"]):
			pool.append(u)
	pool = UpgradePoolPolicy.filter_candidates(
		pool, pool_mode,
		arena.player.get_faction_chip_efficiency("cyber"),
		arena.player.get_faction_chip_efficiency("eldritch")
	)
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
	cyber_pool = UpgradePoolPolicy.avoid_repeat_order(cyber_pool, avoid_ids)
	eldritch_pool = UpgradePoolPolicy.avoid_repeat_order(eldritch_pool, avoid_ids)

	const MAX_CHOICES := 3
	_current_choices.clear()
	if pool_mode == "cyber":
		while _current_choices.size() < MAX_CHOICES and not cyber_pool.is_empty():
			_current_choices.append(cyber_pool.pop_back())
		while _current_choices.size() < MAX_CHOICES and not eldritch_pool.is_empty():
			_current_choices.append(eldritch_pool.pop_back())
	elif pool_mode == "eldritch":
		while _current_choices.size() < MAX_CHOICES and not eldritch_pool.is_empty():
			_current_choices.append(eldritch_pool.pop_back())
		while _current_choices.size() < MAX_CHOICES and not cyber_pool.is_empty():
			_current_choices.append(cyber_pool.pop_back())
	else:
		if not cyber_pool.is_empty():
			_current_choices.append(cyber_pool.pop_back())
		if not eldritch_pool.is_empty():
			_current_choices.append(eldritch_pool.pop_back())
		var remainder: Array[Dictionary] = UpgradePoolPolicy.avoid_repeat_order(cyber_pool + eldritch_pool, avoid_ids)
		while _current_choices.size() < MAX_CHOICES and not remainder.is_empty():
			_current_choices.append(remainder.pop_back())
		_current_choices.shuffle()

	state = GameState.LEVEL_UP
	_levelup_lock_timer = 0.45
	_upgrade_focus_idx = 1 if _current_choices.size() >= 2 else 0
	get_tree().paused = true
	AudioSfx.set_menu_duck(true)
	hud.show_upgrade_choices(_current_choices, arena.player.upgrade_stacks, arena.player)
	hud.set_upgrade_reroll_state(_upgrade_rerolls_left, _upgrade_reroll_cost, arena.shop_mgr.can_afford(_upgrade_reroll_cost))
	hud.set_upgrade_lock_progress(0.0, _upgrade_focus_idx)


func _on_upgrade_reroll() -> void:
	if state != GameState.LEVEL_UP or _levelup_lock_timer > 0.0:
		return
	var previous_ids: Array[String] = []
	for choice in _current_choices:
		previous_ids.append(str(choice.get("id", "")))
	var is_paid: bool = _upgrade_rerolls_left <= 0
	var paid_cost: int = 0
	if is_paid:
		paid_cost = _upgrade_reroll_cost
		if not arena.shop_mgr.spend_credits(paid_cost):
			return
		_upgrade_reroll_cost += UpgradePoolPolicy.PAID_REROLL_STEP_COST
	else:
		_upgrade_rerolls_left -= 1
	AudioSfx.play_ui("ui_click", 0.04)
	if _telemetry != null:
		_telemetry.record("card_reroll", {
			"wave": arena.director.wave_number,
			"remaining": _upgrade_rerolls_left,
			"paid": is_paid,
			"cost": paid_cost,
			"credits": arena.shop_mgr.abyss_credits,
		})
	_refresh_upgrade_choices(previous_ids)


func _on_upgrade_chosen(upg: Dictionary) -> void:
	if _telemetry != null:
		_telemetry.record("card", {
			"id": str(upg.get("id", "")),
			"faction": str(upg.get("faction", "")),
			"stacks": int(arena.player.upgrade_stacks.get(str(upg.get("id", "")), 0)) + 1,
			"san": arena.player.san,
			"route": arena.player.get_san_route_label(),
			"wave": arena.director.wave_number,
		})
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
		_upgrade_rerolls_left = 0
		_upgrade_reroll_cost = UpgradePoolPolicy.PAID_REROLL_BASE_COST
		hud.hide_upgrade_choices()
		state = GameState.PLAYING
		get_tree().paused = false
		AudioSfx.set_menu_duck(false)
		if _unlock_doors_after_modal:
			_unlock_doors_after_modal = false
			arena.advance_after_terminal_reward()


## 死亡信号在死亡演出结束后才发；实战时钟与存活秒数在玩家倒下那一刻就冻结，
## 所以事件里的 c / survived 仍是死亡瞬间，t（世界时钟）才包含死亡演出。
func _on_player_died() -> void:
	if _telemetry != null:
		_telemetry.record("player_death", {
			"wave": arena.director.wave_number,
			"elapsed": arena.elapsed,
			"survived": arena.survived_seconds,
			"hp": arena.player.hp,
			"san": arena.player.san,
			"route": arena.player.get_san_route_label(),
			"level": arena.player.level,
		})
	_end_run(false)


func _end_run(victory: bool) -> void:
	if state == GameState.GAME_OVER:
		return
	state = GameState.GAME_OVER
	hud.hide_tutorial_step()
	arena.stop_run()
	overlay.hide_build_inspector()
	var wave_reached: int = arena.waves_reached()
	var total_waves: int = arena.director.total_waves
	var best_before: int = SaveManager.best_score
	var counts_for_progress: bool = _run_mode != RUN_MODE_BOSS
	var run_summary: Dictionary = SaveManager.record_run_end(
		victory,
		wave_reached,
		arena.score,
		arena.kills,
		arena.parries,
		arena.executions,
		arena.shop_mgr.credits_earned,
		arena.shop_mgr.credits_spent,
		counts_for_progress
	)
	if _run_mode == RUN_MODE_STANDARD or _run_mode == RUN_MODE_CONTINUE:
		SaveManager.clear_run_checkpoint()
	var final_score: int = int(run_summary.get("final_score", arena.score))
	var grade: Dictionary = RunGrade.evaluate(final_score, arena.parries, arena.executions, victory)
	run_summary["grade_id"] = str(grade.get("id", "C"))
	run_summary["grade_label"] = str(grade.get("label", "C"))
	run_summary["best_before"] = best_before
	run_summary["new_best"] = counts_for_progress and final_score > best_before and final_score > 0
	run_summary["run_mode"] = _run_mode
	run_summary["victory"] = victory
	run_summary["wave_reached"] = wave_reached
	run_summary["wave"] = wave_reached
	run_summary["kills"] = arena.kills
	run_summary["parries"] = arena.parries
	run_summary["executions"] = arena.executions
	run_summary["mode"] = _run_mode
	run_summary["elapsed"] = arena.elapsed
	run_summary["combat_sec"] = arena.combat_seconds
	run_summary["survival_sec"] = arena.survived_seconds
	run_summary["route"] = arena.player.get_san_route_label()
	run_summary["san"] = arena.player.san
	run_summary["level"] = arena.player.level
	run_summary["build"] = arena.player.get_build_summary()
	run_summary["credits"] = arena.shop_mgr.abyss_credits
	run_summary["combat_analysis"] = arena.build_combat_analysis()
	if _telemetry != null:
		_telemetry.record("run_end", {
			"victory": victory,
			"wave": wave_reached,
			"elapsed": arena.elapsed,
			"survived": arena.survived_seconds,
			"score": arena.score,
			"final_score": final_score,
			"grade": str(run_summary.get("grade_id", "C")),
			"hp": arena.player.hp,
			"san": arena.player.san,
			"route": arena.player.get_san_route_label(),
			"level": arena.player.level,
		})
		_telemetry.commit(run_summary)
		_telemetry = null
		arena.telemetry = null
	if _run_mode == RUN_MODE_DAILY:
		run_summary["daily_new_best"] = SaveManager.record_daily_result(
			SaveManager.today_key(),
			final_score,
			victory,
			wave_reached
		)
	SaveManager.last_run_summary = run_summary.duplicate(true)
	AudioSfx.set_menu_duck(false)
	AudioSfx.play_ui("victory" if victory else "defeat", 0.01, 0.0)
	get_tree().paused = true
	hud.show_result(
		victory,
		arena.elapsed,
		arena.kills,
		int(run_summary.get("final_score", arena.score)),
		arena.player.level,
		arena.player.san,
		arena.parries,
		arena.executions,
		wave_reached,
		total_waves,
		run_summary
	)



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
	var preview: Dictionary = arena.shop_mgr.shelf[index] if index >= 0 and index < arena.shop_mgr.shelf.size() else {}
	var res: Dictionary = arena.shop_mgr.buy_offer(index, arena.player)
	if _telemetry != null:
		_telemetry.record("shop_buy", {
			"category": str(preview.get("category", "")),
			"id": str(preview.get("id", "")),
			"price": int(preview.get("price", 0)),
			"ok": bool(res.get("ok", false)),
			"wave": arena.director.wave_number,
			"credits": arena.shop_mgr.abyss_credits,
		})
	if bool(res.get("ok", false)):
		var offer: Dictionary = res["offer"]
		AudioSfx.play_ui("level_up", 0.04)
		hud.shop_modal.set_feedback("√ 已购入 %s · 本局立即生效！" % str(offer.get("name", "")), true)
	else:
		AudioSfx.play_ui("ui_hover", 0.03)
		hud.shop_modal.set_feedback("× 无法购买：深渊币不足或已售罄", false)


func _on_shop_refresh() -> void:
	if state != GameState.SHOP:
		return
	var cost_before: int = arena.shop_mgr.refresh_cost
	var ok: bool = arena.shop_mgr.refresh_stock(arena.player)
	if _telemetry != null:
		_telemetry.record("shop_refresh", {
			"cost": cost_before,
			"ok": ok,
			"wave": arena.director.wave_number,
			"credits": arena.shop_mgr.abyss_credits,
		})
	if ok:
		AudioSfx.play_ui("ui_click", 0.04)
		hud.shop_modal.set_feedback("→ 货架已刷新！本波下次刷新费用 ¢%d" % arena.shop_mgr.refresh_cost, false)
	else:
		hud.shop_modal.set_feedback("× 深渊币不足，无法刷新货架", false)


func _on_shop_san_preset(value: float) -> void:
	if state != GameState.SHOP:
		return
	var ok: bool = arena.player.apply_san_calibration(value)
	if _telemetry != null:
		_telemetry.record("san_preset", {
			"value": value,
			"ok": ok,
			"wave": arena.director.wave_number,
		})
	if ok:
		AudioSfx.play_ui("ui_click", 0.04)
		hud.shop_modal.set_feedback("√ 理智已实时校准至 %d" % int(value), true)
		hud.shop_modal._schedule_refresh()


func _on_shop_closed() -> void:
	if state == GameState.SHOP:
		state = GameState.PLAYING
		get_tree().paused = false
		AudioSfx.set_menu_duck(false)
