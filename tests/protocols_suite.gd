extends Node

## M5 古神协议回归：解锁门槛、热力倍率与局内注入。
## 隔离存档：绝不触碰真实玩家档。

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor
const TEST_SAVE := "user://protocols_regression.cfg"
const SuiteTelemetry = preload("res://tests/suite_telemetry.gd")


func _ready() -> void:
	SuiteTelemetry.isolate()
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("FAIL: " + description)


func reset_save(is_cleared: bool) -> void:
	SaveManager.profile_path = TEST_SAVE
	SaveManager.combat_tutorial_completed = true
	SaveManager.stage_cleared.clear()
	if is_cleared:
		SaveManager.stage_cleared["stage_ch1_cthulhu"] = true
	SaveManager.active_protocols.clear()


func _run() -> void:
	reset_save(false)
	_check_protocol_gate()
	reset_save(true)
	_check_protocol_rules()
	await _check_in_run()
	_report()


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


func _check_in_run() -> void:
	SaveManager.active_protocols = ["proto_haste", "proto_glass_hero", "proto_tight_parry", "proto_elite_surge"]
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	await get_tree().process_frame
	var title_min: Vector2 = game.hud._title_panel.get_combined_minimum_size()
	check(title_min.y <= 720.0, "title screen fits a 720p viewport (min height %d)" % int(title_min.y))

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
	check(elite_count == 0, "elite surge does not spawn a wave-1 reaper")
	arena._clear_entities()
	arena.director.wave_number = 3
	arena._spawn_protocol_elites()
	elite_count = 0
	for enemy in arena._enemies:
		if is_instance_valid(enemy) and enemy.ai_type == "elite_reaper":
			elite_count += 1
	check(elite_count == 1, "elite surge starts adding one elite from wave 3")

	var probe: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(260, 0), 1.0)
	check(is_equal_approx(probe.attack_rate_mult, 1.18 * GameData.BASE_ENEMY_CADENCE), "spawned enemies tick cooldowns 18% faster on the global baseline")
	check(is_equal_approx(probe.speed, float(GameData.ENEMIES["cyber_husk"]["speed"]) * 1.18), "spawned enemies move 18% faster")
	check(probe.protocols.is_active("proto_glass_hero"), "enemies share the run's pact snapshot")

	game.queue_free()
	await get_tree().process_frame


func _report() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE + ".tmp"))
	print("M5 PROTOCOLS: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


## Rendered proof only in a real window with `-- --capture-protocols`; headless skips it.
func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless" or "--capture-protocols" not in OS.get_cmdline_user_args():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var dir: String = "res://docs/expansion/validation_protocols"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	get_viewport().get_texture().get_image().save_png(dir + "/" + label + ".png")
