extends Node

## 第一章首领三幕回归：阈值、单向推进、能力开关与井潮节奏。
## 幕表是唯一调参入口，本套件同时守住「旧二阶段钩子不得复活已退役的弱点」。

const SAVE := "user://boss_acts_isolated.cfg"
const SuiteTelemetry = preload("res://tests/suite_telemetry.gd")

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor


func _ready() -> void:
	SuiteTelemetry.isolate()
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: " + label)


func _count_banners(list: Array[String], needle: String) -> int:
	var n: int = 0
	for text in list:
		if text.contains(needle):
			n += 1
	return n


func _test_core_finish(boss: CthulhuBoss) -> void:
	const OVERKILL := 100000.0
	const FAR_POSITION := Vector2(850.0, 0.0)
	const STEP := 0.02
	const EARLY_HP := 0.06
	boss.acts.set_act(3)
	boss.phase_invuln_timer = 0.0
	boss.pos2d = FAR_POSITION
	boss.hp = boss.max_hp * EARLY_HP
	boss.reset_stagger()
	boss.lock_execution(CthulhuBoss.FINISH_WINDOW)
	check(not boss.can_lethal_execute(), "final act cannot be skipped at six percent")
	arena._apply_damage_to_enemy(boss, OVERKILL, Vector2.RIGHT, false, Color.WHITE)
	check(boss.hp > 0.0 and boss.is_stunned() and boss.is_executable(), "burst crossing the last five percent opens a finisher despite prior lock")
	boss.bleed_timer = 1.0
	boss.bleed_dps = OVERKILL
	boss.step_enemy(STEP, player.pos2d, 0.0, arena)
	check(boss.can_lethal_execute() and boss.hp > 0.0, "bleed cannot steal the finishing strike")
	player.reset_for_run()
	player.pos2d = Vector2.ZERO
	var add := arena._spawn_enemy("cyber_husk", Vector2.RIGHT * 100.0, 1.0)
	add.force_stagger()
	var executions_before := arena.combat_ledger.boss_executions
	player.queue_action_press(PlayerActor.PRESS_EXECUTE)
	player.step_player(STEP, arena)
	check(boss.hp == 0.0 and arena.director.state == RunDirector.StageState.VICTORY, "U selects exposed boss over closer adds and wins")
	check(arena.combat_ledger.boss_executions == executions_before + 1, "boss finishing strike is credited once")

	game._start_run()
	arena.set_process(false)
	arena.force_spawn_boss()
	var missed := arena._boss_ref as CthulhuBoss
	missed.acts.set_act(3)
	missed.hp = missed.max_hp * EARLY_HP
	arena._apply_damage_to_enemy(missed, missed.max_hp * 0.02, Vector2.RIGHT, false, Color.WHITE)
	check(missed.can_lethal_execute(), "nonlethal crossing opens the same window")
	missed.step_enemy(CthulhuBoss.FINISH_WINDOW + STEP, player.pos2d, 0.0, arena)
	missed.apply_stun()
	check(not missed.can_lethal_execute(), "subsequent stun cannot reopen the window")
	arena._apply_damage_to_enemy(missed, OVERKILL, Vector2.RIGHT, false, Color.WHITE)
	check(arena.director.state == RunDirector.StageState.VICTORY, "missing the prompt leaves normal victory available")


func _run() -> void:
	SaveManager.profile_path = SAVE
	SaveManager.combat_tutorial_completed = true
	SaveManager.stage_cleared.clear()
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game.set_process(false)
	arena.set_process(false)
	game._start_run()
	arena.set_process(false)

	# 1. 幕表：阈值边界与能力开关
	check(Ch1BossActs.index_for_ratio(1.0) == 0, "full hp sits in act 1")
	check(Ch1BossActs.index_for_ratio(0.71) == 0, "71% still act 1")
	check(Ch1BossActs.index_for_ratio(0.70) == 1, "70% enters act 2")
	check(Ch1BossActs.index_for_ratio(0.36) == 1, "36% still act 2")
	check(Ch1BossActs.index_for_ratio(0.35) == 2, "35% enters act 3")
	check(not bool(Ch1BossActs.def_at(0)["laser_enabled"]), "act 1 locks the laser")
	check(bool(Ch1BossActs.def_at(1)["laser_enabled"]), "act 2 unlocks the laser")
	check(bool(Ch1BossActs.def_at(1)["eye_enabled"]) and not bool(Ch1BossActs.def_at(2)["eye_enabled"]), "eye lives only in act 2")
	check(Ch1BossActs.tide_interval_for_ratio(0.30) < Ch1BossActs.tide_interval_for_ratio(1.0), "act 3 tightens the tide")
	var act2_def: Dictionary = Ch1BossActs.def_at(1)
	var act1_def: Dictionary = Ch1BossActs.def_at(0)
	var act3_def: Dictionary = Ch1BossActs.def_at(2)
	check(float(act2_def["recovery_cd"]) > float(act1_def["recovery_cd"]), "act 2 recovery window is longer than act 1")
	check(float(act2_def["tide_interval"]) > 8.5 and float(act2_def["tide_interval"]) < float(act1_def["tide_interval"]), "act 2 tide is less dense than before but still tighter than act 1")
	check(float(act2_def["tentacle_cd"]) > 3.4 and float(act2_def["laser_cd"]) > 10.5, "act 2 tentacle and laser cooldowns are relaxed")
	check(float(act2_def["blink_cd"]) >= 4.0 and float(act2_def["laser_initial_delay"]) >= 4.5, "act 2 blink and first laser are delayed")
	check(float(act3_def["recovery_cd"]) < float(act2_def["recovery_cd"]) and float(act3_def["tide_interval"]) < float(act2_def["tide_interval"]), "act 3 remains the densest act")
	check(Ch1BossActs.accent_for(0) != Ch1BossActs.accent_for(1) and Ch1BossActs.accent_for(1) != Ch1BossActs.accent_for(2), "three acts read with three distinct accent colors")
	check(
		float(Ch1BossActs.def_at(0)["shift_shake"]) < float(Ch1BossActs.def_at(1)["shift_shake"])
			and float(Ch1BossActs.def_at(1)["shift_shake"]) < float(Ch1BossActs.def_at(2)["shift_shake"]),
		"act shifts escalate screen shake"
	)

	# 2. 状态机：单向、每幕只进入一次
	var machine := BossActMachine.new()
	check(machine.act_number() == 1, "machine starts at act 1")
	check(not machine.step(1.0), "act 1 boundary does not re-fire")
	check(machine.step(0.69) and machine.act_number() == 2, "act 2 fires once at the crossing")
	check(not machine.step(0.55), "act 2 does not re-fire")
	check(machine.step(0.20) and machine.act_number() == 3, "act 3 fires once")
	check(not machine.step(0.05) and machine.act_number() == 3, "act 3 stays latched")

	# 3. 首领：视觉二阶段与幕同阈值，信号不重复
	arena.director.state = RunDirector.StageState.BOSS_FIGHT
	arena._boss_triggered = false
	arena.force_spawn_boss()
	var boss: CthulhuBoss = arena._boss_ref as CthulhuBoss
	check(boss != null, "chapter boss subclass spawned")
	var seen: Array[int] = []
	boss.boss_act_changed.connect(func(act: int, _def: Dictionary) -> void: seen.append(act))
	var banners: Array[String] = []
	arena.banner_requested.connect(func(text: String, _color: Color) -> void: banners.append(text))
	check(is_equal_approx(boss.boss_phase_two_ratio, Ch1BossActs.PHASE_TWO_RATIO), "phase two shares the act threshold")
	arena._apply_damage_to_enemy(boss, boss.max_hp * 0.31, Vector2.RIGHT, false, Color.WHITE, 0)
	check(boss.acts.act_number() == 2 and seen.has(2), "70% crossing enters act 2 and broadcasts on the damaging hit")
	check(boss._boss_phase == 2, "visual phase two fires with act 2")
	check(boss.is_damage_immune() and boss.phase_invuln_timer > 2.0, "act transition opens a multi-second invulnerability window")
	var hp_after_cross: float = boss.hp
	arena._apply_damage_to_enemy(boss, boss.max_hp * 0.50, Vector2.RIGHT, false, Color.WHITE, 0)
	check(is_equal_approx(boss.hp, hp_after_cross) and boss.acts.act_number() == 2, "phase-shift invulnerability blocks burst from skipping act 2")
	var eye_plugin: Ch1CthulhuMechanics = arena.mechanics.find_plugin("ch1_cthulhu") as Ch1CthulhuMechanics
	check(eye_plugin != null and eye_plugin.eye_active, "act 2 transition opens the slumbering eye")
	var eye_hp_before: float = eye_plugin.eye_hp if eye_plugin != null else 0.0
	if eye_plugin != null:
		eye_plugin.damage_slumbering_eye(100.0, arena)
	check(eye_plugin != null and is_equal_approx(eye_plugin.eye_hp, eye_hp_before), "phase-shift invulnerability freezes eye damage")
	check(_count_banners(banners, "第二幕") == 1 and _count_banners(banners, "拉莱耶凝视") == 0, "act 2 shift shows one act banner and no eye banner stacked on it")
	check(eye_plugin != null and eye_plugin.eye_open_progress(boss) < 0.05, "eye starts shut and rises through the act-shift beat")
	check(
		boss._boss_light != null and boss._boss_light.light_energy > 3.2 and boss._boss_light.light_energy < 5.4,
		"act 2 recolors the boss core into the gaze palette"
	)
	# 无敌窗口不吞资源：神经标记不白扣，弹体/轨道炮命中按份额返还弹药
	boss.pos2d = Vector2.ZERO
	boss.position = Arena3DStage.to_world(boss.pos2d, 0.0)
	player.pos2d = Vector2(0.0, 120.0)
	player.position = Arena3DStage.to_world(player.pos2d, 0.0)
	player.force_update_transform()
	player.sidearm_ammo = 40.0
	player.neural_mark_charges = 1
	player.weapon_mount.cancel_pending_melee()
	player.weapon_mount.melee_cooldown = 0.0
	var slash_to_immune: bool = player.weapon_mount.trigger_katana_combo(3, false, false, Vector2.UP, player, arena)
	check(slash_to_immune and player.neural_mark_charges == 1, "heavy slash aimed only at invulnerable boss keeps the neural mark")
	player.weapon_mount.cancel_pending_melee()
	player.weapon_mount.sidearm_cooldown = 0.0
	var ammo_before_shot: float = player.sidearm_ammo
	var shot_ok: bool = player.weapon_mount.trigger_sidearm_fire(Vector2.UP, player, arena)
	check(shot_ok and player.neural_mark_charges == 1, "sidearm fire at invulnerable-only target keeps the neural mark")
	arena._hitstop_timer = 0.0
	for _f in range(10):
		arena._process(1.0 / 60.0)
	check(is_equal_approx(player.sidearm_ammo, ammo_before_shot), "player projectiles hitting invulnerable boss refund their ammo share")
	player.sidearm_ammo = 10.0
	player.pos2d = Vector2(0.0, 120.0)
	player.position = Arena3DStage.to_world(player.pos2d, 0.0)
	arena.fire_rail_laser(player.pos2d, Vector2.UP, 800.0, 30.0, 100.0, false, 40.0, 1.4, 40.0)
	check(is_equal_approx(player.sidearm_ammo, 50.0), "rail laser hitting invulnerable boss refunds its ammo cost")
	player.neural_mark_charges = 0
	var hp_immune: float = boss.hp
	check(not boss.take_damage(1000.0, Vector2.RIGHT, 0.0, 50.0) and is_equal_approx(boss.hp, hp_immune), "phase-shift invulnerability rejects damage and stagger")
	check(not boss.is_executable(), "phase-shift invulnerability blocks execution")
	boss.hp = boss.max_hp * 0.34
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.acts.act_number() == 3 and seen.has(3), "34% crossing enters act 3 and broadcasts")
	check(boss._boss_light != null and boss._boss_light.light_energy > 5.4, "act 3 burns the boss core hotter than phase two")
	check(_count_banners(banners, "第三幕") == 1, "act 3 shift shows exactly one act banner")
	check(seen.size() == 2, "each act broadcasts exactly once")
	check(boss.is_damage_immune() and boss.phase_invuln_timer > 2.0, "act 3 transition refreshes invulnerability window")
	boss.step_enemy(Ch1BossActs.PHASE_SHIFT_INVULN_SEC + 0.1, player.pos2d, 0.0, arena)
	check(not boss.is_damage_immune(), "invulnerability expires after the phase-shift beat")

	# 4. 章节机制：眼睛只在第二幕，第三幕永久退役
	var m: Ch1CthulhuMechanics = arena.mechanics.find_plugin("ch1_cthulhu") as Ch1CthulhuMechanics
	check(m != null, "chapter mechanics installed")
	m.reset()
	m.on_boss_act_changed(1, Ch1BossActs.def_at(0), boss, arena)
	check(not m.eye_active and not m._eye_retired, "act 1 never opens the eye")
	m.on_boss_act_changed(2, Ch1BossActs.def_at(1), boss, arena)
	check(m.eye_active, "act 2 opens the eye")
	m.on_boss_act_changed(3, Ch1BossActs.def_at(2), boss, arena)
	check(not m.eye_active and m._eye_retired, "act 3 retires the eye")
	m.on_boss_phase_changed(2, boss, arena)
	check(not m.eye_active, "legacy phase hook cannot revive a retired eye")
	check(m.tide_cooldown <= 4.2, "act 3 pulls the next tide inside 4.2s")

	# 5. Boss 重做回归：缩小体型 + 近身零360°圆形弹幕 + 扇形绕背安全 + 三幕连斩与弹反打断
	check(boss.radius <= 44.0, "boss collision footprint scaled down")
	arena._projectiles.clear()
	boss.hp = boss.max_hp
	boss.phase_invuln_timer = 0.0
	boss.pos2d = Vector2.ZERO
	boss.acts.set_act(1)
	boss.reset_laser_state()
	boss.staggered_timer = 0.0
	boss._recovery_timer = 0.0
	boss._action_cd = 0.0
	boss.tentacle_cooldown = 0.0
	player.pos2d = Vector2(150.0, 0.0)
	player.hp = player.max_hp
	player.invuln_timer = 0.0
	for _i in range(45):
		boss.step_enemy(0.05, player.pos2d, 0.0, arena)
	check(arena._projectiles.is_empty(), "close-range boss duel never emits 360-degree circular bullet rings")

	# 首领主动走位：中远距离按真实速度逼近，不再原地当木桩
	boss.pos2d = Vector2.ZERO
	boss.phase_invuln_timer = 0.0
	boss._action_cd = 5.0
	boss._recovery_timer = 0.0
	boss.telegraph_timer = 0.0
	player.pos2d = Vector2(520.0, 0.0)
	boss.step_enemy(0.25, player.pos2d, 0.0, arena)
	check(boss.pos2d.x > 20.0, "boss closes distance with real reposition speed")
	player.pos2d = Vector2(150.0, 0.0)

	# 虚空重砸背后完全安全 + 砸后给硬直收招窗
	boss.pos2d = Vector2.ZERO
	boss.telegraph_timer = 0.01
	boss.telegraph_duration = boss.SLAM_TELEGRAPH
	boss.telegraph_kind = "boss_void_slam"
	boss.lunge_dir = Vector2.RIGHT
	player.pos2d = Vector2(-140.0, 0.0)
	var hp_behind: float = player.hp
	var slam_ghosts_before: int = arena.vfx._afterimages.size()
	boss.step_enemy(0.05, player.pos2d, 0.0, arena)
	check(is_equal_approx(player.hp, hp_behind), "standing behind boss avoids forward crimson void slam")
	check(arena.vfx._afterimages.size() >= slam_ghosts_before + 4, "void slam leap leaves afterimages")
	check(boss._recovery_timer >= 0.85, "void slam leaves clear melee recovery window")

	# 三幕金->金->红三连斩队列 + 完美弹反打断后续连段
	boss.acts.set_act(3)
	boss._recovery_timer = 0.0
	boss._action_cd = 0.0
	boss.tentacle_cooldown = 0.0
	boss._last_move_id = ""
	boss.step_enemy(0.02, Vector2(160.0, 0.0), 0.0, arena)
	check(boss.telegraph_kind == "boss_tentacle_sweep" and boss._combo_queue.size() == 2, "act 3 queues gold->gold->red 3-hit combo")
	boss.on_player_parried()
	check(boss._combo_queue.is_empty() and boss._recovery_timer >= 1.0, "perfect parry cancels remaining boss combo and opens punish window")

	# 中远距离发射可弹反金色定向回响弹（非 360° 弹幕）
	arena._projectiles.clear()
	boss.acts.set_act(1)
	boss.telegraph_timer = 0.0
	boss._recovery_timer = 0.0
	boss._action_cd = 0.0
	boss._last_move_id = ""
	player.pos2d = Vector2(360.0, 0.0)
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.telegraph_kind == "boss_echo_volleys", "mid/long range chooses aimed gold echo volleys")
	for _j in range(30):
		boss.step_enemy(0.05, player.pos2d, 0.0, arena)
	check(arena._projectiles.size() >= 3 and arena._projectiles.size() <= 4, "echo volleys fire 3-4 aimed parryable orbs instead of 12/18-bullet circle")
	if not arena._projectiles.is_empty():
		check(arena._projectiles[0].parryable, "echo orb is parryable")

	# 攻击驱动的位移：触手前摇追踪 + 挥砍垫步
	boss.hp = boss.max_hp
	boss.acts.set_act(1)
	boss.phase_invuln_timer = 0.0
	boss.pos2d = Vector2.ZERO
	boss.telegraph_timer = 0.0
	boss._recovery_timer = 0.0
	boss._action_cd = 0.0
	boss._last_move_id = "slam"
	boss.tentacle_cooldown = 0.0
	boss._combo_queue.clear()
	boss._echo_shots_left = 0
	boss.lunge_timer = 0.0
	player.pos2d = Vector2(150.0, 0.0)
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.telegraph_kind == "boss_tentacle_sweep", "act 1 close range opens tentacle sweep")
	var pre_track_x: float = boss.pos2d.x
	boss.step_enemy(0.20, player.pos2d, 0.0, arena)
	check(boss.pos2d.x > pre_track_x + 2.0, "tentacle wind-up tracks toward player")
	var pre_step_x: float = boss.pos2d.x
	var tentacle_ghosts_before: int = arena.vfx._afterimages.size()
	boss.step_enemy(0.60, player.pos2d, 0.0, arena)
	check(boss.pos2d.x > pre_step_x + 20.0, "tentacle release steps forward")
	check(arena.vfx._afterimages.size() >= tentacle_ghosts_before + 4, "tentacle step leaves afterimages")

	# 定向裂隙：74px 侧滑摊进 0.48s 前摇连续完成，出招当帧不再瞬移
	boss.hp = boss.max_hp
	boss.acts.set_act(1)
	boss.phase_invuln_timer = 0.0
	boss.pos2d = Vector2.ZERO
	boss.position = Arena3DStage.to_world(boss.pos2d, 0.0)
	boss.telegraph_timer = 0.0
	boss._recovery_timer = 0.0
	boss._action_cd = 0.0
	boss.lunge_timer = 0.0
	boss._combo_queue.clear()
	boss._echo_shots_left = 0
	player.pos2d = Vector2(150.0, 0.0)
	boss._begin_corridor_rift(Vector2.RIGHT, arena)
	var corridor_start: Vector2 = boss.pos2d
	var max_frame_shift: float = 0.0
	for _c in range(8):
		var frame_before: Vector2 = boss.pos2d
		boss.step_enemy(0.05, player.pos2d, 0.0, arena)
		max_frame_shift = maxf(max_frame_shift, frame_before.distance_to(boss.pos2d))
	check(boss.pos2d.distance_to(corridor_start) > 50.0, "corridor wind-up slides sideways over the telegraph")
	check(max_frame_shift < 20.0, "corridor wind-up slide stays continuous")
	var pre_release: Vector2 = boss.pos2d
	boss.step_enemy(0.10, player.pos2d, 0.0, arena)
	check(boss.pos2d.distance_to(pre_release) < 20.0, "corridor release no longer snaps sideways")

	# 第二幕专属相位折跃：闪现到玩家侧翼并接短前摇横扫
	boss.hp = boss.max_hp
	boss.acts.set_act(2)
	boss.phase_invuln_timer = 0.0
	boss.pos2d = Vector2.ZERO
	boss.telegraph_timer = 0.0
	boss._recovery_timer = 0.0
	boss._action_cd = 0.0
	boss._last_move_id = ""
	boss._combo_queue.clear()
	boss._echo_shots_left = 0
	boss.lunge_timer = 0.0
	boss.tentacle_cooldown = 0.0
	player.pos2d = Vector2(200.0, 0.0)
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.telegraph_kind == "boss_phase_blink", "act 2 close range opens phase blink")
	var blink_ghosts_before: int = arena.vfx._afterimages.size()
	boss.step_enemy(boss.BLINK_TELEGRAPH + 0.05, player.pos2d, 0.0, arena)
	check(boss.pos2d.distance_to(player.pos2d) > 100.0, "phase blink relocates boss to a flank")
	check(arena.vfx._afterimages.size() >= blink_ghosts_before + 4, "phase blink leaves a dash-like afterimage trail")
	check(boss._combo_queue.size() == 1 and boss._combo_queue[0] == "blink_sweep", "phase blink queues follow-up sweep")
	check(boss._blink_cd > 4.0, "act 2 phase blink starts its own cooldown")
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.telegraph_kind == "boss_tentacle_sweep" and boss.telegraph_duration <= 0.45, "blink follow-up is a short wind-up sweep")

	# 第三幕专属深渊冲锋：远距离直接突进贴身
	boss.hp = boss.max_hp
	boss.acts.set_act(3)
	boss.phase_invuln_timer = 0.0
	boss.pos2d = Vector2.ZERO
	boss.telegraph_timer = 0.0
	boss._recovery_timer = 0.0
	boss._action_cd = 0.0
	boss._last_move_id = ""
	boss._combo_queue.clear()
	boss._echo_shots_left = 0
	boss.lunge_timer = 0.0
	player.pos2d = Vector2(420.0, 0.0)
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.telegraph_kind == "boss_abyss_charge", "act 3 range opens abyss charge instead of echo volleys")
	boss.step_enemy(boss.CHARGE_TELEGRAPH + 0.02, player.pos2d, 0.0, arena)
	check(boss.lunge_timer > 0.0 and not boss.lunge_parryable, "abyss charge lunges as unblockable")
	var charge_x0: float = boss.pos2d.x
	boss.step_enemy(0.20, player.pos2d, 0.0, arena)
	check(boss.pos2d.x > charge_x0 + 80.0, "abyss charge covers real ground")

	# 6. 三幕演出与沉眠之眼的反馈：睁眼、凝视、闭合、再睁、破眼各有一套独立信息
	m.reset()
	boss.hp = boss.max_hp * 0.55
	boss.acts.set_act(2)
	boss.phase_invuln_timer = Ch1BossActs.PHASE_SHIFT_INVULN_SEC
	boss.staggered_timer = 0.0
	boss.stagger = 0.0
	boss.pos2d = Vector2.ZERO
	player.reset_for_run()
	player.pos2d = Vector2(220.0, 0.0)
	player.position = Arena3DStage.to_world(player.pos2d, 0.0)
	player.aim_dir = Vector2.LEFT
	player.move_intent = Vector2.ZERO
	var banners_at_open: int = banners.size()
	m.on_boss_act_changed(2, Ch1BossActs.def_at(1), boss, arena)
	check(m.eye_active and m.eye_open_progress(boss) < 0.05, "act 2 wakes the eye from a shut lid")
	check(banners.size() == banners_at_open + 1, "the eye wake does not overwrite the act banner")
	var san_at_open: float = player.san
	m.step(0.2, arena)
	check(is_equal_approx(player.san, san_at_open), "waking eye never erodes while the boss is invulnerable")
	boss.phase_invuln_timer = 0.0
	check(is_equal_approx(m.eye_open_progress(boss), 1.0), "eye is fully open once the shift beat ends")
	for _g in range(8):
		m.step(0.05, arena)
	var gaze_lost: float = san_at_open - player.san
	check(absf(gaze_lost - Ch1CthulhuMechanics.EYE_SAN_DRAIN_PER_SEC * 0.4) < 0.05, "gaze erosion keeps the 7 SAN/s rate")
	check(m._eye_gaze_locked, "gaze lock cue arms on the erosion rising edge")
	player.move_intent = Vector2.RIGHT
	var san_retreat: float = player.san
	for _r in range(10):
		m.step(0.05, arena)
	check(player.san == san_retreat and not m._eye_gaze_locked, "backing away clears the gaze lock")
	player.move_intent = Vector2.ZERO
	m.eye_timer = 1.0
	m.step(0.05, arena)
	check(m._eye_closing_warned, "imminent closure warns before the lid shuts")
	m.eye_timer = 0.02
	m.step(0.05, arena)
	check(not m.eye_active and m.eye_reopen_timer > 0.0, "eye closes on schedule")
	m.eye_reopen_timer = 0.5
	m.step(0.05, arena)
	check(m._eye_reopen_warned, "reopen is telegraphed before the eye returns")
	m.eye_reopen_timer = 0.01
	m.step(0.05, arena)
	check(m.eye_active and is_equal_approx(m.eye_hp, m.eye_max_hp), "eye reopens at full HP")
	arena._hitstop_timer = 0.0
	boss.phase_invuln_timer = 0.0
	boss.staggered_timer = 0.0
	m.eye_hp = 1.0
	var hp_before_break: float = boss.hp
	var banners_before_break: int = banners.size()
	check(m.damage_slumbering_eye(50.0, arena), "damage breaks the eye")
	check(is_equal_approx(hp_before_break - boss.hp, boss.max_hp * 0.10), "break still pays exactly 10% of max HP")
	check(boss.staggered_timer >= 4.5, "break still opens the 4.5s stagger window")
	check(arena._hitstop_timer > 0.0, "break lands a hitstop payoff")
	check(banners.size() == banners_before_break + 1 and banners[-1].contains("沉眠之眼击破"), "break announces its reward exactly once")
	# 第三幕永久熄灭与 12s 自然闭合是两套收尾
	m.reset()
	boss.acts.set_act(2)
	boss.phase_invuln_timer = 0.0
	m.on_boss_act_changed(2, Ch1BossActs.def_at(1), boss, arena)
	var banners_before_retire: int = banners.size()
	m.on_boss_act_changed(3, Ch1BossActs.def_at(2), boss, arena)
	check(not m.eye_active and m._eye_retired, "act 3 retires the eye")
	check(banners.size() == banners_before_retire + 1 and banners[-1].contains("第三幕"), "act 3 banner survives the permanent extinguish cue")

	# 7. 光敏降级：同一幕演出在「降低强冲击帧」下必须只发更弱的冲击帧
	var impact_strengths: Array[float] = []
	arena.impact_frame_requested.connect(func(req: ImpactFrameRequest) -> void: impact_strengths.append(req.strength))
	SaveManager.reduce_flash = false
	arena._on_boss_act_changed(3, Ch1BossActs.def_at(2))
	SaveManager.reduce_flash = true
	arena._on_boss_act_changed(3, Ch1BossActs.def_at(2))
	SaveManager.reduce_flash = false
	check(
		impact_strengths.size() == 2 and impact_strengths[1] < impact_strengths[0],
		"reduced flash softens the act-shift impact frame"
	)

	_test_core_finish(boss)
	game.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + ".tmp"))
	print("CH1 BOSS ACTS: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
