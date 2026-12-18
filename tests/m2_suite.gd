extends Node

## Original-weapons rollback + CH1 permanent regression: isolated profile, real combat APIs, deterministic seed.
var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor
const SAVE := "user://m2_regression_isolated.cfg"
const SuiteTelemetry = preload("res://tests/suite_telemetry.gd")

func _ready() -> void:
	SuiteTelemetry.isolate()
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: " + label)

func target(pos: Vector2, id: String = "cyber_husk", health: float = 10000.0) -> EnemyActor:
	var e: EnemyActor = arena._spawn_enemy(id, pos, 1.0)
	e.max_hp = health
	e.hp = health
	return e

func step_boss(boss: EnemyActor, seconds: float, player_pos: Vector2) -> void:
	var remaining: float = seconds
	while remaining > 0.0:
		var slice: float = minf(0.02, remaining)
		boss.step_enemy(slice, player_pos, 0.0, arena)
		remaining -= slice

const CAST_STEP := 0.01
const HOST_DISTANCE := 300.0
const HOST_ID := "tentacle_host"


func _begin_host_cast(offset: Vector2) -> EnemyActor:
	var host := arena._spawn_enemy(HOST_ID, player.pos2d + offset, 1.0)
	host._shoot_timer = 0.0
	host._melee_cd = 0.0
	host.step_enemy(CAST_STEP, player.pos2d, 0.0, arena)
	check(host.telegraph_timer > 0.0 and arena._hazards.is_empty(), "host warns before striking")
	return host


func _test_host_casts() -> void:
	clean()
	var offset := Vector2.LEFT * HOST_DISTANCE
	var host := _begin_host_cast(offset)
	host.force_stagger()
	host.step_enemy(host.telegraph_duration, player.pos2d, 0.0, arena)
	check(arena._hazards.is_empty(), "breaking posture cancels an uncommitted cast")

	clean()
	player.move_intent = Vector2.UP
	host = _begin_host_cast(offset)
	host.step_enemy(host.telegraph_duration, player.pos2d, 0.0, arena)
	check(arena._hazards.size() == 2, "distant host blocks two positions")
	var first := arena._hazards.front() as HazardZone
	var lead := arena._hazards.back() as HazardZone
	check(first.pos2d == player.pos2d and lead.pos2d.y < first.pos2d.y and first.delay < lead.delay, "second strike leads movement with a longer warning")
	var hp_before := player.hp
	player.pos2d += Vector2.RIGHT * HOST_DISTANCE
	first.step_zone(first.delay)
	lead.step_zone(lead.delay)
	check(player.hp == hp_before, "sidestepping escapes both locked markers")

	clean()
	player.pos2d = Vector2.RIGHT * (arena.stage.current_half_size.x - player.radius)
	player.move_intent = Vector2.RIGHT
	host = _begin_host_cast(offset)
	host.step_enemy(host.telegraph_duration, player.pos2d, 0.0, arena)
	lead = arena._hazards.back()
	check(lead.pos2d.x + lead.radius < player.pos2d.x, "wall-facing lead lands inside the room away from the first strike")

	clean()
	host = _begin_host_cast(Vector2.LEFT * 90.0)
	check(host.telegraph_kind == EnemyActor.GOLD_STRIKE and not host.telegraph_ranged, "host opens at close range with a gold melee swing")
	host.step_enemy(host.telegraph_duration, player.pos2d, 0.0, arena)
	check(player.hp < hp_before and arena._hazards.is_empty(), "sweep hits immediately without spawning ground damage")
	hp_before = player.hp
	player.invuln_timer = 0.0
	host.step_enemy(1.5, player.pos2d, 0.0, arena)
	check(host.telegraph_kind == EnemyActor.RED_STRIKE, "staying close provokes a red slam after the swing")
	host.step_enemy(host.telegraph_duration, player.pos2d, 0.0, arena)
	var slam := arena._hazards.front() as HazardZone
	check(arena._hazards.size() == 1 and slam.pos2d == host.pos2d and slam.radius > 90.0, "close host slams around itself")
	slam.step_zone(slam.delay - CAST_STEP)
	check(player.hp == hp_before, "standing on the telegraph does not inflict damage")
	slam.step_zone(CAST_STEP * 2.0)
	check(player.hp < hp_before, "slam inflicts damage on detonation")


func _test_melee_warnings() -> void:
	const SWEEP_ORIGIN := Vector2.RIGHT * 150.0
	clean()
	var host := _begin_host_cast(SWEEP_ORIGIN)
	player.aim_dir = Vector2.RIGHT
	host.step_enemy(host.telegraph_duration - CAST_STEP, player.pos2d, 0.0, arena)
	check(arena.sweep_active_parry(player.pos2d, 46.0) == 1 and host.is_staggered(), "white flash parry stops the sweep at its outer edge")
	clean()
	host = _begin_host_cast(SWEEP_ORIGIN)
	player.pos2d = host.pos2d + Vector2.RIGHT * 70.0
	var hp_before := player.hp
	host.step_enemy(host.telegraph_duration, player.pos2d, 0.0, arena)
	check(player.hp == hp_before, "moving behind the host evades its committed swing")
	const CLOSE := Vector2.LEFT * 85.0
	const FAR := Vector2.LEFT * 320.0
	clean()
	var larva := target(CLOSE, "spawn_larva")
	larva._melee_cd = 0.0
	larva.step_enemy(CAST_STEP, player.pos2d, 0.0, arena)
	check(larva.telegraph_kind == "parryable" and larva.telegraph_duration < EnemyActor.GOLD_WINDUP, "larvae announce a quicker parryable bite")
	var lane := larva.lunge_dir
	larva.step_enemy(larva.telegraph_duration, Vector2.UP * 150.0, 0.0, arena)
	check(larva.lunge_timer > 0.0 and larva.lunge_dir == lane, "sidestepping does not rotate a committed rush")
	clean()
	var reaper := target(FAR, "abyss_reaper")
	reaper._shoot_timer = 0.0
	reaper.step_enemy(CAST_STEP, player.pos2d, 0.0, arena)
	check(reaper.telegraph_ranged, "distant reaper warns of a ranged attack")
	reaper.step_enemy(reaper.telegraph_duration, reaper.pos2d - CLOSE, 0.0, arena)
	check(reaper.lunge_timer <= 0.0 and not arena._projectiles.is_empty(), "moving close does not turn the volley into an unexpected lunge")


func clean() -> void:
	arena._clear_entities()
	player.reset_for_run()
	player.pos2d = Vector2.ZERO
	player.position = Vector3.ZERO
	player.invuln_timer = 0.0
	player.crit_chance = 0.0
	arena._hitstop_timer = 0.0
	arena._slowmo_timer = 0.0

func _take_upgraded_supply() -> void:
	player.max_sidearm_ammo = 140.0
	player.max_guard_energy = 160.0
	player.sidearm_ammo = 0.0
	player.guard_energy = 1.0
	for item in arena._interactables:
		if item.payload.terminal_id == "supply_cache":
			arena._nearest_interactable = item
	check(arena.try_interact(), "supply cache is available before wave four")
	check(player.sidearm_ammo == 140.0 and player.guard_energy == 160.0, "supply fills upgraded capacities above 100")
	check(arena._interactables.all(func(item: RoomInteractable) -> bool: return item.consumed), "taking supply closes the market")
	game._levelup_lock_timer = 0.0
	game._on_upgrade_chosen(game._current_choices[0])


func _run() -> void:
	seed(2204)
	SaveManager.profile_path = SAVE
	SaveManager.combat_tutorial_completed = true
	SaveManager.unlocked_weapons = {"cyber_katana": true, "pulse_rifle": true, "neon_shotgun": true, "rail_cannon": true}
	SaveManager.equipped_melee = "cyber_katana"
	SaveManager.equipped_relic = ""
	SaveManager.stage_cleared.clear()
	SaveManager.total_kills = 0
	SaveManager.total_parries = 0
	SaveManager.total_executions = 0
	SaveManager.active_protocols.clear()
	SaveManager.save_profile()
	SaveManager.load_profile()
	check(SaveManager.is_weapon_unlocked("rail_cannon"), "fresh profile rail available immediately")
	check(not SaveManager.set_equipped_melee("yellow_twinblades"), "removed melee rejected")
	check(not SaveManager.is_weapon_unlocked("cryo_beam"), "removed sidearm not available")
	var legacy := ConfigFile.new()
	legacy.set_value("stats", "best_score", 123)
	legacy.set_value("meta", "equipped_melee", "chronos_lance")
	legacy.set_value("meta", "equipped_sidearms", ["cryo_beam", "void_swarm"])
	legacy.set_value("meta", "unlocked_weapons", {"chronos_lance": true, "void_swarm": true})
	legacy.save(SAVE)
	SaveManager.load_profile()
	check(SaveManager.equipped_melee == "cyber_katana" and SaveManager.best_score == 123, "legacy equipment normalized without losing records")
	check(SaveManager.unlocked_weapons.size() == 4 and not SaveManager.unlocked_weapons.has("void_swarm"), "legacy weapon unlocks trimmed to originals")
	SaveManager.save_profile()
	legacy.clear() # ConfigFile.load merges keys; inspect the new file, not the old fixture.
	legacy.load(SAVE)
	check(not legacy.has_section_key("meta", "equipped_sidearms"), "old loadout preferences no longer saved")
	for rid in RelicCatalog.RELIC_ORDER:
		SaveManager.unlock_relic(rid)
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game.set_process(false)
	arena.set_process(false)
	game._start_run()
	arena.set_process(false)
	check(player.sidearm_loadout == GameData.SIDEARM_ORDER, "all three original guns equipped every run")
	check(not arena.has_method("claim_overclock") and not player.has_method("upgrade_weapon_tier"), "weapon overclock APIs removed")
	check(not FileAccess.file_exists("res://scripts/ui/armory_modal.gd") and not FileAccess.file_exists("res://scripts/ui/overclock_modal.gd"), "weapon configuration modals removed")
	check(player.RIPOSTE_DURATION == 1.0, "current shared one-second riposte deadline preserved")
	var e: EnemyActor
	for sid_idx in range(3):
		clean()
		player.equip_primary_by_index(sid_idx, arena)
		var sid: String = GameData.SIDEARM_ORDER[sid_idx]
		check(player.active_primary_id == sid and game.hud._weapon_slot_buttons.has(sid), sid + " switches and appears in HUD")
		e = target(Vector2(180, 0))
		check(player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena), sid + " original fire succeeds")
		if sid == "rail_cannon":
			check(e.hp < e.max_hp, "rail original beam hits")
		else:
			check(arena._projectiles.size() == int(GameData.PRIMARY_WEAPONS[sid]["base_projectiles"]), sid + " original projectile count")
	clean()
	e = target(Vector2(60, 0))
	check(player.active_melee_id == "cyber_katana" and player.get_melee_combo_max() == 3, "fixed original katana three-hit combo")
	check(player.weapon_mount.trigger_katana_combo(1, false, false, Vector2.RIGHT, player, arena), "original katana starts swing")
	check(e.hp == e.max_hp, "current delayed melee hit preserved")
	player.weapon_mount.step_pending_melee(0.1)
	check(is_equal_approx(e.max_hp - e.hp, 22.0), "katana original22 damage with no Mk multiplier")
	check(is_equal_approx(player.weapon_mount.melee_cooldown, 0.28), "katana original cadence")
	player.weapon_mount.melee_cooldown = 0
	var pr: Projectile = arena.spawn_projectile(Vector2(55, 0), Vector2.LEFT, 1, 1, Color.RED, false, 4, 0, 3, false, 0)
	player.weapon_mount.trigger_katana_combo(3, false, false, Vector2.RIGHT, player, arena)
	player.weapon_mount.step_pending_melee(0.1)
	check(pr not in arena._projectiles, "katana third hit still cuts bullets")
	check(not player.weapon_mount.trigger_katana_combo(1, true, false, Vector2.RIGHT, player, arena), "charge slash remains disabled")

	# Relics
	clean()
	player.active_relic_id = "relic_cthulhu_eye"
	e = target(Vector2(80, 0))
	player.on_parry_success()
	check(e.hp == e.max_hp, "cthulhu relic no longer triggers on parry")
	player.weapon_mount.melee_cooldown = 0
	player.weapon_mount.trigger_katana_combo(3, false, false, Vector2.RIGHT, player, arena)
	player.weapon_mount.step_pending_melee(0.1)
	check(e.stagger > 22.0 and e.hp < e.max_hp, "cthulhu relic water ring rides the heavy finisher")

	# Chapter mechanics: wave canisters and collisions
	clean()
	var m: Ch1CthulhuMechanics = arena.mechanics.find_plugin("ch1_cthulhu") as Ch1CthulhuMechanics
	m.on_wave_start(1, arena)
	check(m.canisters.size() == 2, "two canisters each wave")
	m.on_wave_start(2, arena)
	check(m.canisters.size() == 2, "canister refresh capped2")
	m.reset()
	m.spawn_canister(Vector2(50, 0))
	e = target(Vector2(145, 0))
	check(m.handle_melee_hit(Vector2.ZERO, Vector2.RIGHT, 100, 2.0, 10, true, arena) == 1, "heavy kicks canister")
	check(m.canisters[0].launched and is_equal_approx(m.canisters[0].vel.length(), 760), "canister 760px/s")
	m.step(0.1, arena)
	check(m.canisters.is_empty() and is_equal_approx(e.max_hp - e.hp, 85) and e.is_staggered(), "canister explosion85/posture75")
	clean()
	m.spawn_canister(Vector2(50, 0))
	m.handle_point_hit(Vector2(50, 0), 6, 20, Vector2.RIGHT, true, arena)
	check(m.canisters[0].launched, "shotgun projectile kicks canister")
	clean()
	m.spawn_canister(Vector2(50, 0))
	arena.fire_rail_laser(Vector2.ZERO, Vector2.RIGHT, 600, 30, 100, false)
	check(m.canisters[0].launched, "rail kicks canister")

	_test_host_casts()
	_test_melee_warnings()
	# New AI + brood eggs, wave cannot clear before egg resolution
	clean()
	var deep: EnemyActor = target(Vector2(300, 0), "deep_one_raider")
	deep.step_enemy(0.01, Vector2.ZERO, 0, arena)
	check(deep._deep_one_stealthed, "deep one stealth>190")
	deep.pos2d = Vector2(120, 0)
	deep._melee_cd = 0
	deep.step_enemy(0.01, Vector2.ZERO, 0, arena)
	check(deep.telegraph_kind == "parryable" and deep._deep_one_combo_left == 1, "deep one two-hit gold lunge")
	arena.on_player_parry_melee(Vector2.ZERO, deep, Vector2.RIGHT)
	check(deep.is_staggered() and deep._deep_one_combo_left == 0, "parrying a deep one breaks posture and cancels the second strike")
	clean()
	var brood: EnemyActor = target(Vector2(150, 0), "star_spawn_brood")
	arena._on_enemy_killed(brood)
	check(m.egg_sacs.size() == 1 and m.egg_sacs[0].hp == 30, "brood death spawns30hp egg")
	arena.director.state = RunDirector.StageState.COMBAT
	arena.director.all_batches_spawned = true
	arena._step_director(0)
	check(arena.director.state == RunDirector.StageState.COMBAT, "egg blocks premature wave clear")
	m.step(4.21, arena)
	check(m.egg_sacs.is_empty() and arena._enemies.size() == 2, "4.2s egg hatches2 larvae")
	for larva in arena._enemies:
		check(larva.enemy_id == "spawn_larva", "hatch larva identity")
	clean()
	m.spawn_egg_sac(Vector2(50, 0))
	player.sidearm_ammo = 0
	m.damage_egg_sac(0, 30, arena)
	m.step(4.3, arena)
	check(arena._enemies.is_empty() and player.sidearm_ammo == 8 and player.xp == 15, "destroy egg +8ammo/XP no hatch")

	# Tide: telegraph, threat, damage, dash, pillars
	clean()
	arena.director.state = RunDirector.StageState.COMBAT
	arena.director.wave_number = 3
	m.tide_cooldown = 0.01
	m.step(0.02, arena)
	check(m.tide_telegraph_timer > 0, "tide1.2s telegraph")
	m.step(1.21, arena)
	check(m.tide_rings.size() == 1, "telegraph emits tide ring")
	m.reset()
	m.trigger_dream_tide(arena)
	player.pos2d = Vector2(100, 0)
	var san0: float = player.san
	m.step(0.01, arena)
	check(player.hp == PlayerActor.BASE_MAX_HP - 16 and is_equal_approx(player.san, san0 - 8), "tide damage16/SAN8")
	m.reset()
	player.reset_for_run()
	player.pos2d = Vector2(100, 0)
	player.invuln_timer = 0.0
	player.try_phase_dash(Vector2.RIGHT, arena)
	m.trigger_dream_tide(arena)
	m.step(0.01, arena)
	check(player.hp == PlayerActor.BASE_MAX_HP, "dash crosses tide safely")
	check(player.wave_charges == 1, "precise tide crossing earns one wave charge")

	m.reset()
	player.reset_for_run()
	player.pos2d = Vector2(510, 348)
	var shield_ring: Dictionary = m.trigger_dream_tide(arena)
	shield_ring.radius = player.pos2d.length()
	m.step(0.001, arena)
	check(player.hp == PlayerActor.BASE_MAX_HP, "anchor pillar shields real tide")

	# Boss eye and tentacle
	clean()
	arena.force_spawn_boss()
	var boss: EnemyActor = arena._boss_ref
	check(boss is CthulhuBoss, "dedicated boss subclass")
	arena._apply_damage_to_enemy(boss, boss.max_hp * 0.45, Vector2.RIGHT, false, Color.WHITE, 0)
	check(m.eye_active and m.eye_hp == 420, "entering act 2 opens420HP eye")
	check(boss.is_damage_immune() and boss.phase_invuln_timer > 2.0, "HP50 crossing opens phase-shift invulnerability")
	boss.phase_invuln_timer = 0.0
	player.aim_dir = (boss.pos2d - player.pos2d).normalized()
	player.pos2d = Vector2(200, 0)
	player.aim_dir = (boss.pos2d - player.pos2d).normalized()
	san0 = player.san
	m.step(0.5, arena)
	check(is_equal_approx(san0 - player.san, 3.5), "facing boss drains7SAN/s")
	player.aim_dir = (boss.pos2d - player.pos2d).normalized()
	player.move_intent = -(boss.pos2d - player.pos2d).normalized()
	san0 = player.san
	m.step(0.5, arena)
	check(player.san == san0, "backing away turns the back and avoids gaze drain")
	player.move_intent = Vector2.ZERO
	player.aim_dir = -player.aim_dir
	san0 = player.san
	m.step(0.5, arena)
	check(player.san == san0, "back-facing avoids gaze")
	var hp0: float = boss.hp
	m.damage_slumbering_eye(420, arena)
	check(is_equal_approx(hp0 - boss.hp, boss.max_hp * 0.1) and boss.staggered_timer >= 4.5, "eye shatter exact10%/4.5stagger")
	boss.staggered_timer = 0
	boss.stagger = 0
	arena.on_player_parry_melee(player.pos2d, boss, Vector2.LEFT)
	check(boss.stagger == 135 and boss._shoot_timer >= 2, "tentacle parry135 + next barrage interrupt")

	# Phase 2 「深渊核心激光扫射」: crimson unblockable sweep, phase-1 locked, pillar-occluded.
	clean()
	arena._boss_triggered = false
	arena.force_spawn_boss()
	boss = arena._boss_ref
	player.reset_for_run()
	boss.pos2d = Vector2(0.0, -760.0)
	player.pos2d = Vector2(0.0, -160.0)
	boss.acts.set_act(1)
	boss.reset_laser_state()
	boss._laser_armed = true
	boss._laser_cd = 0.0
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(not boss.is_laser_active(), "act 1 never opens the abyss laser")
	boss.acts.set_act(2)
	boss.reset_laser_state()
	boss._laser_armed = true
	boss._laser_cd = 0.0
	boss._action_cd = 0.6
	boss._recovery_timer = 0.0
	boss.telegraph_timer = 0.0
	boss._combo_queue.clear()
	boss._echo_shots_left = 0
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(not boss.is_laser_active(), "act 2 laser waits until current recovery cooldown is clear")
	boss._action_cd = 0.0
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.is_laser_charging() and not boss.is_laser_lethal(), "act 2 crimson telegraph before the sweep")
	var hp_laser: float = player.hp
	step_boss(boss, boss.LASER_TELEGRAPH + 0.04, player.pos2d)
	check(boss.is_laser_lethal(), "telegraph escalates into a lethal beam")
	check(player.hp == hp_laser, "telegraph alone deals no damage")
	var beam_ang: float = boss.laser_angle()
	step_boss(boss, 0.2, player.pos2d)
	check(absf(angle_difference(beam_ang, boss.laser_angle())) > 0.1, "beam sweeps across its arc")
	player.invuln_timer = 0.0
	player._parry_window_timer = 0.3
	player.pos2d = boss.pos2d + Vector2.from_angle(boss.laser_angle()) * 320.0
	hp_laser = player.hp
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(player.hp < hp_laser, "crimson laser ignores the parry window (unblockable)")
	player.reset_for_run()
	player.pos2d = boss.pos2d + Vector2.from_angle(boss.laser_angle()) * 320.0
	player._dash_timer = 0.2
	hp_laser = player.hp
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(player.hp == hp_laser, "phase dash crosses the beam safely")
	player.reset_for_run()
	boss.reset_laser_state()
	boss._laser_armed = true
	boss._laser_cd = 0.0
	boss._action_cd = 0.0
	boss._recovery_timer = 0.0
	boss.pos2d = Vector2(440.0, -760.0)
	player.pos2d = Vector2(440.0, 60.0)
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	step_boss(boss, boss.LASER_TELEGRAPH + 0.04, player.pos2d)
	check(boss.is_laser_lethal(), "pillar line fires the beam")
	hp_laser = player.hp
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(player.hp == hp_laser, "anchor pillar occludes the laser")
	step_boss(boss, boss.LASER_SWEEP_TIME + 0.1, player.pos2d)
	check(not boss.is_laser_active() and boss.laser_cooldown() > 0.0, "sweep ends and re-arms the cooldown")
	boss.tentacle_cooldown = 0.0
	arena.on_player_parry_melee(player.pos2d, boss, Vector2.LEFT)
	check(boss.tentacle_cooldown > 0.0, "parrying the tentacle re-arms its sweep cooldown")
	boss.reset_laser_state()
	boss._laser_armed = true
	boss._laser_cd = 0.0
	boss._action_cd = 0.0
	boss._recovery_timer = 0.0
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	boss.force_stagger(3.2)
	check(not boss.is_laser_active(), "posture break cancels the committed laser")

	# Entire six normal waves + boss via real director/spawn/death/terminal APIs.
	SaveManager.equipped_melee = "cyber_katana"
	game._start_run()
	arena.set_process(false)
	for wave_no in range(1, 7):
		check(arena.director.wave_number == wave_no, "full flow wave " + str(wave_no))
		arena.director.state = RunDirector.StageState.COMBAT
		var loops: int = 0
		while arena.director.state == RunDirector.StageState.COMBAT and loops < 100:
			arena._step_director(1.0)
			for victim in arena._enemies.duplicate():
				arena._apply_damage_to_enemy(victim, 100000, Vector2.RIGHT, false, Color.WHITE, 0)
			while not m.egg_sacs.is_empty():
				m.damage_egg_sac(0, 30, arena)
			loops += 1
		check(arena.director.state == RunDirector.StageState.TERMINAL_CHOICE, "full flow clear " + str(wave_no))
		var shop_found: bool = false
		for it in arena._interactables:
			check(it.kind != "weapon_overclock_core", "no weapon core wave " + str(wave_no))
			shop_found = shop_found or it.kind == "black_market_shop"
		check(shop_found, "black market retained wave " + str(wave_no))
		if wave_no == 3:
			_take_upgraded_supply()
		else:
			arena.advance_after_terminal_reward()
	check(arena.director.state == RunDirector.StageState.BOSS_FIGHT and arena.director.wave_number == 7, "6 normal plus boss wave7")
	boss = arena._boss_ref
	arena._apply_damage_to_enemy(boss, 100000, Vector2.RIGHT, false, Color.WHITE, 0)
	check(game.state == game.GameState.PLAYING and arena.director.state == RunDirector.StageState.VICTORY, "boss defeat enters victory beat before result screen")
	arena._tick_victory_beat(CombatArena.VICTORY_BEAT_SEC)
	check(game.state == game.GameState.GAME_OVER, "boss defeat actual result screen")
	check(SaveManager.is_relic_unlocked("relic_cthulhu_eye") and SaveManager.is_weapon_unlocked("rail_cannon"), "CH1 clear horizontal rewards")
	player.reset_for_run()
	check(player.sidearm_loadout == GameData.SIDEARM_ORDER, "new run keeps originals")

	# Live combat simulation through actual player/enemy/projectile frame loop.
	game._start_run()
	arena.set_process(false)
	player.god_mode = true
	Input.action_press("attack")
	Input.action_press("sidearm")
	for tick in range(240):
		arena._process(1.0 / 60.0)
	Input.action_release("attack")
	Input.action_release("sidearm")
	check(arena.elapsed > 0.0 and not player.is_dead(), "live combat 240 frames attack/fire smoke")
	player.god_mode = false

	# Rendered UI and chapter views; screenshots are never used as combat proof.
	get_tree().paused = false
	game.hud.show_title()
	await capture("title")
	game.hud.relic_modal.open()
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.hud.relic_modal.content.get_combined_minimum_size().y <= 660, "relic-only UI viewport height")
	await capture("relics")
	game.hud.relic_modal.close()
	game.hud.show_gameplay()
	clean()
	arena.active = true
	arena.vfx.clear_all()
	arena.stage.reset_camera(Vector2.ZERO)
	arena.director.state = RunDirector.StageState.BOSS_FIGHT
	arena._boss_triggered = false
	arena.force_spawn_boss()
	boss = arena._boss_ref
	boss.hp = boss.max_hp * 0.49
	m.on_boss_phase_changed(2, boss, arena)
	m.on_wave_start(7, arena)
	m.spawn_egg_sac(Vector2(180, 80))
	target(Vector2(-130, 60), "deep_one_raider")
	target(Vector2(170, -80), "star_spawn_brood")
	m.trigger_dream_tide(arena)
	m.step(1.5, arena)
	for actor in arena._enemies:
		actor._clamp_and_sync_visuals(0.016, Vector2.RIGHT, arena)
	game.hud.update_wave("第 1 章 // 深海协议 · 首领机制展示", 0, 0, 0)
	game.hud.update_chain(0, 0)
	game.hud.update_boss_bar(boss.hp, boss.max_hp, 2)
	await capture("chapter1")
	game.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + ".tmp"))
	print("WEAPON ROLLBACK / CH1 REGRESSION: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless" or "--capture-m2" not in OS.get_cmdline_user_args():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://docs/expansion/validation_weapon_rollback/" + label + ".png")
