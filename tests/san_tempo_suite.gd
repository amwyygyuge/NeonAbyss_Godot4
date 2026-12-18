extends Node

## SAN Dual-Route Tempo & 7-Cyber / 7-Eldritch Balance Regression Suite.
## Verifies Plan-B world_scale, hysteresis, firewall, no-attack-speed cyber cards,
## high-tempo eldritch cards, drone slow & symmetric Wave-6 terminals.

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor
const TEST_SAVE := "user://san_tempo_regression_isolated.cfg"
const SuiteTelemetry = preload("res://tests/suite_telemetry.gd")


func _ready() -> void:
	SuiteTelemetry.isolate()
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("FAIL: " + description)


func get_upgrade(id: String) -> Dictionary:
	for u in GameData.UPGRADES:
		if str(u["id"]) == id:
			return u
	return {}


## 以固定步长空跑 1.5s 的神经重构，返回收敛结果与中途采样；用于对比 30/60/120fps。
func _simulate_route_flip(step: float, card: Dictionary) -> Dictionary:
	clean_combat()
	player.apply_upgrade(card) # 50 -> 65 CYBER_SYNC
	# 悬在滞回带内再翻回 LIMINAL，验的是重构本身，不是路由判定。
	player.san = 57.0
	player._san_route = PlayerActor.SanRoute.LIMINAL
	player._last_san_tier = PlayerActor.SanRoute.LIMINAL
	player._chip_eff_cyber = 1.0
	player._chip_eff_eldritch = 0.0
	# 属性按 CYBER 满效写好，再让重构把它拉回 LIMINAL，收敛后必须看到新数值。
	player._recompute_upgrade_stats()
	var stale_multi: float = player.sidearm_dmg_mult
	var elapsed: float = 0.0
	var mid_cyber: float = -1.0
	while elapsed < 1.5 - 0.0001:
		player._step_chip_efficiency(step)
		elapsed += step
		if mid_cyber < 0.0 and elapsed >= 0.75 - step * 0.5 and elapsed <= 0.75 + step * 0.5:
			mid_cyber = player.get_faction_chip_efficiency("cyber")
	return {
		"cyber": player.get_faction_chip_efficiency("cyber"),
		"eldritch": player.get_faction_chip_efficiency("eldritch"),
		"applied_cyber": player._applied_chip_eff_cyber,
		"applied_eldritch": player._applied_chip_eff_eldritch,
		"mid_cyber": player.get_faction_chip_efficiency("cyber") if mid_cyber < 0.0 else mid_cyber,
		"stale_multi": stale_multi,
		"multi": player.sidearm_dmg_mult,
	}


func _collect_card_text(root: Control) -> String:
	var parts := PackedStringArray()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Label:
			parts.append((node as Label).text)
		for child in node.get_children():
			stack.append(child)
	return "\n".join(parts)


func clean_combat() -> void:
	arena._clear_entities()
	player.reset_for_run()
	# reset_for_run 不清超频：上一段测试残留的 HYPERCLOCK 会污染路线判定。
	player.overdrive_timer = 0.0
	player.overdrive_mode = PlayerActor.OverdriveMode.NONE
	player.overdrive_meter = 0.0
	player.pos2d = Vector2.ZERO
	player.position = Vector3.ZERO
	player.invuln_timer = 0.0
	arena._hitstop_timer = 0.0
	arena._slowmo_timer = 0.0


func _test_combat_drift() -> void:
	clean_combat()
	player.apply_upgrade(get_upgrade("cyber_parry_arc"))
	for _i in range(12):
		player.on_parry_success()
	check(player.san > 75.0 and player.san < 85.0, "a dozen parries after a Cyber pick still leave room for another chip")
	var before_slice: float = player.san
	arena.spawn_projectile(Vector2(55, 0), Vector2.LEFT, 1.0, 1.0, Color.RED, false, 4.0, 0, 3.0, false, 0.0)
	arena.perform_melee_slash(Vector2.ZERO, Vector2.RIGHT, 92.0, 1.5, 1.0, 20.0, false, Color.CYAN, Color.WHITE, true)
	check(player.san > before_slice and player.san < before_slice + 0.4, "slicing a bullet near the Cyber extreme gives a small SAN gain")
	var before_chip: float = player.san
	player.apply_upgrade(get_upgrade("cyber_gunblade_core"))
	check(is_equal_approx(player.san, before_chip + 15.0), "deliberate picks keep their full SAN swing near the extreme")

	clean_combat()
	player.restore_san_state(35.0)
	for _i in range(12):
		player.invuln_timer = 0.0
		player.take_damage(1.0, arena, false)
	check(player.san > 18.0 and player.san < 24.0, "repeated direct hits deepen Frenzy without bottoming out")
	for start in [80.0, 20.0]:
		clean_combat()
		player.restore_san_state(start)
		player.fill_overdrive()
		player.queue_action_press(PlayerActor.PRESS_OVERDRIVE)
		player.step_player(0.016, arena)
		check(is_equal_approx(player.san, 81.6 if start > 50.0 else 17.6), "both overdrives respect the remaining SAN headroom at %d" % start)

	clean_combat()
	player.restore_san_state(80.0)
	player.take_damage(1.0, arena, false)
	check(is_equal_approx(player.san, 80.0) and player._cyber_firewall_cd > 0.0, "damping keeps the first direct hit eligible for Firewall")
	player.invuln_timer = 0.0
	player.take_damage(1.0, arena, false)
	check(is_equal_approx(player.san, 78.0), "reversing direction after Firewall uses the center rate")
	player.restore_san_state(99.9)
	player.on_parry_success()
	check(is_equal_approx(player.san, 100.0), "sustained combat can still reach maximum SAN")
	player.restore_san_state(0.1)
	player.invuln_timer = 0.0
	player.take_damage(1.0, arena, false)
	check(is_zero_approx(player.san), "sustained combat can still reach zero SAN")


func _test_route_actions() -> void:
	clean_combat()
	player.restore_san_state(80.0)
	player.weapon_mount.melee_cooldown = 0.3
	player.weapon_mount.sidearm_cooldown = 0.5
	player.on_parry_success(arena)
	player.sidearm_ammo = 0.0
	check(player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena), "Cyber parry immediately fires through cooldown and an empty magazine")
	player.weapon_mount.sidearm_cooldown = 0.0
	check(not player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena), "one parry buys exactly one free countershot")
	player.weapon_mount.melee_cooldown = 0.3
	player.on_parry_success(arena)
	check(player.weapon_mount.trigger_katana_combo(1, false, false, Vector2.RIGHT, player, arena), "Cyber parry cancels melee recovery for an immediate blade counter")
	player.sidearm_ammo = 0.0
	check(not player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena), "a blade counter spends the same free-shot opportunity")

	clean_combat()
	player.overdrive_mode = PlayerActor.OverdriveMode.HYPERCLOCK
	player.overdrive_timer = 2.0
	player.on_parry_success(arena)
	player.sidearm_ammo = 0.0
	check(not player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena), "Hyperclock alone does not borrow Cyber's ammo waiver")

	for thrust in [false, true]:
		clean_combat()
		player.restore_san_state(25.0)
		if thrust:
			player.unlock_run_action("act_dash_thrust")
		player.try_phase_dash(Vector2.RIGHT, arena)
		player.step_player(PlayerActor.PHASE_DASH_DURATION, arena)
		arena._spawn_enemy("cyber_husk", player.pos2d + Vector2.RIGHT * 36.0, 1.0)
		var remaining: float = player._dash_cd_timer - 0.01
		player.queue_melee_attack()
		player.step_player(0.01, arena)
		player.weapon_mount.step_pending_melee(0.1)
		check(is_equal_approx(player._dash_cd_timer, remaining * 0.5), "Abyss rush halves remaining dash cooldown on hit, thrust=%s" % str(thrust))
		player.on_melee_hit(arena)
		check(is_equal_approx(player._dash_cd_timer, remaining * 0.5), "the same dash cannot refund multiple hits")

	clean_combat()
	player.restore_san_state(25.0)
	player.try_phase_dash(Vector2.RIGHT, arena)
	player.step_player(PlayerActor.PHASE_DASH_DURATION, arena)
	player.step_player(PlayerActor.DASH_FOLLOWUP_WINDOW + 0.01, arena)
	var late_cd: float = player._dash_cd_timer
	player.on_melee_hit(arena)
	check(late_cd > 0.0 and is_equal_approx(player._dash_cd_timer, late_cd), "a late melee hit cannot refund a missed rush")


func _run() -> void:
	SaveManager.profile_path = TEST_SAVE
	SaveManager.combat_tutorial_completed = true
	SaveManager.active_protocols.clear()
	SaveManager.assist_mode = false

	# --- 1. 7 Cyber vs 7 Eldritch symmetry & zero attack speed on Cyber cards ---
	var cyber_cnt: int = 0
	var eldritch_cnt: int = 0
	var cyber_has_haste: bool = false
	var cyber_san_ok: bool = true
	var eldritch_san_ok: bool = true
	for u in GameData.UPGRADES:
		var fac: String = str(u.get("faction", ""))
		var eff: Dictionary = u.get("effect", {})
		var sd: float = float(u.get("san_delta", 0.0))
		if fac == "cyber":
			cyber_cnt += 1
			if float(eff.get("fire_rate_mult", 0.0)) > 0.0:
				cyber_has_haste = true
			if sd < 15.0:
				cyber_san_ok = false
		elif fac == "eldritch":
			eldritch_cnt += 1
			if sd > -16.0:
				eldritch_san_ok = false
	check(cyber_cnt == 7 and eldritch_cnt == 7, "upgrade pool is symmetric 7 Cyber vs 7 Eldritch")
	check(not cyber_has_haste, "all Cyber cards removed attack-speed bonuses")
	check(cyber_san_ok and eldritch_san_ok, "Cyber (+15..+24) and Eldritch (-16..-24) SAN deltas are symmetric")

	# --- 1b. 卡面数值行单一来源：effect key 全覆盖、无死元数据、无手写 desc ---
	var missing_meta: Array[String] = []
	var used_keys: Dictionary = {}
	for u in GameData.UPGRADES:
		var eff: Dictionary = u.get("effect", {})
		for k in eff.keys():
			used_keys[str(k)] = true
			if not UpgradeStatMeta.STATS.has(str(k)):
				missing_meta.append("%s:%s" % [str(u["id"]), str(k)])
	check(missing_meta.is_empty(), "every upgrade effect key has a stat-meta row: " + str(missing_meta))
	var unused_meta: Array[String] = []
	for k in UpgradeStatMeta.STATS.keys():
		if not used_keys.has(str(k)):
			unused_meta.append(str(k))
	check(unused_meta.is_empty(), "no dead stat-meta rows: " + str(unused_meta))

	var with_desc: Array[String] = []
	var san_leak: Array[String] = []
	var row_overflow: Array[String] = []
	for u in GameData.UPGRADES:
		if u.has("desc"):
			with_desc.append(str(u["id"]))
		var gains: int = 0
		var costs: int = 0
		for group in UpgradeDetailFormatter.groups_for(u):
			for row in group.rows:
				if row.label == "理智" or row.value_text.contains("理智"):
					san_leak.append(str(u["id"]))
				if row.tone == UpgradeStatMeta.Tone.BUFF:
					gains += 1
				elif row.tone == UpgradeStatMeta.Tone.COST:
					costs += 1
		if gains > 4 or costs > 2:
			row_overflow.append(str(u["id"]))
	check(with_desc.is_empty(), "upgrade cards have no hand-written desc (effect is the only source): " + str(with_desc))
	check(san_leak.is_empty(), "SAN is not repeated as a stat row (header chip only): " + str(san_leak))
	check(row_overflow.is_empty(), "card rows stay within 4 gain / 2 cost lines: " + str(row_overflow))

	var gunblade_rows := PackedStringArray()
	for group in UpgradeDetailFormatter.groups_for(get_upgrade("cyber_gunblade_core")):
		for row in group.rows:
			gunblade_rows.append("%s %s" % [row.label, row.value_text])
	check(
		gunblade_rows.has("副手伤害 +30%") and gunblade_rows.has("穿透 +1") and gunblade_rows.has("移速 -5%"),
		"gunblade card renders labelled rows instead of one number pile"
	)
	check(UpgradeDetailFormatter.san_text(get_upgrade("cyber_parry_arc")) == "理智 +15", "SAN chip carries sign once")
	check(
		UpgradeDetailFormatter.compact_line(get_upgrade("cyber_gunblade_core"), 2, "激活").contains("｜代价：移速 -5%"),
		"build-panel compact line marks costs explicitly"
	)

	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game.set_process(false)
	arena.set_process(false)
	game._start_run()
	arena.set_process(false)

	# --- 2. Wave 6 symmetric pre-boss terminals ---
	arena.director.wave_number = arena.director.total_waves - 1
	var w6_terms: Array[Dictionary] = arena.director.generate_inter_wave_terminals()
	var w6_ids: Array[String] = []
	for t in w6_terms:
		w6_ids.append(str(t["terminal_id"]))
	check(
		w6_ids.has("cyber_overclock_vault") and w6_ids.has("supply_cache") and w6_ids.has("blood_sacrifice"),
		"Wave 6 offers symmetric Cyber Vault / Supply / Blood Sacrifice terminals"
	)

	# --- 3. Hysteresis SAN zones + Plan B world_scale + Token caps ---
	clean_combat()
	check(player.get_san_route() == PlayerActor.SanRoute.LIMINAL, "start SAN 50 is LIMINAL transition zone")
	check(is_equal_approx(player.get_san_world_scale(), 1.0), "LIMINAL world_scale is 1.0")
	check(is_equal_approx(player.get_effective_attack_speed(), 1.0), "LIMINAL attack speed is 1.0")
	var liminal_melee_cap: int = arena._get_attack_token_cap(false)
	var liminal_ranged_cap: int = arena._get_attack_token_cap(true)

	player.modify_san(15.0, true) # 50 -> 65 (enter CYBER_SYNC >= 65, exit < 58)
	player.snap_chip_efficiency_to_route()

	check(player.is_cyber_sync() and is_equal_approx(player.get_san_world_scale(), 0.88), "SAN 65 enters CYBER_SYNC with 0.88x world_scale")
	check(is_equal_approx(player.get_effective_attack_speed(), 0.92), "CYBER_SYNC uses 0.92x deliberate attack tempo")
	check(is_equal_approx(player.get_effective_stagger_mult(), 1.30), "CYBER_SYNC grants 1.30x stagger")
	check(arena._get_attack_token_cap(false) == maxi(1, liminal_melee_cap - 1), "CYBER_SYNC lowers melee token cap")
	check(arena._get_attack_token_cap(true) == maxi(1, liminal_ranged_cap - 1), "CYBER_SYNC lowers ranged token cap")
	check(is_equal_approx(float(player.get_build_summary()["crit_chance"]), player.get_effective_crit_chance()), "build summary crit_chance matches effective crit_chance")

	# Hysteresis check on CYBER_SYNC: drop to 58 stays CYBER_SYNC; drop to 57 exits to LIMINAL
	player.modify_san(-7.0, true) # 65 -> 58
	player.snap_chip_efficiency_to_route()
	check(player.is_cyber_sync(), "CYBER_SYNC hysteresis holds at SAN 58 (> 57)")
	player.modify_san(-1.0, true) # 58 -> 57
	player.snap_chip_efficiency_to_route()
	check(player.get_san_route() == PlayerActor.SanRoute.LIMINAL, "CYBER_SYNC exits to LIMINAL below 58")

	# Enter ABYSS_FRENZY (<= 35) & Hysteresis check
	player.modify_san(-22.0, true) # 57 -> 35
	player.snap_chip_efficiency_to_route()
	check(player.is_abyss_frenzy() and is_equal_approx(player.get_san_world_scale(), 1.06), "SAN 35 enters ABYSS_FRENZY with 1.06x world_scale")
	check(is_equal_approx(player.get_effective_attack_speed(), 1.22), "ABYSS_FRENZY boosts attack speed to 1.22x")
	check(is_equal_approx(player.get_effective_speed(), player.move_speed * 1.18), "ABYSS_FRENZY boosts move speed to 1.18x")
	check(is_equal_approx(player.get_effective_dash_cooldown(), player.dash_cooldown * 0.80), "ABYSS_FRENZY reduces dash CD by 20%")
	check(arena._get_attack_token_cap(false) == liminal_melee_cap + 1, "ABYSS_FRENZY raises melee token cap")
	player.modify_san(5.0, true) # 35 -> 40
	player.snap_chip_efficiency_to_route()
	check(player.is_abyss_frenzy(), "ABYSS_FRENZY hysteresis holds at SAN 40 (<= 42)")
	player.modify_san(2.0, true) # 40 -> 42
	player.snap_chip_efficiency_to_route()
	check(player.is_abyss_frenzy(), "ABYSS_FRENZY hysteresis holds at SAN 42 (<= 42)")
	player.modify_san(1.0, true) # 42 -> 43
	player.snap_chip_efficiency_to_route()
	check(player.get_san_route() == PlayerActor.SanRoute.LIMINAL, "ABYSS_FRENZY exits to LIMINAL above 42")

	# --- 3b. SAN chip efficiency transitions over 1.5s instead of snapping ---
	clean_combat()
	player.san = 66.0
	player._san_route = PlayerActor.SanRoute.CYBER_SYNC
	player._last_san_tier = PlayerActor.SanRoute.CYBER_SYNC
	player._chip_eff_cyber = 1.0
	player._chip_eff_eldritch = 0.0
	player.modify_san(-9.0, true) # 66 -> 57 -> LIMINAL
	check(player.get_san_route() == PlayerActor.SanRoute.LIMINAL, "SAN 57 exits CYBER to LIMINAL")
	check(player.get_faction_chip_efficiency("cyber") > 0.95, "chip efficiency starts from the old route, not an instant cliff")
	player._step_chip_efficiency(0.375)
	check(absf(player.get_faction_chip_efficiency("cyber") - 0.75) < 0.05, "Cyber efficiency fades through the transition")
	check(absf(player.get_faction_chip_efficiency("eldritch") - 0.25) < 0.05, "Eldritch efficiency rises through the transition")
	player._step_chip_efficiency(0.375)
	check(is_equal_approx(player.get_faction_chip_efficiency("cyber"), 0.5), "Cyber efficiency settles at 50% after 1.5s")
	check(is_equal_approx(player.get_faction_chip_efficiency("eldritch"), 0.5), "Eldritch efficiency settles at 50% after 1.5s")

	# --- 4. Cyber Neural Firewall & Hyperclock (0.45x world_scale, no attack speed bonus) ---
	clean_combat()
	player.modify_san(30.0, true) # 50 -> 80 (>= 65 enters CYBER_SYNC)
	player.snap_chip_efficiency_to_route()
	check(player.is_cyber_sync() and is_equal_approx(player.san, 80.0), "SAN 80 establishes CYBER_SYNC before the Firewall test")
	player.modify_san(-6.0) # blocked by firewall!
	player.snap_chip_efficiency_to_route()
	check(is_equal_approx(player.san, 80.0), "Neural Firewall absorbs first SAN loss in CYBER_SYNC")
	player.modify_san(-6.0) # firewall on CD now
	player.snap_chip_efficiency_to_route()
	check(is_equal_approx(player.san, 74.0), "subsequent SAN loss applies while Firewall is on cooldown")

	player.overdrive_mode = PlayerActor.OverdriveMode.HYPERCLOCK
	player.overdrive_timer = 5.5
	check(is_equal_approx(player.get_san_world_scale(), 0.45), "HYPERCLOCK compresses world_scale to 0.45x")
	check(is_equal_approx(player.get_effective_attack_speed(), 0.92), "HYPERCLOCK does NOT inflate attack speed")

	# --- 5. Neural Marks (cap 2 -> 3 with prism), Parry slowmo extension & Heavy stagger mark ---
	clean_combat()
	player.modify_san(30.0, true) # 50 -> 80 CYBER_SYNC
	player.snap_chip_efficiency_to_route()
	player.apply_upgrade(get_upgrade("cyber_parry_arc"))
	player.apply_upgrade(get_upgrade("cyber_parry_prism"))
	check(player.neural_mark_max == 3, "cyber_parry_prism expands neural mark cap to 3")
	var mob: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(70, 0), 1.0)
	mob.max_hp = 5000.0
	mob.hp = 5000.0
	player.on_parry_success()
	check(player.neural_mark_charges == 2, "parry with prism grants +2 neural marks")
	arena._slowmo_timer = 0.0
	arena.on_player_parry_melee(Vector2.ZERO, mob, Vector2.RIGHT)
	check(arena._slowmo_timer >= 0.46, "CYBER_SYNC + cyber_parry_arc extends parry bullet time (>= 0.47s)")

	# Heavy melee stagger break grants +1 neural mark in CYBER_SYNC
	player.neural_mark_charges = 0
	var mob2: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(80, 0), 1.0)
	mob2.max_hp = 5000.0
	mob2.hp = 5000.0
	arena._apply_damage_to_enemy(mob2, 20.0, Vector2.RIGHT, false, Color.CYAN, mob2.max_stagger + 10.0, 100.0, 0.1, true)
	check(player.neural_mark_charges == 1, "heavy melee stagger break grants +1 neural mark in CYBER_SYNC")

	# --- 6. New Eldritch cards (Shadow Thruster & Frenzy Synapse) & Trade-offs in ABYSS_FRENZY ---
	clean_combat()
	player.modify_san(-35.0, true) # 25 -> ABYSS_FRENZY (100% eldritch chip activation)
	player.snap_chip_efficiency_to_route()
	player.snap_chip_efficiency_to_route()
	var base_spd: float = player.move_speed
	var base_dash: float = player.dash_cooldown
	player.apply_upgrade(get_upgrade("eldritch_shadow_thruster"))
	check(player.move_speed > base_spd * 1.13 and player.dash_cooldown < base_dash * 0.81, "eldritch_shadow_thruster raises move speed and cuts dash CD at 100% in ABYSS_FRENZY")
	check(is_equal_approx(player.max_guard_energy, 86.0), "eldritch_shadow_thruster trade-off reduces max_guard_energy by 14")
	var atk_before_dash: float = player.get_effective_attack_speed()
	player.try_phase_dash(Vector2.RIGHT, arena)
	check(player.get_effective_attack_speed() > atk_before_dash * 1.15, "dash triggers 1.2s attack-speed haste window")

	clean_combat()
	player.modify_san(-35.0, true) # 25 -> ABYSS_FRENZY
	player.snap_chip_efficiency_to_route()
	player.apply_upgrade(get_upgrade("eldritch_frenzy_synapse"))
	check(is_equal_approx(player.fire_rate_mult, 1.12), "eldritch_frenzy_synapse grants +12% fire rate in ABYSS_FRENZY")
	check(is_equal_approx(player.max_sidearm_ammo, PlayerActor.BASE_MAX_SIDEARM_AMMO - 12.0), "eldritch_frenzy_synapse trade-off reduces max_sidearm_ammo by 12")
	var dmg_0: float = player.get_effective_damage_mult()
	for _i in range(6):
		player.on_attack_hit_enemy()
	check(is_equal_approx(player.get_effective_damage_mult(), dmg_0 + 0.18), "6 consecutive hits stack +18% frenzy combo damage")

	# --- 8. Drone nerfed support role & mid-SAN [O] preference & cyber supply parity ---
	var slow_e: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(120, 0), 1.0)
	var spd_normal: float = slow_e.get_move_speed()
	slow_e.apply_drone_slow(1.8)
	check(is_equal_approx(slow_e.get_move_speed(), spd_normal * 0.82), "drone slow reduces enemy speed by 18%")
	check(int(GameData.WEAPONS["arc_drone"]["base_count"]) == 1 and float(GameData.WEAPONS["arc_drone"]["base_damage"]) <= 6.0, "arc_drone nerfed to 1-unit low-damage support")

	clean_combat()
	player.san = 40.0
	player._san_route = PlayerActor.SanRoute.LIMINAL
	player.apply_upgrade(get_upgrade("eldritch_blood_lens")) # san 40 -> 24 (ABYSS_FRENZY, 1 eldritch card)
	check(not player.get_preferred_overdrive_is_hyperclock(), "ABYSS_FRENZY [O] chooses Abyss Overdrive when Eldritch cards lead")

	clean_combat()
	player.guard_energy = 10.0
	player.sidearm_ammo = 10.0
	arena.shop_mgr.abyss_credits = 100
	arena.shop_mgr.shelf = [{"category": "supply", "id": "supply_san_cyber", "name": "n", "desc": "", "base_price": 30, "price": 30, "sale": false, "sold": false}]
	check(bool(arena.shop_mgr.buy_offer(0, player).get("ok", false)), "buy supply_san_cyber succeeds")
	check(is_equal_approx(player.guard_energy, player.max_guard_energy) and is_equal_approx(player.sidearm_ammo, 40.0), "supply_san_cyber refills guard and adds +30 ammo")

	# --- 9. No SAN pickup drops on kill + Route-aligned SAN economy & anti-drift guardrails ---
	_test_combat_drift()
	_test_route_actions()
	clean_combat()
	var saw_san_pickup: bool = false
	for _k in range(120):
		var victim: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(100, 0), 1.0)
		arena._on_enemy_killed(victim, Vector2.RIGHT, false)
	for pk in arena._pickups:
		if is_instance_valid(pk) and pk.kind == PickupItem.KIND_SAN:
			saw_san_pickup = true
			break
	check(not saw_san_pickup, "enemy kills never drop SAN pickups")

	# Low-SAN combat actions keep player in low-SAN (no upward drift from parry/slice/execute)
	clean_combat()
	player.modify_san(-35.0, true) # 25 -> ABYSS_FRENZY
	player.snap_chip_efficiency_to_route()
	var san_low_0: float = player.san
	player.on_parry_success()
	check(is_equal_approx(player.san, san_low_0), "parry in ABYSS_FRENZY does not raise SAN")
	var pr_cut: Projectile = arena.spawn_projectile(Vector2(55, 0), Vector2.LEFT, 1.0, 1.0, Color.RED, false, 4.0, 0, 3.0, false, 0.0)
	arena.perform_melee_slash(Vector2.ZERO, Vector2.RIGHT, 92.0, 1.5, 1.0, 20.0, false, Color.PURPLE, Color.MAGENTA, true)
	check(pr_cut not in arena._projectiles and is_equal_approx(player.san, san_low_0), "bullet slice in ABYSS_FRENZY does not raise SAN")
	var exec_t: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(90, 0), 1.0)
	exec_t.force_stagger()
	player._perform_flash_execute(exec_t, arena)
	check(is_equal_approx(player.san, san_low_0 - 0.75), "Abyss execution at SAN 15 deepens Frenzy by only 0.75")

	# 深渊 Boss 战：提高嗜血频率/治疗量，并让 Boss 处决额外回血。
	clean_combat()
	player.san = 25.0
	player.max_hp = 100.0
	player.hp = 50.0
	player._frenzy_lifesteal_cd = 0.0
	arena.director.state = RunDirector.StageState.BOSS_FIGHT
	player.try_frenzy_lifesteal(arena)
	check(is_equal_approx(player.hp, 55.0), "ABYSS boss-fight lifesteal heals 5")
	check(player._frenzy_lifesteal_cd > 1.8 and player._frenzy_lifesteal_cd < 2.1, "ABYSS boss-fight lifesteal shortens cooldown")
	var boss_exec: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(100.0, 0.0), 1.0)
	boss_exec.is_boss = true
	boss_exec.max_hp = 1000.0
	boss_exec.hp = 1000.0
	boss_exec.force_stagger()
	player._exec_cd_timer = 0.0
	player.hp = 50.0
	player._perform_flash_execute(boss_exec, arena)
	check(is_equal_approx(player.hp, 68.0), "ABYSS boss execution heals 18")
	var stagger_boss: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d + Vector2(120.0, 0.0), 1.0)
	stagger_boss.is_boss = true
	stagger_boss.max_stagger = 100.0
	stagger_boss.hp = 1000.0
	arena._apply_damage_to_enemy(stagger_boss, 1.0, Vector2.RIGHT, false, Color.WHITE, 10.0)
	check(is_equal_approx(stagger_boss.stagger, 12.5), "ABYSS boss-fight stagger is multiplied by 1.25")

	# Hyperclock 只提供战斗收益，不应在深渊路线把处决/弹反变成回 SAN 引擎。
	player.overdrive_mode = PlayerActor.OverdriveMode.HYPERCLOCK
	player.overdrive_timer = 5.5
	var san_abyss_hyper: float = player.san
	player.on_parry_success()
	check(is_equal_approx(player.san, san_abyss_hyper), "HYPERCLOCK parry in ABYSS_FRENZY does not raise SAN")
	player._exec_cd_timer = 0.0
	var exec_hyper: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(95, 0), 1.0)
	exec_hyper.force_stagger()
	player._perform_flash_execute(exec_hyper, arena)
	check(player.san < san_abyss_hyper and player.san > san_abyss_hyper - 1.5, "Abyss execution bypasses Hyperclock immunity but retains the SAN taper")
	# High-SAN continuous gaze tick is halved and does NOT burn the 8s discrete Firewall CD
	clean_combat()
	player.modify_san(30.0, true) # 50 -> 80 CYBER_SYNC
	player.snap_chip_efficiency_to_route()
	player.modify_san(-0.14) # simulated Boss gaze tick
	player.snap_chip_efficiency_to_route()
	check(is_equal_approx(player.san, 79.93) and is_equal_approx(player._cyber_firewall_cd, 0.0), "continuous gaze tick halved in CYBER_SYNC without burning Firewall CD")
	player.modify_san(-4.0) # discrete hit still blocked by Firewall!
	player.snap_chip_efficiency_to_route()
	check(is_equal_approx(player.san, 79.93) and player._cyber_firewall_cd > 0.0, "Firewall still blocks discrete SAN hit after gaze tick")

	# --- 10. Plan A State-Activated Soft Mutual Exclusion, Unlocked SAN Range & Chip Trade-offs ---
	clean_combat()
	# SAN range is NOT locked: repeated hits can push a Cyber build all the way to 0 SAN (dormant cyber chips!)
	player.apply_upgrade(get_upgrade("cyber_gunblade_core")) # +30% sidearm, -5% move speed
	player.apply_upgrade(get_upgrade("cyber_resonance_blade")) # +28% stagger, -5% fire rate
	player.snap_chip_efficiency_to_route()
	check(player.is_cyber_sync() and is_equal_approx(player.move_speed, 318.0 * 0.95), "Cyber chip move_speed -5% trade-off active in CYBER_SYNC")
	check(is_equal_approx(player.fire_rate_mult, 0.95), "cyber_resonance_blade fire_rate -5% trade-off active in CYBER_SYNC")
	player._cyber_firewall_cd = 8.0
	for _h in range(25):
		player.modify_san(-6.0)
		player.snap_chip_efficiency_to_route()
		player.snap_chip_efficiency_to_route()
	check(is_equal_approx(player.san, 0.0) and player.is_abyss_frenzy(), "SAN is NOT locked: sustained loss drops Cyber build all the way to 0")
	check(is_equal_approx(player.get_faction_chip_efficiency("cyber"), 0.0), "Cyber chips go dormant (0%) in ABYSS_FRENZY")
	check(is_equal_approx(player.sidearm_dmg_mult, 1.0) and is_equal_approx(player.move_speed, 318.0), "Dormant Cyber chips suspend both bonuses and trade-offs cleanly")

	# Eldritch chip stolen in high SAN goes dormant (cannot steal haste/speed into slow Cyber build!)
	clean_combat()
	player.modify_san(-35.0, true) # 25 -> ABYSS_FRENZY
	player.snap_chip_efficiency_to_route()
	player.apply_upgrade(get_upgrade("eldritch_frenzy_synapse")) # +12% fire_rate, -12 max ammo
	player.apply_upgrade(get_upgrade("eldritch_blood_lens")) # +8% crit, -10 max ammo
	player.apply_upgrade(get_upgrade("eldritch_whisper_frenzy")) # +8% dmg_taken
	var base_ammo_cap: float = PlayerActor.BASE_MAX_SIDEARM_AMMO
	check(is_equal_approx(player.max_sidearm_ammo, base_ammo_cap - 22.0), "two purple chips stack -22 max_sidearm_ammo trade-off in ABYSS_FRENZY")
	check(is_equal_approx(player.chip_dmg_taken_add, 0.08), "eldritch_whisper_frenzy adds +8% damage taken trade-off in ABYSS_FRENZY")
	# Pivot to LIMINAL (50% half activation)
	player.modify_san(50.0, true) # -> LIMINAL (50%)
	player.snap_chip_efficiency_to_route()
	player.snap_chip_efficiency_to_route()
	check(player.get_san_route() == PlayerActor.SanRoute.LIMINAL and is_equal_approx(player.get_faction_chip_efficiency("eldritch"), 0.5), "Eldritch chips run at 50% efficiency in LIMINAL")
	check(is_equal_approx(player.max_sidearm_ammo, base_ammo_cap - 11.0) and is_equal_approx(player.fire_rate_mult, 1.06), "LIMINAL halves both bonuses and ammo cap trade-off")
	# Pivot to CYBER_SYNC (0% dormant)
	player.modify_san(35.0, true) # -> CYBER_SYNC
	player.snap_chip_efficiency_to_route()
	check(player.is_cyber_sync() and is_equal_approx(player.get_faction_chip_efficiency("eldritch"), 0.0), "Eldritch chips go dormant (0%) in CYBER_SYNC — cannot steal haste")
	check(is_equal_approx(player.fire_rate_mult, 1.0) and is_equal_approx(player.max_sidearm_ammo, base_ammo_cap) and is_equal_approx(player.chip_dmg_taken_add, 0.0), "Dormant Eldritch chips fully restore base stats with zero drift")
	# Pivot back to ABYSS_FRENZY -> exact same stats restored
	player.modify_san(-75.0, true) # -> ABYSS_FRENZY
	player.snap_chip_efficiency_to_route()
	check(is_equal_approx(player.max_sidearm_ammo, base_ammo_cap - 22.0) and is_equal_approx(player.fire_rate_mult, 1.12), "round-trip SAN switching restores exact stats with zero drift")

	# --- 11. Tri-Form Hand-Drawn Sprite Sheet Switching (Liminal / High-SAN Cyber / Low-SAN Abyss) ---
	clean_combat()
	var loaded_forms: Dictionary = player.get_loaded_visual_forms()
	check(int(loaded_forms.get("liminal", 0)) == 7, "liminal base hero sprite bank loads all 7 animations")
	check(int(loaded_forms.get("cyber", 0)) == 7, "high-SAN cyber hero sprite bank loads all 7 animations")
	check(int(loaded_forms.get("abyss", 0)) == 7, "low-SAN abyss hero sprite bank loads all 7 animations")
	check(player.get_visual_form() == "liminal", "LIMINAL route uses liminal hand-drawn sprite set")
	check("player_cyber_" not in player._current_tex.resource_path and "player_abyss_" not in player._current_tex.resource_path, "LIMINAL binds original base sprite texture")

	player.modify_san(30.0, true) # 50 -> 80 CYBER_SYNC
	player.snap_chip_efficiency_to_route()
	check(player.get_visual_form() == "cyber", "CYBER_SYNC seamlessly switches hero sprite form to cyber")
	check("player_cyber_" in player._current_tex.resource_path, "CYBER_SYNC binds player_cyber_* hand-drawn sprite sheet")

	player.modify_san(-60.0, true) # 80 -> 20 ABYSS_FRENZY
	player.snap_chip_efficiency_to_route()
	check(player.get_visual_form() == "abyss", "ABYSS_FRENZY seamlessly switches hero sprite form to abyss")
	check("player_abyss_" in player._current_tex.resource_path, "ABYSS_FRENZY binds player_abyss_* hand-drawn sprite sheet")

	player.modify_san(30.0, true) # 20 -> 50 (LIMINAL, above the 42 Abyss exit)
	player.snap_chip_efficiency_to_route()
	check(player.get_visual_form() == "liminal", "returning to LIMINAL restores original base hero sprite sheet")

	# --- 12. 纯函数滞回边界：卡面预览与真实切换共用同一套阈值 ---
	check(PlayerActor.route_for_san(65.0) == PlayerActor.SanRoute.CYBER_SYNC and PlayerActor.route_for_san(64.99) == PlayerActor.SanRoute.LIMINAL, "CYBER entry sits exactly at SAN 65")
	check(PlayerActor.route_for_san(35.0) == PlayerActor.SanRoute.ABYSS_FRENZY and PlayerActor.route_for_san(35.01) == PlayerActor.SanRoute.LIMINAL, "ABYSS entry sits exactly at SAN 35")
	check(is_equal_approx(PlayerActor.sweep_ratio_for_san(42.0), 0.0) and is_equal_approx(PlayerActor.sweep_ratio_for_san(35.0), 1.0), "Abyss sweep ratio spans the 42 -> 35 exit band")
	check(is_equal_approx(PlayerActor.sweep_ratio_for_san(30.0), 1.0) and is_equal_approx(PlayerActor.sweep_ratio_for_san(50.0), 0.0), "Abyss sweep ratio clamps outside the band")
	check(is_equal_approx(PlayerActor.chip_efficiency_for_route(PlayerActor.SanRoute.LIMINAL, "cyber"), 0.5) and is_equal_approx(PlayerActor.chip_efficiency_for_route(PlayerActor.SanRoute.LIMINAL, "eldritch"), 0.5), "LIMINAL runs both chip factions at 50%")

	# --- 13. 芯片效率平滑：30 / 60 / 120fps 同一时刻收敛到同一档位 ---
	var cyber_card: Dictionary = get_upgrade("cyber_gunblade_core")
	var smooth_30: Dictionary = _simulate_route_flip(1.0 / 30.0, cyber_card)
	var smooth_60: Dictionary = _simulate_route_flip(1.0 / 60.0, cyber_card)
	var smooth_120: Dictionary = _simulate_route_flip(1.0 / 120.0, cyber_card)
	check(is_equal_approx(float(smooth_30["cyber"]), float(smooth_60["cyber"])) and is_equal_approx(float(smooth_60["cyber"]), float(smooth_120["cyber"])), "chip efficiency converges identically at 30/60/120fps")
	check(is_equal_approx(float(smooth_30["cyber"]), 0.5) and is_equal_approx(float(smooth_30["eldritch"]), 0.5), "flipped cards settle at the LIMINAL 50% half-activation")
	check(absf(float(smooth_30["mid_cyber"]) - float(smooth_120["mid_cyber"])) <= 0.05, "mid-transition efficiency matches within one recompute step across frame rates")
	check(absf(float(smooth_30["applied_cyber"]) - 0.5) <= 0.001 and absf(float(smooth_30["applied_eldritch"]) - 0.5) <= 0.001, "final recompute writes the settled efficiency into stats")
	check(is_equal_approx(float(smooth_30["stale_multi"]), 1.30), "full Cyber efficiency writes +30% sidearm damage first")
	check(is_equal_approx(float(smooth_30["multi"]), 1.15) and is_equal_approx(float(smooth_120["multi"]), 1.15), "settled stats reflect the new route, not a stale recompute")

	# --- 14. 卡面预测：预测 SAN / 路线 / 蓝紫芯片档位，且完全不改玩家状态 ---
	clean_combat()
	var san_before: float = player.san
	var route_before: int = player.get_san_route()
	var eff_cyber_before: float = player.get_faction_chip_efficiency("cyber")
	var eff_eldritch_before: float = player.get_faction_chip_efficiency("eldritch")
	var caps_before: float = player.max_guard_energy
	var san_card_preview: Dictionary = player.preview_upgrade_san(cyber_card)
	check(is_equal_approx(float(san_card_preview["predicted_san"]), 65.0), "preview predicts SAN 50 -> 65 for a +15 cyber card")
	check(int(san_card_preview["route"]) == PlayerActor.SanRoute.CYBER_SYNC and bool(san_card_preview["route_changed"]), "preview predicts the Cyber Sync crossing")
	check(is_equal_approx(player.san, san_before) and player.get_san_route() == route_before, "preview does not write SAN or route")
	check(is_equal_approx(player.get_faction_chip_efficiency("cyber"), eff_cyber_before) and is_equal_approx(player.get_faction_chip_efficiency("eldritch"), eff_eldritch_before), "preview does not move chip efficiency")
	check(is_equal_approx(player.max_guard_energy, caps_before), "preview does not recompute upgrade stats")

	# 已装蓝卡 + 紫卡时，预测必须把「当前构筑影响」一并摆出：蓝卡激活、紫卡休眠。
	clean_combat()
	player.modify_san(30.0, true) # 50 -> 80 CYBER_SYNC
	player.apply_upgrade(get_upgrade("eldritch_blood_lens")) # 80 -> 64
	player.modify_san(16.0, true) # 64 -> 80, rebuild the Cyber hold
	player.apply_upgrade(get_upgrade("cyber_parry_arc")) # 80 -> 95
	player.snap_chip_efficiency_to_route()
	check(is_equal_approx(player.get_faction_chip_efficiency("eldritch"), 0.0) and is_equal_approx(player.get_faction_chip_efficiency("cyber"), 1.0), "Cyber build runs blue at 100% and purple dormant")
	var abyss_preview: Dictionary = player.preview_upgrade_san(get_upgrade("eldritch_void_echo"), {"eldritch_blood_lens": 1, "cyber_parry_arc": 1})
	check(is_equal_approx(float(abyss_preview["predicted_san"]), 77.0), "preview keeps the across-the-boundary SAN exact (95 - 18)")
	check(int(abyss_preview["route"]) == PlayerActor.SanRoute.CYBER_SYNC and not bool(abyss_preview["route_changed"]), "preview honours hysteresis: dropping to 77 stays Cyber Sync")
	var purple_chip: Dictionary = {}
	var blue_chip: Dictionary = {}
	for chip in abyss_preview["chips"]:
		if str(chip["faction"]) == "eldritch":
			purple_chip = chip
		else:
			blue_chip = chip
	check(is_equal_approx(float(purple_chip["after"]), 0.0) and str(purple_chip["after_text"]) == "休眠", "preview keeps purple chips dormant inside Cyber Sync")
	check(is_equal_approx(float(blue_chip["before"]), 1.0) and str(blue_chip["before_text"]) == "激活", "preview reports the active blue build before picking")
	check((abyss_preview["impact"] as Array).is_empty(), "no chip impact is claimed when the route holds")

	# 真正跨档：悬在 Cyber 滞回带内的 58 -> 34 进深渊，蓝卡掉到休眠、紫卡拉满。
	clean_combat()
	player.modify_san(30.0, true) # 50 -> 80 CYBER_SYNC
	player.modify_san(-22.0, true) # 80 -> 58 (still CYBER_SYNC by hysteresis)
	player.snap_chip_efficiency_to_route()
	check(player.is_cyber_sync() and is_equal_approx(player.san, 58.0), "SAN 58 holds Cyber Sync before the pick")
	var abyss_cross_low: Dictionary = player.preview_upgrade_san(get_upgrade("eldritch_whisper_frenzy"), {"eldritch_blood_lens": 1, "cyber_parry_arc": 1})
	check(is_equal_approx(float(abyss_cross_low["predicted_san"]), 34.0) and int(abyss_cross_low["route"]) == PlayerActor.SanRoute.ABYSS_FRENZY, "preview predicts the Abyss Frenzy crossing at SAN 34")
	var cross_impact: Array = abyss_cross_low["impact"]
	check(cross_impact.has("蓝芯片 ×1 激活→休眠") and cross_impact.has("紫芯片 ×2 休眠→激活"), "preview lists every chip band the crossing flips")
	check(player.is_cyber_sync() and is_equal_approx(player.san, 58.0), "chip preview leaves the live route untouched")

	# 卡面实际渲染：预测行必须落到控件树里。
	var preview_card := UpgradeCardView.new()
	add_child(preview_card)
	preview_card.configure(get_upgrade("eldritch_whisper_frenzy"), 0, 1, false, abyss_cross_low)
	var preview_text: String = _collect_card_text(preview_card)
	check(preview_text.contains("理智 34") and preview_text.contains("深渊狂化"), "card renders the predicted SAN and route")
	check(preview_text.contains("激活→休眠") and preview_text.contains("休眠→激活"), "card renders both chip band flips")
	preview_card.queue_free()
	var warm_card := UpgradeCardView.new()
	add_child(warm_card)
	warm_card.configure(cyber_card, 0, 0, true, {})
	check(not _collect_card_text(warm_card).contains("理智 65"), "card without a preview stays on the plain SAN chip")
	warm_card.queue_free()

	# --- 15. 校准仪与读档：显式预设和快照恢复都要落回正确路线 ---
	clean_combat()
	player.unlock_run_action("act_san_preset")
	player.modify_san(30.0, true) # 50 -> 80 CYBER_SYNC
	player.snap_chip_efficiency_to_route()
	check(player.is_cyber_sync(), "calibration starts from CYBER_SYNC")
	check(player.apply_san_calibration(60.0) and player.get_san_route() == PlayerActor.SanRoute.LIMINAL, "preset 60 returns to LIMINAL even from Cyber Sync (58 exit band ignored)")
	check(is_equal_approx(player.san, 60.0) and is_equal_approx(player.get_faction_chip_efficiency("cyber"), 0.5), "preset 60 snaps chips to the LIMINAL 50%")
	check(player.apply_san_calibration(80.0) and player.is_cyber_sync(), "preset 80 lands in Cyber Sync")
	check(player.apply_san_calibration(25.0) and player.is_abyss_frenzy(), "preset 25 lands in Abyss Frenzy")
	check(not player.apply_san_calibration(50.0), "only the three authored presets are accepted")

	# 快照恢复：深渊滞回带内的 40 必须保持 ABYSS_FRENZY，而不是被当成 LIMINAL 起点。
	player.restore_san_state(40.0, PlayerActor.SanRoute.ABYSS_FRENZY)
	check(player.is_abyss_frenzy() and is_equal_approx(player.san, 40.0), "checkpoint restore keeps the Abyss hold at SAN 40")
	check(is_equal_approx(player.get_faction_chip_efficiency("eldritch"), 1.0), "checkpoint restore re-snaps chip efficiency")
	player.restore_san_state(40.0)
	check(player.get_san_route() == PlayerActor.SanRoute.LIMINAL, "old saves without a route fall back to route_for_san")

	game.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("SAN TEMPO & BALANCE REGRESSION: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
