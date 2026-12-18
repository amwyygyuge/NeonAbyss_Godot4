extends Node

## P2 + 伤害账本 + Boss 平衡回归：全部断言走真实 Arena/Player/HUD 接口。

const TEST_SAVE := "user://p2_regression_isolated.cfg"
const SuiteTelemetry = preload("res://tests/suite_telemetry.gd")

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor


func _ready() -> void:
	SuiteTelemetry.isolate()
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("FAIL: " + description)


func approx(a: float, b: float, tolerance: float = 0.5) -> bool:
	return absf(a - b) <= tolerance


func get_upgrade(id: String) -> Dictionary:
	for u in GameData.UPGRADES:
		if str(u["id"]) == id:
			return u
	return {}


func clean_combat() -> void:
	arena._clear_entities()
	arena._clear_combat_remnants()
	arena.combat_ledger.reset()
	arena.active_wave_event = {}
	arena._wave_event_credit_mult = 1.0
	arena._wave_event_score_mult = 1.0
	arena._boss_exec_count_in_act = 0
	player.reset_for_run()
	player.overdrive_timer = 0.0
	player.overdrive_mode = PlayerActor.OverdriveMode.NONE
	player.overdrive_meter = 0.0
	player.pos2d = Vector2.ZERO
	player.position = Vector3.ZERO
	player.invuln_timer = 0.0
	arena._hitstop_timer = 0.0
	arena._slowmo_timer = 0.0


func spawn_mob(id: String = "cyber_husk", offset: Vector2 = Vector2(80.0, 0.0)) -> EnemyActor:
	var enemy: EnemyActor = arena._spawn_enemy(id, player.pos2d + offset, 1.0)
	return enemy


func _run() -> void:
	SaveManager.profile_path = TEST_SAVE
	SaveManager.combat_tutorial_completed = true
	SaveManager.active_protocols.clear()
	SaveManager.assist_mode = false

	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game._start_run()
	game.set_process(false)
	arena.set_process(false)

	_test_ledger()
	_test_boss_balance()
	_test_revive_and_tentacle()
	_test_archetypes()
	_test_resonance()
	_test_wave_events()
	_test_opening_cards()
	_test_pool_and_reroll()
	_test_assist_steps()
	_test_bomber_threat()
	_test_bomber_interrupts()
	_test_arena_combo_and_result()

	print("P2 / TELEMETRY / BOSS BALANCE: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func _test_ledger() -> void:
	var ledger: CombatLedger = CombatLedger.new()
	ledger.record_damage(CombatLedger.SOURCE_KATANA_SLASH, 100.0)
	ledger.record_damage(CombatLedger.SOURCE_KATANA_SLASH, 50.0, true)
	ledger.record_damage(CombatLedger.SOURCE_EXECUTION, 25.0, true)
	ledger.record_boss_start(10.0)
	ledger.record_boss_act(2, 22.0)
	ledger.record_boss_act(3, 35.0)
	ledger.record_boss_kill(50.0, true)
	ledger.record_boss_execution()
	var summary: Dictionary = ledger.to_summary()
	check(approx(float(summary["total_damage"]), 175.0, 0.01), "ledger sums total damage")
	check(approx(float(summary["boss_total_damage"]), 75.0, 0.01), "ledger sums boss-only damage")
	check(approx(float(summary["damage_by_source"][CombatLedger.SOURCE_KATANA_SLASH]), 150.0, 0.01), "ledger groups by source")
	check(approx(float(summary["boss_duration_by_act"]["1"]), 12.0, 0.01), "ledger closes boss act 1 at act 2")
	check(approx(float(summary["boss_duration_by_act"]["2"]), 13.0, 0.01), "ledger closes boss act 2 at act 3")
	check(approx(float(summary["boss_duration_by_act"]["3"]), 15.0, 0.01), "ledger closes boss act 3 at kill")
	check(approx(float(summary["boss_total_sec"]), 40.0, 0.01), "ledger boss total excludes post-kill beat")
	check(int(summary["boss_executions"]) == 1, "ledger counts boss executions")
	var lines: Array[String] = CombatLedger.format_source_lines(summary["damage_by_source"], float(summary["total_damage"]), 2)
	check(lines.size() == 2 and lines[0].contains("太刀连斩") and lines[0].contains("86%"), "ledger formats ranked source contribution")

	clean_combat()
	var mob: EnemyActor = spawn_mob()
	var before: float = mob.hp
	arena._apply_damage_to_enemy(mob, 30.0, Vector2.RIGHT, false, Color.WHITE, 0.0, -1.0, 0.0, false, false, CombatLedger.SOURCE_KATANA_SLASH)
	check(approx(before - mob.hp, 30.0, 0.01), "damage entry deals expected HP loss")
	check(approx(float(arena.combat_ledger.damage_by_source.get(CombatLedger.SOURCE_KATANA_SLASH, 0.0)), 30.0, 0.01), "real damage entry feeds ledger")
	check(arena.build_combat_analysis().has("damage_by_source"), "arena exposes combat analysis snapshot")


func _test_boss_balance() -> void:
	check(approx(float(GameData.ENEMIES["boss_cthulhu_os"]["hp"]), 40000.0, 0.1), "boss base HP retuned to 40000")
	check(approx(float(GameData.ENEMIES["boss_cthulhu_os"]["stagger_max"]), 560.0, 0.1), "boss stagger bar raised to 560")
	check(CombatArena.EXEC_BOSS_STUN_SEC < 1.5 and CombatArena.EXEC_BOSS_LOCK_SEC < 1.8, "boss execution free window reduced")

	clean_combat()
	player.restore_san_state(90.0, PlayerActor.SanRoute.CYBER_SYNC)
	player.staggered_dmg_bonus = 0.40
	player.san = 90.0
	var boss: EnemyActor = arena._spawn_enemy("boss_cthulhu_os", Vector2(160.0, 0.0), 1.0)
	boss.phase_invuln_timer = 0.0
	var hp_before: float = boss.hp
	arena._apply_damage_to_enemy(boss, 1000.0, Vector2.RIGHT, false, Color.WHITE, 0.0, -1.0, 0.0, false, false, CombatLedger.SOURCE_KATANA_SLASH)
	check(approx(hp_before - boss.hp, 1000.0, 1.0), "staggered bonus does not apply to non-staggered boss")
	boss.force_stagger(2.0)
	hp_before = boss.hp
	arena._apply_damage_to_enemy(boss, 1000.0, Vector2.RIGHT, false, Color.WHITE, 0.0, -1.0, 0.0, false, false, CombatLedger.SOURCE_KATANA_SLASH)
	# 1400（血瞳 +40%）× 1.10（Boss 失衡窗口承伤） = 1540；仅当真正失衡时叠加。
	check(approx(hp_before - boss.hp, 1540.0, 2.0), "staggered bonus applies once to genuinely staggered boss")

	clean_combat()
	player.restore_san_state(90.0, PlayerActor.SanRoute.CYBER_SYNC)
	player.staggered_dmg_bonus = 0.40
	boss = arena._spawn_enemy("boss_cthulhu_os", Vector2(160.0, 0.0), 1.0)
	boss.phase_invuln_timer = 0.0
	hp_before = boss.hp
	var expected_break: float = boss.max_hp * CombatArena.EXEC_BOSS_DAMAGE_RATIO * 1.40
	arena.resolve_flash_execution(player.pos2d, boss.pos2d, boss.pos2d + Vector2.RIGHT * 48.0, boss, 1)
	check(approx(hp_before - boss.hp, expected_break, 2.0), "boss execution applies stagger bonus exactly once")
	check(int(arena.combat_ledger.boss_executions) == 1, "boss execution recorded separately in ledger")
	hp_before = boss.hp
	var second_expected: float = boss.max_hp * CombatArena.EXEC_BOSS_DAMAGE_RATIO * 1.40 * CombatArena.EXEC_BOSS_DIMINISHING
	arena.resolve_flash_execution(player.pos2d, boss.pos2d, boss.pos2d + Vector2.RIGHT * 48.0, boss, 1)
	check(approx(hp_before - boss.hp, second_expected, 2.0), "same-act boss execution damage diminishes")
	check(arena._boss_exec_count_in_act == 2, "same-act boss execution counter increments")
	var analysis: Dictionary = arena.build_combat_analysis()
	check(float(analysis.get("boss_total_sec", -1.0)) < 0.0, "boss kill time stays unset when boss is alive")


func _test_revive_and_tentacle() -> void:
	clean_combat()
	var seen_before: int = arena.telemetry._events.size() if arena.telemetry != null else 0
	player.apply_chassis_upgrade("revive_core")
	check(player.revive_available and not player.revive_used, "revive core is ready after purchase")
	player.invuln_timer = 0.0
	player.hp = 1.0
	player.take_damage(1000.0, arena, false)
	check(not player.is_dead() and player.revive_used and not player.revive_available, "lethal hit consumes revive core once")
	check(approx(player.hp, player.max_hp * 0.4, 0.5), "revive restores 40% max HP")
	var saw_revive_event: bool = false
	if arena.telemetry != null:
		for i in range(seen_before, arena.telemetry._events.size()):
			if str(arena.telemetry._events[i].get("kind", "")) == "revive_triggered":
				saw_revive_event = true
	check(saw_revive_event, "revive trigger writes revive_triggered telemetry")
	var summary: Dictionary = player.get_build_summary()
	check(bool(summary.get("revive_used", false)) and not bool(summary.get("revive_available", true)), "build summary exposes spent revive state")

	player.reset_for_run()
	arena._restore_player_build({
		"upgrade_stacks": {},
		"level": 1,
		"chassis_levels": {"revive_core": 1},
		"actions": {},
		"revive_available": false,
		"revive_used": true,
		"hp": 100.0,
	})
	check(player.revive_used and not player.revive_available, "checkpoint restore keeps revive core consumed")
	clean_combat()
	check(approx(float(GameData.WEAPONS["abyss_tentacle"]["base_damage"]), 15.0, 0.01), "abyss tentacle base damage halved from 30 to 15")


func _test_archetypes() -> void:
	clean_combat()
	var preview: Dictionary = player.preview_upgrade_san(get_upgrade("cyber_resonance_blade"), {"cyber_iai_afterimage": 2})
	check(preview.get("synergy", []).size() > 0 and str(preview["synergy"][0]).contains("激活"), "card preview announces archetype activation")

	# 太刀流派：3 层太刀卡 + 终结重斩自动追加 2 道剑气。
	clean_combat()
	player.restore_san_state(50.0, PlayerActor.SanRoute.LIMINAL)
	for i in range(3):
		player.apply_upgrade(get_upgrade("cyber_resonance_blade"))
	player.snap_chip_efficiency_to_route()
	check(player.is_archetype_active(BuildArchetypeRules.TAG_KATANA), "three effective katana stacks activate katana archetype")
	var mob: EnemyActor = spawn_mob()
	mob.hp = 5000.0
	arena._clear_combat_remnants()
	player.crit_chance = 0.0
	check(player.weapon_mount.trigger_katana_combo(3, false, false, Vector2.RIGHT, player, arena), "katana finisher starts")
	player.weapon_mount.step_pending_melee(0.30)
	var wave_count: int = 0
	for pr in arena._projectiles:
		if pr.damage_source == CombatLedger.SOURCE_KATANA_WAVE:
			wave_count += 1
	check(wave_count >= 2, "katana archetype finisher spawns two shadow waves")
	check(mob.hp < 5000.0, "katana finisher connects with target")

	# 处决流派：25% 斩杀线 + 处决后下一刀必暴。
	clean_combat()
	player.restore_san_state(50.0, PlayerActor.SanRoute.LIMINAL)
	player.apply_upgrade(get_upgrade("eldritch_blood_lens"))
	player.apply_upgrade(get_upgrade("eldritch_blood_lens"))
	player.apply_upgrade(get_upgrade("eldritch_flesh_siphon"))
	player.snap_chip_efficiency_to_route()
	check(player.is_archetype_active(BuildArchetypeRules.TAG_EXECUTION), "three effective execution stacks activate execution archetype")
	check(approx(player.get_execute_lethal_ratio(), 0.25, 0.001), "execution archetype raises lethal threshold to 25%")
	var victim: EnemyActor = spawn_mob()
	victim.hp = victim.max_hp * 0.24
	victim.execute_threshold_ratio = player.get_execute_lethal_ratio()
	check(victim.can_lethal_execute(), "24% HP enemy is lethal under execution archetype")
	arena.resolve_flash_execution(player.pos2d, victim.pos2d, victim.pos2d + Vector2.RIGHT * 48.0, victim, 1)
	check(not arena._enemies.has(victim), "lethal execution removes target")
	check(player.consume_execution_archetype_crit(), "execution arms guaranteed crit for next katana strike")
	check(not player.consume_execution_archetype_crit(), "execution crit is consumed once")

	# 闪避流派：完美闪避刷新冲刺冷却并延长追击。
	clean_combat()
	player.restore_san_state(50.0, PlayerActor.SanRoute.LIMINAL)
	player.apply_upgrade(get_upgrade("eldritch_shadow_thruster"))
	player.apply_upgrade(get_upgrade("eldritch_shadow_thruster"))
	player.apply_upgrade(get_upgrade("eldritch_void_echo"))
	player.snap_chip_efficiency_to_route()
	check(player.is_archetype_active(BuildArchetypeRules.TAG_DODGE), "three effective dodge stacks activate dodge archetype")
	check(player.try_phase_dash(Vector2.RIGHT, arena), "dash starts")
	player.invuln_timer = 0.0
	player.take_damage(10.0, arena, false)
	check(approx(player._dash_cd_timer, 0.0, 0.001), "dodge archetype refreshes dash cooldown on perfect dodge")
	check(player._pursuit_remaining > PlayerActor.PURSUIT_DURATION, "dodge archetype extends pursuit window")
	player.fire_rate_mult = 3.0
	player.crit_chance = 1.0
	check(player.get_effective_attack_speed() <= PlayerActor.ATTACK_SPEED_CAP + 0.001, "attack speed is capped at 1.55")
	check(player.get_effective_crit_chance() <= PlayerActor.CRIT_CHANCE_CAP + 0.001, "crit chance is capped at 66%")


func _test_resonance() -> void:
	clean_combat()
	player.restore_san_state(50.0, PlayerActor.SanRoute.LIMINAL)
	var mob: EnemyActor = spawn_mob()
	mob.hp = 5000.0
	var hp_before: float = mob.hp
	player.add_resonance_stack(arena)
	player.add_resonance_stack(arena)
	check(player.resonance_stacks == 2 and approx(mob.hp, hp_before, 0.01), "liminal route accumulates resonance without early pulse")
	player.add_resonance_stack(arena)
	check(player.resonance_stacks == 0, "third resonance stack consumes and fires pulse")
	check(mob.hp < hp_before, "resonance pulse damages nearby enemies")
	check(float(arena.combat_ledger.damage_by_source.get(CombatLedger.SOURCE_RESONANCE_PULSE, 0.0)) > 0.0, "resonance pulse is attributed in ledger")
	player.restore_san_state(10.0, PlayerActor.SanRoute.ABYSS_FRENZY)
	player.add_resonance_stack(arena)
	check(player.resonance_stacks == 0, "non-liminal routes cannot accumulate resonance")


func _test_wave_events() -> void:
	var first: String = str(WaveEventRules.event_for_wave(12345, 3, 6).get("id", ""))
	var again: String = str(WaveEventRules.event_for_wave(12345, 3, 6).get("id", ""))
	check(first != "" and first == again, "wave event is deterministic for seed and wave")
	check(WaveEventRules.event_for_wave(12345, 1, 6).is_empty() and WaveEventRules.event_for_wave(12345, 7, 6).is_empty(), "wave 1 and boss wave have no random event")
	var adjacent_same: bool = false
	for wave in range(2, 6):
		if str(WaveEventRules.event_for_wave(12345, wave, 6).get("id", "")) == str(WaveEventRules.event_for_wave(12345, wave + 1, 6).get("id", "")):
			adjacent_same = true
	check(not adjacent_same, "consecutive wave events do not repeat")

	clean_combat()
	arena.run_seed = 12345
	arena.director.wave_number = 2
	arena._apply_wave_event()
	var evt: Dictionary = arena.active_wave_event
	check(not evt.is_empty(), "arena draws a wave event for wave 2")
	check(approx(player.wave_event_overdrive_mult, float(evt.get("overdrive_mult", 1.0)), 0.001), "overdrive event modifier applied")
	check(approx(player.wave_event_stagger_mult, float(evt.get("stagger_mult", 1.0)), 0.001), "stagger event modifier applied")
	check(approx(player.wave_event_parry_add, float(evt.get("parry_add", 0.0)), 0.001), "parry event modifier applied")
	arena.director.wave_number = 1
	arena._apply_wave_event()
	check(arena.active_wave_event.is_empty() and approx(player.wave_event_overdrive_mult, 1.0, 0.001), "wave 1 resets wave event modifiers")

	clean_combat()
	arena.director.wave_number = 2
	arena.active_wave_event = {}
	var base_mob: EnemyActor = spawn_mob()
	var base_hp: float = base_mob.max_hp
	arena._clear_entities()
	arena.active_wave_event = WaveEventRules.event_by_id("bounty")
	var bounty_mob: EnemyActor = spawn_mob()
	check(approx(bounty_mob.max_hp, base_hp * 1.12, 1.0), "bounty event multiplies spawned enemy HP")


func _test_opening_cards() -> void:
	const VISIBLE_EFFECTS := ["weapon_upgrade", "iai_extra_waves", "parry_lightning", "dash_nova"]
	const MODES := ["cyber", "eldritch", "mixed"]
	const ROLLS := 3
	for mode in MODES:
		var previous: Array[String] = []
		for roll in range(ROLLS):
			var choices := UpgradePoolPolicy.draw_choices(GameData.UPGRADES, {
				"mode": mode, "avoid": previous, "is_opening": true,
			})
			var ids: Array[String] = []
			var effects := {}
			for card in choices:
				check(not ids.has(card.id) and not previous.has(card.id), "opening %s roll %d offers fresh cards" % [mode, roll])
				check(mode == "mixed" or card.faction == mode, "opening respects terminal faction")
				ids.append(card.id)
				effects.merge(card.effect)
			var has_ability := VISIBLE_EFFECTS.any(func(key: String) -> bool: return effects.has(key))
			check(ids.size() == 3 and has_ability, "first choice and rerolls offer a visible ability")
			previous = ids


func _test_pool_and_reroll() -> void:
	var sample: Array[Dictionary] = [
		{"id": "c", "faction": "cyber", "tag": "太刀流派"},
		{"id": "e", "faction": "eldritch", "tag": "闪避流派"},
	]
	var filtered: Array[Dictionary] = UpgradePoolPolicy.filter_candidates(sample, "mixed", 1.0, 0.0)
	check(filtered.size() == 1 and str(filtered[0]["faction"]) == "cyber", "mixed pool filters 0%-efficiency faction")
	check(UpgradePoolPolicy.filter_candidates(sample, "cyber", 1.0, 0.0).size() == 2, "pure terminal pool is not filtered")

	clean_combat()
	player.restore_san_state(10.0, PlayerActor.SanRoute.ABYSS_FRENZY)
	player.snap_chip_efficiency_to_route()
	game._pending_reward_pools.clear()
	game._pending_reward_pools.append("mixed")
	arena.shop_mgr.abyss_credits = 0
	game._open_next_upgrade_modal()
	check(game._upgrade_rerolls_left == 1, "each offering starts with one reroll")
	check(game._current_choices.size() == 3, "offering still has three choices")
	var all_eldritch: bool = true
	var first_offer_ids: Array[String] = []
	for choice in game._current_choices:
		first_offer_ids.append(str(choice.get("id", "")))
		if str(choice.get("faction", "")) != "eldritch":
			all_eldritch = false
	check(all_eldritch, "abyss build only sees live eldritch cards in mixed offering")
	check(game.hud._upgrade_reroll_btn != null, "upgrade panel exposes a reroll button")
	game._levelup_lock_timer = 0.0
	game._on_upgrade_reroll()
	check(game._upgrade_rerolls_left == 0 and game._current_choices.size() == 3, "reroll refreshes choices once")
	var second_offer_ids: Array[String] = []
	for choice in game._current_choices:
		second_offer_ids.append(str(choice.get("id", "")))
	var overlaps_first: bool = false
	for card_id in second_offer_ids:
		if first_offer_ids.has(card_id):
			overlaps_first = true
	check(not overlaps_first, "free reroll avoids repeating the previous offering when alternatives exist")
	game._on_upgrade_reroll()
	check(game._upgrade_rerolls_left == 0 and arena.shop_mgr.abyss_credits == 0, "paid reroll is rejected without credits")
	arena.shop_mgr.add_credits(100, false)
	var credits_before: int = arena.shop_mgr.abyss_credits
	game._levelup_lock_timer = 0.0
	game._on_upgrade_reroll()
	check(arena.shop_mgr.abyss_credits == credits_before - UpgradePoolPolicy.PAID_REROLL_BASE_COST, "paid reroll spends the configured base cost")
	check(game._upgrade_reroll_cost == UpgradePoolPolicy.PAID_REROLL_BASE_COST + UpgradePoolPolicy.PAID_REROLL_STEP_COST, "paid reroll cost escalates after use")
	check(game._current_choices.size() == 3, "paid reroll still refreshes three choices")
	check(game.state == game.GameState.LEVEL_UP, "game stays on the card offering after reroll")
	game._levelup_lock_timer = 0.0
	game._on_upgrade_chosen(game._current_choices[0])
	check(game.state == game.GameState.PLAYING, "choosing after reroll resumes gameplay")


func _test_assist_steps() -> void:
	check(is_equal_approx(SaveManager.assist_damage_mult_for(0), 0.70), "assist mode starts at 30% damage reduction")
	check(is_equal_approx(SaveManager.assist_damage_mult_for(2), 0.60), "assist reduction steps down 5% per consecutive defeat")
	check(is_equal_approx(SaveManager.assist_damage_mult_for(20), 0.50), "assist reduction caps at 50%")
	clean_combat()
	player.san = 50.0
	player._san_route = PlayerActor.SanRoute.LIMINAL
	player.assist_mode = true
	SaveManager.assist_mode = true
	SaveManager.assist_defeats = 2
	check(approx(player.get_effective_damage_taken_mult(), 0.60, 0.001), "player damage taken uses the stepped assist multiplier")
	SaveManager.assist_defeats = 0
	SaveManager.assist_mode = false
	player.assist_mode = false


const BOMBER := "neon_bomber"
const FRAME := 0.016
const TRIGGER_POS := Vector2(190.0, 0.0)


func _ignite_bomber(offset: Vector2) -> EnemyActor:
	var enemy := spawn_mob(BOMBER, offset)
	enemy.step_enemy(FRAME, player.pos2d, 0.0, arena)
	check(enemy.telegraph_kind == EnemyActor.RED_STRIKE and enemy.telegraph_timer > 0.0, "bomber ignites with an unblockable warning")
	return enemy


func _test_bomber_threat() -> void:
	clean_combat()
	var initial_hp := player.hp
	var credits_before := arena.shop_mgr.abyss_credits
	var score_before := arena.score
	var bomber := _ignite_bomber(TRIGGER_POS)
	var peer := spawn_mob(BOMBER, Vector2.RIGHT * 70.0)
	var mob := spawn_mob()
	mob.hp = 1.0
	var departure := bomber.pos2d
	for frame in range(34):
		bomber.step_enemy(FRAME, player.pos2d, 0.0, arena)
	check(bomber.pos2d.distance_to(player.pos2d) < departure.distance_to(player.pos2d), "lit bomber rushes the player")
	check(player.hp == initial_hp and arena.sweep_active_parry(player.pos2d, 46.0) == 0, "fuse does not inflict contact damage or grant a parry")
	var survives := bomber.step_enemy(bomber.telegraph_timer + FRAME, player.pos2d, 0.0, arena)
	check(not survives and player.hp < initial_hp, "staying inside the blast consumes the bomber and damages the player")
	check(mob.hp == 1.0 and mob.stagger == 0.0 and peer.hp == peer.max_hp and peer.telegraph_timer == 0.0, "blast does not harm enemies, stagger them or ignite another bomber")
	check(arena.score == score_before and arena.shop_mgr.abyss_credits == credits_before and arena.combat_ledger.arena_combo_count == 0, "self destruction awards no score, money or environmental combo")

	clean_combat()
	bomber = _ignite_bomber(TRIGGER_POS)
	bomber.step_enemy(0.55, player.pos2d, 0.0, arena)
	player.pos2d = Vector2.UP * 300.0
	bomber.step_enemy(bomber.telegraph_timer + FRAME, player.pos2d, 0.0, arena)
	check(player.hp == initial_hp, "leaving the locked blast radius avoids the explosion")


func _test_bomber_interrupts() -> void:
	clean_combat()
	var bomber := _ignite_bomber(Vector2.RIGHT * 75.0)
	var initial_hp := player.hp
	arena.fire_rail_laser(player.pos2d, Vector2.RIGHT, 400.0, 30.0, 60.0, false, 150.0)
	check(bomber.is_staggered() and bomber.telegraph_timer == 0.0 and bomber.hp < bomber.max_hp, "rail deals direct damage and disarms the fuse")
	bomber.step_enemy(1.0, player.pos2d, 0.0, arena)
	check(player.hp == initial_hp and arena._hazards.is_empty(), "interrupted fuse leaves no delayed blast")
	clean_combat()
	bomber = _ignite_bomber(Vector2.RIGHT * 75.0)
	arena.perform_melee_slash(player.pos2d, Vector2.RIGHT, 110.0, PI, 1.0, 35.0, false, Color.WHITE, Color.GOLD, true, 22.0, true, "heavy")
	check(bomber.hp < bomber.max_hp and bomber.telegraph_timer > 0.0, "heavy slash deals ordinary damage without launching the bomber")
	arena._apply_damage_to_enemy(bomber, bomber.max_hp, Vector2.RIGHT, false, Color.WHITE)
	check(not arena._enemies.has(bomber) and arena._hazards.is_empty() and player.hp == initial_hp, "killing a lit bomber is safe")


func _test_arena_combo_and_result() -> void:
	clean_combat()
	player.restore_san_state(90.0, PlayerActor.SanRoute.CYBER_SYNC)
	const STAGE_PLUGIN := "ch1_cthulhu"
	var chapter := arena.mechanics.find_plugin(STAGE_PLUGIN) as Ch1CthulhuMechanics
	chapter.spawn_canister(Vector2(160.0, 0.0))
	var mob1: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(190.0, 20.0), 1.0)
	var mob2: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(190.0, -20.0), 1.0)
	mob1.hp = 1.0
	mob2.hp = 1.0
	var credits_before: int = arena.shop_mgr.abyss_credits
	var score_before: int = arena.score
	chapter._detonate_canister(chapter.canisters.size() - 1, arena)
	check(arena.combat_ledger.arena_combo_count >= 1 and arena.shop_mgr.abyss_credits > credits_before, "canister kills grant arena combo bonus")
	check(arena.score > score_before, "arena combo grants score")
	check(arena.combat_ledger.environment_kills >= 1, "canister kills count as environment kills")

	var result_summary: Dictionary = {
		"grade_label": "甲",
		"run_mode": "standard",
		"combat_analysis": {
			"damage_by_source": {
				CombatLedger.SOURCE_KATANA_SLASH: 900.0,
				CombatLedger.SOURCE_EXECUTION: 100.0,
			},
			"total_damage": 1000.0,
			"boss_total_sec": 50.0,
			"boss_duration_by_act": {"1": 10.0, "2": 15.0, "3": 25.0},
			"boss_executions": 3,
			"arena_combo_count": 2,
			"environment_kills": 4,
			"arena_combo_bonus_credits": 13,
			"archetypes": ["★ 太刀·终结剑势：终结重斩必定暴击"],
		},
	}
	game.hud.show_result(true, 120.0, 12, 5000, 7, 50.0, 5, 4, 7, 7, result_summary)
	var result_text: String = game.hud._result_body.text
	check(result_text.contains("伤害构成") and result_text.contains("太刀连斩"), "result screen displays damage source breakdown")
	check(result_text.contains("首领 50.0 秒") and result_text.contains("处决 3 次"), "result screen displays boss act times and executions")
	check(result_text.contains("场地连锁 2 次"), "result screen displays arena combo summary")
	check(result_text.contains("太刀·终结剑势"), "result screen displays active archetype")
	get_tree().paused = false
