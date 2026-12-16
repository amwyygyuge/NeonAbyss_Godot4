class_name CombatArena
extends Node3D

## Core 2.5D Diorama Action-Combat Simulation Arena:
## - Bullet-Time Slow-Mo (enemies/bullets slow to 0.22x while player stays crisp at 0.78x!)
## - Synapse Style Rank System (D -> C -> B -> A -> S -> SS -> ABYSS with move-variety bonus!)
## - Sekiro-Style Parry Reflection, Flash Execution + Chain Shockwave, Bomber Bowling & Pure Keyboard Soft-Lock!

signal wave_updated(wave_title: String, elapsed: float, kills: int, score: int)
signal boss_spawned(boss_name: String, hp: float, max_hp: float)
signal boss_hp_updated(hp: float, max_hp: float, phase: int)
signal boss_defeated()
signal banner_requested(text: String, color: Color)
signal hit_flash_requested(intensity: float)
signal hit_dir_requested(dir_screen: Vector2)
signal impact_flash_requested(intensity: float)
signal impact_frame_requested(request: ImpactFrameRequest)
signal chain_updated(chain_count: int, chain_ratio: float)
signal style_updated(rank_id: String, rank_title: String, rank_color: Color, rank_ratio: float, parries: int, executions: int)
signal radar_updated(player_pos: Vector2, player_angle: float, enemy_points: Array, hostiles_count: int)
signal radar_layout_updated(half_size: Vector2, solid_walls: Array[Rect2], interactable_points: Array)
signal room_reward_triggered(reward_type: String, pool_mode: String, card_picks: int)
signal shop_requested()
signal credits_updated(credits: int)
signal interact_prompt_changed(is_visible: bool, title: String, subtitle: String, color: Color)
signal room_transition_updated(alpha: float)
signal coach_hint_requested(text: String)
signal san_route_flashed(is_cyber: bool)
signal tutorial_step_changed(step: int, total: int, title: String, prompt: String)
signal tutorial_completed()

## 近战触发漫画冲击帧的刀种与强度；普通命中/终段重击仍只走对比度冲击。
const MELEE_IMPACT_FRAME_STRENGTH: Dictionary = {
	"iai": 0.80,
	"riposte": 0.78,
}
## 敌人身体分离：拉大间距防止群怪叠成肉球互相遮挡前摇。
const ENEMY_SEPARATION_PUSH: float = 9.0
const ENEMY_SEPARATION_GAP: float = 26.0
## AI 攻击令牌池：同时最多放行有限数量的近战/远程出手，错峰间隔防止同帧齐发。
const ATTACK_TOKEN_STAGGER_SEC: float = 0.35
## 斩杀冲击波只负责推开周围杂兵制造呼吸感，不再顺手把全屏推进连环破防。
const EXEC_SHOCKWAVE_RADIUS: float = 155.0
const EXEC_SHOCKWAVE_DAMAGE: float = 6.0
const EXEC_SHOCKWAVE_STAGGER: float = 8.0
const EXEC_CHAIN_SHOCKWAVE_RADIUS: float = 280.0
const EXEC_CHAIN_SHOCKWAVE_DAMAGE: float = 12.0
const EXEC_CHAIN_SHOCKWAVE_STAGGER: float = 18.0
## Boss 处决扣最大生命比例；非 Boss 高于 20% 血量破防处决造成高额伤害 + 晕眩 + 重置架势条。
## 每次首领处决扣最大生命比例（首刀）；同一幕重复处决逐次衰减并延长锁定。
const EXEC_BOSS_DAMAGE_RATIO: float = 0.02
const EXEC_BOSS_DIMINISHING: float = 0.65
const EXEC_BOSS_LOCK_GROWTH: float = 0.35
const EXEC_STAGGER_BREAK_DMG_RATIO: float = 0.28
const EXEC_STAGGER_BREAK_STUN_SEC: float = 2.2
const EXEC_BOSS_STUN_SEC: float = 1.15
const EXEC_BOSS_LOCK_SEC: float = 1.6
const ABYSS_BOSS_STAGGER_MULT: float = 1.25
const TRAINING_HEADER: String = "零九训练舱 · 基础战斗"
## Boss 击破后的终结演出（真实秒）：先看消亡爆散、慢动作与横幅，再进结算画面。
const VICTORY_BEAT_SEC: float = 2.2
const VICTORY_SLOWMO_SEC: float = 0.9
const VICTORY_INVULN_MARGIN: float = 0.5

var stage: Arena3DStage = null
var _stage_preview_ready: bool = false
var vfx: Vfx3DLayer = null
var player: PlayerActor = null
var director: RunDirector = RunDirector.new()
var shop_mgr: InRunShopManager = InRunShopManager.new()
var mechanics: StageMechanicsRegistry = null
var protocols: ProtocolRules = ProtocolRules.new()
var coach: CoachDirector = null
var tutorial: CombatTutorial = null
## 平衡遥测：由 Main 在开局时注入；为空时所有记录自动跳过。
var telemetry: RunTelemetry = null
## 本局伤害/首领阶段账本（结算写入 summary，不逐击刷 JSONL）。
var combat_ledger: CombatLedger = CombatLedger.new()
## 本局种子：驱动波次异变等确定性随机；由 Main 在 start_new_run 前写入。
var run_seed: int = 0
var active_wave_event: Dictionary = {}
var _wave_event_credit_mult: float = 1.0
var _wave_event_score_mult: float = 1.0
var _longest_exec_chain: int = 0
var _boss_exec_count_in_act: int = 0

var _enemies: Array[EnemyActor] = []
var _projectiles: Array[Projectile] = []
var _pickups: Array[PickupItem] = []
var _hazards: Array[HazardZone] = []
var _interactables: Array[RoomInteractable] = []
var _nearest_interactable: RoomInteractable = null

var _entity_root: Node3D = null
var _warmup_root: Node3D = null
var active: bool = false
var checkpoints_enabled: bool = true
var elapsed: float = 0.0
var kills: int = 0
var score: int = 0
var parries: int = 0
var executions: int = 0
var _spawn_timer: float = 0.8
var _boss_ref: EnemyActor = null
var _boss_triggered: bool = false
var _victory_beat_timer: float = 0.0
var _victory_cleanup_pending: bool = false
## 震屏：22 为满创伤基准；噪声平滑 + 轻微 roll，替代逐帧均匀随机。
const SHAKE_FULL_AMOUNT: float = 22.0
const SHAKE_MAX_OFFSET: float = 24.0
const SHAKE_MAX_ROLL: float = 0.035
const SHAKE_DECAY: float = 2.2
const SHAKE_DIRECTION_BLEND: float = 0.45

var _shake_trauma: float = 0.0
var _shake_dir: Vector2 = Vector2.ZERO
var _shake_clock: float = 0.0
var _cam_kick: Vector2 = Vector2.ZERO
var _zoom_punch: float = 0.0
var _hitstop_timer: float = 0.0
var _hit_stop_policy: HitStopPolicy = HitStopPolicy.new()
var _fx_clock: float = 0.0
var _slowmo_timer: float = 0.0
var _combo_count: int = 0
var _combo_timer: float = 0.0
var _rain_splash_timer: float = 0.0
var _radar_timer: float = 0.0
var _nav_timer: float = 0.0
var _gimmick_timer: float = 5.5
var _boss_add_timer: float = 11.0
var _last_prompt_key: String = ""
var selected_stage_id: String = RoomLibrary.DEFAULT_STAGE_ID
var waves_cleared: int = 0
var elite_waves_cleared: int = 0
var survived_seconds: float = 0.0
## 未缩放的真实战斗秒数：只累积 COMBAT/BOSS_FIGHT 帧（顿帧算、菜单/终端/结算不算），
## 遥测的实战时长与 Boss TTK 用它，避免子弹时间把 TTK 压短或拉长。
var combat_seconds: float = 0.0

# Synapse Style Rank state
var _style_pts: float = 0.0
var _style_decay_delay: float = 0.0
var _last_style_action: String = ""
var _current_style_id: String = "D"
# AI 攻击令牌池：限制同时进入前摇/攻击的近战与远程敌人数量并错峰发放
var _melee_attack_tokens: Dictionary = {}
var _ranged_attack_tokens: Dictionary = {}
var _last_attack_grant_time: float = -10.0
var _current_world_scale: float = 1.0


func get_current_world_scale() -> float:
	return _current_world_scale


func _ready() -> void:
	stage = Arena3DStage.new()
	add_child(stage)

	_entity_root = Node3D.new()
	add_child(_entity_root)

	vfx = Vfx3DLayer.new()
	vfx.camera_ref = stage.camera
	add_child(vfx)

	add_child(ModelResidency.new())
	mechanics = StageMechanicsRegistry.new()
	add_child(mechanics)
	mechanics.activate_stage(RoomLibrary.resolve_blueprint_id(selected_stage_id))
	player = PlayerActor.new()
	_entity_root.add_child(player)
	shop_mgr.credits_changed.connect(_on_credits_changed)
	player.san_route_changed.connect(_on_player_san_route_changed)

	coach = CoachDirector.new()
	coach.bind_seen(SaveManager.tutorial_seen)
	coach.hint_requested.connect(func(text: String) -> void:
		if tutorial == null or not tutorial.is_active():
			coach_hint_requested.emit(text)
	)
	add_child(coach)


func preview_stage(stage_id: String) -> void:
	selected_stage_id = stage_id
	var stage_data: RoomData = RoomLibrary.get_stage(stage_id)
	stage.load_room(stage_data)
	stage.reset_camera(Vector2.ZERO)
	stage.set_vista_mode(true, true)
	# 标题页已经建过同一个房间：首局直接复用，省掉一次整场 GLB/灯光/材质重建。
	_stage_preview_ready = true


## Web 启动序列：逐帧装配停机坪后就把"预览已就绪"置位，
## 首局 `start_new_run` 直接复用，不再重建整场。
func prepare_preview_async(stage_id: String, on_progress: Callable = Callable()) -> void:
	selected_stage_id = stage_id
	var stage_data: RoomData = RoomLibrary.get_stage(stage_id)
	await stage.prepare_room_async(stage_data, on_progress)
	stage.reset_camera(Vector2.ZERO)
	stage.set_vista_mode(true, true)
	_stage_preview_ready = true


## 首次出现才编译/上传的内容（敌人贴图、章节机关 GLB、弹幕与 VFX 材质）在加载阶段预热。
func warmup_content_async(on_progress: Callable = Callable()) -> void:
	var service: ContentWarmupService = ContentWarmupService.new()
	await service.run(self, on_progress)
	if _warmup_root != null and is_instance_valid(_warmup_root):
		_warmup_root.queue_free()
		_warmup_root = null


## 预热实体统一挂这里：与战斗实体同世界、同相机，预热完整体释放。
func warmup_root() -> Node3D:
	if _warmup_root == null or not is_instance_valid(_warmup_root):
		_warmup_root = Node3D.new()
		_warmup_root.name = "WarmupRoot"
		_entity_root.add_child(_warmup_root)
	return _warmup_root


func _reset_run_state() -> void:
	_clear_entities()
	mechanics.activate_stage(RoomLibrary.resolve_blueprint_id(selected_stage_id))
	vfx.clear_all()
	player.reset_for_run()
	protocols = ProtocolRules.from_active(SaveManager.active_protocols)
	player.protocols = protocols
	shop_mgr.reset_for_run()
	if coach != null:
		coach.reset()
		coach.bind_seen(SaveManager.tutorial_seen)
	elapsed = 0.0
	kills = 0
	score = 0
	parries = 0
	executions = 0
	_longest_exec_chain = 0
	_boss_exec_count_in_act = 0
	combat_ledger.reset()
	active_wave_event = {}
	_wave_event_credit_mult = 1.0
	_wave_event_score_mult = 1.0
	waves_cleared = 0
	elite_waves_cleared = 0
	survived_seconds = 0.0
	combat_seconds = 0.0
	_boss_ref = null
	_boss_triggered = false
	_victory_beat_timer = 0.0
	_victory_cleanup_pending = false
	shake_trauma_reset()
	_cam_kick = Vector2.ZERO
	_zoom_punch = 0.0
	_hitstop_timer = 0.0
	_hit_stop_policy.reset()
	_fx_clock = 0.0
	_slowmo_timer = 0.0
	_combo_count = 0
	_combo_timer = 0.0
	_rain_splash_timer = 0.0
	_radar_timer = 0.0
	_nav_timer = 0.0
	_gimmick_timer = 6.5
	_boss_add_timer = 11.5
	_last_prompt_key = ""
	_style_pts = 0.0
	_style_decay_delay = 0.0
	_last_style_action = ""
	_current_style_id = "D"
	AudioSfx.set_menu_duck(false)
	chain_updated.emit(0, 0.0)
	_emit_style_rank()
	room_transition_updated.emit(0.0)
	interact_prompt_changed.emit(false, "", "", GameData.COLOR_CYBER_CYAN)


func _end_tutorial() -> void:
	if tutorial == null:
		return
	tutorial.abort()
	tutorial.queue_free()
	tutorial = null


## 首次进入正式局前的独立训练舱：无波次、无机关，只保留指定 AI 的训练机偶。
func start_tutorial() -> void:
	selected_stage_id = RoomLibrary.TRAINING_STAGE_ID
	_end_tutorial()
	_reset_run_state()
	protocols = ProtocolRules.new()
	player.protocols = protocols
	active = true
	checkpoints_enabled = false
	var st_data: RoomData = RoomLibrary.get_training_stage()
	director.current_stage = st_data
	director.stage_id = st_data.id
	director.wave_number = 1
	director.total_waves = 1
	director.state = RunDirector.StageState.COMBAT
	_stage_preview_ready = false
	stage.load_room(st_data)
	AudioSfx.start_bgm("battle")
	AudioSfx.start_ambience(false)
	stage.set_stage_intensity(0)
	var safe_spawn: Vector2 = stage.resolve_obstacle_push(st_data.player_spawn, player.radius)
	player.set_room_spawn(safe_spawn)
	stage.reset_camera(safe_spawn)
	stage.nav.update_flow_to(safe_spawn, true)
	var dummy_pos: Vector2 = stage.resolve_obstacle_push(safe_spawn + CombatTutorial.DUMMY_AHEAD, 24.0)
	var dummy: EnemyActor = _spawn_enemy("training_husk", dummy_pos, 1.0)
	tutorial = CombatTutorial.new()
	add_child(tutorial)
	tutorial.step_changed.connect(func(step: int, total: int, title: String, prompt: String) -> void:
		tutorial_step_changed.emit(step, total, title, prompt)
	)
	# 训练时机反馈（按早/按晚/朝向/距离）走底部情境提示条：与正式局同一套呈现，不额外开 UI。
	tutorial.hint_requested.connect(func(text: String) -> void:
		coach_hint_requested.emit(text)
	)
	tutorial.completed.connect(func() -> void:
		tutorial_completed.emit()
	)
	tutorial.begin(self, dummy)
	if coach != null:
		coach.notice_run_start()
	wave_updated.emit(TRAINING_HEADER, 0.0, 0, 0)
	AudioSfx.play_ui("wave_banner", 0.03, 0.0)
	banner_requested.emit("战斗训练 · 先学会活下来", GameData.COLOR_CYBER_CYAN)
	_emit_radar_layout()


func start_new_run(stage_id: String = "", record_start: bool = true) -> void:
	if stage_id != "":
		selected_stage_id = stage_id
	_end_tutorial()
	_reset_run_state()
	active = true
	if record_start:
		SaveManager.record_run_start()

	var st_data: RoomData = director.start_stage(selected_stage_id)
	var reuse_preview_stage: bool = _stage_preview_ready and stage.current_stage_id == st_data.id
	_stage_preview_ready = false
	if not reuse_preview_stage:
		stage.load_room(st_data)
	AudioSfx.start_bgm("battle")
	AudioSfx.start_ambience(false)
	stage.set_stage_intensity(0)
	var safe_spawn: Vector2 = stage.resolve_obstacle_push(st_data.player_spawn, player.radius)
	player.set_room_spawn(safe_spawn)
	if reuse_preview_stage:
		# 从标题高空巡航景别平滑俯冲推进到战斗机位
		stage.set_vista_mode(false, false)
	else:
		stage.reset_camera(safe_spawn)
	stage.nav.update_flow_to(safe_spawn, true)
	_on_wave_started()

	var theme: Dictionary = RoomLibrary.get_theme(st_data.theme_id)
	var col: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)
	banner_requested.emit("%s · %s" % [st_data.display_name, st_data.gimmick_name], col)
	AudioSfx.play_ui("wave_banner", 0.03, 0.0)
	_emit_radar_layout()
	wave_updated.emit(director.get_header_text(), elapsed, kills, score)
	if coach != null:
		coach.notice_run_start()


func waves_reached() -> int:
	return director.wave_number


func _on_wave_started() -> void:
	_apply_wave_event()
	mechanics.on_wave_start(director.wave_number, self)
	_spawn_protocol_elites()
	if telemetry != null:
		telemetry.record("wave_start", {
			"wave": director.wave_number,
			"elite": director.current_wave_is_elite,
			"difficulty": director.get_wave_difficulty(),
			"hp_scale": director.get_wave_hp_scale(),
			"hp": player.hp,
			"san": player.san,
			"route": player.get_san_route_label(),
			"level": player.level,
		})


## 每波重置临时异变修正，并为本波普通战抽取一个确定性事件（第 1 波、首领波为空）。
func _apply_wave_event() -> void:
	player.reset_wave_event_modifiers()
	var normal_waves: int = maxi(director.total_waves - 1, 0)
	active_wave_event = WaveEventRules.event_for_wave(run_seed, director.wave_number, normal_waves)
	_wave_event_credit_mult = float(active_wave_event.get("credit_mult", 1.0))
	_wave_event_score_mult = float(active_wave_event.get("score_mult", 1.0))
	player.wave_event_overdrive_mult = float(active_wave_event.get("overdrive_mult", 1.0))
	player.wave_event_stagger_mult = float(active_wave_event.get("stagger_mult", 1.0))
	player.wave_event_parry_add = float(active_wave_event.get("parry_add", 0.0))
	if active_wave_event.is_empty():
		return
	if telemetry != null:
		telemetry.record("wave_event", {
			"id": str(active_wave_event.get("id", "")),
			"name": str(active_wave_event.get("name", "")),
			"wave": director.wave_number,
		})
	coach_hint_requested.emit("本波异变 · %s：%s" % [
		str(active_wave_event.get("name", "")),
		str(active_wave_event.get("desc", "")),
	])


func _scaled_credits(base: int) -> int:
	if base <= 0:
		return 0
	return maxi(1, roundi(float(base) * _wave_event_credit_mult))


## 眷属潮涌：每波额外多刷 1 名精英（首领波不叠，避免挤占 Boss 演出）。
func _spawn_protocol_elites() -> void:
	# 第 1 波没有构筑与商店资源；额外精英从第 3 波开始，避免 950 HP 收割者堵死开局。
	if protocols.extra_elites_per_wave() <= 0 or director.state == RunDirector.StageState.BOSS_FIGHT or director.wave_number < 3:
		return
	for _i in range(protocols.extra_elites_per_wave()):
		_spawn_enemy("abyss_reaper", _pick_spawn_position(), director.get_wave_difficulty())


func _spawn_inter_wave_terminals() -> void:
	_clear_interactables()
	var st: RoomData = director.current_stage
	if st == null:
		return
	shop_mgr.ensure_wave_stock(director.wave_number, player)
	var choices: Array[Dictionary] = director.generate_inter_wave_terminals()
	var positions: Array[Vector2] = st.get_terminal_positions(choices.size())
	for i in range(choices.size()):
		var ch: Dictionary = choices[i]
		var tdef: Dictionary = ch["def"]
		var pos: Vector2 = stage.resolve_obstacle_push(positions[i], 44.0)
		var term := RoomInteractable.new()
		term.setup(
			"reward_terminal",
			pos,
			tdef.get("color", GameData.COLOR_CYBER_CYAN),
			"[F] %s · 选择后关闭黑市" % str(tdef.get("title", "核心终端")),
			str(tdef.get("desc", "")),
			{"terminal_id": str(ch["terminal_id"]), "pool_mode": str(tdef.get("pool_mode", "cyber")), "card_picks": int(ch.get("card_picks", 1))},
			112.0
		)
		_entity_root.add_child(term)
		_interactables.append(term)
		vfx.spawn_ring(pos, 12.0, 125.0, term.accent_color, 0.40, 4.2)
		vfx.spawn_glow(pos, term.accent_color, 115.0, 0.34, 0.85)
	# Independent non-consuming Black Market Shop terminal beside inter-wave choice terminals
	var shop_pos: Vector2 = stage.resolve_obstacle_push(st.terminal_anchor + Vector2(0.0, 148.0), 44.0)
	var shop_term := RoomInteractable.new()
	shop_term.setup(
		"black_market_shop",
		shop_pos,
		Color(1.0, 0.72, 0.16, 1.0),
		"[F] 黑市义体商栈 (持有 ¢%d)" % shop_mgr.abyss_credits,
		"购买动作模组 / 底盘强化 / 补给 · 不占路线终端",
		{"terminal_id": "black_market_shop"},
		112.0
	)
	_entity_root.add_child(shop_term)
	_interactables.append(shop_term)
	vfx.spawn_ring(shop_pos, 12.0, 130.0, shop_term.accent_color, 0.40, 4.2)
	vfx.spawn_glow(shop_pos, shop_term.accent_color, 120.0, 0.34, 0.85)
	_emit_radar_layout()


func _on_credits_changed(val: int) -> void:
	credits_updated.emit(val)
	for it in _interactables:
		if is_instance_valid(it) and it.kind == "black_market_shop" and not it.consumed:
			it.title = "[F] 黑市义体商栈 (持有 ¢%d)" % val


func _clear_interactables() -> void:
	for it in _interactables:
		if is_instance_valid(it):
			it.queue_free()
	_interactables.clear()
	_nearest_interactable = null
	_last_prompt_key = ""
	interact_prompt_changed.emit(false, "", "", GameData.COLOR_CYBER_CYAN)


func advance_after_terminal_reward() -> void:
	if not active or director.state != RunDirector.StageState.TERMINAL_CHOICE:
		return
	_clear_interactables()
	if not director.advance_to_next_wave():
		return
	stage.set_stage_intensity(director.get_atmosphere_level())
	_on_wave_started()
	if director.state == RunDirector.StageState.BOSS_FIGHT:
		_trigger_boss()
	else:
		AudioSfx.play_ui("wave_banner", 0.03, 0.0)
		var col: Color = GameData.COLOR_GOLD if director.current_wave_is_elite else GameData.COLOR_CYBER_CYAN
		var wave_banner: String = director.current_wave_title
		if not active_wave_event.is_empty():
			wave_banner += " // " + str(active_wave_event.get("name", ""))
			coach_hint_requested.emit(WaveEventRules.label_for(active_wave_event))
		banner_requested.emit(wave_banner, col)
	_emit_radar_layout()
	wave_updated.emit(director.get_header_text(), elapsed, kills, score)
	_store_checkpoint()


func try_interact() -> bool:
	if not active or _nearest_interactable == null or not is_instance_valid(_nearest_interactable) or _nearest_interactable.consumed:
		return false

	var item: RoomInteractable = _nearest_interactable
	if item.kind == "black_market_shop":
		shop_requested.emit()
		return true
	if item.kind == "reward_terminal":
		var term_id: String = str(item.payload.get("terminal_id", "cyber_chip"))
		var pool_mode: String = str(item.payload.get("pool_mode", "cyber"))
		var card_picks: int = int(item.payload.get("card_picks", 1))
		# Consume all inter-wave choice terminals once player picks their route!
		for it in _interactables:
			if is_instance_valid(it):
				it.mark_consumed()
		interact_prompt_changed.emit(false, "", "", GameData.COLOR_CYBER_CYAN)
		AudioSfx.play_ui("level_up", 0.04, 1.0)

		if term_id == "supply_cache":
			player.heal(45.0)
			player.refill_combat_reserves()
			vfx.spawn_ring(player.pos2d, 10.0, 115.0, Color(0.24, 1.0, 0.56, 1.0), 0.34, 4.0)
			vfx.spawn_text(player.pos2d + Vector2(0, -34), "生命恢复 · 弹药护盾补满", Color(0.24, 1.0, 0.56, 1.0), true)
		elif term_id == "elite_vault":
			player.fill_overdrive()
			vfx.spawn_ring(player.pos2d, 10.0, 130.0, GameData.COLOR_GOLD, 0.34, 4.2)
			vfx.spawn_text(player.pos2d + Vector2(0, -34), "双核金库 · 超载充能满额!", GameData.COLOR_GOLD, true)
		elif term_id == "cyber_overclock_vault":
			player.hp = maxf(player.hp - 20.0, 10.0)
			player.hp_changed.emit(player.hp, player.max_hp)
			if player.san < 85.0:
				player.modify_san(85.0 - player.san, true)
			player.fill_overdrive()
			vfx.spawn_ring(player.pos2d, 12.0, 140.0, GameData.COLOR_CYBER_CYAN, 0.36, 4.4)
			vfx.spawn_text(player.pos2d + Vector2(0, -34), "-20 生命 · 精密过载 · 双赛博芯片！", GameData.COLOR_CYBER_CYAN, true)
		elif term_id == "blood_sacrifice":
			player.hp = maxf(player.hp - 20.0, 10.0)
			player.hp_changed.emit(player.hp, player.max_hp)
			player.modify_san(-20.0, true)
			player.fill_overdrive()
			vfx.spawn_ring(player.pos2d, 12.0, 140.0, GameData.COLOR_ABYSS_CRIMSON, 0.36, 4.4)
			vfx.spawn_text(player.pos2d + Vector2(0, -34), "-20 生命 · 血肉献祭 · 双深渊契约！", GameData.COLOR_ABYSS_PURPLE, true)

		_emit_radar_layout()
		room_reward_triggered.emit(term_id, pool_mode, card_picks)
		return true
	return false


func _emit_radar_layout() -> void:
	var ipoints: Array = []
	for it in _interactables:
		if is_instance_valid(it) and not it.consumed:
			ipoints.append({
				"pos": it.pos2d,
				"kind": it.kind,
				"color": it.accent_color,
			})
	radar_layout_updated.emit(stage.current_half_size, stage.solid_walls, ipoints)


func stop_run() -> void:
	active = false
	_end_tutorial()
	_victory_beat_timer = 0.0
	_victory_cleanup_pending = false
	interact_prompt_changed.emit(false, "", "", GameData.COLOR_CYBER_CYAN)
	AudioSfx.stop_bgm(0.65)


## 结算/暂停回标题：保留已装配好的停机坪，清掉本局实体并复位可复用状态，
## 避免回标题后残留敌人、终端、Boss 或死亡姿势。
func return_to_title() -> void:
	active = false
	_end_tutorial()
	_boss_ref = null
	_boss_triggered = false
	_victory_beat_timer = 0.0
	_victory_cleanup_pending = false
	_clear_entities()
	vfx.clear_all()
	shop_mgr.reset_for_run()
	player.reset_for_run()
	stage.set_stage_intensity(0)
	stage.restore_all_props()
	stage.reset_camera(Vector2.ZERO)
	stage.set_vista_mode(true, true)
	stage.nav.update_flow_to(Vector2.ZERO, true)
	director.state = RunDirector.StageState.ENTERING
	room_transition_updated.emit(0.0)
	interact_prompt_changed.emit(false, "", "", GameData.COLOR_CYBER_CYAN)


func _clear_entities() -> void:
	if mechanics != null:
		mechanics.reset()
	for e in _enemies:
		if is_instance_valid(e):
			e.queue_free()
	_enemies.clear()
	for p in _projectiles:
		if is_instance_valid(p):
			p.queue_free()
	_projectiles.clear()
	for item in _pickups:
		if is_instance_valid(item):
			item.queue_free()
	_pickups.clear()
	for h in _hazards:
		if is_instance_valid(h):
			h.queue_free()
	_hazards.clear()
	_melee_attack_tokens.clear()
	_ranged_attack_tokens.clear()
	_last_attack_grant_time = -10.0
	_clear_interactables()


func force_spawn_boss() -> void:
	if not active or _boss_triggered:
		return
	for e in _enemies:
		if is_instance_valid(e):
			e.queue_free()
	_enemies.clear()
	_clear_interactables()
	director.jump_to_boss_wave()
	stage.set_stage_intensity(2)
	_trigger_boss()


# --- DevTools (F1) Helpers for Boutique Arena & Web Preview Testing ---

func dev_clear_wave() -> void:
	if not active:
		return
	for e in _enemies:
		if is_instance_valid(e):
			if e.is_boss:
				_boss_ref = null
			e.queue_free()
	_enemies.clear()
	for pr in _projectiles:
		if is_instance_valid(pr) and not pr.is_player:
			pr.queue_free()
	_projectiles = _projectiles.filter(func(p: Projectile) -> bool: return is_instance_valid(p))
	director.all_batches_spawned = true
	if director.state == RunDirector.StageState.BOSS_FIGHT:
		_begin_victory_beat()
		return
	if director.state == RunDirector.StageState.ENTERING or director.state == RunDirector.StageState.COMBAT:
		_on_wave_cleared()


func dev_skip_next_wave() -> void:
	if not active:
		return
	for e in _enemies:
		if is_instance_valid(e):
			e.queue_free()
	_enemies.clear()
	_clear_interactables()
	if director.advance_to_next_wave():
		stage.set_stage_intensity(director.get_atmosphere_level())
		if director.state == RunDirector.StageState.BOSS_FIGHT:
			_trigger_boss()
		else:
			banner_requested.emit(director.current_wave_title, GameData.COLOR_CYBER_CYAN)


func dev_toggle_god_mode() -> bool:
	player.god_mode = not player.god_mode
	banner_requested.emit("调试 // 无敌模式：" + ("开启" if player.god_mode else "关闭"), GameData.COLOR_GOLD)
	return player.god_mode


func dev_toggle_web_preview() -> bool:
	var on: bool = stage.toggle_web_preview_mode()
	banner_requested.emit("调试 // 网页兼容光照预览：" + ("开启" if on else "关闭"), GameData.COLOR_CYBER_CYAN)
	return on


func dev_toggle_floor_san() -> bool:
	var on: bool = stage.toggle_floor_san_morph()
	banner_requested.emit("调试 // 地板理智双向异变：" + ("开启" if on else "关闭"), GameData.COLOR_ABYSS_PURPLE)
	return on


func dev_refill_all() -> void:
	player.heal(player.max_hp)
	player.refill_combat_reserves()
	player.fill_overdrive()
	banner_requested.emit("调试 // 全资源已补满（生命/弹药/护盾/超载）", GameData.COLOR_CYBER_CYAN)


func dev_set_san(val: float) -> void:
	player.modify_san(val - player.san, true)
	banner_requested.emit("调试 // 理智值设定为 %d" % int(round(player.san)), GameData.COLOR_ABYSS_PURPLE if val <= 35.0 else GameData.COLOR_CYBER_CYAN)


func _process(delta: float) -> void:
	if not active:
		stage.step_stage(delta, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, 0.0, 0.0)
		return

	# 处决流派阈值可随构筑实时变化：每帧同步到现有敌人。
	for existing in _enemies:
		if is_instance_valid(existing):
			existing.execute_threshold_ratio = player.get_execute_lethal_ratio()

	if not player.is_dead():
		survived_seconds += delta
	if _is_combat_state() and not player.is_dead():
		combat_seconds += delta
	_fx_clock += delta
	var madness: float = player.get_madness_ratio()
	vfx.step_vfx(delta, player.pos2d)
	_step_camera(delta, madness)
	_rain_splash_timer -= delta
	if _rain_splash_timer <= 0.0:
		_spawn_rain_ripple()

	if _victory_cleanup_pending:
		_victory_cleanup_pending = false
		_clear_victory_field()
	if _tick_victory_beat(delta):
		return

	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			_combo_count = 0
			chain_updated.emit(0, 0.0)
		else:
			chain_updated.emit(_combo_count, clampf(_combo_timer / 2.8, 0.0, 1.0))

	var tutorial_pending: bool = tutorial != null
	var in_combat: bool = tutorial_pending or _is_combat_state()
	if in_combat:
		if _style_decay_delay > 0.0:
			_style_decay_delay -= delta
		elif _style_pts > 0.0:
			var decay_rate: float = 11.0 + _style_pts * 0.08
			_style_pts = maxf(0.0, _style_pts - decay_rate * delta)
			_emit_style_rank()
	if coach != null:
		coach.step(delta)
		coach.notice_ammo(player.sidearm_ammo)

	player.tick_riposte(delta, self)
	if _hitstop_timer > 0.0:
		# Preserve discrete presses during impact freeze: J keeps its one-slot buffer,
		# the other action keys are latched and replayed on the first unfrozen frame.
		if Input.is_action_just_pressed("attack") and not player.is_dead():
			player.queue_melee_attack()
		for action in PlayerActor.BUFFERED_PRESS_ACTIONS:
			if Input.is_action_just_pressed(action):
				player.queue_action_press(action)
		_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
		return

	var world_scale: float = 1.0
	var player_scale: float = 1.0
	if _slowmo_timer > 0.0:
		_slowmo_timer = maxf(0.0, _slowmo_timer - delta)
		world_scale = 0.24
		player_scale = 0.84
	else:
		world_scale = player.get_san_world_scale()
		player_scale = 1.0
	_current_world_scale = world_scale

	var world_dt: float = delta * world_scale
	var player_dt: float = delta * player_scale

	elapsed += world_dt
	AudioSfx.set_madness(madness)

	# 1. Step Player
	player.step_player(player_dt, self)

	# Update GridNav flow-field toward player ~5Hz
	_nav_timer -= delta
	if _nav_timer <= 0.0:
		_nav_timer = 0.18
		stage.nav.update_flow_to(player.pos2d)

	# 2. Boutique Arena Wave Director + Map-Specific Battlefield Gimmick!
	if tutorial_pending:
		tutorial.step(world_dt)
	else:
		_step_director(world_dt)
	if not tutorial_pending and _is_combat_state():
		_step_map_gimmick(world_dt)
		mechanics.step(world_dt, self)

	# 3. Step Enemies & contact checks
	var p_pos: Vector2 = player.pos2d
	for i in range(_enemies.size() - 1, -1, -1):
		if i >= _enemies.size():
			continue
		var e: EnemyActor = _enemies[i]
		if not is_instance_valid(e):
			_enemies.remove_at(i)
			continue
		var alive: bool = e.step_enemy(world_dt, p_pos, madness, self)
		if not alive:
			release_attack_token(e)
			_enemies.erase(e)
			e.queue_free()
			continue
		# 接触税与招式分离：身体重叠只结算轻量接触伤害，所有致命威胁仍来自带前摇的招式/弹幕。
		if not e.is_launched_bomb:
			var sep_vec: Vector2 = p_pos - e.pos2d
			var min_contact_d: float = e.radius + player.radius
			var sep_d: float = sep_vec.length()
			if sep_d < min_contact_d:
				var push_n: Vector2 = (sep_vec / sep_d) if sep_d > 0.01 else Vector2.RIGHT
				var overlap: float = min_contact_d - sep_d
				if e.is_boss:
					player.pos2d = stage.resolve_obstacle_push(player.pos2d + push_n * overlap, player.radius)
				else:
					e.pos2d = stage.resolve_obstacle_push(e.pos2d - push_n * (overlap * 0.65), e.radius)
					player.pos2d = stage.resolve_obstacle_push(player.pos2d + push_n * (overlap * 0.35), player.radius)
				p_pos = player.pos2d
				player.position = Arena3DStage.to_world(player.pos2d, 0.0)
				e.position = Arena3DStage.to_world(e.pos2d, 0.0)
				e.try_contact_hit(player, self)

	_separate_enemies(world_dt)

	# 4. Step Ground Hazards
	for i in range(_hazards.size() - 1, -1, -1):
		var hz: HazardZone = _hazards[i]
		if not is_instance_valid(hz):
			_hazards.remove_at(i)
			continue
		if not hz.step_zone(world_dt):
			_hazards.remove_at(i)
			hz.queue_free()

	# 5. Step Projectiles & solid wall / prop / hit / parry checks
	var cur_half: Vector2 = stage.current_half_size
	for i in range(_projectiles.size() - 1, -1, -1):
		var pr: Projectile = _projectiles[i]
		if not is_instance_valid(pr):
			_projectiles.remove_at(i)
			continue
		var homing_t: Node3D = null
		if pr.is_player and pr.homing_strength > 0.0:
			homing_t = find_nearest_enemy(pr.pos2d, 520.0)
		var p_step_dt: float = player_dt if pr.is_player else world_dt
		if not pr.step(p_step_dt, homing_t, cur_half):
			_projectiles.remove_at(i)
			pr.queue_free()
			continue

		if stage != null and stage.point_in_wall(pr.pos2d, pr.radius * 0.5):
			vfx.spawn_burst(pr.pos2d, pr.color, 6, 75.0, 200.0, 2.8)
			vfx.spawn_impact_star(pr.pos2d, pr.color, 0.65, 0.06, 0.50)
			vfx.spawn_vertical_ring(pr.pos2d, pr.velocity, 4.0, 20.0, pr.color, 0.14)
			vfx.spawn_decal(pr.pos2d, pr.color, 9.0)
			_projectiles.remove_at(i)
			pr.queue_free()
			continue

		if pr.is_player and mechanics.handle_point_hit(pr.pos2d, pr.radius, pr.damage, pr.velocity.normalized(), pr.launches_bomber, self):
			if pr.pierce_left > 0:
				pr.pierce_left -= 1
			else:
				_projectiles.remove_at(i)
				pr.queue_free()
				continue

		if stage != null and stage.has_method("damage_prop_at") and stage.damage_prop_at(pr.pos2d, pr.radius, pr.damage * (0.9 if pr.is_player else 0.55), vfx):
			if pr.pierce_left > 0:
				pr.pierce_left -= 1
			else:
				_projectiles.remove_at(i)
				pr.queue_free()
				continue

		if pr.is_player:
			var consumed: bool = false
			for e in _enemies.duplicate():
				if not is_instance_valid(e):
					continue
				var eid: int = e.get_instance_id()
				if pr.hit_ids.has(eid):
					continue
				if pr.pos2d.distance_to(e.pos2d) <= e.radius + pr.radius:
					pr.hit_ids[eid] = true
					_refund_ammo_on_immune_hit(pr, e)
					if pr.launches_bomber and e.ai_type == "bomber" and not e.is_launched_bomb:
						_launch_bomber_into_pack(e, pr.velocity.normalized())
					else:
						var impact_pos: Vector2 = e.pos2d
						if pr.style == "drone_slow":
							e.apply_drone_slow(1.8)
						var projectile_source: String = _projectile_damage_source(pr)
						_apply_damage_to_enemy(e, pr.damage, pr.velocity, pr.is_crit, pr.color, pr.stagger_damage, -1.0, 0.0, false, pr.ignores_armor, projectile_source)
						_apply_projectile_special(pr, impact_pos, eid, projectile_source)
					if pr.pierce_left > 0:
						pr.pierce_left -= 1
					else:
						consumed = true
						break
			if consumed:
				_projectiles.remove_at(i)
				pr.queue_free()
		else:
			var d_player: float = pr.pos2d.distance_to(p_pos)
			if d_player <= player.radius + pr.radius - 2.0:
				if player.is_parry_window_active() and pr.parryable and player.is_in_front_guard_arc(pr.pos2d - p_pos):
					_reflect_projectile_by_parry(pr, p_pos)
					player.on_parry_success()
				elif player.take_damage(pr.damage, self, pr.parryable, null, pr.velocity.normalized()):
					_projectiles.remove_at(i)
					pr.queue_free()

	# 6. Step Pickups (auto-vacuum entire arena between waves!)
	var eff_magnet: float = 2200.0 if director.state == RunDirector.StageState.TERMINAL_CHOICE else player.magnet_radius
	for i in range(_pickups.size() - 1, -1, -1):
		var item: PickupItem = _pickups[i]
		if not is_instance_valid(item):
			_pickups.remove_at(i)
			continue
		if item.step(player_dt, p_pos, eff_magnet):
			_collect_pickup(item)
			_pickups.remove_at(i)
			item.queue_free()

	# 7. Step Inter-Wave Choice Terminals
	_step_interactables(delta, p_pos)
	if Input.is_action_just_pressed("interact"):
		try_interact()

	# 8. Emit HUD & Tactical Minimap radar data
	var header_text: String = TRAINING_HEADER if tutorial_pending else director.get_header_text()
	wave_updated.emit(header_text, elapsed, kills, score)

	_radar_timer -= delta
	if _radar_timer <= 0.0:
		_radar_timer = 0.05
		var pts: Array = []
		var has_exec: bool = false
		for e in _enemies:
			if is_instance_valid(e):
				if e.is_executable():
					has_exec = true
				pts.append({
					"pos": e.pos2d,
					"boss": e.is_boss,
					"elite": e.ai_type == "elite_reaper",
					"exec": e.is_executable(),
				})
		if has_exec:
			coach.notice_executable()
		radar_updated.emit(p_pos, player.facing_angle, pts, _enemies.size())


## 结算/分析统一出口：遥测 summary 与 HUD 读取同一份账本快照。
func build_combat_analysis() -> Dictionary:
	var out: Dictionary = combat_ledger.to_summary()
	out["longest_exec_chain"] = _longest_exec_chain
	if player != null:
		out["archetypes"] = player.get_build_summary().get("archetypes", [])
		out["resonance_stacks"] = player.resonance_stacks
	return out


func trigger_resonance_pulse(origin: Vector2) -> void:
	if player == null or player.is_dead() or player.get_san_route() != PlayerActor.SanRoute.LIMINAL:
		return
	const PULSE_RADIUS := 235.0
	const PULSE_BASE_DAMAGE := 46.0
	const PULSE_LEVEL_DAMAGE := 8.0
	const PULSE_STAGGER := 55.0
	const PULSE_GUARD_GAIN := 18.0
	const PULSE_OVERDRIVE_GAIN := 8.0
	var pulse_damage: float = (PULSE_BASE_DAMAGE + PULSE_LEVEL_DAMAGE * float(player.level)) * player.get_effective_damage_mult()
	var cyan: Color = GameData.COLOR_CYBER_CYAN
	var purple: Color = GameData.COLOR_ABYSS_PURPLE
	vfx.spawn_ring(origin, 12.0, PULSE_RADIUS, cyan, 0.34, 4.5)
	vfx.spawn_ring(origin, 24.0, PULSE_RADIUS * 0.72, purple, 0.30, 4.0)
	vfx.spawn_glow(origin, Color(0.72, 0.78, 1.0, 1.0), 140.0, 0.28, 0.9)
	vfx.spawn_text(origin + Vector2(0.0, -48.0), "边缘共振 · 双相脉冲", Color(0.78, 0.84, 1.0, 1.0), true)
	player.add_guard_energy(PULSE_GUARD_GAIN)
	player.add_overdrive(PULSE_OVERDRIVE_GAIN)
	add_style_points("resonance_pulse", 24.0)
	add_shake(7.0)
	AudioSfx.play("parry", 0.06, 1.5)
	for i in range(_enemies.size() - 1, -1, -1):
		var e: EnemyActor = _enemies[i]
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var rel: Vector2 = e.pos2d - origin
		if rel.length() <= PULSE_RADIUS + e.radius:
			var push_dir: Vector2 = rel.normalized() if rel.length_squared() > 1.0 else Vector2.RIGHT
			_apply_damage_to_enemy(
				e, pulse_damage, push_dir * 1.6, false, Color(0.78, 0.84, 1.0, 1.0),
				PULSE_STAGGER, 260.0, 0.22, false, false, CombatLedger.SOURCE_RESONANCE_PULSE
			)


func _step_map_gimmick(delta: float) -> void:
	var st: RoomData = director.current_stage
	if st == null or st.gimmick_id == "none":
		return
	_gimmick_timer -= delta
	if _gimmick_timer > 0.0:
		return

	match st.gimmick_id:
		"pit_surge":
			# Sector-09 Central Containment Pit leaks overclocked abyssal surges starting from Wave 4!
			if director.wave_number < 4:
				_gimmick_timer = 2.0
				return
			_gimmick_timer = 7.6 if director.wave_number < 6 else 5.8
			var base_ang: float = randf() * TAU
			var pulse_count: int = 3 if director.wave_number < 7 else 4
			for k in range(pulse_count):
				var p_ang: float = base_ang + float(k) * (TAU / float(pulse_count))
				var pt: Vector2 = Vector2.from_angle(p_ang) * randf_range(260.0, 440.0)
				pt = stage.resolve_obstacle_push(pt, 40.0)
				# Pit surge lightning rings hurt enemies too (rewarding clever luring around the pit!)
				spawn_hazard_zone(pt, 98.0, 20.0, 1.12, GameData.COLOR_ABYSS_PURPLE, true)
			vfx.spawn_ring(Vector2.ZERO, 28.0, 265.0, GameData.COLOR_ABYSS_PURPLE, 0.38, 4.4)
		"server_pulse":
			_gimmick_timer = 7.4 if director.wave_number < 5 else 6.0
			var base_ang: float = randf() * TAU
			for k in range(3):
				var p_ang: float = base_ang + float(k) * (TAU / 3.0)
				var pt: Vector2 = Vector2(0.0, -40.0) + Vector2.from_angle(p_ang) * randf_range(290.0, 440.0)
				pt = stage.resolve_obstacle_push(pt, 40.0)
				spawn_hazard_zone(pt, 98.0, 20.0, 1.10, GameData.COLOR_ABYSS_PURPLE, false)
			vfx.spawn_ring(Vector2(0.0, -40.0), 30.0, 240.0, GameData.COLOR_CYBER_MAGENTA, 0.35, 4.0)
		"storm_lightning":
			_gimmick_timer = 6.2 if director.wave_number < 5 else 4.9
			for k in range(3):
				var target_p: Vector2 = player.pos2d + Vector2.from_angle(randf() * TAU) * randf_range(75.0, 280.0)
				if k > 0 and not _enemies.is_empty():
					var rand_e: EnemyActor = _enemies[randi() % _enemies.size()]
					if is_instance_valid(rand_e):
						target_p = rand_e.pos2d + Vector2(randf_range(-40.0, 40.0), randf_range(-40.0, 40.0))
				target_p = stage.resolve_obstacle_push(target_p, 40.0)
				spawn_hazard_zone(target_p, 102.0, 22.0, 1.05, GameData.COLOR_GOLD, true)


func _step_interactables(delta: float, p_pos: Vector2) -> void:
	var best: RoomInteractable = null
	var best_d: float = INF
	for it in _interactables:
		if not is_instance_valid(it) or it.consumed:
			continue
		var d: float = p_pos.distance_to(it.pos2d)
		var near: bool = d <= it.interact_radius
		it.step_visual(delta, near)
		if near and d < best_d:
			best_d = d
			best = it

	_nearest_interactable = best
	var new_key: String = (str(best.get_instance_id()) + best.title) if best != null else ""
	if new_key != _last_prompt_key:
		_last_prompt_key = new_key
		if best != null:
			interact_prompt_changed.emit(true, best.title, best.subtitle, best.accent_color)
		else:
			interact_prompt_changed.emit(false, "", "", GameData.COLOR_CYBER_CYAN)


func _step_camera(delta: float, madness: float) -> void:
	_shake_clock += delta
	var trauma_sq: float = _shake_trauma * _shake_trauma
	var shake_roll: float = _shake_noise(41.7) * trauma_sq * SHAKE_MAX_ROLL
	var shake_offset := Vector2.ZERO
	if _shake_trauma > 0.001:
		var noise := Vector2(_shake_noise(0.0), _shake_noise(17.3))
		shake_offset = (noise + _shake_dir * SHAKE_DIRECTION_BLEND) * (pow(_shake_trauma, 1.35) * SHAKE_MAX_OFFSET)
	_shake_trauma = maxf(0.0, _shake_trauma - delta * SHAKE_DECAY)
	_shake_dir = _shake_dir.lerp(Vector2.ZERO, minf(delta * 7.0, 1.0))
	_cam_kick = _cam_kick.lerp(Vector2.ZERO, minf(delta * 16.0, 1.0))
	_zoom_punch = lerpf(_zoom_punch, 0.0, minf(delta * 12.0, 1.0))
	# 超频视觉强度从精密义体入口线性升到满 SAN，阈值跟玩家路线常量走。
	var hyperclock_ratio: float = clampf(
		(player.san - PlayerActor.SAN_CYBER_ENTER) / maxf(player.max_san - PlayerActor.SAN_CYBER_ENTER, 1.0),
		0.0,
		1.0
	)
	stage.step_stage(delta, player.pos2d, _cam_kick, shake_offset, _zoom_punch, madness, hyperclock_ratio, shake_roll)


func _shake_noise(seed: float) -> float:
	return sin(_shake_clock * 31.0 + seed) * 0.62 + sin(_shake_clock * 57.0 + seed * 1.7) * 0.38


func shake_trauma_reset() -> void:
	_shake_trauma = 0.0
	_shake_dir = Vector2.ZERO
	_shake_clock = 0.0


func _spawn_rain_ripple() -> void:
	_rain_splash_timer = randf_range(0.09, 0.18)
	if stage == null or not stage.is_raining() or player.is_dead():
		return
	var half: Vector2 = stage.current_half_size * 0.9
	var p := player.pos2d + Vector2(randf_range(-340.0, 340.0), randf_range(-260.0, 260.0))
	p.x = clampf(p.x, -half.x, half.x)
	p.y = clampf(p.y, -half.y, half.y)
	vfx.spawn_rain_ripple(p, randf_range(0.55, 1.0))


func _step_director(delta: float) -> void:
	var st: RoomData = director.current_stage
	if st == null:
		return

	if director.state == RunDirector.StageState.ENTERING:
		director.enter_timer -= delta
		if director.enter_timer <= 0.0:
			director.state = RunDirector.StageState.COMBAT
		return

	if director.state == RunDirector.StageState.BOSS_FIGHT:
		# Periodic light adds during Boss fight (gives players ammo/execution fountains!)
		if not st.boss_adds.is_empty() and _count_live_enemies() < 5:
			_boss_add_timer -= delta
			if _boss_add_timer <= 0.0:
				_boss_add_timer = 9.5
				var add_id: String = st.boss_adds[randi() % st.boss_adds.size()]
				_spawn_enemy(add_id, _pick_spawn_position(), director.get_wave_difficulty() * 0.85)
		return

	if director.state != RunDirector.StageState.COMBAT:
		return

	var next_batch: Dictionary = director.should_spawn_next_batch(delta, _count_live_enemies())
	if not next_batch.is_empty():
		_spawn_scripted_batch(st, next_batch)

	if director.all_batches_spawned and _count_live_enemies() <= 0 and not mechanics.is_wave_clear_blocked():
		_on_wave_cleared()


func _count_live_enemies() -> int:
	var cnt: int = 0
	for e in _enemies:
		if is_instance_valid(e):
			cnt += 1
	return cnt


func _spawn_scripted_batch(st: RoomData, batch_cfg: Dictionary) -> void:
	var diff_scale: float = director.get_wave_difficulty()
	var spawns: Array = batch_cfg.get("spawns", [])
	for entry in spawns:
		if not (entry is Dictionary):
			continue
		var eid: String = str(entry.get("id", "cyber_husk"))
		var cnt: int = int(entry.get("count", 1))
		var sp_idx: int = int(entry.get("sp", 0))
		var anchor: Vector2 = _pick_spawn_position()
		if not st.spawn_points.is_empty():
			anchor = st.spawn_points[posmod(sp_idx, st.spawn_points.size())]
		var base_ang: float = randf() * TAU
		for k in range(cnt):
			# 弧形分散进场（115~175px），避免同批 3~5 只怪挤成一个点重叠刷出
			var jitter: Vector2 = Vector2.ZERO
			if cnt > 1:
				var ang: float = base_ang + (TAU * float(k) / float(cnt)) + randf_range(-0.22, 0.22)
				jitter = Vector2.from_angle(ang) * randf_range(115.0, 175.0)
			var sp_pos: Vector2 = stage.resolve_obstacle_push(anchor + jitter, 30.0)
			if sp_pos.distance_to(player.pos2d) < 185.0:
				sp_pos = _pick_spawn_position()
			_spawn_enemy(eid, sp_pos, diff_scale)


## AI 攻击令牌池：同屏限制近战/远程同时前摇数量，且相邻起手强制错峰 0.35s。
func _prune_attack_tokens(pool: Dictionary) -> int:
	var total_cost: int = 0
	for eid in pool.keys():
		var inst := instance_from_id(int(eid))
		if inst == null or not is_instance_valid(inst) or not (inst in _enemies):
			pool.erase(eid)
			continue
		var enemy := inst as EnemyActor
		if enemy.telegraph_timer <= 0.0 and enemy.lunge_timer <= 0.0 and enemy._melee_cd > 0.25 and enemy._shoot_timer > 0.25:
			enemy._has_attack_token = false
			pool.erase(eid)
			continue
		total_cost += int(pool[eid])
	return total_cost


func _get_attack_token_cap(is_ranged: bool) -> int:
	var base_cap: int = 2 if is_ranged else (3 if director.wave_number >= 5 else 2)
	if player != null and is_instance_valid(player):
		if player.is_cyber_sync():
			return maxi(1, base_cap - 1)
		if player.is_abyss_frenzy():
			return base_cap + 1
	return base_cap


func _get_attack_token_stagger() -> float:
	if player != null and is_instance_valid(player):
		if player.is_cyber_sync():
			return ATTACK_TOKEN_STAGGER_SEC * 1.35
		if player.is_abyss_frenzy():
			return ATTACK_TOKEN_STAGGER_SEC * 0.70
	return ATTACK_TOKEN_STAGGER_SEC


func has_attack_slot_available(e: EnemyActor, is_ranged: bool) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	var pool: Dictionary = _ranged_attack_tokens if is_ranged else _melee_attack_tokens
	var iid: int = e.get_instance_id()
	if pool.has(iid):
		return true
	var used: int = _prune_attack_tokens(pool)
	var cap: int = _get_attack_token_cap(is_ranged)
	var cost: int = 2 if (not is_ranged and e.ai_type == "elite_reaper") else 1
	return used + cost <= cap or (used == 0 and cost > cap)


func try_acquire_attack_token(e: EnemyActor, is_ranged: bool) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	if e.is_boss:
		return true
	var pool: Dictionary = _ranged_attack_tokens if is_ranged else _melee_attack_tokens
	var iid: int = e.get_instance_id()
	if pool.has(iid):
		e._has_attack_token = true
		return true
	var used: int = _prune_attack_tokens(pool)
	if _fx_clock - _last_attack_grant_time < _get_attack_token_stagger() and used > 0:
		return false
	var cap: int = _get_attack_token_cap(is_ranged)
	var cost: int = 2 if (not is_ranged and e.ai_type == "elite_reaper") else 1
	if used + cost > cap and not (used == 0 and cost > cap):
		return false
	pool[iid] = cost
	e._has_attack_token = true
	_last_attack_grant_time = _fx_clock
	return true


func release_attack_token(e: EnemyActor) -> void:
	if e == null:
		return
	var iid: int = e.get_instance_id()
	_melee_attack_tokens.erase(iid)
	_ranged_attack_tokens.erase(iid)
	if is_instance_valid(e):
		e._has_attack_token = false


func _is_combat_state() -> bool:
	return director.state == RunDirector.StageState.COMBAT or director.state == RunDirector.StageState.BOSS_FIGHT


## Boss 击破：进入慢动作演出并标记清场，延时后再由 _tick_victory_beat 发结算信号。
## 清场不能在本帧同步做——击杀可能发生在遍历 _projectiles/_enemies 的循环里，下一帧再清避免越界。
func _begin_victory_beat() -> void:
	if _victory_beat_timer > 0.0:
		return
	_boss_ref = null
	director.state = RunDirector.StageState.VICTORY
	_victory_beat_timer = VICTORY_BEAT_SEC
	_victory_cleanup_pending = true
	_slowmo_timer = maxf(_slowmo_timer, VICTORY_SLOWMO_SEC)
	player.invuln_timer = maxf(player.invuln_timer, VICTORY_BEAT_SEC + VICTORY_INVULN_MARGIN)
	vfx.spawn_ring(Vector2.ZERO, 30.0, 420.0, GameData.COLOR_GOLD, 0.55, 4.5)
	banner_requested.emit("首领击破 // 深渊退潮", GameData.COLOR_GOLD)
	AudioSfx.play_ui("wave_banner", 0.03, 0.0)


func _clear_victory_field() -> void:
	_clear_combat_remnants()
	for e in _enemies.duplicate():
		if is_instance_valid(e):
			release_attack_token(e)
			vfx.spawn_explosion(e.pos2d, 72.0, e.accent_color, false, 4)
			e.queue_free()
	_enemies.clear()


func _tick_victory_beat(delta: float) -> bool:
	if _victory_beat_timer <= 0.0:
		return false
	_victory_beat_timer -= delta
	if _victory_beat_timer > 0.0:
		return false
	_victory_beat_timer = 0.0
	boss_defeated.emit()
	return true


## 清掉上一波残留的地面危险区与飞行弹体/剑气，避免它们卡进波间选奖励阶段继续结算。
func _clear_combat_remnants() -> void:
	for hz in _hazards:
		if is_instance_valid(hz):
			hz.queue_free()
	_hazards.clear()
	for pr in _projectiles:
		if is_instance_valid(pr):
			pr.queue_free()
	_projectiles.clear()


func _on_wave_cleared() -> void:
	if director.state == RunDirector.StageState.TERMINAL_CHOICE:
		return
	waves_cleared += 1
	var wave_credit_base: int = 50 if director.current_wave_is_elite else 30
	if director.current_wave_is_elite:
		elite_waves_cleared += 1
	var wave_credits: int = shop_mgr.add_credits(_scaled_credits(wave_credit_base))
	if wave_credits > 0 and vfx != null:
		vfx.spawn_text(player.pos2d + Vector2(0, -56), "+¢%d 清波赏金" % wave_credits, GameData.COLOR_GOLD, true)
	for i in range(_enemies.size() - 1, -1, -1):
		var e: EnemyActor = _enemies[i]
		if is_instance_valid(e):
			e.queue_free()
		_enemies.remove_at(i)
	_clear_combat_remnants()
	director.state = RunDirector.StageState.TERMINAL_CHOICE
	_slowmo_timer = maxf(_slowmo_timer, 0.34)
	add_zoom_punch(0.035)
	AudioSfx.play_ui("level_up", 0.04, 1.0)
	var pre_boss: bool = (director.wave_number == director.total_waves - 1)
	var heading := "终战整备" if pre_boss else "第 %d 波清除" % director.wave_number
	var msg := "%s · 可先逛黑市，选完奖励即开战" % heading
	banner_requested.emit(msg, GameData.COLOR_ABYSS_CRIMSON if pre_boss else GameData.COLOR_GOLD)
	_spawn_inter_wave_terminals()
	if telemetry != null:
		telemetry.record("wave_clear", {
			"wave": director.wave_number,
			"elite": director.current_wave_is_elite,
			"elapsed": elapsed,
			"kills": kills,
			"score": score,
			"hp": player.hp,
			"san": player.san,
			"route": player.get_san_route_label(),
			"level": player.level,
			"credits": shop_mgr.abyss_credits,
		})


func _trigger_boss() -> void:
	_boss_triggered = true
	_boss_exec_count_in_act = 0
	AudioSfx.play("boss_alarm", 0.02, 1.5)
	AudioSfx.switch_to_boss_bgm("boss")
	add_shake(14.0)
	var st: RoomData = director.current_stage
	var boss_id: String = st.boss_id if (st != null and st.boss_id != "") else "boss_cthulhu_os"
	var spawn_pos: Vector2 = st.spawn_points[0] if (st != null and not st.spawn_points.is_empty()) else Vector2(0.0, -340.0)
	var pos: Vector2 = stage.resolve_obstacle_push(spawn_pos, 64.0)
	_boss_ref = _spawn_enemy(boss_id, pos, 1.0)
	combat_ledger.record_boss_start(combat_seconds)
	var hp_mult: float = (st.boss_hp_mult if st != null else 1.0) * protocols.boss_hp_mult()
	if hp_mult > 1.01:
		_boss_ref.max_hp *= hp_mult
		_boss_ref.hp = _boss_ref.max_hp
	if telemetry != null:
		telemetry.record("boss_start", {
			"boss": boss_id,
			"hp": _boss_ref.hp,
			"max_hp": _boss_ref.max_hp,
			"san": player.san,
			"route": player.get_san_route_label(),
			"level": player.level,
			"elapsed": elapsed,
		})
	if st != null and st.boss_title_override != "":
		_boss_ref.display_name = st.boss_title_override
	_boss_ref.boss_phase_changed.connect(_on_boss_phase_changed)
	_boss_ref.boss_act_changed.connect(_on_boss_act_changed)
	if protocols.boss_starts_enraged():
		_boss_ref.force_boss_phase_two()
	banner_requested.emit("※ 封锁告破：%s 降临 ※" % _boss_ref.display_name, GameData.COLOR_ABYSS_CRIMSON)
	vfx.spawn_explosion(pos, 120.0, GameData.COLOR_ABYSS_PURPLE, true, 10)
	boss_spawned.emit(_boss_ref.display_name, _boss_ref.hp, _boss_ref.max_hp)
	wave_updated.emit(director.get_header_text(), elapsed, kills, score)


## 标题页「Boss 挑战」的固定起始构筑：不写存档、只影响本局。
const DEMO_CHALLENGE_ACTIONS: Array[String] = ["act_double_dash", "act_riposte_wave", "act_chain_exec"]
const DEMO_CHALLENGE_CHASSIS: Dictionary = {"max_hp": 4, "max_guard": 3, "max_ammo": 3}
const DEMO_CHALLENGE_CARDS: Array[String] = ["cyber_parry_arc", "cyber_resonance_blade", "cyber_ammo_capacitor", "eldritch_blood_lens"]
const DEMO_CHALLENGE_CREDITS: int = 0


func apply_demo_loadout() -> void:
	for action_id in DEMO_CHALLENGE_ACTIONS:
		player.unlock_run_action(action_id)
	for chassis_id in DEMO_CHALLENGE_CHASSIS:
		for _i in range(int(DEMO_CHALLENGE_CHASSIS[chassis_id])):
			player.apply_chassis_upgrade(str(chassis_id))
	for upgrade_id in DEMO_CHALLENGE_CARDS:
		var upgrade: Dictionary = _find_upgrade(upgrade_id)
		if not upgrade.is_empty():
			player.apply_upgrade(upgrade)
	shop_mgr.add_credits(DEMO_CHALLENGE_CREDITS, false)
	player.hp = player.max_hp
	player.sidearm_ammo = player.max_sidearm_ammo
	player.guard_energy = player.max_guard_energy
	player.emit_all_hud_signals()
	credits_updated.emit(shop_mgr.abyss_credits)


func _find_upgrade(upgrade_id: String) -> Dictionary:
	for upgrade in GameData.UPGRADES:
		if str(upgrade.get("id", "")) == upgrade_id:
			return upgrade
	return {}


func _store_checkpoint() -> void:
	if not checkpoints_enabled or not active:
		return
	SaveManager.store_run_checkpoint({
		"stage_id": selected_stage_id,
		"wave": director.wave_number,
		"elapsed": elapsed,
		"kills": kills,
		"score": score,
		"parries": parries,
		"executions": executions,
		"waves_cleared": waves_cleared,
		"elite_waves_cleared": elite_waves_cleared,
		"credits": shop_mgr.abyss_credits,
		"credits_earned": shop_mgr.credits_earned,
		"credits_spent": shop_mgr.credits_spent,
		"hp": player.hp,
		"san": player.san,
		"san_route": player.get_san_route(),
		"sidearm_ammo": player.sidearm_ammo,
		"guard_energy": player.guard_energy,
		"overdrive_meter": player.overdrive_meter,
		"level": player.level,
		"xp": player.xp,
		"xp_next": player.xp_next,
		"upgrade_stacks": player.upgrade_stacks.duplicate(),
		"chassis_levels": player.chassis_levels.duplicate(),
		"actions": player.unlocked_run_actions.duplicate(),
		"run_seed": run_seed,
		"revive_available": player.revive_available,
		"revive_used": player.revive_used,
	})


## 从波间快照恢复：重建构筑与统计，再从该波开头继续（不重复记 runs_started）。
func restore_checkpoint(snapshot: Dictionary) -> bool:
	if not active or snapshot.is_empty():
		return false
	_clear_entities()
	var target_wave: int = clampi(int(snapshot.get("wave", 1)), 1, director.total_waves)
	_restore_player_build(snapshot)
	shop_mgr.restore_economy(
		int(snapshot.get("credits", 0)),
		int(snapshot.get("credits_earned", 0)),
		int(snapshot.get("credits_spent", 0))
	)
	elapsed = maxf(0.0, float(snapshot.get("elapsed", 0.0)))
	survived_seconds = elapsed
	kills = maxi(0, int(snapshot.get("kills", 0)))
	score = maxi(0, int(snapshot.get("score", 0)))
	parries = maxi(0, int(snapshot.get("parries", 0)))
	executions = maxi(0, int(snapshot.get("executions", 0)))
	waves_cleared = maxi(0, int(snapshot.get("waves_cleared", target_wave - 1)))
	elite_waves_cleared = maxi(0, int(snapshot.get("elite_waves_cleared", 0)))
	director.jump_to_wave(target_wave)
	stage.set_stage_intensity(director.get_atmosphere_level())
	_on_wave_started()
	if director.state == RunDirector.StageState.BOSS_FIGHT:
		_trigger_boss()
	else:
		banner_requested.emit("断点续跑 · 第 %d/%d 波" % [target_wave, director.total_waves], GameData.COLOR_CYBER_CYAN)
		AudioSfx.play_ui("wave_banner", 0.03, 0.0)
	player.emit_all_hud_signals()
	credits_updated.emit(shop_mgr.abyss_credits)
	_emit_radar_layout()
	wave_updated.emit(director.get_header_text(), elapsed, kills, score)
	return true


func _restore_player_build(snapshot: Dictionary) -> void:
	var stacks: Dictionary = snapshot.get("upgrade_stacks", {})
	for upgrade_id in stacks.keys():
		var upgrade: Dictionary = _find_upgrade(str(upgrade_id))
		if upgrade.is_empty():
			continue
		for _i in range(int(stacks[upgrade_id])):
			player.apply_upgrade(upgrade)
	player.replay_level_growth(int(snapshot.get("level", 1)))
	var chassis: Dictionary = snapshot.get("chassis_levels", {})
	for chassis_id in chassis.keys():
		for _i in range(int(chassis[chassis_id])):
			player.apply_chassis_upgrade(str(chassis_id))
	var has_revive_core: bool = player.get_chassis_level("revive_core") > 0
	var saved_revive_used: bool = bool(snapshot.get("revive_used", false))
	var saved_revive_available: bool = bool(snapshot.get("revive_available", has_revive_core and not saved_revive_used))
	player.restore_revive_state(saved_revive_available and has_revive_core, saved_revive_used)
	var actions: Dictionary = snapshot.get("actions", {})
	for action_id in actions.keys():
		if bool(actions[action_id]):
			player.unlock_run_action(str(action_id))
	player.hp = clampf(float(snapshot.get("hp", player.max_hp)), 1.0, player.max_hp)
	player.restore_san_state(
		float(snapshot.get("san", PlayerActor.SAN_INITIAL)),
		int(snapshot.get("san_route", -1))
	)
	player.sidearm_ammo = clampf(float(snapshot.get("sidearm_ammo", player.max_sidearm_ammo)), 0.0, player.max_sidearm_ammo)
	player.guard_energy = clampf(float(snapshot.get("guard_energy", player.max_guard_energy)), 0.0, player.max_guard_energy)
	player.overdrive_meter = clampf(float(snapshot.get("overdrive_meter", 0.0)), 0.0, 100.0)
	player.xp = maxi(0, int(snapshot.get("xp", 0)))
	player.xp_next = maxi(1, int(snapshot.get("xp_next", 75)))


func _on_boss_phase_changed(phase: int) -> void:
	if telemetry != null:
		telemetry.record("boss_phase", {
			"phase": phase,
			"hp_ratio": _boss_ref.hp / maxf(_boss_ref.max_hp, 1.0) if _boss_ref != null and is_instance_valid(_boss_ref) else 0.0,
			"elapsed": elapsed,
		})
	# 随第二幕转幕一起触发时（首领正处于转幕无敌），整套演出由 `_on_boss_act_changed` 统一负责，
	# 这里只做机关挂钩，避免同一帧叠两遍警报/震屏/冲击帧/爆炸。
	var act_shift_owns_fx: bool = _boss_ref != null and is_instance_valid(_boss_ref) and _boss_ref.is_damage_immune()
	if not act_shift_owns_fx:
		AudioSfx.play("boss_alarm", 0.04, 3.5)
		add_shake(20.0)
		add_zoom_punch(0.06)
		trigger_hitstop("boss_phase")
	if _boss_ref != null and is_instance_valid(_boss_ref):
		if not act_shift_owns_fx:
			var phase_impact: float = 1.0 if not SaveManager.reduce_flash else 0.55
			request_impact_frame(ImpactFrameRequest.new(phase_impact, _boss_ref.pos2d, GameData.COLOR_ABYSS_CRIMSON))
		mechanics.on_boss_phase_changed(phase, _boss_ref, self)
		if not act_shift_owns_fx:
			vfx.spawn_explosion(_boss_ref.pos2d, 160.0, GameData.COLOR_ABYSS_CRIMSON, true, 12)
			vfx.spawn_glitch_cubes(_boss_ref.pos2d, GameData.COLOR_ABYSS_GREEN, 18)
		boss_hp_updated.emit(_boss_ref.hp, _boss_ref.max_hp, phase)



## 幕推进演出：三幕各用一套强调色/震屏/冲击帧强度（数据在 `Ch1BossActs`），
## 最后一幕额外叠猩红电弧与更大一圈冲击波；具体机关开关交给章节插件。
func _on_boss_act_changed(act: int, def: Dictionary) -> void:
	if act > 1:
		_boss_exec_count_in_act = 0
		combat_ledger.record_boss_act(act, combat_seconds)
	if telemetry != null:
		telemetry.record("boss_act", {
			"act": act,
			"id": str(def.get("id", "")),
			"hp_ratio": _boss_ref.hp / maxf(_boss_ref.max_hp, 1.0) if _boss_ref != null and is_instance_valid(_boss_ref) else 0.0,
			"elapsed": elapsed,
			"san": player.san,
			"route": player.get_san_route_label(),
		})
	var accent: Color = def.get("accent", GameData.COLOR_ABYSS_PURPLE)
	var final_act: bool = act >= Ch1BossActs.ACT_COUNT
	var strong: bool = not SaveManager.reduce_flash
	add_shake(float(def.get("shift_shake", 12.0)))
	add_zoom_punch(float(def.get("shift_zoom", 0.04)))
	trigger_hitstop("boss_act")
	AudioSfx.play("boss_alarm", 0.05, 1.0 + float(act) * 0.9)
	if _boss_ref == null or not is_instance_valid(_boss_ref):
		return
	var impact_strength: float = float(def.get("shift_impact", 0.60))
	if not strong:
		impact_strength *= 0.55
	request_impact_frame(ImpactFrameRequest.new(impact_strength, _boss_ref.pos2d, accent))
	vfx.spawn_ring(_boss_ref.pos2d, 22.0, 340.0, accent, 0.42, 5.0)
	vfx.spawn_glitch_cubes(_boss_ref.pos2d, accent, (8 + act * 3) if strong else 6)
	if final_act:
		vfx.spawn_ring(_boss_ref.pos2d, 34.0, 520.0, accent, 0.52, 6.0)
		vfx.spawn_directional_sparks(_boss_ref.pos2d, Vector2.UP, accent, 12 if strong else 6, 0.90, 120.0, 320.0)
		if strong:
			for i in range(3):
				var ang: float = TAU * float(i) / 3.0 + 0.40
				var arc_from: Vector2 = _boss_ref.pos2d + Vector2.from_angle(ang) * 46.0
				vfx.spawn_arc_lightning(arc_from, arc_from + Vector2.from_angle(ang + 1.1) * 190.0, accent, 6, 22.0, 0.22)
	boss_hp_updated.emit(_boss_ref.hp, _boss_ref.max_hp, act)
	mechanics.on_boss_act_changed(act, def, _boss_ref, self)

func _pick_spawn_position() -> Vector2:
	var half: Vector2 = stage.current_half_size if stage != null else GameData.ARENA_HALF_SIZE
	var margin := Vector2(75.0, 75.0)
	for _attempt in range(10):
		var ang: float = randf() * TAU
		var dist: float = randf_range(340.0, 520.0)
		var pos: Vector2 = player.pos2d + Vector2.from_angle(ang) * dist
		pos.x = clampf(pos.x, -half.x + margin.x, half.x - margin.x)
		pos.y = clampf(pos.y, -half.y + margin.y, half.y - margin.y)
		if stage == null or not stage.point_in_wall(pos, 32.0):
			return pos
	return stage.resolve_obstacle_push(Vector2(0.0, -half.y * 0.5), 32.0)


func _spawn_enemy(eid: String, pos: Vector2, diff_scale: float) -> EnemyActor:
	var e: EnemyActor = EnemyActorFactory.create(eid)
	e.setup(eid, pos, diff_scale)
	e.apply_wave_hp_scale(director.get_wave_hp_scale())
	var event_hp_mult: float = float(active_wave_event.get("enemy_hp_mult", 1.0))
	if event_hp_mult != 1.0:
		e.max_hp *= event_hp_mult
		e.hp *= event_hp_mult
	_apply_run_modifiers(e)
	e.execute_threshold_ratio = player.get_execute_lethal_ratio() if player != null else 0.20
	_entity_root.add_child(e)
	_enemies.append(e)
	vfx.spawn_ring(pos, 8.0, e.radius * 2.2, e.body_color, 0.28, 2.5)
	return e


## 古神协议的数值修正统一在出生点施加一次，敌人自身只读自己的字段。
func _apply_run_modifiers(e: EnemyActor) -> void:
	e.protocols = protocols
	e.attack_rate_mult = protocols.enemy_attack_rate_mult() * GameData.BASE_ENEMY_CADENCE
	e.speed *= protocols.enemy_speed_mult() * float(active_wave_event.get("enemy_speed_mult", 1.0))


func _separate_enemies(delta: float) -> void:
	var n: int = _enemies.size()
	for i in range(n):
		var a: EnemyActor = _enemies[i]
		if a.is_launched_bomb:
			continue
		for j in range(i + 1, n):
			var b: EnemyActor = _enemies[j]
			if b.is_launched_bomb:
				continue
			var diff: Vector2 = a.pos2d - b.pos2d
			var min_d: float = a.radius + b.radius + ENEMY_SEPARATION_GAP
			var d_sq: float = diff.length_squared()
			if d_sq > 0.01 and d_sq < min_d * min_d:
				var d: float = sqrt(d_sq)
				var push: Vector2 = (diff / d) * (min_d - d) * ENEMY_SEPARATION_PUSH * delta
				if not a.is_boss:
					a.pos2d += push
				if not b.is_boss:
					b.pos2d -= push


# --- Synapse Style Rank Engine ---

func add_style_points(action_tag: String, base_pts: float) -> void:
	var variety_mult: float = 1.60 if (action_tag != _last_style_action and _last_style_action != "") else 0.85
	_last_style_action = action_tag
	_style_pts = clampf(_style_pts + base_pts * variety_mult, 0.0, 260.0)
	_style_decay_delay = 2.4
	_emit_style_rank()


func _emit_style_rank() -> void:
	var rank_cfg: Dictionary = GameData.get_style_rank(_style_pts)
	var rank_id: String = str(rank_cfg["id"])
	if rank_id != _current_style_id:
		_current_style_id = rank_id
	player.set_style_bonuses(rank_cfg)

	# Compute progress ratio within current tier
	var idx: int = 0
	for i in range(GameData.STYLE_RANKS.size()):
		if str(GameData.STYLE_RANKS[i]["id"]) == rank_id:
			idx = i
			break
	var cur_min: float = float(GameData.STYLE_RANKS[idx]["min_pts"])
	var next_min: float = float(GameData.STYLE_RANKS[idx + 1]["min_pts"]) if idx + 1 < GameData.STYLE_RANKS.size() else 260.0
	var ratio: float = clampf((_style_pts - cur_min) / maxf(next_min - cur_min, 1.0), 0.0, 1.0)
	style_updated.emit(rank_id, str(rank_cfg["title"]), rank_cfg["color"], ratio, parries, executions)


# --- Pure Keyboard Soft-Lock & Executable Target Finders ---

func find_soft_lock_target(from_pos: Vector2, move_dir: Vector2, max_range: float, mode: int = PlayerActor.SoftLockMode.NEAREST) -> Node3D:
	var dir_n: Vector2 = move_dir.normalized() if move_dir.length_squared() > 0.01 else Vector2.RIGHT
	var is_forward_lock: bool = mode == PlayerActor.SoftLockMode.FORWARD
	var best_cone: EnemyActor = null
	var best_cone_score: float = INF
	var best_any: EnemyActor = null
	var best_any_d_sq: float = max_range * max_range

	for e in _enemies:
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var rel: Vector2 = e.pos2d - from_pos
		var d_sq: float = rel.length_squared()
		if d_sq > max_range * max_range or d_sq < 0.01:
			continue
		if d_sq < best_any_d_sq:
			best_any_d_sq = d_sq
			best_any = e
		if is_forward_lock:
			var dist: float = sqrt(d_sq)
			var dot_v: float = (rel / dist).dot(dir_n)
			if dot_v >= 0.30: # Forward ~145 deg sector
				var priority_bonus: float = 0.72 if e.is_executable() else 1.0
				var sc: float = dist * (1.28 - dot_v * 0.48) * priority_bonus
				if sc < best_cone_score:
					best_cone_score = sc
					best_cone = e
	return best_cone if best_cone != null else best_any


func find_executable_target(from_pos: Vector2, move_dir: Vector2, max_range: float) -> Node3D:
	var dir_n: Vector2 = move_dir.normalized() if move_dir.length_squared() > 0.01 else Vector2.RIGHT
	var best: EnemyActor = null
	var best_score: float = INF
	var r_sq: float = max_range * max_range
	for e in _enemies:
		if not is_instance_valid(e) or not e.is_executable():
			continue
		var rel: Vector2 = e.pos2d - from_pos
		var d_sq: float = rel.length_squared()
		if d_sq > r_sq:
			continue
		var dist: float = sqrt(d_sq)
		var dot_v: float = (rel / maxf(dist, 0.001)).dot(dir_n)
		var sc: float = dist * (1.25 - maxf(dot_v, -0.4) * 0.35) * (0.75 if e.is_staggered() else 1.0)
		if sc < best_score:
			best_score = sc
			best = e
	return best


# --- Sekiro-Style Parry, Flash Execution & Bomber Bowling ---

func _on_player_san_route_changed(route_name: String, route_color: Color, is_cyber: bool) -> void:
	if not active or player == null:
		return
	if telemetry != null:
		telemetry.record("san_route", {
			"route": route_name,
			"is_cyber": is_cyber,
			"san": player.san,
			"wave": director.wave_number,
			"level": player.level,
		})
	banner_requested.emit(route_name, route_color)
	san_route_flashed.emit(is_cyber)
	if vfx == null:
		return
	vfx.spawn_ring(player.pos2d, 10.0, 150.0, route_color, 0.34, 4.5)
	vfx.spawn_glow(player.pos2d, route_color, 130.0, 0.28, 0.85)
	if is_cyber:
		vfx.spawn_ring(player.pos2d, 20.0, 480.0, GameData.COLOR_CYBER_CYAN, 0.55, 5.0)
		add_zoom_punch(0.028)
	else:
		vfx.spawn_ring(player.pos2d, 20.0, 520.0, GameData.COLOR_ABYSS_PURPLE, 0.65, 5.5)
		add_shake(5.5)


func spawn_abyss_frenzy_tentacles(origin: Vector2, dir: Vector2, base_dmg: float) -> void:
	var norm_d: Vector2 = dir.normalized() if dir.length_squared() > 0.01 else Vector2.RIGHT
	var tent_dmg: float = maxf(16.0, base_dmg * 0.42)
	for side_i in [-1, 1]:
		var whip_dir: Vector2 = norm_d.rotated(float(side_i) * 0.34)
		var end_pt: Vector2 = origin + whip_dir * 195.0
		vfx.spawn_tentacle_whip(origin, end_pt, GameData.COLOR_ABYSS_PURPLE, 0.28)
		vfx.spawn_ring(end_pt, 6.0, 48.0, GameData.COLOR_CYBER_MAGENTA, 0.20, 2.5)
	var hit_any: bool = false
	for i in range(_enemies.size() - 1, -1, -1):
		var e: EnemyActor = _enemies[i]
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var rel: Vector2 = e.pos2d - origin
		var d: float = rel.length()
		if d <= 205.0 + e.radius:
			var ang_diff: float = absf(wrapf(rel.angle() - norm_d.angle(), -PI, PI))
			if ang_diff <= 0.74:
				hit_any = true
				_apply_damage_to_enemy(e, tent_dmg, rel.normalized() if d > 1.0 else norm_d, false, GameData.COLOR_ABYSS_PURPLE, 14.0, 185.0, 0.12, false, false, CombatLedger.SOURCE_KATANA_TENTACLE)
	if hit_any:
		player.try_frenzy_lifesteal(self)


func on_player_overdrive_start(pos: Vector2, is_hyperclock: bool = false) -> void:
	_slowmo_timer = maxf(_slowmo_timer, 0.26)
	trigger_hitstop("overdrive_start")
	AudioSfx.play("overdrive", 0.03, 1.5 if is_hyperclock else 2.0)
	add_shake(13.0)
	add_zoom_punch(0.055)
	request_impact_frame(ImpactFrameRequest.new(0.90, pos, GameData.COLOR_CYBER_CYAN if is_hyperclock else GameData.COLOR_ABYSS_PURPLE))
	if is_hyperclock:
		vfx.spawn_explosion(pos, 175.0, GameData.COLOR_CYBER_CYAN, false, 8)
		vfx.spawn_ring(pos, 12.0, 240.0, GameData.COLOR_CYBER_CYAN, 0.36, 5.0)
		banner_requested.emit("◆ 战术超频 // 强子弹时间 · 节弹必暴重击", GameData.COLOR_CYBER_CYAN)
		for e in _enemies:
			if is_instance_valid(e) and e.pos2d.distance_to(pos) <= 230.0:
				var push_d: Vector2 = (e.pos2d - pos).normalized()
				_apply_damage_to_enemy(e, 28.0, push_d * 2.0, true, GameData.COLOR_CYBER_CYAN, 70.0, -1.0, 0.0, false, false, CombatLedger.SOURCE_OVERDRIVE_BURST)
		add_style_points("hyperclock", 32.0)
	else:
		vfx.spawn_explosion(pos, 175.0, GameData.COLOR_ABYSS_PURPLE, false, 8)
		vfx.spawn_ring(pos, 12.0, 210.0, GameData.COLOR_CYBER_MAGENTA, 0.36, 5.0)
		banner_requested.emit("◇ 深渊降临 // 每刀剑气触手 · 嗜血狂暴", GameData.COLOR_ABYSS_PURPLE)
		for e in _enemies:
			if is_instance_valid(e) and e.pos2d.distance_to(pos) <= 210.0:
				var push_d: Vector2 = (e.pos2d - pos).normalized()
				_apply_damage_to_enemy(e, 38.0, push_d * 2.0, true, GameData.COLOR_ABYSS_PURPLE, 65.0, -1.0, 0.0, false, false, CombatLedger.SOURCE_OVERDRIVE_BURST)
		add_style_points("overdrive", 32.0)


func sweep_active_parry(p_pos: Vector2, aim_dir: Vector2, parry_radius: float) -> int:
	var parried_total: int = 0
	# 1. Intercept incoming enemy projectiles right at the front 145 deg holographic shield surface (46px)!
	for pr in _projectiles:
		if is_instance_valid(pr) and not pr.is_player and pr.parryable:
			var rel_p: Vector2 = pr.pos2d - p_pos
			if rel_p.length() <= parry_radius + pr.radius and player.is_in_front_guard_arc(rel_p):
				_reflect_projectile_by_parry(pr, p_pos)
				parried_total += 1
				break # One clean parry per activation window (prevents infinite chain-vacuum!)

	if parried_total > 0:
		return parried_total

	# 2. Parry lunging strikes, charging bombers, OR melee gold telegraphs inside the 0.14s parry flash beat!
	for e in _enemies:
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var rel_e: Vector2 = e.pos2d - p_pos
		var d: float = rel_e.length()
		if not player.is_in_front_guard_arc(rel_e):
			continue
		var in_close_parry: bool = d <= 46.0 + e.radius
		var flash_reach: float = 235.0 if e.telegraph_kind == "boss_tentacle_sweep" else EnemyActor.PARRY_FLASH_REACH + e.radius
		var in_flash_beat: bool = (not e.telegraph_ranged) and e.telegraph_timer > 0.0 and e.telegraph_timer <= EnemyActor.PARRY_FLASH_LEAD and (e.telegraph_kind == "parryable" or e.telegraph_kind == "boss_tentacle_sweep") and d <= flash_reach
		if in_close_parry and e.ai_type == "bomber":
			var launch_d: Vector2 = rel_e.normalized() if d > 2.0 else aim_dir
			_launch_bomber_into_pack(e, launch_d)
			parries += 1
			shop_mgr.add_credits(_scaled_credits(4))
			player.add_resonance_stack(self)
			parried_total += 1
			break
		elif (in_close_parry and e.lunge_timer > 0.0 and e.lunge_parryable) or in_flash_beat:
			on_player_parry_melee(p_pos, e, rel_e.normalized())
			parried_total += 1
			break

	return parried_total


func _reflect_projectile_by_parry(pr: Projectile, p_pos: Vector2) -> void:
	parries += 1
	score += 80
	shop_mgr.add_credits(_scaled_credits(4))
	player.add_resonance_stack(self)
	# Aimed directional reflection with gentle +/-24 deg forward cone aim-assist (feels crisp, no 360 auto-aim!)
	var fwd: Vector2 = player.aim_dir.normalized() if player.aim_dir.length_squared() > 0.01 else -pr.velocity.normalized()
	var reflect_dir: Vector2 = fwd
	var best_d: float = 640.0
	for e in _enemies:
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var rel: Vector2 = e.pos2d - pr.pos2d
		var d: float = rel.length()
		if d > 8.0 and d < best_d and fwd.dot(rel / d) >= 0.91: # +/-24 deg cone
			best_d = d
			reflect_dir = rel / d
	var reflect_dmg: float = 48.0 * player.get_effective_damage_mult()
	pr.reflect_by_parry(reflect_dir, reflect_dmg)
	# Phase Prism Upgrade: split reflected projectile into light stagger-suppressing side bolts!
	if player.parry_split_count > 0:
		for si in range(player.parry_split_count):
			var spread_ang: float = (float(si) - float(player.parry_split_count - 1) * 0.5) * 0.28
			if absf(spread_ang) < 0.05:
				spread_ang = 0.18 if (si % 2 == 0) else -0.18
			spawn_projectile(
				pr.pos2d,
				reflect_dir.rotated(spread_ang),
				750.0,
				reflect_dmg * 0.48,
				GameData.COLOR_GOLD,
				true,
				7.0,
				0,
				1.6,
				false,
				2.5,
				24.0,
				false
			)
	if player.parry_lightning_level > 0:
		_trigger_parry_lightning(p_pos, player.parry_lightning_level)

	vfx.spawn_vertical_ring(pr.pos2d, reflect_dir, 10.0, 56.0, GameData.COLOR_GOLD, 0.18)
	vfx.spawn_cross_cut(pr.pos2d, reflect_dir.angle() + 0.65, GameData.COLOR_GOLD, 84.0, 0.13)
	vfx.spawn_cross_cut(pr.pos2d, reflect_dir.angle() - 0.65, GameData.COLOR_CYBER_CYAN, 76.0, 0.13)
	vfx.spawn_impact_star(pr.pos2d, GameData.COLOR_GOLD, 1.30, 0.085)
	vfx.spawn_directional_sparks(pr.pos2d, reflect_dir, GameData.COLOR_GOLD, 16, 0.65, 200.0, 480.0)
	vfx.spawn_text(p_pos + Vector2(0, -34), "弹反！", GameData.COLOR_GOLD, true)
	AudioSfx.play("parry", 0.05, 1.0)
	trigger_hitstop("parry_bullet")
	var bullet_slowmo: float = (0.35 if player.is_cyber_sync() else 0.18) + player.parry_slowmo_bonus
	_slowmo_timer = maxf(_slowmo_timer, bullet_slowmo)
	add_shake(6.5)
	add_zoom_punch(0.028)
	request_impact_frame(ImpactFrameRequest.new(0.65, pr.pos2d, GameData.COLOR_GOLD))
	add_style_points("parry_bullet", 18.0)


func on_player_parry_melee(p_pos: Vector2, attacker: Node, hit_dir: Vector2) -> void:
	coach.notice_success("parry")
	if tutorial != null:
		tutorial.notify_parried()
	parries += 1
	score += 100
	shop_mgr.add_credits(_scaled_credits(4))
	player.add_resonance_stack(self)
	var dir_out: Vector2 = hit_dir.normalized() if hit_dir.length_squared() > 0.01 else player.aim_dir
	AudioSfx.play("parry", 0.04, 2.0)
	trigger_hitstop("parry_melee")
	var melee_slowmo: float = (0.35 if player.is_cyber_sync() else 0.24) + player.parry_slowmo_bonus
	_slowmo_timer = maxf(_slowmo_timer, melee_slowmo)
	add_shake(9.5)
	add_zoom_punch(0.038)
	var clash_pos: Vector2 = p_pos + dir_out * 24.0
	request_impact_frame(ImpactFrameRequest.new(0.80, clash_pos, GameData.COLOR_GOLD))
	vfx.spawn_vertical_ring(clash_pos, dir_out, 12.0, 78.0, GameData.COLOR_GOLD, 0.22)
	vfx.spawn_cross_cut(clash_pos, dir_out.angle() + 0.72, GameData.COLOR_GOLD, 138.0, 0.15)
	vfx.spawn_cross_cut(clash_pos, dir_out.angle() - 0.72, GameData.COLOR_CYBER_CYAN, 124.0, 0.15)
	vfx.spawn_ring(p_pos, 12.0, 88.0, GameData.COLOR_GOLD, 0.22, 3.2)
	vfx.spawn_impact_star(clash_pos, GameData.COLOR_GOLD, 1.65, 0.11)
	vfx.spawn_directional_sparks(clash_pos, dir_out, GameData.COLOR_GOLD, 20, 0.85, 220.0, 540.0)
	vfx.spawn_text(p_pos + Vector2(0, -38), "完美弹反！！", GameData.COLOR_GOLD, true)
	add_style_points("parry_melee", 26.0)
	if player.parry_lightning_level > 0:
		_trigger_parry_lightning(p_pos, player.parry_lightning_level)

	if attacker != null and is_instance_valid(attacker) and attacker is EnemyActor:
		var e := attacker as EnemyActor
		if e.ai_type == "bomber":
			_launch_bomber_into_pack(e, (e.pos2d - p_pos).normalized())
		else:
			if player.is_cyber_sync():
				# Cyber Sync Signature: Neural Lock-On Beam marks counter-target for next sidearm crit!
				vfx.spawn_beam(p_pos, e.pos2d, GameData.COLOR_CYBER_CYAN, 14.0, 0.24)
				vfx.spawn_text(p_pos + Vector2(0, -56), "◎ 神经标记就绪 [I]必暴穿透!", GameData.COLOR_CYBER_CYAN, false)

			# High-Payoff Sekiro Posture Rule: Zero lethal parry-spam damage, HUGE posture break!
			# Regular mob -> instant 100% Stagger ([U] Execute ready!) | Elite -> 55% Stagger | Boss -> +115 Stagger!
			var push_dir: Vector2 = (e.pos2d - p_pos).normalized() if e.pos2d.distance_squared_to(p_pos) > 1.0 else dir_out
			var was_staggered: bool = e.is_staggered()
			var stag_hit: float = 135.0 if e.is_boss else (e.max_stagger * 0.55 if e.ai_type == "elite_reaper" else e.max_stagger * 1.05)
			e.on_player_parried()
			release_attack_token(e)
			e.lunge_timer = 0.0
			e.telegraph_timer = 0.0
			e.take_damage(0.0, push_dir, 320.0, stag_hit, 0.72, true)
			if not was_staggered and e.is_staggered():
				AudioSfx.play("stagger_break", 0.05, 0.0)
				vfx.spawn_ring(e.pos2d, 8.0, e.radius * 3.0, GameData.COLOR_GOLD, 0.28, 4.0)
				vfx.spawn_text(e.pos2d + Vector2(0, -34), "破防! [U]斩杀 / 反击爆发!", GameData.COLOR_GOLD, true)
			else:
				vfx.spawn_text(e.pos2d + Vector2(0, -32), "重挫失衡! 反击强化!", GameData.COLOR_GOLD, false)


func _trigger_parry_lightning(origin: Vector2, lv: int) -> void:
	# Posture-focused stun arcs (non-lethal: leaves at least 1 HP so standing & spamming L never kills!)
	var max_targets: int = 2 + lv
	var arc_dmg: float = (10.0 + float(lv - 1) * 5.0) * player.get_effective_damage_mult()
	var arc_stagger: float = 24.0 + float(lv - 1) * 8.0
	var struck: int = 0
	var prev_pt: Vector2 = origin
	for i in range(_enemies.size() - 1, -1, -1):
		if struck >= max_targets:
			break
		var e: EnemyActor = _enemies[i]
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		if e.pos2d.distance_to(origin) <= 290.0:
			var target_pos: Vector2 = e.pos2d
			vfx.spawn_arc_lightning(prev_pt, target_pos, GameData.COLOR_CYBER_CYAN, 6, 16.0, 0.22)
			vfx.spawn_impact_star(target_pos, GameData.COLOR_CYBER_CYAN, 1.05, 0.08)
			var safe_dmg: float = minf(arc_dmg, maxf(0.0, e.hp - 1.0))
			_apply_damage_to_enemy(e, safe_dmg, (target_pos - prev_pt).normalized(), false, GameData.COLOR_CYBER_CYAN, arc_stagger, -1.0, 0.0, false, false, CombatLedger.SOURCE_PARRY_LIGHTNING)
			prev_pt = target_pos
			struck += 1


func resolve_enemy_melee_attack(attacker: EnemyActor, dmg: float, hit_dir: Vector2, parryable: bool) -> void:
	if not is_instance_valid(attacker):
		return
	player.take_damage(dmg, self, parryable, attacker, hit_dir)


const EXEC_CHAIN_FINISH := 3
const EXECUTION_BEATS := [
	{"width": 14.0, "shake": 6.0, "zoom": 0.020, "slowmo": 0.12, "cut": 134.0},
	{"width": 20.0, "shake": 9.0, "zoom": 0.032, "slowmo": 0.18, "cut": 168.0},
	{"width": 26.0, "shake": 14.0, "zoom": 0.058, "slowmo": 0.28, "cut": 210.0},
]


func _play_execution_beat(strike: Dictionary) -> void:
	var chain: int = strike.chain
	var is_finish: bool = chain == EXEC_CHAIN_FINISH or strike.elite_kill
	var beat: Dictionary = EXECUTION_BEATS.back() if is_finish else EXECUTION_BEATS[chain - 1]
	var dir: Vector2 = strike.dir
	var pos: Vector2 = strike.pos
	var color: Color = strike.color
	AudioSfx.play("execute", 0.05, float(chain))
	trigger_hitstop("execution_finish" if is_finish else "execution")
	_slowmo_timer = maxf(_slowmo_timer, beat.slowmo)
	add_shake_dir(beat.shake, dir)
	add_zoom_punch(beat.zoom)
	add_cam_kick(dir * float(beat.shake))
	vfx.spawn_beam(strike.origin, strike.end, color, beat.width, 0.22)
	vfx.spawn_cross_cut(pos, dir.angle() + 0.55, GameData.COLOR_GOLD, beat.cut, 0.20)
	vfx.spawn_cross_cut(pos, dir.angle() - 0.55, color, beat.cut, 0.20)
	vfx.spawn_impact_star(pos, GameData.COLOR_GOLD, 0.95 + 0.30 * chain, 0.12)
	if is_finish:
		request_impact_frame(ImpactFrameRequest.new(0.95, pos, GameData.COLOR_GOLD))
		vfx.spawn_glitch_cubes(pos, player.get_trail_color(), 14)
		AudioSfx.play("heavy_kill", 0.04, 2.0)
	elif strike.lethal:
		vfx.spawn_ring(pos, 14.0, EXEC_SHOCKWAVE_RADIUS, color, 0.28, 4.0)
		impact_flash_requested.emit(0.52)
	var label := "斩杀！" if strike.lethal else "重创 · 晕眩"
	if chain > 1:
		label = "连锁 ×%d · %s" % [chain, label]
	vfx.spawn_text(pos + Vector2.UP * 42.0, label, color, true)


func resolve_flash_execution(start_pos: Vector2, target_pos: Vector2, end_pos: Vector2, target: Node3D, chain_idx: int) -> void:
	coach.notice_success("execute")
	if tutorial != null:
		tutorial.notify_executed()
	executions += 1
	_longest_exec_chain = maxi(_longest_exec_chain, chain_idx)
	score += int(round(float(150 + chain_idx * 60) * _wave_event_score_mult))
	shop_mgr.add_credits(_scaled_credits(5))
	var enemy := target as EnemyActor
	if is_instance_valid(enemy):
		enemy.execute_threshold_ratio = player.get_execute_lethal_ratio()
	var is_lethal := is_instance_valid(enemy) and enemy.can_lethal_execute()
	var slash_dir: Vector2 = (end_pos - start_pos).normalized() if start_pos.distance_squared_to(end_pos) > 4.0 else player.aim_dir
	var exec_col := player.get_trail_color() if is_lethal else GameData.COLOR_GOLD
	_play_execution_beat({
		"origin": start_pos, "pos": target_pos, "end": end_pos, "dir": slash_dir,
		"color": exec_col, "chain": chain_idx, "lethal": is_lethal,
		"elite_kill": is_lethal and enemy.ai_type == "elite_reaper",
	})
	add_style_points("execute_" + str(chain_idx), 32.0 + float(chain_idx) * 8.0)
	player.add_resonance_stack(self)

	# <=20%(处决流派 25%) non-boss: lethal execution (instant kill).
	# >阈值 staggered (or Boss): heavy damage + real stun + reset stagger bar!
	if target != null and is_instance_valid(target) and target is EnemyActor:
		var e := target as EnemyActor
		if e.can_lethal_execute():
			combat_ledger.record_damage(CombatLedger.SOURCE_EXECUTION, maxf(0.0, e.hp), e.is_boss)
			e.set_meta("last_damage_source", CombatLedger.SOURCE_EXECUTION)
			_on_enemy_killed(e, slash_dir, true)
		else:
			release_attack_token(e)
			e.reset_stagger()
			var break_dmg: float
			var boss_lock_sec: float = EXEC_BOSS_LOCK_SEC
			if e.is_boss:
				# 只在这里乘一次对失衡增伤；reset_stagger 之后 _apply_damage_to_enemy 不会再乘。
				# 同一幕连续处决按 0.65^n 衰减，避免高速构筑无限刷新眩晕窗口。
				var exec_scale: float = pow(EXEC_BOSS_DIMINISHING, float(_boss_exec_count_in_act))
				break_dmg = e.max_hp * EXEC_BOSS_DAMAGE_RATIO * (1.0 + player.staggered_dmg_bonus) * exec_scale
				boss_lock_sec = EXEC_BOSS_LOCK_SEC + EXEC_BOSS_LOCK_GROWTH * float(_boss_exec_count_in_act)
				_boss_exec_count_in_act += 1
				combat_ledger.record_boss_execution()
				if _boss_exec_count_in_act > 1:
					vfx.spawn_text(e.pos2d + Vector2(0.0, -64.0), "首领处决抗性 ×%.2f" % exec_scale, GameData.COLOR_CYBER_CYAN, false)
			else:
				var raw_chunk: float = maxf(e.max_hp * EXEC_STAGGER_BREAK_DMG_RATIO, 55.0 * player.get_effective_damage_mult())
				break_dmg = raw_chunk * (1.0 + player.staggered_dmg_bonus)
			_apply_damage_to_enemy(e, break_dmg, slash_dir, true, GameData.COLOR_GOLD, 0.0, 220.0, 0.0, false, true, CombatLedger.SOURCE_EXECUTION)
			if is_instance_valid(e) and e.hp > 0.0:
				e.apply_stun(EXEC_BOSS_STUN_SEC if e.is_boss else EXEC_STAGGER_BREAK_STUN_SEC)
				if e.is_boss:
					e.lock_execution(boss_lock_sec)
	player.arm_execution_archetype_crit()

	# Execution Shockwave: primes weakened enemies for Chain Execute without
	# auto-staggering full-health packs into an infinite invuln loop!
	var third_chain: bool = chain_idx == EXEC_CHAIN_FINISH and player.has_run_action("act_chain_exec")
	var wave_r: float = EXEC_CHAIN_SHOCKWAVE_RADIUS if third_chain else EXEC_SHOCKWAVE_RADIUS
	if third_chain:
		vfx.spawn_ring(target_pos, 14.0, wave_r, GameData.COLOR_GOLD, 0.4, 5.0)
	for i in range(_enemies.size() - 1, -1, -1):
		var other: EnemyActor = _enemies[i]
		if not is_instance_valid(other) or other == target:
			continue
		var d: float = other.pos2d.distance_to(target_pos)
		if d <= wave_r + other.radius:
			var push_d: Vector2 = (other.pos2d - target_pos).normalized() if d > 1.0 else slash_dir
			_apply_damage_to_enemy(
				other,
				(EXEC_CHAIN_SHOCKWAVE_DAMAGE if third_chain else EXEC_SHOCKWAVE_DAMAGE) * player.get_effective_damage_mult(),
				push_d * 1.8,
				false,
				GameData.COLOR_GOLD if third_chain else exec_col,
				EXEC_CHAIN_SHOCKWAVE_STAGGER if third_chain else EXEC_SHOCKWAVE_STAGGER,
				-1.0,
				0.0,
				false,
				false,
				CombatLedger.SOURCE_EXECUTION_SHOCKWAVE,
			)


func _slash_damage_source(slash_kind: String) -> String:
	if slash_kind == "heavy":
		return CombatLedger.SOURCE_KATANA_HEAVY
	if slash_kind == "iai":
		return CombatLedger.SOURCE_KATANA_IAI
	if slash_kind == "riposte":
		return CombatLedger.SOURCE_KATANA_RIPOSTE
	return CombatLedger.SOURCE_KATANA_SLASH


func _projectile_damage_source(pr: Projectile) -> String:
	if pr.damage_source != "":
		return pr.damage_source
	if pr.is_reflected:
		return CombatLedger.SOURCE_PARRY_REFLECT
	if pr.style == "crescent" or pr.style == "wave":
		return CombatLedger.SOURCE_KATANA_WAVE
	if pr.style == "drone_slow" or pr.style == "drone":
		return CombatLedger.SOURCE_SUPPORT_DRONE
	if pr.style == "neon_shotgun":
		return CombatLedger.SOURCE_NEON_SHOTGUN
	if pr.style == "pulse_rifle":
		return CombatLedger.SOURCE_PULSE_RIFLE
	return CombatLedger.SOURCE_OTHER


func _launch_bomber_into_pack(bomber: EnemyActor, dir: Vector2) -> void:
	if not is_instance_valid(bomber) or bomber.is_launched_bomb:
		return
	var launch_d: Vector2 = dir.normalized()
	# Smart-steer slightly toward nearest enemy cluster for glorious bowling strikes!
	var best_peer: EnemyActor = null
	var best_score: float = INF
	for other in _enemies:
		if not is_instance_valid(other) or other == bomber:
			continue
		var rel: Vector2 = other.pos2d - bomber.pos2d
		var dist: float = rel.length()
		if dist > 40.0 and dist < 440.0:
			var dot_v: float = (rel / dist).dot(launch_d)
			if dot_v > 0.35 and dist < best_score:
				best_score = dist
				best_peer = other
	if best_peer != null:
		launch_d = (best_peer.pos2d - bomber.pos2d).normalized()

	bomber.launch_as_bomb(launch_d, 760.0)
	AudioSfx.play("crit_hit", 0.08, 1.0)
	vfx.spawn_ring(bomber.pos2d, 8.0, 62.0, Color(1.0, 0.55, 0.12, 1.0), 0.20, 3.0)
	vfx.spawn_text(bomber.pos2d + Vector2(0, -28), "全垒打！轰飞引爆", Color(1.0, 0.72, 0.18, 1.0), true)
	add_style_points("bomber_bowling", 26.0)
	trigger_hitstop("bomber_launch")


func check_launched_bomber_collision(bomber: EnemyActor) -> bool:
	for other in _enemies:
		if not is_instance_valid(other) or other == bomber or other.is_launched_bomb:
			continue
		if other.pos2d.distance_to(bomber.pos2d) <= other.radius + bomber.radius + 14.0:
			return true
	return false


func detonate_launched_bomber(bomber: EnemyActor) -> void:
	var pos: Vector2 = bomber.pos2d
	var blast_r: float = 185.0
	vfx.spawn_explosion(pos, blast_r, Color(1.0, 0.48, 0.10, 1.0), true, 12)
	vfx.spawn_ring(pos, 16.0, blast_r, GameData.COLOR_GOLD, 0.32, 4.5)
	AudioSfx.play("explosion", 0.06, 2.5)
	add_shake(13.5)
	add_zoom_punch(0.045)
	trigger_hitstop("bomber_detonate")
	request_impact_frame(ImpactFrameRequest.new(0.75, pos, Color(1.0, 0.48, 0.10, 1.0)))

	var blast_dmg: float = 125.0 * player.get_effective_damage_mult()
	var blast_hits: int = 0
	for i in range(_enemies.size() - 1, -1, -1):
		var other: EnemyActor = _enemies[i]
		if not is_instance_valid(other) or other == bomber:
			continue
		var d: float = other.pos2d.distance_to(pos)
		if d <= blast_r + other.radius:
			var push_d: Vector2 = (other.pos2d - pos).normalized() if d > 1.0 else Vector2.RIGHT
			if other.ai_type == "bomber" and not other.is_launched_bomb:
				_launch_bomber_into_pack(other, push_d)
			else:
				blast_hits += 1
				_apply_damage_to_enemy(
					other, blast_dmg, push_d * 2.2, true, Color(1.0, 0.58, 0.16, 1.0), 110.0,
					-1.0, 0.0, false, false, CombatLedger.SOURCE_BOMBER_EXPLOSION
				)
	if blast_hits >= 2:
		var combo_credits: int = _scaled_credits(mini(4 + blast_hits * 2, 18))
		shop_mgr.add_credits(combo_credits)
		score += blast_hits * 25
		combat_ledger.record_arena_combo(combo_credits)
		vfx.spawn_text(pos + Vector2(0.0, -48.0), "连锁爆破 ×%d · +¢%d" % [blast_hits, combo_credits], GameData.COLOR_GOLD, true)
		if telemetry != null:
			telemetry.record("arena_combo", {"combo": "bomber_chain", "hits": blast_hits, "credits": combo_credits, "wave": director.wave_number})


# --- Damage & Kill Feedback ---

func _apply_damage_to_enemy(
	e: EnemyActor,
	amount: float,
	kb_dir: Vector2,
	is_crit: bool,
	hit_color: Color,
	stagger_dmg: float = 12.0,
	kb_override: float = -1.0,
	hitstun_dur: float = 0.0,
	is_heavy_melee: bool = false,
	ignores_armor: bool = false,
	source: String = CombatLedger.SOURCE_OTHER
) -> void:
	if not is_instance_valid(e):
		return
	if e.is_damage_immune():
		e.on_immune_hit(self)
		return
	var was_staggered: bool = e.is_staggered()
	var final_amount: float = amount
	# 对失衡目标增伤只在目标真正失衡时生效；旧版对 Boss 全程生效并造成处决双乘。
	if was_staggered and player.staggered_dmg_bonus > 0.0:
		final_amount *= (1.0 + player.staggered_dmg_bonus)
	var shot_dir: Vector2 = kb_dir.normalized() if kb_dir.length_squared() > 0.01 else Vector2.RIGHT
	var kb_val: float = kb_override if kb_override >= 0.0 else (190.0 if is_crit else 108.0)
	var effective_stagger: float = stagger_dmg
	if e.is_boss and stagger_dmg > 0.0 and player.is_abyss_frenzy():
		effective_stagger *= ABYSS_BOSS_STAGGER_MULT
	var hp_before: float = e.hp
	var died_now: bool = e.take_damage(final_amount, shot_dir, kb_val, effective_stagger, hitstun_dur, is_heavy_melee, ignores_armor)
	var dealt: float = maxf(0.0, hp_before - maxf(e.hp, 0.0))
	e.set_meta("last_damage_source", source)
	combat_ledger.record_damage(source, dealt, e.is_boss)
	if not died_now:
		e.on_damage_applied(self)
	player.on_attack_hit_enemy()

	vfx.spawn_directional_sparks(e.pos2d, shot_dir, hit_color, 13 if (is_crit or is_heavy_melee) else 7, 0.72, 190.0, 500.0 if (is_crit or is_heavy_melee) else 360.0)
	vfx.spawn_glow(e.pos2d, GameData.COLOR_GOLD if is_crit else hit_color, 76.0 if is_crit else 48.0, 0.14, 0.68 if is_crit else 0.38)

	if not died_now and not was_staggered and e.is_staggered():
		release_attack_token(e)
		AudioSfx.play("stagger_break", 0.06, 0.0)
		vfx.spawn_ring(e.pos2d, 8.0, e.radius * 3.0, GameData.COLOR_GOLD, 0.28, 4.0)
		vfx.spawn_text(e.pos2d + Vector2(0, -34), "破防！[U]重创/斩杀", GameData.COLOR_GOLD, true)
		add_style_points("stagger_break", 18.0)
		if is_heavy_melee and player.is_cyber_sync():
			player.add_neural_mark(1)
			vfx.spawn_text(player.pos2d + Vector2(0, -52), "◎ 重斩破防 · 神经标记 +1", GameData.COLOR_CYBER_CYAN, false)

	if is_crit:
		vfx.spawn_ring(e.pos2d, 4.0, e.radius * 2.1, GameData.COLOR_GOLD, 0.20, 3.5)
		vfx.spawn_arc_lightning(e.pos2d - shot_dir * 26.0, e.pos2d + shot_dir * 28.0, GameData.COLOR_GOLD, 5, 12.0, 0.14)
		add_shake_dir(4.2, shot_dir)
		add_cam_kick(shot_dir * 5.0)
		trigger_hitstop("crit_hit")
		AudioSfx.play("crit_hit", 0.12, -2.0)
	else:
		add_shake(1.4)
		AudioSfx.play("hit", 0.15, -5.0)

	var dmg_txt: String = str(int(round(final_amount))) + ("!" if is_crit else "")
	vfx.spawn_text(e.pos2d, dmg_txt, GameData.COLOR_GOLD if is_crit else Color.WHITE, is_crit)

	if e.is_boss:
		boss_hp_updated.emit(maxf(e.hp, 0.0), e.max_hp, e._boss_phase)

	if died_now:
		_on_enemy_killed(e, shot_dir, false)


func _on_enemy_killed(e: EnemyActor, kill_dir: Vector2 = Vector2.RIGHT, was_executed: bool = false) -> void:
	if not is_instance_valid(e) or e not in _enemies:
		return
	release_attack_token(e)
	var pos: Vector2 = e.pos2d
	mechanics.on_enemy_killed(e, self)
	var was_boss: bool = e.is_boss
	var was_elite: bool = e.ai_type == "elite_reaper"
	var was_bomber: bool = e.ai_type == "bomber"
	var kill_source: String = str(e.get_meta("last_damage_source", CombatLedger.SOURCE_OTHER))
	if was_executed:
		kill_source = CombatLedger.SOURCE_EXECUTION
	var is_environment_kill: bool = (not was_boss) and CombatLedger.ENVIRONMENT_SOURCES.has(kill_source)
	if telemetry != null:
		telemetry.record("kill", {
			"enemy": e.enemy_id,
			"elite": was_elite,
			"boss": was_boss,
			"executed": was_executed,
			"source": kill_source,
			"wave": director.wave_number,
			"hp": player.hp,
			"san": player.san,
		})
	kills += 1
	score += int(round(float(e.score_value * (2 if was_executed else 1)) * _wave_event_score_mult))
	shop_mgr.add_credits(_scaled_credits(80 if was_boss else (24 if was_elite else 8)))
	if is_environment_kill:
		var env_credits: int = _scaled_credits(4 if was_elite else 3)
		shop_mgr.add_credits(env_credits)
		score += 30
		combat_ledger.record_environment_kill(kill_source)
		combat_ledger.record_arena_combo(env_credits)
		vfx.spawn_text(pos + Vector2(0.0, -34.0), "环境处决 +¢%d" % env_credits, GameData.COLOR_GOLD, false)
		if telemetry != null:
			telemetry.record("arena_combo", {"combo": "environment_kill", "source": kill_source, "credits": env_credits, "wave": director.wave_number})
	_combo_count += 1
	_combo_timer = 2.8
	chain_updated.emit(_combo_count, 1.0)
	player.add_overdrive(9.0 if was_elite else 5.0)
	player.extend_overdrive(0.45)
	if player.is_abyss_frenzy():
		player.try_frenzy_lifesteal(self)

	if was_boss:
		combat_ledger.record_boss_kill(combat_seconds, true)
		if telemetry != null:
			# 真正的击杀帧：Boss TTK 用它收尾，而不是结算画面出现时的 run_end。
			telemetry.record("boss_kill", {
				"boss": e.enemy_id,
				"wave": director.wave_number,
				"elapsed": elapsed,
				"kills": kills,
				"hp": player.hp,
				"san": player.san,
				"route": player.get_san_route_label(),
				"level": player.level,
			})
		vfx.spawn_explosion(pos, 185.0, GameData.COLOR_ABYSS_CRIMSON, true, 16)
		vfx.spawn_glitch_cubes(pos, e.accent_color, 22)
		add_shake(22.0)
		add_zoom_punch(0.07)
		trigger_hitstop("boss_kill")
		request_impact_frame(ImpactFrameRequest.new(1.0, pos, GameData.COLOR_ABYSS_CRIMSON))
		AudioSfx.play("heavy_kill", 0.04, 4.0)
	elif was_executed:
		# 处决已有独立演出，避免同帧再叠加灼烧坑。
		vfx.spawn_explosion(pos, 92.0, e.body_color, false, 6)
	elif was_elite or was_bomber:
		vfx.spawn_explosion(pos, 108.0 if was_elite else 82.0, e.body_color, true, 10 if was_elite else 6)
		vfx.spawn_glitch_cubes(pos, e.accent_color, 12)
		if not was_executed:
			add_shake_dir(11.0 if was_elite else 7.5, kill_dir)
			add_zoom_punch(0.04 if was_elite else 0.025)
			trigger_hitstop("elite_kill" if was_elite else "bomber_kill")
			request_impact_frame(ImpactFrameRequest.new(0.55, pos, e.accent_color))
			AudioSfx.play("heavy_kill" if was_elite else "explosion", 0.08, 1.2)
	else:
		# 杂兵击杀终结演出：明显区别于普通受击（大爆散 + 碎块 + 星爆 + 高辨识击杀环 + 42ms 独立顿帧 + 击飞解体）
		vfx.spawn_decal(pos, e.body_color, 30.0)
		vfx.spawn_burst(pos, e.accent_color, 12, 130.0, 340.0, 4.4)
		vfx.spawn_debris(pos, e.body_color, 6, 1.20)
		vfx.spawn_directional_sparks(pos, kill_dir, e.accent_color, 14, 0.85, 200.0, 500.0)
		vfx.spawn_glitch_cubes(pos, e.accent_color, 8)
		vfx.spawn_impact_star(pos, e.accent_color.lerp(Color.WHITE, 0.45), 1.30, 0.09)
		vfx.spawn_ring(pos, 8.0, e.radius * 3.8, e.accent_color, 0.28, 4.0)
		vfx.spawn_glow(pos, e.body_color.lerp(Color(1.0, 0.65, 0.24), 0.50), 108.0, 0.30, 0.92)
		add_shake_dir(6.2, kill_dir)
		add_cam_kick(kill_dir * 7.5)
		add_zoom_punch(0.022)
		trigger_hitstop("kill")
		AudioSfx.play("kill", 0.08, 1.5)

	if player.lifesteal_chance > 0.0 and randf() < player.lifesteal_chance:
		player.heal(3.0)
		vfx.spawn_text(player.pos2d, "+3 生命", Color(0.25, 1.0, 0.55, 1.0), false)

	_spawn_pickup(pos, "xp", float(e.xp_value))
	var drop_roll: float = randf()
	if drop_roll < 0.055:
		_spawn_pickup(pos + Vector2(18, 0), "hp", 18.0)

	var idx: int = _enemies.find(e)
	if idx >= 0:
		_enemies.remove_at(idx)
	if e.has_method("spawn_death_dissolve"):
		e.spawn_death_dissolve(_entity_root, kill_dir)
	e.queue_free()

	if was_boss:
		_begin_victory_beat()


func _spawn_pickup(pos: Vector2, kind: String, val: float) -> void:
	var p := PickupItem.new()
	p.setup(pos, kind, val)
	_entity_root.add_child(p)
	_pickups.append(p)


func _collect_pickup(item: PickupItem) -> void:
	AudioSfx.play_pickup(item.kind)
	match item.kind:
		"xp":
			player.add_xp(int(item.value))
			vfx.spawn_burst(player.pos2d, GameData.COLOR_CYBER_CYAN, 4, 50.0, 140.0, 2.5)
		"hp":
			player.heal(item.value)
			vfx.spawn_ring(player.pos2d, 8.0, 48.0, Color(0.25, 1.0, 0.55, 1.0), 0.25, 3.0)
			vfx.spawn_text(player.pos2d, "+" + str(int(item.value)) + " 生命", Color(0.25, 1.0, 0.55, 1.0), false)
		"san":
			player.modify_san(item.value)
			vfx.spawn_ring(player.pos2d, 8.0, 48.0, GameData.COLOR_CYBER_CYAN, 0.25, 3.0)
			vfx.spawn_text(player.pos2d, "+" + str(int(item.value)) + " 理智", GameData.COLOR_CYBER_CYAN, false)


# --- Callbacks used by Player, Weapons & Enemies ---

func add_shake(amount: float) -> void:
	_shake_trauma = maxf(_shake_trauma, clampf(amount / SHAKE_FULL_AMOUNT, 0.0, 1.0))


## 带方向的震屏：命中/击杀/轨道炮沿冲击轴叠加少量方向分量。
func add_shake_dir(amount: float, dir: Vector2) -> void:
	add_shake(amount)
	if dir.length_squared() > 0.001:
		var trauma: float = clampf(amount / SHAKE_FULL_AMOUNT, 0.0, 1.0)
		if trauma >= _shake_trauma:
			_shake_dir = dir.normalized() * trauma


func add_cam_kick(kick_vec: Vector2) -> void:
	const KICK_LIMIT := 22.0
	if kick_vec.length_squared() > _cam_kick.length_squared():
		_cam_kick = kick_vec.limit_length(KICK_LIMIT)


func add_zoom_punch(amount: float) -> void:
	const ZOOM_LIMIT := 0.085
	_zoom_punch = maxf(_zoom_punch, minf(amount, ZOOM_LIMIT))


func trigger_hitstop(kind: String) -> void:
	var duration: float = _hit_stop_policy.request(kind, _fx_clock)
	if duration > 0.0:
		_hitstop_timer = maxf(_hitstop_timer, duration)


## 强打击统一入口：对比度冲击照常触发，漫画冲击帧以真实命中点为发散中心。
func request_impact_frame(request: ImpactFrameRequest) -> void:
	impact_flash_requested.emit(request.strength)
	impact_frame_requested.emit(request)


func on_player_shot(muzzle_pos: Vector2, dir: Vector2, col: Color, scale_mult: float = 1.0, recoil_power: float = 1.0, weapon_type: String = "pulse") -> void:
	vfx.spawn_muzzle_flash_typed(muzzle_pos, dir, col, weapon_type, scale_mult)
	vfx.spawn_shell_casing(muzzle_pos - dir * 10.0, dir, GameData.COLOR_GOLD if weapon_type == "pulse" else col)
	add_shake_dir(1.35 * recoil_power, -dir)
	add_cam_kick(-dir * (2.6 * recoil_power))
	if recoil_power >= 1.8:
		vfx.spawn_vertical_ring(muzzle_pos + dir * 10.0, dir, 6.0, 44.0, col, 0.16)
		add_zoom_punch(0.016)
		trigger_hitstop("shotgun_recoil")
		impact_flash_requested.emit(0.55)


func on_perfect_dodge(direction: Vector2) -> void:
	const DODGE_SLOWMO_SEC := 0.13
	const DODGE_STYLE := 14.0
	const DODGE_KIND := "perfect_dodge"
	var color := player.get_trail_color()
	_slowmo_timer = maxf(_slowmo_timer, DODGE_SLOWMO_SEC)
	add_style_points(DODGE_KIND, DODGE_STYLE)
	vfx.spawn_vertical_ring(player.pos2d, direction, 12.0, 72.0, color, 0.20)
	vfx.spawn_text(player.pos2d + Vector2.UP * 44.0, "完美闪避 · [J] 追击", color, true)
	AudioSfx.play("katana_deflect", 0.05, -2.0)


func on_player_dash_start(pos: Vector2, dir: Vector2) -> void:
	coach.notice_success("dodge")
	if tutorial != null:
		tutorial.notify_dodged()
	var color := player.get_trail_color()
	vfx.spawn_ring(pos, 8.0, 66.0, color, 0.24, 3.5)
	vfx.spawn_directional_sparks(pos, -dir, color, 12, 0.55, 140.0, 360.0)
	vfx.spawn_glow(pos, color, 110.0, 0.24, 0.72)
	add_shake(3.0)
	add_zoom_punch(0.02)


func on_player_damaged(amount: float, threat_dir: Vector2 = Vector2.ZERO) -> void:
	combat_ledger.record_damage_taken(CombatLedger.SOURCE_ENEMY_HIT, amount)
	if telemetry != null:
		telemetry.record("player_hit", {
			"amount": amount,
			"hp": player.hp,
			"san": player.san,
			"wave": director.wave_number,
			"route": player.get_san_route_label(),
		})
	# Taking a direct hit drops Style Rank!
	_style_pts = maxf(0.0, _style_pts - 42.0)
	_emit_style_rank()
	if threat_dir.length_squared() > 0.001:
		add_shake_dir(15.0, -threat_dir.normalized())
		hit_dir_requested.emit(threat_dir.normalized())
	else:
		add_shake(15.0)
		hit_dir_requested.emit(Vector2.ZERO)
	add_zoom_punch(0.048)
	trigger_hitstop("player_hurt")
	hit_flash_requested.emit(1.0)
	vfx.spawn_burst(player.pos2d, GameData.COLOR_ABYSS_CRIMSON, 22, 110.0, 340.0, 5.0)
	vfx.spawn_ring(player.pos2d, 10.0, 96.0, GameData.COLOR_ABYSS_CRIMSON, 0.32, 4.8)
	vfx.spawn_glitch_cubes(player.pos2d, GameData.COLOR_CYBER_MAGENTA, 10)
	vfx.spawn_glow(player.pos2d, GameData.COLOR_ABYSS_CRIMSON, 136.0, 0.32, 0.95)
	vfx.spawn_text(player.pos2d + Vector2(0, -18), "-" + str(int(round(amount))), GameData.COLOR_ABYSS_CRIMSON, true)


func on_player_contact_damage(amount: float) -> void:
	combat_ledger.record_damage_taken(CombatLedger.SOURCE_CONTACT_DAMAGE, amount)
	if telemetry != null:
		telemetry.record("contact_hit", {
			"amount": amount,
			"hp": player.hp,
			"san": player.san,
			"wave": director.wave_number,
		})


func on_player_weapon_switched(pos: Vector2, weapon_name: String, col: Color) -> void:
	vfx.spawn_ring(pos, 10.0, 52.0, col, 0.22, 2.5)
	vfx.spawn_glow(pos, col, 95.0, 0.18, 0.65)
	vfx.spawn_text(pos, weapon_name, col, false)


func spawn_player_afterimage_3d(pos: Vector2, tex: Texture2D, flip_h: bool, frame_idx: int, hframes: int, vframes: int, pixel_sz: float, tint_col: Color = GameData.COLOR_CYBER_CYAN) -> void:
	vfx.spawn_afterimage(pos, 0.0, tint_col, tex, flip_h, frame_idx, hframes, vframes, pixel_sz)


## 只在确认命中后、每次挥刀播放一次，避免多目标横扫覆盖下一次预警。
func _play_finisher_impact(pos: Vector2, direction: Vector2) -> void:
	const KICK := 9.0
	const ZOOM := 0.026
	const FLASH := 0.52
	const TRACE := 68.0
	var color := player.get_trail_color()
	var axis := direction.orthogonal() * TRACE
	add_cam_kick(direction * KICK)
	add_zoom_punch(ZOOM)
	impact_flash_requested.emit(FLASH)
	match player.get_san_route():
		PlayerActor.SanRoute.CYBER_SYNC:
			vfx.spawn_arc_lightning(pos - axis, pos + axis, color, 7, 6.0, 0.16)
		PlayerActor.SanRoute.ABYSS_FRENZY:
			vfx.spawn_tentacle_whip(pos - axis, pos + axis, color, 0.22)
		_:
			vfx.spawn_vertical_ring(pos, direction, 10.0, TRACE, color, 0.18)


func perform_melee_slash(
	from_pos: Vector2,
	dir: Vector2,
	slash_radius: float,
	arc_rad: float,
	swing_sign: float,
	dmg: float,
	is_crit: bool,
	col: Color,
	accent: Color,
	deflect_bullets: bool,
	stagger_dmg: float = 26.0,
	launches_bomber: bool = false,
	slash_kind: String = "slash"
) -> void:
	var norm_dir: Vector2 = dir.normalized()
	var base_ang: float = norm_dir.angle()
	var half_arc: float = arc_rad * 0.5
	var is_heavy_slash: bool = slash_kind in ["heavy", "iai", "riposte"]
	vfx.spawn_slash_arc(from_pos, base_ang, slash_radius, arc_rad, swing_sign, col, accent, 0.24 if is_heavy_slash else 0.18)
	if slash_kind == "riposte":
		vfx.spawn_slash_arc(from_pos, base_ang, slash_radius * 0.90, arc_rad, swing_sign, Color(1.0, 0.96, 0.72), GameData.COLOR_GOLD, 0.18)
	# 1~2 段平 A 降噪：精简空挥火花，避免刀光盖住敌人金/红前摇
	vfx.spawn_directional_sparks(from_pos + norm_dir * (slash_radius * 0.55), norm_dir, col, 12 if is_heavy_slash else 6, half_arc, 160.0, 440.0 if is_heavy_slash else 320.0)
	add_shake(0.5 if is_heavy_slash else 0.25) # Empty swings stay light; impact feedback belongs to confirmed hits.
	add_cam_kick(norm_dir * (1.0 if is_heavy_slash else 0.5))

	var melee_kb: float = 540.0 if slash_kind in ["iai", "riposte"] else (445.0 if slash_kind == "heavy" else 265.0)
	var melee_hitstun: float = 0.36 if slash_kind in ["iai", "riposte"] else (0.28 if slash_kind == "heavy" else 0.17)

	var hits_count: int = mechanics.handle_melee_hit(from_pos, dir, slash_radius, arc_rad, dmg, launches_bomber, self)
	var impact_pos: Vector2 = from_pos + norm_dir * (slash_radius * 0.55)
	var strike_targets: Array[Dictionary] = []
	for enemy in _enemies:
		var e: EnemyActor = enemy
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var rel: Vector2 = e.pos2d - from_pos
		var dist: float = rel.length()
		if dist > slash_radius + e.radius:
			continue
		var ang_diff: float = absf(wrapf(rel.angle() - base_ang, -PI, PI))
		# 收紧扇形额外容差（±6°），与收窄后的刀光严格对齐
		if ang_diff <= half_arc + 0.10 or dist <= e.radius + 22.0:
			strike_targets.append({"enemy": e, "dist": dist})
	# 由近到远排序：最近的目标满额，其后按 CLEAVE 表衰减，堆叠不再等于多份满额伤害。
	strike_targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))

	var damaged_rank: int = 0
	for entry in strike_targets:
		var e: EnemyActor = entry["enemy"]
		if not is_instance_valid(e):
			continue
		if e.is_damage_immune():
			e.on_immune_hit(self)
			continue
		var rel: Vector2 = e.pos2d - from_pos
		var dist: float = rel.length()
		var e_pos: Vector2 = e.pos2d
		if damaged_rank == 0:
			impact_pos = e_pos
		hits_count += 1
		var hit_dir: Vector2 = rel.normalized() if dist > 1.0 else norm_dir
		var e_col: Color = e.body_color
		# 分层命中特效：重斩/暴击给足十字斩与碎块，普通 1~2 段轻斩干净利落不糊屏
		if is_heavy_slash or is_crit:
			vfx.spawn_cross_cut(e_pos, base_ang + 0.65 * swing_sign, col, 148.0, 0.16)
			vfx.spawn_impact_star(e_pos, col, 1.28, 0.08)
			vfx.spawn_vertical_ring(e_pos, hit_dir, 8.0, 52.0, col, 0.18)
			vfx.spawn_directional_sparks(e_pos, hit_dir, e_col.lerp(GameData.COLOR_ABYSS_CRIMSON, 0.45), 12, 0.65, 190.0, 440.0)
			vfx.spawn_debris(e_pos, e_col, 2, 0.58)
			vfx.spawn_decal(e_pos + hit_dir * 12.0, e_col, 16.0)
		else:
			vfx.spawn_impact_star(e_pos, col, 0.72, 0.06)
			vfx.spawn_vertical_ring(e_pos, hit_dir, 6.0, 28.0, col, 0.13)
			vfx.spawn_directional_sparks(e_pos, hit_dir, e_col.lerp(col, 0.35), 5, 0.50, 150.0, 290.0)
			vfx.spawn_decal(e_pos + hit_dir * 10.0, e_col, 10.0)
		if launches_bomber and e.ai_type == "bomber":
			_launch_bomber_into_pack(e, hit_dir)
			continue
		var cleave_mult: float = GameData.melee_cleave_mult(damaged_rank)
		var stagger_cleave: float = GameData.melee_cleave_stagger_mult(damaged_rank)
		damaged_rank += 1
		_apply_damage_to_enemy(e, dmg * cleave_mult, hit_dir, is_crit, col, stagger_dmg * stagger_cleave, melee_kb, melee_hitstun, is_heavy_slash, false, _slash_damage_source(slash_kind))
		if slash_kind == "heavy" and player.has_relic("relic_cthulhu_eye"):
			_emit_relic_water_ring(e.pos2d)

	if hits_count > 0:
		add_shake_dir(7.0 if slash_kind == "riposte" else (4.0 if is_heavy_slash else 2.0), norm_dir)
		AudioSfx.play_melee_hit(slash_kind)
		player.on_melee_hit(self)
		# Melee hits fuel sidearm ammo, overdrive & style rank!
		var ammo_per_hit: float = 5.0 + player.melee_ammo_bonus
		player.add_sidearm_ammo(minf(float(hits_count) * ammo_per_hit, 12.0 + player.melee_ammo_bonus * 2.0))
		player.add_overdrive(minf(float(hits_count) * 4.5, 12.0))
		add_style_points("melee_" + slash_kind, (18.0 if slash_kind == "iai" else (14.0 if slash_kind == "heavy" else 8.5)) + float(hits_count - 1) * 3.0)
		var hitstop_kind: String = "melee_slash"
		if slash_kind == "riposte":
			hitstop_kind = "melee_riposte"
		elif is_heavy_slash:
			hitstop_kind = "melee_heavy"
		elif is_crit:
			hitstop_kind = "melee_crit"
		trigger_hitstop(hitstop_kind)
		if MELEE_IMPACT_FRAME_STRENGTH.has(slash_kind):
			var strength: float = MELEE_IMPACT_FRAME_STRENGTH[slash_kind]
			request_impact_frame(ImpactFrameRequest.new(strength, impact_pos, GameData.COLOR_GOLD))
		elif is_heavy_slash:
			_play_finisher_impact(impact_pos, norm_dir)
		if slash_kind == "iai":
			vfx.spawn_text(from_pos + norm_dir * 45.0, "居合破防！", GameData.COLOR_GOLD, true)

	if deflect_bullets:
		var sliced: int = 0
		for i in range(_projectiles.size() - 1, -1, -1):
			var pr: Projectile = _projectiles[i]
			if not is_instance_valid(pr) or pr.is_player:
				continue
			var rel: Vector2 = pr.pos2d - from_pos
			var dist: float = rel.length()
			if dist <= slash_radius + pr.radius + 14.0:
				var ang_diff: float = absf(wrapf(rel.angle() - base_ang, -PI, PI))
				if ang_diff <= half_arc + 0.26:
					var bpos: Vector2 = pr.pos2d
					vfx.spawn_cross_cut(bpos, base_ang + 0.78, col, 58.0, 0.12)
					vfx.spawn_cross_cut(bpos, base_ang - 0.78, accent, 58.0, 0.12)
					vfx.spawn_burst(bpos, col, 8, 120.0, 320.0, 3.0)
					_projectiles.remove_at(i)
					pr.queue_free()
					sliced += 1
		if sliced > 0:
			score += sliced * 15
			if player.is_cyber_sync():
				player.modify_san(minf(float(sliced) * 1.2, 3.5))
			elif not player.is_abyss_frenzy():
				player.modify_san(minf(float(sliced) * 0.8, 2.5))
			player.add_sidearm_ammo(float(sliced) * 2.5)
			player.add_wave_charge(sliced)
			add_style_points("bullet_cut", 12.0 + float(sliced) * 2.5)
			var cut_msg: String = "剑气就绪！" if player.wave_charges >= 3 else ("劈弹 ×%d！[%d/3]" % [sliced, player.wave_charges])
			vfx.spawn_text(from_pos + norm_dir * 44.0, cut_msg, GameData.COLOR_GOLD if player.wave_charges >= 3 else col, player.wave_charges >= 3)
			impact_flash_requested.emit(0.35)
			AudioSfx.play("katana_deflect", 0.10, 0.0)


func spawn_projectile(
	start_pos: Vector2,
	dir: Vector2,
	speed: float,
	dmg: float,
	color: Color,
	is_player: bool,
	rad: float,
	pierce: int,
	life: float,
	is_crit: bool,
	homing: float,
	stagger_dmg: float = 12.0,
	launches_bomber: bool = false,
	p_style: String = "",
	p_ammo_refund: float = 0.0,
	p_damage_source: String = ""
) -> Projectile:
	if _projectiles.size() > 420:
		return null
	var pr := Projectile.new()
	pr.setup(start_pos, dir, speed, dmg, color, is_player, rad, pierce, life, is_crit, homing, stagger_dmg, launches_bomber, p_style, p_ammo_refund, p_damage_source)
	_entity_root.add_child(pr)
	_projectiles.append(pr)
	return pr


func _refund_ammo_on_immune_hit(pr: Projectile, e: EnemyActor) -> void:
	if not pr.is_player or pr.ammo_refund <= 0.0 or not e.is_damage_immune():
		return
	player.add_sidearm_ammo(pr.ammo_refund)
	pr.ammo_refund = 0.0


## 神经标记消耗前检查：扇形内是否存在可受伤敌人（Boss 转幕无敌期间为 false，避免空耗标记）。
func has_damageable_enemy_in_arc(from_pos: Vector2, dir: Vector2, radius: float, arc_rad: float) -> bool:
	var dir_n: Vector2 = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	var half_arc: float = arc_rad * 0.5
	for e in _enemies:
		if not is_instance_valid(e) or e.is_launched_bomb or e.hp <= 0.0 or e.is_damage_immune():
			continue
		var rel: Vector2 = e.pos2d - from_pos
		var d: float = rel.length()
		if d > radius + e.radius:
			continue
		var ang_diff: float = absf(wrapf(rel.angle() - dir_n.angle(), -PI, PI))
		if ang_diff <= half_arc + 0.10 or d <= e.radius + 22.0:
			return true
	return false


## 副手射击消耗神经标记前检查：瞄准锥内是否存在可受伤敌人。
func has_damageable_enemy_in_cone(from_pos: Vector2, dir: Vector2, max_range: float, min_dot: float) -> bool:
	var dir_n: Vector2 = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	for e in _enemies:
		if not is_instance_valid(e) or e.is_launched_bomb or e.hp <= 0.0 or e.is_damage_immune():
			continue
		var rel: Vector2 = e.pos2d - from_pos
		var d: float = rel.length()
		if d > max_range:
			continue
		if d <= 60.0 or (rel / maxf(d, 0.001)).dot(dir_n) >= min_dot:
			return true
	return false


func spawn_hazard_zone(pos: Vector2, rad: float, dmg: float, delay: float, col: Color, hurts_enemies: bool = false) -> void:
	var hz := HazardZone.new()
	hz.setup(pos, rad, dmg, delay, col)
	hz.hurts_enemies = hurts_enemies
	hz.detonated.connect(_on_hazard_detonated)
	_entity_root.add_child(hz)
	_hazards.append(hz)
	AudioSfx.play("hazard_warn", 0.08, -1.0)


func _on_hazard_detonated(zone: HazardZone) -> void:
	vfx.spawn_explosion(zone.pos2d, zone.radius, zone.color, true, 10)
	add_shake(8.5)
	AudioSfx.play("explosion", 0.12, -1.0)
	if player.pos2d.distance_to(zone.pos2d) <= zone.radius + player.radius * 0.7:
		player.take_damage(zone.damage, self, false, null, (player.pos2d - zone.pos2d).normalized())
	if zone.hurts_enemies:
		# Orbital Storm Lightning: double-edged battlefield hazard! Lure enemies into lightning strikes!
		for i in range(_enemies.size() - 1, -1, -1):
			var e: EnemyActor = _enemies[i]
			if is_instance_valid(e) and e.pos2d.distance_to(zone.pos2d) <= zone.radius + e.radius:
				var kdir: Vector2 = (e.pos2d - zone.pos2d).normalized()
				_apply_damage_to_enemy(e, 95.0, kdir * 420.0, true, GameData.COLOR_GOLD, 72.0, -1.0, 0.0, false, false, CombatLedger.SOURCE_PIT_HAZARD)


func find_nearest_enemy(from_pos: Vector2, max_range: float) -> Node3D:
	var best: EnemyActor = null
	var best_d_sq: float = max_range * max_range
	for e in _enemies:
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var d_sq: float = from_pos.distance_squared_to(e.pos2d)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best = e
	return best


func fire_rail_laser(
	from_pos: Vector2,
	dir: Vector2,
	length: float,
	width: float,
	dmg: float,
	is_crit: bool,
	stagger_dmg: float = 65.0,
	launches_bomber: bool = false,
	staggered_boss_mult: float = 1.15,
	p_ammo_refund: float = 0.0,
	source: String = CombatLedger.SOURCE_RAIL_CANNON
) -> void:
	var norm_dir: Vector2 = dir.normalized()
	var end_pos: Vector2 = from_pos + norm_dir * length
	var eff_length: float = length
	if stage != null:
		var ray: Dictionary = stage.raycast_walls(from_pos, end_pos, 4.0)
		if bool(ray["hit"]):
			end_pos = ray["point"]
			eff_length = from_pos.distance_to(end_pos)
			vfx.spawn_burst(end_pos, GameData.COLOR_GOLD if is_crit else GameData.COLOR_CYBER_CYAN, 10, 110.0, 280.0, 3.6)
	var beam_col: Color = GameData.COLOR_GOLD if is_crit else GameData.COLOR_CYBER_CYAN
	vfx.spawn_beam(from_pos, end_pos, beam_col, width, 0.34)
	vfx.spawn_muzzle_flash_typed(from_pos + norm_dir * 8.0, norm_dir, beam_col, "rail", 1.15)
	add_shake_dir(10.5, -norm_dir)
	add_cam_kick(-norm_dir * 10.5)
	add_zoom_punch(0.032)
	impact_flash_requested.emit(0.65)
	mechanics.handle_beam_hit(from_pos, norm_dir, eff_length, width, dmg, true, self)
	var half_w: float = width * 0.6
	var rail_hit_any: bool = false
	var refunded: bool = false
	for i in range(_enemies.size() - 1, -1, -1):
		var e: EnemyActor = _enemies[i]
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var rel: Vector2 = e.pos2d - from_pos
		var proj: float = rel.dot(norm_dir)
		if proj >= -e.radius and proj <= eff_length + e.radius:
			var perp_d: float = absf(rel.x * norm_dir.y - rel.y * norm_dir.x)
			if perp_d <= half_w + e.radius:
				rail_hit_any = true
				if e.is_damage_immune() and p_ammo_refund > 0.0 and not refunded:
					refunded = true
					player.add_sidearm_ammo(p_ammo_refund)
				var bonus_hit: bool = e.is_staggered() or e.is_boss
				var shot_dmg: float = dmg * (staggered_boss_mult if bonus_hit else 1.0)
				var hit_col: Color = GameData.COLOR_GOLD if (is_crit or bonus_hit) else beam_col
				vfx.spawn_impact_star(e.pos2d, hit_col, 1.55 if bonus_hit else 1.35, 0.088)
				if launches_bomber and e.ai_type == "bomber":
					_launch_bomber_into_pack(e, norm_dir)
				else:
					_apply_damage_to_enemy(e, shot_dmg, norm_dir, is_crit or bonus_hit, hit_col, stagger_dmg, -1.0, 0.0, false, false, source)
	if rail_hit_any:
		trigger_hitstop("rail_crit" if is_crit else "rail_hit")


func fire_abyss_tentacles(from_pos: Vector2, strikes: int, range_r: float, base_dmg: float, p_actor: PlayerActor) -> bool:
	var candidates: Array[EnemyActor] = []
	var r_sq: float = range_r * range_r
	for e in _enemies:
		if is_instance_valid(e) and not e.is_launched_bomb and from_pos.distance_squared_to(e.pos2d) <= r_sq:
			candidates.append(e)
	if candidates.is_empty():
		return false
	candidates.shuffle()
	var hit_count: int = mini(strikes, candidates.size())
	for i in range(hit_count):
		var target: EnemyActor = candidates[i]
		if not is_instance_valid(target):
			continue
		var t_pos: Vector2 = target.pos2d
		vfx.spawn_tentacle_whip(from_pos, t_pos, GameData.COLOR_ABYSS_PURPLE, 0.28)
		var roll: Dictionary = p_actor.roll_damage(base_dmg)
		_apply_damage_to_enemy(target, float(roll["damage"]), t_pos - from_pos, bool(roll["crit"]), GameData.COLOR_ABYSS_PURPLE, 22.0, -1.0, 0.0, false, false, CombatLedger.SOURCE_SUPPORT_TENTACLE)
	return true


func fire_dash_nova(from_pos: Vector2, nova_lv: int) -> void:
	var count: int = 8 + (nova_lv - 1) * 4
	var dmg: float = (24.0 + float(nova_lv - 1) * 10.0) * player.get_effective_damage_mult()
	AudioSfx.play("tentacle", 0.14, -3.5)
	for i in range(count):
		var ang: float = float(i) * (TAU / float(count))
		spawn_projectile(from_pos, Vector2.from_angle(ang), 520.0, dmg, GameData.COLOR_ABYSS_PURPLE, true, 5.5, 1, 0.9, false, 0.0, 14.0, false, "void", 0.0, CombatLedger.SOURCE_DASH_NOVA)


func on_player_neural_restart(origin: Vector2) -> void:
	vfx.spawn_ring(origin, 8.0, 220.0, GameData.COLOR_CYBER_CYAN, 0.4, 5.0)
	vfx.spawn_text(origin + Vector2(0, -52), "◆ 神经重启!", GameData.COLOR_GOLD, true)
	banner_requested.emit("紧急备用义心触发 · 恢复 40% 生命 · 1.4s 无敌", GameData.COLOR_GOLD)
	coach_hint_requested.emit("备用义心已消耗，本局不会再次触发")
	if telemetry != null:
		telemetry.record("revive_triggered", {
			"wave": director.wave_number,
			"hp": player.hp,
			"max_hp": player.max_hp,
			"elapsed": elapsed,
		})
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.pos2d.distance_to(origin) <= 220.0:
			enemy.take_damage(0.0, (enemy.pos2d - origin).normalized(), 560.0, 30.0, 0.5, true)

func perform_dash_thrust(origin: Vector2, dir: Vector2, damage: float, is_crit: bool, stagger_damage: float) -> void:
	var end: Vector2 = stage.get_safe_landing_pos(origin, origin + dir * 120.0, player.radius)
	vfx.spawn_beam(origin, end, GameData.COLOR_CYBER_CYAN, 26.0, 0.18)
	var hits: int = 0
	for i in range(_enemies.size() - 1, -1, -1):
		var enemy: EnemyActor = _enemies[i]
		if not is_instance_valid(enemy) or enemy.is_launched_bomb:
			continue
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(enemy.pos2d, origin, end)
		if enemy.pos2d.distance_to(closest) <= enemy.radius + 22.0:
			hits += 1
			_apply_damage_to_enemy(enemy, damage, dir, is_crit, GameData.COLOR_CYBER_CYAN, stagger_damage, 540.0, 0.36, true, false, CombatLedger.SOURCE_DASH_THRUST)
	player.pos2d = end
	player.position = Arena3DStage.to_world(end)
	if hits > 0:
		player.add_sidearm_ammo(minf(hits * (5.0 + player.melee_ammo_bonus), 12.0 + player.melee_ammo_bonus * 2.0))
		player.on_melee_hit(self)
		player.add_overdrive(6.0)
		add_style_points("dash_thrust", 16.0)



func _emit_relic_water_ring(origin: Vector2) -> void:
	vfx.spawn_ring(origin, 8.0, 170.0, GameData.COLOR_CYBER_CYAN, 0.30, 4.0)
	for e in _enemies:
		if is_instance_valid(e) and e.pos2d.distance_to(origin) <= 170.0 + e.radius:
			e.take_damage(0.0, (e.pos2d - origin).normalized(), 220.0, 22.0)

func _apply_projectile_special(pr: Projectile, origin: Vector2, exclude_id: int, source: String = CombatLedger.SOURCE_OTHER) -> void:
	if pr.explosion_radius > 0.0:
		vfx.spawn_explosion(origin, pr.explosion_radius, pr.color, false, 5)
		for e in _enemies.duplicate():
			if is_instance_valid(e) and e.get_instance_id() != exclude_id and e.pos2d.distance_to(origin) <= pr.explosion_radius + e.radius:
				_apply_damage_to_enemy(e, pr.damage * 0.55, (e.pos2d - origin).normalized(), false, pr.color, pr.stagger_damage * 0.65, -1.0, 0.0, false, false, source)
	if pr.arc_bounce > 0:
		var count: int = 0
		for e in _enemies.duplicate():
			if is_instance_valid(e) and e.get_instance_id() != exclude_id and e.pos2d.distance_to(origin) <= 180.0:
				vfx.spawn_arc_lightning(origin, e.pos2d, pr.color, 5, 12.0, 0.18)
				_apply_damage_to_enemy(e, pr.damage * 0.6, (e.pos2d - origin).normalized(), false, pr.color, 12.0, -1.0, 0.0, false, false, source)
				count += 1
				if count >= pr.arc_bounce:
					break
