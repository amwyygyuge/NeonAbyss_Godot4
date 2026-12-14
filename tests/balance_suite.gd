extends Node

## 平衡基准套件：验证遥测、接触伤害，并输出可比较的 DPS / 难度系数 / 预计时长。
## 这是静态参考模型；真实对局数据由 user://balance_runs.jsonl 累积。

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor
const TEST_SAVE := "user://balance_regression_isolated.cfg"
const TEST_TELEMETRY := "user://balance_test_telemetry.jsonl"
const BASELINE_JSON := "user://balance_baseline.json"
const TEST_RUN_TELEMETRY := "user://balance_live_run.jsonl"


func _ready() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("FAIL: " + description)


func _run() -> void:
	SaveManager.profile_path = TEST_SAVE
	SaveManager.combat_tutorial_completed = true
	SaveManager.active_protocols.clear()
	SaveManager.assist_mode = false

	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game.set_process(false)
	arena.set_process(false)
	game._start_run(game.RUN_MODE_STANDARD, true)
	arena.set_process(false)

	check(arena.telemetry != null, "standard run creates a RunTelemetry session")

	_test_telemetry_roundtrip()
	_test_contact_damage()

	BalanceAnalyzer.make_reference_player(player)
	var stage: RoomData = arena.director.current_stage
	var cyber: Dictionary = _analyze_at_san(stage, 80.0)
	var liminal: Dictionary = _analyze_at_san(stage, 60.0)
	var abyss: Dictionary = _analyze_at_san(stage, 25.0)

	print("### BALANCE BASELINE")
	print(BalanceAnalyzer.format_report(cyber, "精密义体 · 7级无卡参考"))
	print(BalanceAnalyzer.format_report(liminal, "边缘共振 · 7级无卡参考"))
	print(BalanceAnalyzer.format_report(abyss, "深渊狂化 · 7级无卡参考"))

	check(cyber["waves"].size() == 6, "reference run has six normal waves")
	check(float(cyber["total_hp"]) > 0.0, "wave HP model is populated")
	check(int(cyber["expected_level"]) == 7, "reference run reaches about level 7")
	check(float(cyber["estimated_duration_sec"]) > 8.0 * 60.0, "estimated run duration is at least 8 minutes")
	check(float(cyber["estimated_duration_sec"]) < 40.0 * 60.0, "estimated run duration is below 40 minutes")
	check(float(cyber["boss"]["clear_time"]) >= 60.0, "boss TTK model is not trivially short")
	check(float(cyber["boss"]["clear_time"]) <= 600.0, "boss TTK model is within 10 minutes")
	check(float(abyss["player"]["sustained_dps"]) > float(cyber["player"]["sustained_dps"]), "Abyss reference DPS exceeds Cyber")
	check(float(abyss["estimated_duration_sec"]) < float(cyber["estimated_duration_sec"]), "Abyss reference clears faster than Cyber")
	check(is_finite(float(cyber["waves"][0]["difficulty_coefficient"])), "difficulty coefficient is finite")

	_test_terminal_normalization()
	_test_elite_surge_gate()
	_test_balance_adjustments()

	_save_report({"cyber": cyber, "liminal": liminal, "abyss": abyss})
	_test_live_run_telemetry()
	print("### BALANCE BASELINE RESULT: %d checks, %d failures" % [checks, failures.size()])
	if failures.is_empty():
		print("BALANCE BASELINE PASS")
	else:
		print("BALANCE BASELINE FAIL")
		for f in failures:
			print(" - " + f)
	_finish_suite()


func _analyze_at_san(stage: RoomData, value: float) -> Dictionary:
	player.san = value
	player._san_route = PlayerActor.SanRoute.LIMINAL
	player.get_san_route()
	player.snap_chip_efficiency_to_route()
	return BalanceAnalyzer.analyze_run(stage, player)


func _test_telemetry_roundtrip() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_TELEMETRY))
	var telemetry := RunTelemetry.new()
	telemetry.write_path = TEST_TELEMETRY
	telemetry.begin_run({"mode": "test", "seed": 1, "stage_id": "stage_sector09_helipad", "protocols": [], "protocol_heat": 0, "assist": false})
	telemetry.record("probe", {"value": 7})
	var ok: bool = telemetry.commit({"victory": true, "wave": 7})
	check(ok, "telemetry commit writes a JSONL record")
	var file := FileAccess.open(TEST_TELEMETRY, FileAccess.READ)
	check(file != null, "telemetry file exists")
	if file != null:
		var first: String = file.get_line()
		file.close()
		var parsed: Variant = JSON.parse_string(first)
		check(parsed is Dictionary, "telemetry line parses as JSON object")
		if parsed is Dictionary:
			var data: Dictionary = parsed
			check(int(data.get("schema", 0)) == RunTelemetry.SCHEMA_VERSION, "telemetry schema version is recorded")
			check(data.get("events", []) is Array and (data.get("events", []) as Array).size() == 1, "telemetry events are recorded")
			check(bool((data.get("summary", {}) as Dictionary).get("victory", false)), "telemetry summary is recorded")


func _test_contact_damage() -> void:
	arena._clear_entities()
	player.reset_for_run()
	player.hp = 100.0
	player.san = 60.0
	player._san_route = PlayerActor.SanRoute.LIMINAL
	player.invuln_timer = 0.0
	player.contact_invuln_timer = 0.0
	var style_before: float = arena._style_pts
	var enemy: EnemyActor = arena._spawn_enemy("cyber_husk", player.pos2d, 1.0)
	enemy.contact_damage = 5.0
	enemy._contact_cd = 0.0
	var hp_before: float = player.hp
	check(enemy.try_contact_hit(player, arena), "contact hit applies on overlap")
	check(player.hp < hp_before, "contact hit reduces HP")
	check(is_equal_approx(player.san, 60.0), "contact hit does not change SAN")
	check(is_equal_approx(arena._style_pts, style_before), "contact hit does not drop style")
	check(not enemy.try_contact_hit(player, arena), "enemy contact cooldown blocks immediate second tick")
	player.contact_invuln_timer = 0.0
	enemy._contact_cd = 0.0
	player.hp = 1.0
	check(enemy.try_contact_hit(player, arena), "contact tick is allowed at low HP")
	check(is_equal_approx(player.hp, 1.0), "contact damage is nonlethal and floors at 1 HP")
	player.contact_invuln_timer = 0.0
	enemy._contact_cd = 0.0
	player._dash_timer = 0.1
	check(not enemy.try_contact_hit(player, arena), "dash i-frames block contact damage")
	player._dash_timer = 0.0


func _test_terminal_normalization() -> void:
	arena.director.jump_to_wave(1)
	var w1: Array[Dictionary] = arena.director.generate_inter_wave_terminals()
	check(int(w1[0].get("card_picks", 0)) == 1, "early terminals grant one card pick")
	arena.director.jump_to_wave(4)
	var w4: Array[Dictionary] = arena.director.generate_inter_wave_terminals()
	check(w4.size() == 3, "elite wave still offers three terminals")
	for t in w4:
		check(int(t.get("card_picks", 0)) == 2, "elite terminals normalize to two card picks")
	arena.director.jump_to_wave(6)
	var w6: Array[Dictionary] = arena.director.generate_inter_wave_terminals()
	for t in w6:
		check(int(t.get("card_picks", 0)) == 2, "pre-boss terminals normalize to two card picks")


func _test_elite_surge_gate() -> void:
	arena._clear_entities()
	arena.protocols = ProtocolRules.from_active(["proto_elite_surge"])
	arena.director.wave_number = 1
	arena._spawn_protocol_elites()
	check(arena._enemies.is_empty(), "elite surge does not spawn a wave-1 reaper")
	arena.director.wave_number = 3
	arena._spawn_protocol_elites()
	check(arena._enemies.size() == 1, "elite surge spawns from wave 3 onward")
	arena.protocols = ProtocolRules.new()
	arena._clear_entities()


func _test_balance_adjustments() -> void:
	player.reset_for_run()
	player.san = 25.0
	player._san_route = PlayerActor.SanRoute.ABYSS_FRENZY
	player.snap_chip_efficiency_to_route()
	check(is_equal_approx(player.get_effective_damage_taken_mult(), 1.15), "Abyss direct-hit multiplier is now 1.15")

	player.reset_for_run()
	player.unlock_run_action("act_quick_reload")
	player.sidearm_ammo = 0.0
	player.on_sidearm_fired()
	player.on_melee_hit(arena)
	check(is_equal_approx(player.sidearm_ammo, 18.0), "quick reload restores 18 ammo")

	player.reset_for_run()
	for _i in range(3):
		player.apply_upgrade(get_upgrade("cyber_ammo_capacitor"))
	player.snap_chip_efficiency_to_route()
	check(player.ammo_cost_mult >= 0.61, "ammo capacitor no longer reaches the old 0.512 cost factor")
	check(is_equal_approx(player.melee_ammo_bonus, 9.0), "ammo capacitor now grants +9 melee ammo at three stacks")

	var grade: Dictionary = RunGrade.evaluate(18825, 20, 10, true)
	check(str(grade.get("id", "C")) == "B", "baseline victory with light action play reaches B")
	check(CombatArena.DEMO_CHALLENGE_CREDITS == 0, "boss trial no longer grants unusable credits")


func _test_live_run_telemetry() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RUN_TELEMETRY))
	arena.telemetry.write_path = TEST_RUN_TELEMETRY
	game._end_run(true)
	var file := FileAccess.open(TEST_RUN_TELEMETRY, FileAccess.READ)
	check(file != null, "finished run writes a telemetry record")
	if file != null:
		var first: String = file.get_line()
		file.close()
		var parsed: Variant = JSON.parse_string(first)
		check(parsed is Dictionary, "finished run telemetry parses as JSON")
		if parsed is Dictionary:
			var data: Dictionary = parsed
			var summary: Dictionary = data.get("summary", {})
			check(str(summary.get("mode", "")) == "standard", "finished run telemetry records mode")
			check(str(summary.get("run_mode", "")) == "standard", "finished run summary records run mode")
			check((data.get("events", []) as Array).size() > 0, "finished run telemetry contains events")
	var summary: Dictionary = TelemetryAnalyzer.summarize_file(TEST_RUN_TELEMETRY)
	check(int(summary.get("runs", 0)) == 1, "telemetry analyzer reads finished runs")
	check(int(summary.get("victories", 0)) == 1 and is_equal_approx(float(summary.get("win_rate", 0.0)), 1.0), "telemetry analyzer computes win rate")
	check(float(summary.get("avg_duration_sec", 0.0)) >= 0.0, "telemetry analyzer reports duration")


func get_upgrade(id: String) -> Dictionary:
	for upgrade in GameData.UPGRADES:
		if str(upgrade.id) == id:
			return upgrade
	return {}


func _save_report(data: Dictionary) -> void:
	var file := FileAccess.open(BASELINE_JSON, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


func _finish_suite() -> void:
	game.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures.is_empty() else 1)
