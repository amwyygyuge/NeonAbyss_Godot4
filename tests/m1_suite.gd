extends Node

## Permanent M1 regression scene (Plan A: In-Run Black Market Shop + Horizontal SaveManager).
## Never writes the real player profile.

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor
const TEST_SAVE := "user://m1_regression_isolated.cfg"


func _ready() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("FAIL: " + description)


func reset_save() -> void:
	SaveManager.profile_path = TEST_SAVE
	SaveManager.stage_cleared.clear()
	SaveManager.stage_best_wave.clear()
	SaveManager.unlocked_stages = {"stage_ch1_cthulhu": true, "stage_sector09_helipad": true}
	SaveManager.unlocked_weapons = {"cyber_katana": true, "pulse_rifle": true, "neon_shotgun": true}
	SaveManager.unlocked_relics.clear()
	SaveManager.equipped_melee = "cyber_katana"
	SaveManager.equipped_relic = ""
	SaveManager.active_protocols.clear()
	SaveManager.endless_best_wave = 0
	SaveManager.last_selected_stage = "stage_sector09_helipad"
	SaveManager.runs_started = 0
	SaveManager.runs_cleared = 0
	SaveManager.best_score = 0
	SaveManager.total_kills = 0
	SaveManager.total_parries = 0
	SaveManager.total_executions = 0


func get_upgrade(id: String) -> Dictionary:
	for upgrade in GameData.UPGRADES:
		if upgrade.id == id:
			return upgrade
	return {}


func spawn_target(pos: Vector2, id: String = "cyber_husk", hp_value: float = 3000.0) -> EnemyActor:
	var enemy: EnemyActor = arena._spawn_enemy(id, pos, 1.0)
	enemy.max_hp = hp_value
	enemy.hp = hp_value
	return enemy


func buy_specific(category: String, item_id: String, price: int) -> bool:
	arena.shop_mgr.shelf = [{
		"category": category,
		"id": item_id,
		"name": item_id,
		"desc": "",
		"base_price": price,
		"price": price,
		"sale": false,
		"sold": false,
	}]
	var res: Dictionary = arena.shop_mgr.buy_offer(0, player, game.add_reroll_charges)
	return bool(res.get("ok", false))


func _run() -> void:
	# --- 1. SaveManager horizontal unlocks, legacy migration & protocol multipliers ---
	reset_save()
	var legacy := ConfigFile.new()
	legacy.set_value("meta", "abyss_shards", 999) # deprecated field must be safely ignored
	legacy.set_value("stages", "stage_sector09_helipad_cleared", true)
	legacy.set_value("stats", "best_score", 456)
	legacy.save(TEST_SAVE)
	SaveManager.load_profile()
	check(SaveManager.best_score == 456, "legacy stats migration")
	check(SaveManager.is_stage_cleared("stage_ch1_cthulhu"), "CH1 compatibility alias migration")

	reset_save()
	SaveManager.unlock_weapon("cyber_katana")
	SaveManager.unlock_relic("relic_cthulhu_eye")
	SaveManager.unlock_stage("stage_ch2_hastur")
	check(SaveManager.set_equipped_melee("cyber_katana"), "original katana remains fixed")
	check(not SaveManager.set_equipped_melee("chronos_lance"), "reject locked melee")
	check(SaveManager.set_equipped_relic("relic_cthulhu_eye"), "equip unlocked relic")
	check(not SaveManager.set_equipped_relic("relic_pale_mask"), "reject locked relic")
	SaveManager.active_protocols = ["proto_haste", "proto_glass_hero"]
	SaveManager.endless_best_wave = 14
	check(SaveManager.get_protocol_heat() == 3, "protocol heat sum = 3")
	check(is_equal_approx(SaveManager.get_credit_multiplier(), 1.45), "heat 3 grants 1.45x in-run credits")
	check(is_equal_approx(SaveManager.get_score_multiplier(), 1.75), "heat 3 grants 1.75x score")
	SaveManager.save_profile()

	SaveManager.unlocked_weapons = {"cyber_katana": true}
	SaveManager.unlocked_relics.clear()
	SaveManager.active_protocols.clear()
	SaveManager.endless_best_wave = 0
	SaveManager.load_profile()
	check(
		SaveManager.is_weapon_unlocked("cyber_katana")
		and SaveManager.is_relic_unlocked("relic_cthulhu_eye")
		and SaveManager.is_stage_unlocked("stage_ch2_hastur")
		and SaveManager.equipped_melee == "cyber_katana"
		and SaveManager.equipped_relic == "relic_cthulhu_eye"
		and SaveManager.active_protocols == ["proto_haste", "proto_glass_hero"]
		and SaveManager.endless_best_wave == 14,
		"horizontal unlocks & records survive disk roundtrip"
	)

	reset_save()
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game.set_process(false)
	arena.set_process(false)

	# --- 2. Clean run baseline & in-run credit economy ---
	game._start_run()
	arena.set_process(false)
	check(arena.shop_mgr.abyss_credits == 0 and player.max_hp == 100.0 and player.san == 60.0 and not player.revive_available, "fresh run has zero meta stat inflation")
	check(game.reroll_charges == 1, "fresh run starts with 1 base [R] reroll")
	check(player.unlocked_run_actions.is_empty() and player.chassis_levels.is_empty(), "fresh run starts with empty actions & chassis")

	var mob: EnemyActor = spawn_target(Vector2(100, 0), "cyber_husk", 10.0)
	arena._on_enemy_killed(mob, Vector2.RIGHT, false)
	check(arena.shop_mgr.abyss_credits == 8, "ordinary kill grants +8 credits")
	var elite: EnemyActor = spawn_target(Vector2(120, 0), "abyss_reaper", 10.0)
	arena._on_enemy_killed(elite, Vector2.RIGHT, false)
	check(arena.shop_mgr.abyss_credits == 32, "elite kill grants +24 credits")
	var attacker: EnemyActor = spawn_target(Vector2(60, 0))
	arena.on_player_parry_melee(Vector2.ZERO, attacker, Vector2.RIGHT)
	check(arena.shop_mgr.abyss_credits == 36, "parry grants +4 credits")
	arena.resolve_flash_execution(Vector2.ZERO, attacker.pos2d, attacker.pos2d + Vector2(30, 0), attacker, 1)
	check(arena.shop_mgr.abyss_credits == 49, "flash execution grants +5 exec +8 kill = +13 credits")

	# Protocol heat multiplier boosts in-run credits
	SaveManager.active_protocols = ["proto_haste", "proto_glass_hero"] # heat 3 -> 1.45x
	var boosted: int = arena.shop_mgr.add_credits(20)
	check(boosted == 29, "heat 3 multiplies +20 credits to +29")
	SaveManager.active_protocols.clear()

	# --- 3. Inter-wave Black Market Shop terminal (non-consuming) & shelf rules ---
	arena.director.state = RunDirector.StageState.COMBAT
	arena.director.current_wave_is_elite = false
	var before_wave_credits: int = arena.shop_mgr.abyss_credits
	arena._on_wave_cleared()
	check(arena.shop_mgr.abyss_credits == before_wave_credits + 30, "normal wave clear grants +30 credits")

	var shop_term: RoomInteractable = null
	var route_terms: Array[RoomInteractable] = []
	for it in arena._interactables:
		if it.kind == "black_market_shop":
			shop_term = it
		elif it.kind == "reward_terminal":
			route_terms.append(it)
	check(shop_term != null and not route_terms.is_empty(), "inter-wave spawns both black_market_shop and route terminals")
	check(arena.shop_mgr.shelf.size() == 6, "shop generates 6 rotating offers")
	var sale_count: int = 0
	var seen_ids: Dictionary = {}
	for offer in arena.shop_mgr.shelf:
		seen_ids[str(offer.id)] = true
		if bool(offer.sale):
			sale_count += 1
			check(int(offer.price) < int(offer.base_price), "sale offer has discounted price")
	check(sale_count == 1 and seen_ids.size() == 6, "shelf has 6 distinct items with 1 discounted offer")

	# Interacting with shop opens modal without consuming route terminals
	arena._nearest_interactable = shop_term
	check(arena.try_interact(), "interact with black_market_shop succeeds")
	check(game.state == game.GameState.SHOP and game.hud.shop_modal.is_open(), "shop modal opens and enters SHOP state")
	check(not shop_term.consumed and not route_terms[0].consumed, "opening shop does NOT consume route or shop terminals")

	# Layout check on 720px viewport
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.hud.shop_modal.content.get_combined_minimum_size().y <= 660.0, "shop modal fits 720px viewport with scrolling")
	check(game.hud.shop_modal.content.get_child(0).size.y <= 60.0 and game.hud.shop_modal.content.get_child(2).size.y >= 300.0, "shop header does not squeeze item grid")

	# Refresh shelf deducts escalating cost (25 -> 40)
	arena.shop_mgr.abyss_credits = 100
	var refresh_before: int = arena.shop_mgr.refresh_cost
	game._on_shop_refresh()
	check(refresh_before == 25 and arena.shop_mgr.abyss_credits == 75 and arena.shop_mgr.refresh_cost == 40, "first refresh costs 25 and escalates to 40")
	arena.shop_mgr.abyss_credits = 10
	game._on_shop_refresh()
	check(arena.shop_mgr.abyss_credits == 10 and arena.shop_mgr.refresh_cost == 40, "refresh rejected when credits insufficient")
	game.hud.shop_modal.close()
	check(game.state == game.GameState.PLAYING and not game.hud.shop_modal.is_open(), "closing shop restores PLAYING state")

	# --- 4. Purchasing chassis, actions & supplies in-run takes immediate effect ---
	arena.shop_mgr.abyss_credits = 2000
	check(buy_specific("chassis", "max_hp", 35), "buy max_hp Lv1")
	check(buy_specific("chassis", "max_hp", 50), "buy max_hp Lv2")
	check(is_equal_approx(player.max_hp, 124.0) and is_equal_approx(player.hp, 124.0), "max_hp Lv2 increases max_hp and heals immediately")
	check(buy_specific("chassis", "max_guard", 40), "buy max_guard Lv1")
	check(player.max_guard_energy == 115.0 and is_equal_approx(player.guard_chassis_regen, 1.08), "max_guard raises capacity and regen")
	check(buy_specific("chassis", "max_ammo", 40), "buy max_ammo Lv1")
	check(player.max_sidearm_ammo == 115.0 and player.melee_ammo_bonus == 1.5, "max_ammo raises capacity and melee recovery")
	check(buy_specific("chassis", "reroll_charges", 35), "buy reroll_charges Lv1")
	check(game.reroll_charges == 2, "reroll_charges immediately adds +1 [R] charge")
	check(buy_specific("supply", "supply_reroll_ticket", 25), "buy supply_reroll_ticket")
	check(game.reroll_charges == 3, "supply_reroll_ticket adds +1 [R] charge")
	player.hp = 50.0
	check(buy_specific("supply", "supply_medkit", 35) and is_equal_approx(player.hp, 85.0), "supply_medkit heals +35 HP")
	check(buy_specific("supply", "supply_san_cyber", 30) and is_equal_approx(player.san, 82.0), "supply_san_cyber adds +22 SAN")
	check(buy_specific("supply", "supply_san_abyss", 30) and is_equal_approx(player.san, 60.0) and player.overdrive_meter > 0.0, "supply_san_abyss drains SAN and charges overdrive")
	check(buy_specific("chassis", "revive_core", 140), "buy revive_core Lv1")
	check(not buy_specific("chassis", "revive_core", 140), "maxed revive_core cannot be bought again")

	for aid in GameData.ACTION_UNLOCKS:
		check(buy_specific("action", str(aid), int(GameData.ACTION_UNLOCKS[aid].cost)), "buy action " + str(aid))
	check(not buy_specific("action", "act_double_dash", 65), "owned action cannot be bought twice")

	# Sold offer & insufficient credits checks
	arena.shop_mgr.shelf = [{"category": "supply", "id": "supply_medkit", "name": "m", "desc": "", "base_price": 35, "price": 35, "sale": false, "sold": false}]
	arena.shop_mgr.abyss_credits = 10
	check(not bool(arena.shop_mgr.buy_offer(0, player).get("ok", false)), "insufficient credits blocks purchase")
	arena.shop_mgr.abyss_credits = 100
	check(bool(arena.shop_mgr.buy_offer(0, player).get("ok", false)), "valid purchase succeeds")
	check(not bool(arena.shop_mgr.buy_offer(0, player).get("ok", false)), "already sold offer rejected")

	# SAN calibrator works live inside the run
	check(player.apply_san_calibration(80.0) and player.is_cyber_sync(), "SAN calibrator switches live to Cyber Sync (80)")
	check(player.apply_san_calibration(25.0) and player.is_abyss_frenzy(), "SAN calibrator switches live to Abyss Frenzy (25)")
	check(not player.apply_san_calibration(50.0), "invalid SAN calibration rejected")
	check(player.apply_san_calibration(60.0), "SAN calibrator restores 60")

	# Revive core test
	player.invuln_timer = 0.0
	player.take_damage(1000.0, arena, false)
	check(not player.is_dead() and player.revive_used and is_equal_approx(player.hp, 49.6) and player.invuln_timer == 1.4, "first lethal damage revives at 40% for 1.4s")
	player.invuln_timer = 0.0
	player.take_damage(1000.0, arena, false)
	check(player.is_dead(), "second lethal damage kills")

	# --- 5. Re-verify all 6 in-run action modules in combat ---
	game._start_run()
	arena.set_process(false)
	check(arena.shop_mgr.abyss_credits == 0 and player.max_hp == 100.0 and player.unlocked_run_actions.is_empty() and game.reroll_charges == 1, "new run completely resets credits, chassis, actions & rerolls")

	arena.shop_mgr.abyss_credits = 2000
	for aid in GameData.ACTION_UNLOCKS:
		buy_specific("action", str(aid), int(GameData.ACTION_UNLOCKS[aid].cost))
	buy_specific("chassis", "max_ammo", 40)

	check(player.try_phase_dash(Vector2.RIGHT, arena), "first dash")
	player.step_player(0.19, arena)
	var guard_before: float = player.guard_energy
	check(player.try_phase_dash(Vector2.RIGHT, arena), "second dash inside 0.45s end window")
	check(is_equal_approx(player.guard_energy, guard_before - 14.0), "second dash costs exactly 14 guard")
	player.step_player(0.19, arena)
	check(not player.try_phase_dash(Vector2.RIGHT, arena), "third dash rejected until cooldown")

	player._dash_cd_timer = 0.0
	player._second_dash_available = false
	player.try_phase_dash(Vector2.RIGHT, arena)
	player.step_player(0.19, arena)
	player.guard_energy = 13.0
	check(not player.try_phase_dash(Vector2.RIGHT, arena), "second dash rejected below 14 guard")

	player.guard_energy = 100.0
	player._dash_cd_timer = 0.0
	player.try_phase_dash(Vector2.RIGHT, arena)
	player.step_player(0.19, arena)
	player.step_player(0.46, arena)
	check(not player.try_phase_dash(Vector2.RIGHT, arena), "second dash window expires after 0.45s")

	arena._clear_entities()
	player.on_parry_success()
	var bullets_before: int = arena._projectiles.size()
	player.weapon_mount.trigger_katana_combo(1, false, false, false, Vector2.RIGHT, player, arena)
	player.weapon_mount.step_pending_melee(0.1)
	check(arena._projectiles.size() == bullets_before + 1, "riposte wave spawns golden crescent projectile")
	var wave: Projectile = arena._projectiles.back()
	check(wave.style == "crescent" and wave.pierce_left == 2 and wave.color == GameData.COLOR_GOLD, "golden crescent pierces 3 enemies")

	arena._clear_entities()
	var enemy: EnemyActor = spawn_target(Vector2(65, 0))
	player.pos2d = Vector2.ZERO
	player.sidearm_ammo = 0.0
	player.on_sidearm_fired()
	player.weapon_mount.sidearm_cooldown = 0.5
	arena.perform_melee_slash(Vector2.ZERO, Vector2.RIGHT, 96.0, 2.0, 1.0, 1.0, false, Color.CYAN, Color.MAGENTA, false)
	check(is_equal_approx(player.sidearm_ammo, 33.5) and player.weapon_mount.sidearm_cooldown == 0.0, "quick reload adds +18 ammo + melee recovery & clears sidearm cooldown")
	arena.perform_melee_slash(Vector2.ZERO, Vector2.RIGHT, 96.0, 2.0, 1.0, 1.0, false, Color.CYAN, Color.MAGENTA, false)
	check(is_equal_approx(player.sidearm_ammo, 49.0), "quick reload triggers only once per shot")

	arena._clear_entities()
	player.pos2d = Vector2.ZERO
	player.weapon_mount.melee_cooldown = 0.0
	enemy = spawn_target(Vector2(70, 0))
	var thrust_hp: float = enemy.hp
	player.weapon_mount.trigger_dash_thrust(Vector2.RIGHT, player, arena)
	check(is_equal_approx(player.pos2d.x, 120.0) and enemy.hp < thrust_hp, "dash thrust moves 120px and damages line target")

	# Chain execution 3-chain & cap
	arena._clear_entities()
	player.pos2d = Vector2.ZERO
	var distant: EnemyActor = spawn_target(Vector2(500, 0))
	distant.force_stagger()
	player._chain_exec_timer = 1.1
	player._exec_chain_count = 1
	check(arena.find_executable_target(Vector2.ZERO, Vector2.RIGHT, 540.0) == distant, "chain execution expands finder to 540px")
	player._exec_chain_count = 2
	var other: EnemyActor = spawn_target(Vector2(700, 0))
	var before_chain: float = other.hp
	player._perform_flash_execute(distant, arena)
	check(player._exec_chain_count == 3 and other.hp < before_chain, "third chain emits expanded golden shockwave")
	var before_fourth: int = arena.executions
	player._perform_flash_execute(other, arena)
	check(arena.executions == before_fourth, "fourth enhanced chain blocked inside same window")

	# --- 6. All 4 Synergies (3/3 awakenings) ---
	player.reset_for_run()
	arena._clear_entities()
	var awaken_count: Array[int] = [0]
	player.synergy_awakened.connect(func(_id: String) -> void: awaken_count[0] += 1)
	for i in range(3):
		player.apply_upgrade(get_upgrade("cyber_iai_afterimage"))
	check(player.synergy_mgr.is_awakened("syn_katana") and awaken_count[0] == 1, "3 katana layers awaken once")
	player.apply_upgrade(get_upgrade("cyber_resonance_blade"))
	check(awaken_count[0] == 1, "4th layer does not repeat awakening")
	enemy = spawn_target(Vector2(60, 0))
	arena.perform_melee_slash(Vector2.ZERO, Vector2.RIGHT, 96.0, 2.0, 1.0, 100.0, false, Color.CYAN, Color.MAGENTA, false, 1.0, false, "heavy")
	check(arena.dimension_marks.marks.size() == 1, "heavy finisher records delayed dimension mark")
	var after_first: float = enemy.hp
	arena.dimension_marks.step(0.41, arena)
	check(enemy.hp == after_first, "dimension mark waits full 0.42s")
	arena.dimension_marks.step(0.09, arena)
	check(is_equal_approx(after_first - enemy.hp, 65.0) and enemy.stagger == 25.0, "dimension mark deals 65% +24 posture")

	player.reset_for_run()
	arena._clear_entities()
	for i in range(3):
		player.apply_upgrade(get_upgrade("cyber_parry_arc"))
	enemy = spawn_target(Vector2(50, 0))
	enemy.telegraph_timer = 1.0
	var before_parry_hp: float = enemy.hp
	player.on_parry_success()
	check(player.parry_counter_timer == 1.0 and player.parry_counter_charges == 2, "parry awakening grants two charges inside shared 1s deadline")
	check(enemy.hp == before_parry_hp and enemy.stagger == 20.0 and enemy.telegraph_timer == 0.0, "parry shock ring deals 0 damage and +20 posture interrupt")
	check(player.consume_parry_counter() and player.parry_counter_timer > 0.0 and player.consume_parry_counter() and not player.consume_parry_counter(), "two riposte charges consumed cleanly")

	player.reset_for_run()
	arena._clear_entities()
	for i in range(3):
		player.apply_upgrade(get_upgrade("cyber_gunblade_core"))
	player.sidearm_ammo = 20.0
	player.equip_primary_by_index(1, arena)
	check(player.sidearm_ammo == 45.0 and player._double_volley_timer == 1.2, "gunblade switch grants +25 ammo & 1.2s double volley")
	player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena)
	check(arena._projectiles.size() == 12, "shotgun double volley fires 12 pellets")
	player.weapon_mount.sidearm_cooldown = 0.0
	player.sidearm_ammo = 100.0
	player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena)
	check(arena._projectiles.size() == 18, "next shotgun fires normal 6 pellets")
	var ammo_before: float = player.sidearm_ammo
	player.equip_primary_by_index(0, arena)
	check(player.sidearm_ammo == ammo_before, "2.2s gunblade switch cooldown blocks ammo spam")

	player.reset_for_run()
	arena._clear_entities()
	for i in range(3):
		player.apply_upgrade(get_upgrade("cyber_thruster"))
	enemy = spawn_target(Vector2(150, 0))
	other = spawn_target(Vector2(260, 0))
	var far_enemy: EnemyActor = spawn_target(Vector2(500, 0))
	var boss: EnemyActor = spawn_target(Vector2(300, 0), "boss_cthulhu_os", 6000.0)
	arena.on_player_perfect_dodge(Vector2.ZERO, Vector2.RIGHT)
	check(arena.is_reaper_target(enemy) and not arena.is_reaper_target(far_enemy) and not arena.is_reaper_target(boss), "reaper marks only non-boss within 340px")
	enemy._clamp_and_sync_visuals(0.016, Vector2.RIGHT, arena)
	check(enemy._exec_diamond.visible, "reaper mark lights up execution diamond")
	player._perform_flash_execute(enemy, arena)
	check(not arena.is_reaper_target(other) and arena._reaper_consumed, "only one forced harvest per bullet-time")
	boss.force_stagger()
	var before_boss: float = boss.hp
	player._perform_flash_execute(boss, arena)
	check(is_equal_approx(before_boss - boss.hp, 1320.0), "boss takes 2x execution damage during reaper window")

	# --- 7. [R] card reroll, pause build archive & result summary ---
	game._start_run()
	arena.set_process(false)
	game._pending_reward_pools.append("mixed")
	game._open_next_upgrade_modal()
	var key := InputEventKey.new()
	key.keycode = KEY_R
	key.pressed = true
	game._unhandled_input(key)
	check(game.reroll_charges == 1, "R blocked during 0.45s lock")
	var old_ids: Array[String] = []
	for choice in game._current_choices:
		old_ids.append(str(choice.id))
	game._process(0.46)
	game._unhandled_input(key)
	check(game.reroll_charges == 0 and game._levelup_lock_timer == 0.45, "KEY_R consumes charge and relocks")
	var new_ids: Array[String] = []
	for choice in game._current_choices:
		new_ids.append(str(choice.id))
	check(new_ids.size() == 3 and new_ids[0] != new_ids[1] and new_ids[1] != new_ids[2] and new_ids[0] != new_ids[2], "reroll yields 3 distinct cards")
	var changed: bool = false
	for id in new_ids:
		changed = changed or id not in old_ids
	check(changed, "reroll changes offered set")
	game._process(0.46)
	var choose := InputEventKey.new()
	choose.keycode = KEY_ENTER
	choose.pressed = true
	game._unhandled_input(choose)
	check(not player.upgrade_stacks.is_empty(), "Enter confirms focused card")

	arena.shop_mgr.abyss_credits = 250
	buy_specific("chassis", "max_hp", 35)
	buy_specific("action", "act_double_dash", 65)
	buy_specific("action", "act_san_preset", 90)
	game._toggle_pause()
	check(
		game.hud._pause_build_label.text.contains("本局构筑档案")
		and game.hud._pause_build_label.text.contains("深渊币：¢")
		and game.hud._pause_build_label.text.contains("纳米骨骼强化")
		and game.hud._pause_build_label.text.contains("二段相位冲刺"),
		"ESC pause archive lists credits, chassis, actions & synergies"
	)
	game._toggle_pause()

	arena.score = 1000
	game._end_run(false)
	var runs_after_end: int = SaveManager.best_score
	game._end_run(false)
	check(SaveManager.best_score == runs_after_end and game.hud._result_body.text.contains("本局黑市经济"), "result screen settles once and displays in-run black market economy")

	# Optional rendered captures for visual inspection
	if DisplayServer.get_name() != "headless" and "--capture-m1" in OS.get_cmdline_user_args():
		game.hud.show_title()
		await capture("title")
		game.hud.show_gameplay()
		arena.shop_mgr.abyss_credits = 260
		arena.shop_mgr.ensure_wave_stock(2, player)
		game.hud.shop_modal.open(arena.shop_mgr, player)
		await capture("shop")
		game.hud.shop_modal.close()
		var pause_sum: Dictionary = player.get_build_summary()
		pause_sum["abyss_credits"] = arena.shop_mgr.abyss_credits
		game.hud.set_pause_build_summary(pause_sum)
		game.hud.set_pause_visible(true)
		await capture("pause_build")
		game.hud.set_pause_visible(false)
		var choices: Array[Dictionary] = [get_upgrade("cyber_parry_arc"), get_upgrade("cyber_iai_afterimage"), get_upgrade("eldritch_void_echo")]
		game.hud.show_upgrade_choices(choices, {"syn_parry": 2, "syn_katana": 3}, 1)
		game.hud.set_upgrade_lock_progress(1.0, 1)
		await capture("cards")

	get_tree().paused = false
	game.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE + ".tmp"))
	print("M1 PLAN-A REGRESSION: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func capture(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var dir: String = "res://docs/expansion/validation_m1"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	get_viewport().get_texture().get_image().save_png(dir + "/" + label + ".png")
