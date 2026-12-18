extends Node

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor
const SuiteTelemetry = preload("res://tests/suite_telemetry.gd")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: " + label)

func fresh() -> void:
	Input.action_release("attack")
	Input.action_release("guard")
	arena._clear_entities()
	player.reset_for_run()
	player.invuln_timer = 0.0
	arena._hitstop_timer = 0.0
	arena._slowmo_timer = 0.0

func target() -> EnemyActor:
	var enemy: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(65, 0), 1.0)
	enemy.max_hp = 3000.0
	enemy.hp = 3000.0
	return enemy

func _test_perfect_dodge() -> void:
	fresh()
	var hp_before := player.hp
	player.try_phase_dash(Vector2.RIGHT, arena)
	player.take_damage(18.0, arena, false)
	player.take_damage(12.0, arena)
	check(player.hp == hp_before and player.wave_charges == 1, "overlapping hits only reward one perfect dodge per dash")
	check(arena._slowmo_timer > 0.0, "perfect dodge opens a slow-motion counter window")
	player.step_player(PlayerActor.PHASE_DASH_DURATION, arena)
	var enemy := target()
	enemy.pos2d = player.pos2d + Vector2.RIGHT * (110.0 + enemy.radius)
	player.weapon_mount.trigger_katana_combo(1, false, false, Vector2.RIGHT, player, arena)
	player.weapon_mount.step_pending_melee(0.10)
	check(enemy.max_hp - enemy.hp > 22.0 and not player.consume_pursuit(), "next strike reaches beyond normal range with bonus damage exactly once")
	fresh()
	player.try_phase_dash(Vector2.UP, arena)
	player.step_player(PlayerActor.PERFECT_DODGE_WINDOW + 0.02, arena)
	player.take_damage(12.0, arena, false)
	check(player.hp == hp_before and player.wave_charges == 0 and not player.consume_pursuit(), "late dash remains safe without precision rewards")
	fresh()
	player._exec_anim_timer = 0.1
	player.take_damage(12.0, arena)
	check(not player.consume_pursuit() and player.wave_charges == 0, "execution invulnerability cannot earn pursuit")
	fresh()
	player.try_phase_dash(Vector2.RIGHT, arena)
	player.take_damage(12.0, arena)
	player.step_player(PlayerActor.PURSUIT_DURATION + 0.01, arena)
	check(not player.consume_pursuit(), "unused pursuit expires")


func _test_impact_priority() -> void:
	fresh()
	var frames: Array[ImpactFrameRequest] = []
	var capture := func(request: ImpactFrameRequest) -> void: frames.append(request)
	arena.impact_frame_requested.connect(capture)
	var enemy := target()
	arena.perform_melee_slash(player.pos2d, Vector2.RIGHT, 96.0, PI, 1.0, 20.0, true, Color.WHITE, Color.WHITE, false)
	check(enemy.hp < enemy.max_hp and frames.is_empty(), "ordinary melee crit is visible without a full-screen impact")
	arena._cam_kick = Vector2.ZERO
	arena._zoom_punch = 0.0
	arena.perform_melee_slash(player.pos2d, Vector2.RIGHT, 110.0, PI, 1.0, 30.0, false, Color.WHITE, Color.WHITE, false, 10.0, false, "heavy")
	var kick := arena._cam_kick
	var zoom := arena._zoom_punch
	arena.add_cam_kick(Vector2.LEFT)
	arena.add_zoom_punch(0.01)
	check(kick.x > 1.0 and zoom > 0.01 and kick == arena._cam_kick and zoom == arena._zoom_punch, "weaker impacts cannot displace a confirmed third strike")
	for chain in range(1, 4):
		fresh()
		enemy = target()
		enemy.hp = 1.0
		arena.resolve_flash_execution(Vector2.ZERO, enemy.pos2d, enemy.pos2d + Vector2.RIGHT, enemy, chain)
		check(frames.size() == (1 if chain == 3 else 0), "comic frame reserved for chain finish %d" % chain)
	arena.impact_frame_requested.disconnect(capture)


func _test_basic_chain() -> void:
	fresh()
	const FOLLOW_DISTANCE := 320.0
	const INPUT_FRAME := 0.016
	const RECOVERY := 0.14
	const OUTSIDE_WINDOW := 0.9
	var start := arena.executions
	for index in range(PlayerActor.EXEC_CHAIN_LIMIT):
		var distance := 100.0 if index == 0 else FOLLOW_DISTANCE
		var target := arena._spawn_enemy("cyber_husk", player.pos2d + Vector2.RIGHT * distance, 1.0)
		player.queue_action_press(PlayerActor.PRESS_EXECUTE)
		player.step_player(INPUT_FRAME, arena)
		target.force_stagger()
		player.step_player(RECOVERY, arena)
		check(target.is_stunned(), "buffered U lands on a newly staggered target")
	var fourth := arena._spawn_enemy("cyber_husk", player.pos2d + Vector2.RIGHT * 100.0, 1.0)
	fourth.force_stagger()
	player.queue_action_press(PlayerActor.PRESS_EXECUTE)
	player.step_player(RECOVERY, arena)
	check(arena.executions == start + 3 and not fourth.is_stunned(), "base chain stops after three strikes")
	player.step_player(OUTSIDE_WINDOW, arena)
	check(player.get_execution_range() == 0.0, "expired chain still observes normal cooldown")
	player.step_player(RECOVERY, arena)
	check(player.get_execution_range() == PlayerActor.EXEC_RANGE_BASE and not fourth.is_stunned(), "old press cannot leak into next chain")


func _ready() -> void:
	SuiteTelemetry.isolate()
	call_deferred("run_suite")

func run_suite() -> void:
	SaveManager.profile_path = "user://combat_feel_isolated.cfg"
	SaveManager.combat_tutorial_completed = true
	SaveManager.equipped_melee = "cyber_katana"
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game._start_run()
	game.set_process(false)
	arena.set_process(false)
	_test_perfect_dodge()
	_test_impact_priority()
	fresh()
	var enemy: EnemyActor = target()
	var hp_before: float = enemy.hp
	check(player.weapon_mount.trigger_katana_combo(1, false, false, Vector2.RIGHT, player, arena), "tap starts swing")
	check(enemy.hp == hp_before, "no instant damage before blade travel")
	player.weapon_mount.step_pending_melee(0.02)
	check(enemy.hp == hp_before, "startup has not hit early")
	player.weapon_mount.step_pending_melee(0.03)
	check(enemy.hp < hp_before, "blade contact applies damage")
	var after_hit: float = enemy.hp
	player.weapon_mount.step_pending_melee(0.2)
	check(enemy.hp == after_hit, "one swing damages only once")
	check(not player.weapon_mount.trigger_katana_combo(1, true, false, Vector2.RIGHT, player, arena), "charge slash cannot be activated")

	fresh()
	enemy = target()
	hp_before = enemy.hp
	player.weapon_mount.trigger_katana_combo(1, false, false, Vector2.RIGHT, player, arena)
	player._attack_buffer_timer = 0.18
	check(player.try_phase_dash(Vector2.UP, arena), "dash cancels startup")
	check(player._attack_buffer_timer == 0.0, "dash clears stale next-swing buffer")
	player.weapon_mount.step_pending_melee(0.2)
	check(enemy.hp == hp_before, "cancelled slash deals no delayed damage")

	fresh()
	Input.action_press("attack")
	await get_tree().process_frame
	player.step_player(0.016, arena)
	check(player._melee_swing_counter == 1, "initial J press starts exactly one attack")
	await get_tree().process_frame
	for i in range(80):
		player.step_player(0.016, arena)
	check(player._melee_swing_counter == 1, "holding J for 1.28s does not repeat")
	check(not player._iai_charging, "holding J does not charge")
	Input.action_release("attack")
	await get_tree().process_frame
	player.queue_melee_attack()
	player.step_player(0.016, arena)
	check(player._melee_swing_counter == 2, "new discrete request starts another swing")
	player.weapon_mount.melee_cooldown = 0.10
	player.queue_melee_attack()
	player.step_player(0.016, arena)
	check(player._attack_buffer_timer > 0.0, "early discrete request buffers one next swing")
	await get_tree().process_frame
	for i in range(12):
		player.step_player(0.016, arena)
	check(player._melee_swing_counter == 3 and player._attack_buffer_timer <= 0.0, "buffer executes once when cooldown opens")

	fresh()
	enemy = target()
	player._is_guarding = true
	player.take_damage(10.0, arena, true, enemy, Vector2.LEFT)
	check(player.parry_counter_timer == 0.0, "ordinary block never awards gold riposte")
	check(player.hp < player.max_hp, "ordinary guard chip damage retained")
	fresh()
	enemy = target()
	player._parry_window_timer = 0.18
	player.take_damage(10.0, arena, true, enemy, Vector2.LEFT)
	check(player.parry_counter_timer == 1.0 and player.parry_counter_charges == 1, "precision parry awards exact 1s / one charge")
	check(player._parry_cooldown_timer == 0.28, "successful parry cadence unchanged")
	player._update_riposte_visuals(0.016, arena)
	player._step_animation(0.016)
	check(player._riposte_ring.visible and player.weapon_mount.riposte_ratio == 1.0, "dedicated arc and weapon state visible")
	check(player._sprite.modulate.r > 2.0, "hero gold tint active")
	player.tick_riposte(0.99, arena)
	check(player.parry_counter_timer > 0.0, "gold persists until 1s deadline")
	player.tick_riposte(0.011, arena)
	player._update_riposte_visuals(0.016, arena)
	check(player.parry_counter_timer == 0.0 and player.parry_counter_charges == 0 and not player._riposte_ring.visible, "deadline clears charges and arc")
	check(not player.consume_parry_counter(), "expired gold cannot be consumed")

	fresh()
	player.on_parry_success()
	player.weapon_mount.trigger_katana_combo(1, false, false, Vector2.RIGHT, player, arena)
	check(player.parry_counter_timer == 0.0, "J consumes gold at swing start even on whiff")
	fresh()
	player.on_parry_success()
	player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena)
	check(player.parry_counter_timer == 0.0, "I consumes gold on successful fire")
	check(arena._projectiles.size() > 0 and arena._projectiles[0].color == GameData.COLOR_GOLD, "gold bullets not overwritten by cyan super-shot")
	fresh()
	player.on_parry_success()
	player.sidearm_ammo = 0.0
	check(not player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena) and player.parry_counter_timer == 1.0, "failed empty-ammo shot does not consume gold")
	for upgrade in GameData.UPGRADES:
		if upgrade.id == "cyber_parry_arc":
			for i in range(3):
				player.apply_upgrade(upgrade)
	player.on_parry_success()
	check(player.parry_counter_timer == 1.0 and player.parry_counter_charges == 1, "single gold charge inside the shared 1s deadline")
	player.tick_riposte(0.4, arena)
	player.consume_parry_counter()
	check(player.parry_counter_timer == 0.0 and not player.consume_parry_counter(), "single gold charge consumed ends the window")

	fresh()
	player.on_parry_success()
	arena.active = true
	arena._hitstop_timer = 0.2
	arena._process(0.10)
	check(is_equal_approx(player.parry_counter_timer, 0.9), "hitstop does not extend 1s gameplay deadline")
	fresh()
	player.on_parry_success()
	arena._slowmo_timer = 0.5
	arena._process(0.1)
	check(is_equal_approx(player.parry_counter_timer, 0.9), "slowmo does not extend deadline")
	fresh()
	player._parry_window_timer = 0.001
	player.step_player(0.016, arena)
	check(player._parry_cooldown_timer == 0.95 and is_equal_approx(player._parry_whiff_stun_timer, PlayerActor.PARRY_WHIFF_STUN_DUR), "whiff penalty applies 0.12s recovery and 0.95s parry CD")
	check(player.try_phase_dash(Vector2.RIGHT, arena) and player._parry_whiff_stun_timer == 0.0, "dash cancels parry whiff recovery")

	# 路线1：取消普通接触蹭血改为物理推挤；受击回传攻击源方向。
	fresh()
	arena.active = true
	var hp_pre_touch: float = player.hp
	var touch_mob: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(10.0, 0.0), 1.0)
	touch_mob._melee_cd = 5.0
	var san_pre_touch: float = player.san
	var style_pre_touch: float = arena._style_pts
	arena._process(0.016)
	check(is_equal_approx(player.hp, hp_pre_touch), "pushing through a normal enemy costs no health")
	check(is_equal_approx(player.san, san_pre_touch) and is_equal_approx(arena._style_pts, style_pre_touch), "physical separation preserves SAN and style")
	check(touch_mob.pos2d.distance_to(player.pos2d) > 10.0, "overlapping enemy and player are physically separated")

	# 路线1：金招最后 0.14s 拍点闪白窗口内可提前弹反并打断起手。
	fresh()
	var tele_mob: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(85.0, 0.0), 1.0)
	tele_mob.telegraph_timer = 0.12
	tele_mob.telegraph_duration = 0.56
	tele_mob.telegraph_kind = "parryable"
	tele_mob.telegraph_ranged = false
	player.aim_dir = Vector2.RIGHT
	check(arena.sweep_active_parry(player.pos2d, 46.0) == 1 and tele_mob.telegraph_timer == 0.0, "gold telegraph flash beat accepts active parry")

	# 双段 [U] 机制：<=20% 血量可直接一击斩杀；>20% 血量打空架势触发破防重创 + 真实晕眩 + 重置架势条。
	fresh()
	var exec_mob: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(120.0, 0.0), 1.0)
	exec_mob.hp = exec_mob.max_hp * 0.30
	check(not exec_mob.is_executable(), "30% HP non-staggered enemy is not executable")
	exec_mob.hp = exec_mob.max_hp * 0.20
	check(exec_mob.is_executable() and exec_mob.can_lethal_execute(), "20% HP enemy is lethally executable")
	var exec_mob2: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(140.0, 0.0), 1.0)
	exec_mob2.force_stagger()
	player._perform_flash_execute(exec_mob, arena)
	check(not is_instance_valid(exec_mob) or exec_mob.is_queued_for_deletion(), "<=20% HP target is instantly killed by [U]")
	var execs_after_first: int = arena.executions
	player._perform_flash_execute(exec_mob2, arena)
	check(arena.executions == execs_after_first + 1, "base loadout can follow the first execution with a second")
	_test_basic_chain()

	# 架势条打空但血量 >20%：不秒杀，造成重创伤害 + 真实晕眩（无法移动）+ 重置架势条
	fresh()
	var tough_mob: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(120.0, 0.0), 1.0)
	tough_mob.max_hp = 500.0
	tough_mob.hp = 400.0 # 80% HP (> 20%)
	tough_mob.force_stagger()
	check(tough_mob.is_executable() and not tough_mob.can_lethal_execute(), "staggered >20% HP enemy is triggerable but non-lethal")
	player._perform_flash_execute(tough_mob, arena)
	check(is_instance_valid(tough_mob) and tough_mob.hp > 0.0 and tough_mob.hp < 400.0, "staggered >20% HP [U] deals heavy damage without instant kill")
	check(is_equal_approx(tough_mob.stagger, 0.0) and not tough_mob.is_staggered(), "non-lethal stagger break resets stagger bar to 0")
	check(tough_mob.is_stunned(), "non-lethal stagger break applies real stun")

	var stunned_pos0: Vector2 = tough_mob.pos2d
	tough_mob._knockback = Vector2.ZERO
	tough_mob.step_enemy(0.25, player.pos2d, 0.0, arena)
	check(tough_mob.pos2d.distance_to(stunned_pos0) < 0.5 and tough_mob.is_stunned(), "stunned enemy cannot move or attack during stun duration")

	# 首领处决锁：一次处决后即使重新失衡，也不能在锁定期内被 [U] 连点续杀。
	fresh()
	var boss_mob: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(120.0, 0.0), 1.0)
	boss_mob.is_boss = true
	boss_mob.max_hp = 1000.0
	boss_mob.hp = 1000.0
	boss_mob.force_stagger()
	player._exec_cd_timer = 0.0
	player._perform_flash_execute(boss_mob, arena)
	check(boss_mob.execution_lock_timer > 0.0, "boss execution arms a re-execution lock")
	boss_mob.force_stagger()
	check(not boss_mob.is_executable(), "re-staggered boss is not executable during the lock")
	boss_mob.execution_lock_timer = 0.0
	check(boss_mob.is_executable(), "expired lock restores boss executable state")

	# AI 攻击令牌池限制同时近战前摇数量并强制错峰。
	fresh()
	var tk_a: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(120.0, 0.0), 1.0)
	var tk_b: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(-120.0, 0.0), 1.0)
	var tk_c: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(0.0, 120.0), 1.0)
	tk_a.telegraph_timer = 0.5
	tk_b.telegraph_timer = 0.5
	tk_c.telegraph_timer = 0.5
	arena._fx_clock = 10.0
	check(arena.try_acquire_attack_token(tk_a, false), "first melee attacker acquires token")
	check(not arena.try_acquire_attack_token(tk_b, false), "second attacker staggered inside 0.35s window")
	arena._fx_clock = 10.40
	check(arena.try_acquire_attack_token(tk_b, false), "second melee attacker acquires token after stagger delay")
	arena._fx_clock = 10.80
	check(not arena.try_acquire_attack_token(tk_c, false), "third melee attacker blocked by cap of 2 tokens")
	arena.release_attack_token(tk_a)
	check(arena.try_acquire_attack_token(tk_c, false), "releasing a token frees slot for waiting attacker")

	# P0: impact frame is a 3-render-frame hard cut, not a smooth fade.
	var feedback := ScreenImpactFeedback.new()
	feedback.request_impact_frame(ImpactFrameRequest.new(0.9, Vector2(65.0, 0.0), GameData.COLOR_GOLD), Vector2(0.5, 0.5))
	feedback.step(0.016)
	check(feedback.impact_frame > 0.0, "impact frame renders on its first held frame")
	feedback.step(0.016)
	feedback.step(0.016)
	check(is_equal_approx(feedback.impact_frame, 0.9), "impact frame holds for three render frames")
	feedback.step(0.016)
	check(feedback.impact_frame == 0.0, "impact frame hard-cuts after the hold")
	feedback.request_impact_frame(ImpactFrameRequest.new(0.3, Vector2.ZERO, Color.WHITE), Vector2.ZERO)
	feedback.step(0.01)
	check(feedback.impact_frame == 0.0, "weaker frame cannot restart during remaining cooldown after hard cut")
	# Weaker duplicates are throttled; a stronger kill/phase hit may escalate during the cooldown.
	feedback.request_impact_frame(ImpactFrameRequest.new(0.9, Vector2.ZERO, GameData.COLOR_GOLD), Vector2(0.5, 0.5))
	feedback.step(0.02)
	feedback.request_impact_frame(ImpactFrameRequest.new(0.5, Vector2.ZERO, GameData.COLOR_CYBER_CYAN), Vector2(0.2, 0.2))
	check(feedback.impact_uv == Vector2(0.5, 0.5), "equal or weaker impact request is throttled")
	feedback.request_impact_frame(ImpactFrameRequest.new(1.0, Vector2.ZERO, GameData.COLOR_ABYSS_CRIMSON), Vector2(0.8, 0.8))
	check(feedback.impact_uv == Vector2(0.8, 0.8), "stronger impact request escalates during cooldown")
	# The contrast channel shares the frame envelope: two held frames, then a hard cut.
	feedback.reset()
	feedback.request_impact_flash(0.8)
	feedback.step(0.016)
	feedback.step(0.016)
	check(is_equal_approx(feedback.impact_flash, 0.8), "contrast flash holds for two render frames")
	feedback.step(0.016)
	check(feedback.impact_flash == 0.0, "contrast flash hard-cuts after the hold")

	# P0: arena -> main wiring maps the real hit point into screen UV.
	game._screen_fx.reset()
	arena.impact_frame_requested.emit(ImpactFrameRequest.new(0.9, Vector2(65.0, 0.0), GameData.COLOR_GOLD))
	game._screen_fx.step(0.016)
	var hit_uv: Vector2 = game._impact_screen_uv(Vector2(65.0, 0.0))
	check(game._screen_fx.impact_frame > 0.0, "strong impact signal reaches the screen feedback channel")
	check(hit_uv.x >= 0.0 and hit_uv.x <= 1.0 and hit_uv.y >= 0.0 and hit_uv.y <= 1.0, "hit point maps inside screen UV")
	game._screen_fx.reset()

	# P0: hitstop latches dash/guard/execute/overdrive instead of eating the presses.
	fresh()
	arena.active = true
	Input.action_press("dash")
	arena._hitstop_timer = 0.10
	arena._process(0.016)
	Input.action_release("dash")
	await get_tree().process_frame
	check(not player._queued_presses.is_empty(), "dash press is latched during hitstop")
	check(not player.is_dashing(), "hitstop still freezes the world")
	player.step_player(0.016, arena)
	check(player.is_dashing(), "dash press latched during hitstop replays on the first free frame")

	fresh()
	arena.active = true
	Input.action_press("guard")
	arena._hitstop_timer = 0.08
	arena._process(0.016)
	Input.action_release("guard")
	await get_tree().process_frame
	check(not player._queued_presses.is_empty(), "guard press is latched during hitstop")
	player.step_player(0.016, arena)
	check(player._parry_window_timer > 0.0, "guard press latched during hitstop replays on the first free frame")
	fresh()

	# P1: hitstop durations are centralized and same-source repeats are throttled.
	var policy := HitStopPolicy.new()
	var light_stop := policy.request("melee_slash", 0.0)
	var heavy_stop := policy.request("melee_heavy", 0.0)
	check(light_stop > 0.0 and light_stop < heavy_stop and heavy_stop < policy.request("parry_melee", 0.0), "confirmed hits escalate from light to finisher to parry")
	check(policy.request("melee_slash", 0.05) == 0.0, "same hitstop source is throttled inside 100ms")
	check(policy.request("melee_slash", 0.11) > 0.0, "hitstop source reopens after its cooldown")

	# P1: camera shake is trauma-based and decays instead of per-frame random noise.
	arena.shake_trauma_reset()
	arena.add_shake(22.0)
	check(is_equal_approx(arena._shake_trauma, 1.0), "max shake maps to full trauma")
	arena._step_camera(0.05, 0.0)
	check(arena._shake_trauma < 1.0, "shake trauma decays over time")
	arena.shake_trauma_reset()

	# P1: rings/vertical rings share one additive material and one mesh.
	arena.vfx.clear_all()
	arena.vfx.spawn_ring(Vector2.ZERO, 6.0, 40.0, GameData.COLOR_CYBER_CYAN, 0.2, 1.0)
	arena.vfx.spawn_vertical_ring(Vector2.ZERO, Vector2.RIGHT, 6.0, 40.0, GameData.COLOR_GOLD, 0.2)
	var ring_node: MeshInstance3D = arena.vfx._rings[0]["node"]
	var vring_node: MeshInstance3D = arena.vfx._vrings[0]["node"]
	check(ring_node.material_override == arena.vfx._tint_mat and vring_node.material_override == arena.vfx._tint_mat, "rings share the additive tint material")

	# P1: decal overflow marks the oldest for a fade instead of an instant pop.
	arena.vfx.clear_all()
	for i in range(90):
		arena.vfx.spawn_decal(Vector2(float(i), 0.0), Color.WHITE, 10.0)
	var expiring_decals: int = 0
	for d in arena.vfx._decals:
		if bool(d.get("expiring", false)):
			expiring_decals += 1
	check(arena.vfx._decals.size() >= 86 and expiring_decals > 0, "decal overflow fades instead of popping")
	arena.vfx.clear_all()

	# P1: wet footsteps/rain reuse the pooled ring + spark systems.
	arena.vfx.clear_all()
	arena.vfx.spawn_water_splash(Vector2.ZERO, 1.0)
	check(arena.vfx._rings.size() > 0 and arena.vfx._sparks.size() > 0, "water splash uses pooled rings and beads")
	arena.vfx.clear_all()

	# P2: photosensitivity mode blocks the strong frame but keeps the soft contrast pop.
	var soft_feedback := ScreenImpactFeedback.new()
	soft_feedback.strong_frames_enabled = false
	soft_feedback.request_impact_frame(ImpactFrameRequest.new(1.0, Vector2.ZERO, GameData.COLOR_GOLD), Vector2(0.5, 0.5))
	soft_feedback.step(0.016)
	check(soft_feedback.impact_frame == 0.0, "reduced-flash mode blocks strong impact frames")
	soft_feedback.request_impact_flash(0.8)
	soft_feedback.step(0.016)
	check(soft_feedback.impact_flash > 0.0, "reduced-flash mode keeps the soft contrast pop")

	# P2: stacked damage numbers offset vertically instead of overlapping.
	arena.vfx.clear_all()
	arena.vfx.spawn_text(Vector2.ZERO, "1", Color.WHITE, false)
	arena.vfx.spawn_text(Vector2.ZERO, "2", Color.WHITE, false)
	var text_y0: float = float(arena.vfx._texts[0]["world_pos"].y)
	var text_y1: float = float(arena.vfx._texts[1]["world_pos"].y)
	check(text_y1 < text_y0 - 0.10, "stacked damage numbers offset vertically")
	arena.vfx.clear_all()

	# P2: pulse rifle muzzle now emits a short smoke puff.
	arena.vfx.clear_all()
	arena.vfx.spawn_muzzle_flash_typed(Vector2.ZERO, Vector2.RIGHT, GameData.COLOR_CYBER_CYAN, "pulse")
	check(arena.vfx._smokes.size() > 0, "pulse muzzle flash emits smoke")
	arena.vfx.clear_all()

	# P2: ambient abyss embers exist and are driven by the stage.
	check(arena.stage._ember_mesh != null and arena.stage._ember_mesh.multimesh.instance_count > 0, "ambient abyss embers are active")

	# 软锁默认锁定最近敌人；[Tab] 切换后才改为朝向扇区优先。
	fresh()
	var near_enemy: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(0.0, -70.0), 1.0)
	var far_enemy: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(320.0, 0.0), 1.0)
	check(arena.find_soft_lock_target(player.pos2d, Vector2.RIGHT, 640.0) == near_enemy, "soft lock defaults to nearest enemy")
	player.toggle_aim_mode()
	check(arena.find_soft_lock_target(player.pos2d, Vector2.RIGHT, 640.0, player.soft_lock_mode) == far_enemy, "toggled soft lock prefers the forward cone")
	player.toggle_aim_mode()
	check(arena.find_soft_lock_target(player.pos2d, Vector2.RIGHT, 640.0, player.soft_lock_mode) == near_enemy, "toggling back restores nearest lock")

	# 近战横扫按距离衰减：堆叠不再等于多份满额伤害。
	fresh()
	var cleave_near: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(60.0, 0.0), 1.0)
	var cleave_far: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(92.0, 0.0), 1.0)
	arena.perform_melee_slash(player.pos2d, Vector2.RIGHT, 96.0, deg_to_rad(116.0), 1.0, 22.0, false, GameData.COLOR_CYBER_CYAN, GameData.COLOR_CYBER_MAGENTA, false, 20.0, false, "slash")
	check(is_equal_approx(cleave_near.max_hp - cleave_near.hp, 22.0), "cleave primary target takes full damage")
	check(is_equal_approx(cleave_far.max_hp - cleave_far.hp, 22.0 * GameData.melee_cleave_mult(1)), "cleave second target takes falloff damage")

	# 同波敌人各自取得不同的接近扇区，重叠会被身体分离推开。
	fresh()
	var fan_a: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(120.0, 0.0), 1.0)
	var fan_b: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(125.0, 0.0), 1.0)
	check(not is_equal_approx(fan_a._flank_angle, fan_b._flank_angle), "same-wave enemies get different flank bearings")
	check(fan_a._flank_approach(Vector2.RIGHT, 600.0).is_equal_approx(Vector2.RIGHT), "far approach stays on the nav ray")
	var gap_before: float = fan_a.pos2d.distance_to(fan_b.pos2d)
	arena._separate_enemies(0.05)
	check(fan_a.pos2d.distance_to(fan_b.pos2d) > gap_before, "overlapping enemies are pushed apart")

	if DisplayServer.get_name() != "headless":
		fresh()
		game.hud.show_gameplay()
		arena.vfx.clear_all()
		player.pos2d = Vector2(260, 280)
		arena.stage.reset_camera(player.pos2d)
		player.on_parry_success()
		player.tick_riposte(0.45, arena)
		player._parry_success_flash = 0.0
		player._update_riposte_visuals(0.016, arena)
		player.step_player(0.016, arena)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://docs/combat_feel_gold.png")
	# Boss 击破先进入终结演出 VICTORY，延时结束才发 boss_defeated 进结算画面。
	fresh()
	var defeat_hits: Array[int] = [0]
	arena.boss_defeated.connect(func() -> void: defeat_hits[0] += 1)
	var dummy_boss: EnemyActor = arena._spawn_enemy("boss_cthulhu_os", player.pos2d + Vector2(0.0, -180.0), 1.0)
	arena._boss_ref = dummy_boss
	arena._on_enemy_killed(dummy_boss)
	check(arena.director.state == RunDirector.StageState.VICTORY and defeat_hits[0] == 0, "boss kill enters victory beat before result screen")
	check(not arena._tick_victory_beat(CombatArena.VICTORY_BEAT_SEC * 0.5) and defeat_hits[0] == 0, "victory beat holds during death showcase")
	check(arena._tick_victory_beat(CombatArena.VICTORY_BEAT_SEC) and defeat_hits[0] == 1, "victory beat emits boss_defeated after delay")
	SaveManager.reduce_flash = true
	SaveManager.save_profile()
	SaveManager.reduce_flash = false
	SaveManager.load_profile()
	check(SaveManager.reduce_flash, "photosensitivity setting persists in the profile")
	SaveManager.reduce_flash = false
	Input.action_release("attack")
	Input.action_release("guard")
	game.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.profile_path))
	print("COMBAT FEEL: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
