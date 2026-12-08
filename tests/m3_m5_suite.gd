extends Node

## M3 chapter-select gating + M5 ancient protocols / endless loop regression.
## Isolated profile: never touches the real player save.

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor
const TEST_SAVE := "user://m3_m5_regression.cfg"


func _ready() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("FAIL: " + description)


func reset_save(is_cleared: bool) -> void:
	SaveManager.profile_path = TEST_SAVE
	SaveManager.unlocked_stages = {"stage_ch1_cthulhu": true, "stage_sector09_helipad": true}
	SaveManager.stage_cleared.clear()
	SaveManager.stage_best_wave.clear()
	if is_cleared:
		SaveManager.stage_cleared["stage_ch1_cthulhu"] = true
	SaveManager.active_protocols.clear()
	SaveManager.endless_best_wave = 0
	SaveManager.last_selected_stage = RoomLibrary.DEFAULT_STAGE_ID


func _run() -> void:
	reset_save(false)
	_check_chapter_gate()
	_check_protocol_gate()
	reset_save(true)
	_check_protocol_rules()
	_check_endless_curve()
	await _check_in_run()
	_report()


func _check_chapter_gate() -> void:
	var entries: Array[Dictionary] = RoomLibrary.selector_entries()
	check(entries.size() == RoomLibrary.CHAPTERS.size() + 1, "selector = story chapters + endless slot")
	check(str(entries[entries.size() - 1]["id"]) == RoomLibrary.ENDLESS_STAGE_ID, "endless is the last selector slot")
	check(RoomLibrary.selector_index(RoomLibrary.ENDLESS_STAGE_ID) == entries.size() - 1, "endless selector index roundtrip")
	check(RoomLibrary.is_chapter_launchable("stage_sector09_helipad"), "chapter 1 launchable by default")
	SaveManager.save_profile()
	check(not RoomLibrary.is_chapter_launchable("stage_ch2_hastur"), "unbuilt chapter 2 never launchable")
	check(not RoomLibrary.has_stage_content("stage_ch2_hastur"), "chapter 2 has no battlefield yet")
	check(not SaveManager.set_selected_stage("stage_ch2_hastur"), "selecting an unbuilt chapter is rejected")
	check(SaveManager.last_selected_stage == RoomLibrary.DEFAULT_STAGE_ID, "rejected selection keeps the previous stage")
	check(not RoomLibrary.is_chapter_launchable(RoomLibrary.ENDLESS_STAGE_ID), "endless locked before any clear")
	SaveManager.last_selected_stage = "stage_ch2_hastur"
	SaveManager.save_profile()
	check(SaveManager.last_selected_stage == "stage_ch2_hastur", "profile can persist a stale selection")
	SaveManager.load_profile()
	check(SaveManager.last_selected_stage == RoomLibrary.DEFAULT_STAGE_ID, "profile load sanitises an unlaunchable stage")


func _check_protocol_gate() -> void:
	check(not SaveManager.is_protocols_unlocked(), "protocols need one clear")
	check(not SaveManager.set_protocol_active("proto_haste", true), "protocol toggle blocked before first clear")
	check(SaveManager.active_protocols.is_empty(), "blocked toggle writes nothing")
	check(not SaveManager.set_protocol_active("proto_unknown", true), "unknown protocol id rejected")


func _check_protocol_rules() -> void:
	check(SaveManager.set_protocol_active("proto_haste", true), "enable haste after first clear")
	check(SaveManager.set_protocol_active("proto_glass_hero", true), "enable glass hero")
	check(SaveManager.get_protocol_heat() == 3, "heat = 1 + 2")
	check(is_equal_approx(SaveManager.get_credit_multiplier(), 1.45), "heat 3 -> 1.45x credits")
	check(is_equal_approx(SaveManager.get_score_multiplier(), 1.75), "heat 3 -> 1.75x score")
	var rules: ProtocolRules = ProtocolRules.from_active(SaveManager.active_protocols)
	check(is_equal_approx(rules.enemy_speed_mult(), 1.18), "haste raises enemy speed 18%")
	check(is_equal_approx(rules.enemy_attack_rate_mult(), 1.18), "haste raises attack cadence 18%")
	check(is_equal_approx(rules.damage_taken_mult(), 1.35), "glass hero +35% damage taken")
	check(is_equal_approx(rules.crit_chance_add(), 0.10), "glass hero +10% crit")
	check(is_zero_approx(rules.parry_window_delta()), "no parry penalty without tight parry")
	check(rules.extra_elites_per_wave() == 0, "no extra elites without surge")

	SaveManager.set_protocol_active("proto_tight_parry", true)
	SaveManager.set_protocol_active("proto_elite_surge", true)
	SaveManager.set_protocol_active("proto_san_drift", true)
	SaveManager.set_protocol_active("proto_boss_frenzy", true)
	var full: ProtocolRules = ProtocolRules.from_active(SaveManager.active_protocols)
	check(is_equal_approx(full.parry_window_delta(), -0.03), "tight parry -0.03s window")
	check(is_equal_approx(full.riposte_damage_mult(), 1.20), "tight parry +20% riposte")
	check(is_equal_approx(full.san_swing_mult(), 1.5), "san drift x1.5 swing")
	check(full.extra_elites_per_wave() == 1, "elite surge spawns one extra elite")
	check(is_equal_approx(full.boss_hp_mult(), 1.30), "boss frenzy +30% boss HP")
	check(full.boss_starts_enraged(), "boss frenzy starts phase two")
	var neutral: ProtocolRules = ProtocolRules.from_active([] as Array[String])
	check(neutral.heat() == 0 and is_equal_approx(neutral.credit_multiplier(), 1.0), "empty rules are neutral")
	SaveManager.clear_protocols()
	check(SaveManager.get_protocol_heat() == 0, "clear_protocols resets heat")


func _check_endless_curve() -> void:
	check(is_equal_approx(EndlessController.enemy_hp_mult(1), 1.0), "loop 1 keeps base HP")
	check(is_equal_approx(EndlessController.enemy_hp_mult(2), 1.28), "loop 2 HP x1.28")
	check(is_equal_approx(EndlessController.enemy_damage_mult(3), 1.2544), "loop 3 damage x1.12^2")
	check(EndlessController.cumulative_wave(2, 3) == 8, "cumulative wave counts earlier loops")
	check(EndlessController.blueprint_id_for_loop(1) == RoomLibrary.DEFAULT_STAGE_ID, "loop 1 uses the built battlefield")
	check(EndlessController.boss_id_for_loop(2) == "boss_cthulhu_os", "endless boss rotates over built stages")
	check(RoomLibrary.is_chapter_launchable(RoomLibrary.ENDLESS_STAGE_ID), "endless unlocks after one clear")
	check(not RoomLibrary.is_chapter_launchable("stage_ch2_hastur"), "clearing ch1 still cannot launch the unbuilt ch2")
	SaveManager.record_run_end(RoomLibrary.ENDLESS_STAGE_ID, false, 12, 500, 0, 0, 0)
	check(SaveManager.endless_best_wave == 12, "endless run records its best wave")
	SaveManager.record_endless_wave(7)
	check(SaveManager.endless_best_wave == 12, "a lower wave never lowers the record")


func _check_in_run() -> void:
	SaveManager.active_protocols = ["proto_haste", "proto_glass_hero", "proto_tight_parry", "proto_elite_surge"]
	SaveManager.last_selected_stage = RoomLibrary.DEFAULT_STAGE_ID
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	await get_tree().process_frame
	var title_min: Vector2 = game.hud._title_panel.get_combined_minimum_size()
	check(title_min.y <= 720.0, "title screen fits a 720p viewport (min height %d)" % int(title_min.y))
	check(game.overlay._stage_panel.visible, "chapter selector shows on the title screen")

	await capture("title")
	game.hud.protocol_modal.open()
	await capture("protocol_modal")
	game.hud.protocol_modal.close()
	await capture("title_closed")

	game._start_run()
	check(is_equal_approx(player.get_parry_window(), 0.15), "tight parry shortens the in-run window")
	check(is_equal_approx(player.get_riposte_damage_mult(), 1.98), "riposte multiplier carries the pact")
	check(is_equal_approx(player.protocols.damage_taken_mult(), 1.35), "player carries the run's pact")
	var elite_count: int = 0
	for enemy in arena._enemies:
		if is_instance_valid(enemy) and enemy.ai_type == "elite_reaper":
			elite_count += 1
	check(elite_count == 1, "elite surge adds exactly one elite on wave 1")

	var probe: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(260, 0), 1.0)
	check(is_equal_approx(probe.attack_rate_mult, 1.18), "spawned enemies tick cooldowns 18% faster")
	check(is_equal_approx(probe.speed, float(GameData.ENEMIES["cyber_husk"]["speed"]) * 1.18), "spawned enemies move 18% faster")
	check(probe.protocols.is_active("proto_glass_hero"), "enemies share the run's pact snapshot")

	await _check_endless_run()

	game.queue_free()
	await get_tree().process_frame


func _check_endless_run() -> void:
	SaveManager.active_protocols.clear()
	SaveManager.last_selected_stage = RoomLibrary.ENDLESS_STAGE_ID
	arena.start_new_run(RoomLibrary.ENDLESS_STAGE_ID)
	check(arena.is_endless_run(), "endless stage starts in endless mode")
	check(arena.director.endless and arena.director.total_waves == EndlessController.LOOP_LENGTH, "endless loop is 5 waves")
	check(arena.waves_reached() == 1, "first endless wave counts as 1")
	arena.director.wave_number = arena.director.total_waves
	arena._advance_endless_loop()
	check(arena.director.loop_index == 2, "loop 2 begins after the loop boss")
	check(arena.director.wave_number == 1, "loop 2 restarts at wave 1")
	check(arena.waves_reached() == 6, "loop 2 wave 1 is cumulative wave 6")
	check(SaveManager.endless_best_wave >= 5, "loop boss records the reached wave")
	var loop_probe: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(-260, 0), 1.0)
	check(loop_probe.max_hp > float(GameData.ENEMIES["cyber_husk"]["hp"]), "loop 2 enemies scale their HP")
	arena.stop_run()


func _report() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE + ".tmp"))
	print("M3 CHAPTERS / M5 PROTOCOLS + ENDLESS: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


## Rendered proof only in a real window with `-- --capture-m3m5`; headless skips it.
func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless" or "--capture-m3m5" not in OS.get_cmdline_user_args():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var dir: String = "res://docs/expansion/validation_m3_m5"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	get_viewport().get_texture().get_image().save_png(dir + "/" + label + ".png")
