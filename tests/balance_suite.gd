extends Node

## 平衡基准套件：验证遥测、身体推挤，并输出可比较的 DPS / 难度系数 / 预计时长。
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
const SuiteTelemetry = preload("res://tests/suite_telemetry.gd")


func _ready() -> void:
	SuiteTelemetry.isolate()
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
	check(is_equal_approx(arena.combat_seconds, 0.0), "new run starts the unscaled combat clock at zero")

	_test_telemetry_roundtrip()
	_test_telemetry_semantics()
	_test_pacing_targets()
	_test_telemetry_calibration()
	_test_body_overlap()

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
	check(float(cyber["boss"]["clear_time"]) <= 720.0, "boss TTK model is within 12 minutes")
	check(float(abyss["player"]["sustained_dps"]) > float(cyber["player"]["sustained_dps"]), "Abyss reference DPS exceeds Cyber")
	check(float(abyss["estimated_duration_sec"]) < float(cyber["estimated_duration_sec"]), "Abyss reference clears faster than Cyber")
	check(is_finite(float(cyber["waves"][0]["difficulty_coefficient"])), "difficulty coefficient is finite")

	for reference in [cyber, liminal, abyss]:
		var seconds := float(reference.waves[4].clear_time)
		check(BalanceTargets.wave_clear_status(seconds, false) == BalanceTargets.STATUS_IN_RANGE, "swarm stays in the normal clear window at reference DPS")
	_test_wave_five_swarm(liminal["waves"][4])
	const PRE_SWARM_XP := 659
	const PRE_SWARM_SCORE := 2255
	var swarm: Dictionary = liminal["waves"][4]
	check(swarm.xp == PRE_SWARM_XP and swarm.score == PRE_SWARM_SCORE, "swarm preserves progression and base score going into the elite wave")
	_test_terminal_normalization()
	_test_elite_surge_gate()
	_test_balance_adjustments()
	_test_card_budget()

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
	telemetry.clock = func() -> float: return 40.0
	telemetry.combat_clock = func() -> float: return 12.5
	telemetry.begin_run({"mode": "test", "seed": 1, "stage_id": "stage_sector09_helipad", "protocols": [], "protocol_heat": 0, "assist": false})
	check(telemetry.source == RunTelemetry.SOURCE_HUMAN, "run defaults to the human source")
	telemetry.record("probe", {"value": 7})
	var ok: bool = telemetry.commit({"victory": true, "wave": 7})
	check(ok, "telemetry commit writes a JSONL record")
	telemetry.mark_debug("test_skip")
	check(telemetry.source == RunTelemetry.SOURCE_DEBUG, "debug hook flips the run source to debug")
	check(telemetry.commit({"victory": false, "wave": 2}), "debug run still commits")
	var file := FileAccess.open(TEST_TELEMETRY, FileAccess.READ)
	check(file != null, "telemetry file exists")
	if file != null:
		var first: String = file.get_line()
		var second: String = file.get_line()
		file.close()
		var parsed: Variant = JSON.parse_string(first)
		check(parsed is Dictionary, "telemetry line parses as JSON object")
		if parsed is Dictionary:
			var data: Dictionary = parsed
			check(int(data.get("schema", 0)) == RunTelemetry.SCHEMA_VERSION, "telemetry schema version is recorded")
			check(data.get("events", []) is Array and (data.get("events", []) as Array).size() == 1, "telemetry events are recorded")
			check(bool((data.get("summary", {}) as Dictionary).get("victory", false)), "telemetry summary is recorded")
			check(str(data.get("source", "")) == RunTelemetry.SOURCE_HUMAN, "finished record carries the run source")
			check(not bool(data.get("continuation", true)), "standard run is not a continuation")
			check(is_equal_approx(float(data.get("duration_sec", -1.0)), 40.0), "world clock elapsed is recorded as duration_sec")
			check(is_equal_approx(float(data.get("combat_sec", -1.0)), 12.5), "unscaled combat clock is recorded separately")
			var events: Array = data.get("events", [])
			if events.size() == 1 and events[0] is Dictionary:
				var probe: Dictionary = events[0]
				check(is_equal_approx(float(probe.get("t", -1.0)), 40.0), "events keep the world-clock timestamp in t")
				check(is_equal_approx(float(probe.get("c", -1.0)), 12.5), "events keep the combat-clock timestamp in c")
		var debug_parsed: Variant = JSON.parse_string(second)
		check(debug_parsed is Dictionary, "debug record appends as a second line")
		if debug_parsed is Dictionary:
			var debug_data: Dictionary = debug_parsed
			check(str(debug_data.get("source", "")) == RunTelemetry.SOURCE_DEBUG, "debug run is re-tagged on commit")
			var debug_kinds: Array[String] = []
			for event in debug_data.get("events", []):
				if event is Dictionary:
					debug_kinds.append(str((event as Dictionary).get("kind", "")))
			check(debug_kinds.has("debug"), "debug run records the hook that tainted it")
	_test_telemetry_event_cap()


func _test_telemetry_event_cap() -> void:
	var telemetry := RunTelemetry.new()
	telemetry.begin_run({"mode": "test"})
	telemetry.clock = func() -> float: return 1.0
	telemetry.combat_clock = func() -> float: return -1.0
	for i in range(RunTelemetry.MAX_EVENTS + 5):
		telemetry.record("kill", {"i": i})
	telemetry.record("run_end", {"victory": false})
	var record: Dictionary = telemetry.finalize({"victory": false})
	var events: Array = record.get("events", [])
	check(events.size() == RunTelemetry.MAX_EVENTS + 1, "settlement events bypass the event cap")
	check(int(record.get("dropped_events", 0)) == 5, "overflowing events are counted as dropped")
	check(str((events[events.size() - 1] as Dictionary).get("kind", "")) == "run_end", "run_end survives a flooded event buffer")
	check(is_equal_approx(float(record.get("combat_sec", 0.0)), -1.0), "missing combat clock is unknown, not zero seconds")


func _test_telemetry_semantics() -> void:
	var victory: Dictionary = _fake_record(RunTelemetry.SOURCE_HUMAN, false, true, 600.0, 300.0, [
		{"t": 500.0, "c": 240.0, "kind": "boss_start", "data": {}},
		{"t": 580.0, "c": 280.0, "kind": "boss_kill", "data": {"boss": "boss_cthulhu_os"}},
		{"t": 700.0, "c": 300.0, "kind": "run_end", "data": {"victory": true}},
	])
	var defeat: Dictionary = _fake_record(RunTelemetry.SOURCE_HUMAN, false, false, 420.0, 210.0, [
		{"t": 300.0, "c": 150.0, "kind": "boss_start", "data": {}},
		{"t": 400.0, "c": 200.0, "kind": "player_death", "data": {"survived": 180.0}},
		{"t": 420.0, "c": 210.0, "kind": "run_end", "data": {"victory": false}},
	])
	var continuation: Dictionary = _fake_record(RunTelemetry.SOURCE_HUMAN, true, true, 500.0, 250.0, [
		{"t": 500.0, "c": 250.0, "kind": "run_end", "data": {"victory": true}},
	])
	var bot: Dictionary = _fake_record(RunTelemetry.SOURCE_BOT, false, true, 900.0, 450.0, [
		{"t": 100.0, "c": 50.0, "kind": "boss_start", "data": {}},
		{"t": 400.0, "c": 200.0, "kind": "boss_kill", "data": {}},
		{"t": 900.0, "c": 450.0, "kind": "run_end", "data": {"victory": true}},
	])
	var debug: Dictionary = _fake_record(RunTelemetry.SOURCE_DEBUG, false, false, 300.0, 90.0, [
		{"t": 120.0, "c": 40.0, "kind": "player_death", "data": {"survived": 60.0}},
		{"t": 300.0, "c": 90.0, "kind": "run_end", "data": {"victory": false}},
	])
	var legacy: Dictionary = {
		"schema": 1,
		"mode": "standard",
		"duration_sec": 700.0,
		"events": [
			{"t": 500.0, "kind": "boss_start", "data": {}},
			{"t": 700.0, "kind": "run_end", "data": {"victory": true}},
		],
		"summary": {"victory": true, "elapsed": 700.0, "wave": 7, "route": "cyber"},
	}
	var records: Array[Dictionary] = [victory, defeat, continuation, bot, debug, legacy]

	var human: Dictionary = TelemetryAnalyzer.summarize(records)
	check(int(human.get("runs", 0)) == 2, "default summary keeps only clean human runs")
	check(int(human.get("victories", 0)) == 1 and int(human.get("defeats", 0)) == 1, "default summary splits victories and defeats")
	check(is_equal_approx(float(human.get("win_rate", 0.0)), 0.5), "default win rate uses only clean human runs")
	check(int(human.get("excluded", 0)) == 4, "bot/debug/continuation/unknown runs are reported as excluded")
	var sources: Dictionary = human.get("sources", {})
	check(int(sources.get(RunTelemetry.SOURCE_HUMAN, 0)) == 3, "source census counts every human record including continuations")
	check(int(sources.get(RunTelemetry.SOURCE_BOT, 0)) == 1 and int(sources.get(RunTelemetry.SOURCE_DEBUG, 0)) == 1, "source census counts bot and debug runs")
	check(int(sources.get(RunTelemetry.SOURCE_UNKNOWN, 0)) == 1, "legacy records without a source are counted as unknown")
	check(int(human.get("continuation_runs", 0)) == 1, "continuation runs are reported separately")
	check(is_equal_approx(float(human.get("avg_duration_sec", 0.0)), 510.0), "world duration averages the world clock")
	check(is_equal_approx(float(human.get("avg_combat_sec", 0.0)), 255.0), "combat duration averages the unscaled clock")
	check(int(human.get("combat_samples", 0)) == 2, "only runs with a combat clock feed the combat average")
	check(int(human.get("boss_ttk_samples", 0)) == 1, "victory boss TTK needs a concrete boss kill")
	check(is_equal_approx(float(human.get("boss_ttk_avg", 0.0)), 40.0), "victory boss TTK runs from boss_start to the kill frame")
	check(not is_equal_approx(float(human.get("boss_ttk_avg", 0.0)), 200.0), "victory boss TTK does not borrow the run_end timestamp")
	check(is_equal_approx(float(human.get("boss_ttk_world_avg", 0.0)), 80.0), "world-clock boss TTK is reported alongside the combat one")
	check(int(human.get("boss_survival_samples", 0)) == 1, "defeat boss survival is counted separately from TTK")
	check(is_equal_approx(float(human.get("boss_survival_avg", 0.0)), 50.0), "defeat boss survival ends at the player death clock")
	check(int(human.get("survival_samples", 0)) == 1, "defeat survival has its own sample count")
	check(is_equal_approx(float(human.get("avg_survival_sec", 0.0)), 180.0), "defeat survival uses the recorded survival seconds, not the run duration")
	check(int(human.get("boss_ttk_legacy_samples", 0)) == 0, "legacy run_end TTK never leaks into the clean average")

	var all_runs: Dictionary = TelemetryAnalyzer.summarize(records, TelemetryAnalyzer.FILTER_ALL)
	check(int(all_runs.get("runs", 0)) == 6, "all filter keeps every record")
	check(int(all_runs.get("boss_ttk_samples", 0)) == 2, "all filter includes bot boss kills")
	check(is_equal_approx(float(all_runs.get("boss_ttk_avg", 0.0)), (40.0 + 150.0) * 0.5), "bot TTK is averaged only when explicitly requested")

	var bot_only: Dictionary = TelemetryAnalyzer.summarize(records, RunTelemetry.SOURCE_BOT)
	check(int(bot_only.get("runs", 0)) == 1, "bot filter selects bot runs only")
	check(is_equal_approx(float(bot_only.get("boss_ttk_avg", 0.0)), 150.0), "bot filter reports its own boss TTK")

	var debug_only: Dictionary = TelemetryAnalyzer.summarize(records, RunTelemetry.SOURCE_DEBUG)
	check(int(debug_only.get("runs", 0)) == 1 and int(debug_only.get("defeats", 0)) == 1, "debug filter selects debug runs only")

	var unknown_only: Dictionary = TelemetryAnalyzer.summarize(records, RunTelemetry.SOURCE_UNKNOWN)
	check(int(unknown_only.get("runs", 0)) == 1, "unknown filter selects legacy records")
	check(int(unknown_only.get("boss_ttk_samples", 0)) == 0, "legacy records produce no clean boss TTK sample")
	check(int(unknown_only.get("boss_ttk_legacy_samples", 0)) == 1, "legacy records fall back to a clearly labelled run_end span")
	check(is_equal_approx(float(unknown_only.get("boss_ttk_legacy_avg", 0.0)), 200.0), "legacy fallback span is boss_start to run_end")
	check(int(unknown_only.get("combat_samples", 0)) == 0, "legacy records without a combat clock are not counted as zero-second combat")

	var no_records: Array[Dictionary] = []
	var empty: Dictionary = TelemetryAnalyzer.summarize(no_records)
	check(int(empty.get("runs", 0)) == 0 and is_equal_approx(float(empty.get("win_rate", 1.0)), 0.0), "empty input yields a zero summary")
	check(TelemetryAnalyzer.format_report(empty).contains("Boss TTK"), "empty summary still formats a report")
	check(TelemetryAnalyzer.format_report(human).contains("实战时长"), "report shows the unscaled combat duration")


func _test_pacing_targets() -> void:
	check(BalanceTargets.wave_clear_status(30.0, false) == BalanceTargets.STATUS_IN_RANGE, "30s normal wave clear is in target range")
	check(BalanceTargets.wave_clear_status(20.0, false) == BalanceTargets.STATUS_TOO_FAST, "20s normal wave clear is too fast")
	check(BalanceTargets.wave_clear_status(50.0, false) == BalanceTargets.STATUS_TOO_SLOW, "50s normal wave clear is too slow")
	check(BalanceTargets.wave_clear_status(40.0, true) == BalanceTargets.STATUS_IN_RANGE, "40s elite wave clear is in target range")
	check(BalanceTargets.boss_ttk_status(80.0) == BalanceTargets.STATUS_TOO_FAST, "80s boss TTK is too fast")
	check(BalanceTargets.boss_ttk_status(105.0) == BalanceTargets.STATUS_IN_RANGE, "105s boss TTK is in target range")
	check(BalanceTargets.boss_ttk_status(140.0) == BalanceTargets.STATUS_TOO_SLOW, "140s boss TTK is too slow")
	check(BalanceTargets.boss_act_status(35.0) == BalanceTargets.STATUS_IN_RANGE, "35s boss act is in target range")
	check(BalanceTargets.run_duration_status(420.0) == BalanceTargets.STATUS_IN_RANGE, "7min combat run is in target range")
	check(BalanceTargets.run_duration_status(300.0) == BalanceTargets.STATUS_TOO_FAST, "5min combat run is too fast")
	check(BalanceTargets.run_duration_status(540.0) == BalanceTargets.STATUS_TOO_SLOW, "9min combat run is too slow")
	check(is_equal_approx(BalanceTargets.boss_hp_for_ttk(381.818), 40000.0), "boss HP calibration rounds to nearest 500")
	check(is_equal_approx(BalanceTargets.boss_hp_for_ttk(0.0), 0.0), "boss HP calibration needs DPS samples")


func _test_telemetry_calibration() -> void:
	var records: Array[Dictionary] = []
	var runs: Array[Dictionary] = [
		{"ttk": 100.0, "damage": 40000.0, "route": "精密义体", "extra_card": "eldritch_void_echo", "victory": true},
		{"ttk": 110.0, "damage": 42000.0, "route": "精密义体", "extra_card": "", "victory": true},
		{"ttk": 120.0, "damage": 45000.0, "route": "精密义体", "extra_card": "", "victory": true},
	]
	for run in runs:
		var ttk: float = float(run["ttk"])
		var events: Array = [
			{"t": 500.0, "c": 100.0, "kind": "boss_start", "data": {"max_hp": 42000.0}},
			{"t": 500.0 + ttk, "c": 100.0 + ttk, "kind": "boss_kill", "data": {}},
			{"t": 650.0, "c": 400.0, "kind": "run_end", "data": {"victory": true}},
			{"t": 200.0, "c": 50.0, "kind": "card", "data": {"id": "cyber_resonance_blade"}},
			{"t": 10.0, "c": 10.0, "kind": "wave_start", "data": {"wave": 1}},
			{"t": 40.0, "c": 40.0, "kind": "wave_clear", "data": {"wave": 1, "elite": false}},
			{"t": 60.0, "c": 60.0, "kind": "wave_start", "data": {"wave": 4}},
			{"t": 100.0, "c": 100.0, "kind": "wave_clear", "data": {"wave": 4, "elite": true}},
		]
		if str(run["extra_card"]) != "":
			events.append({"t": 220.0, "c": 60.0, "kind": "card", "data": {"id": str(run["extra_card"])}})
		records.append({
			"schema": RunTelemetry.SCHEMA_VERSION,
			"mode": "standard",
			"source": RunTelemetry.SOURCE_HUMAN,
			"continuation": false,
			"duration_sec": 700.0,
			"combat_sec": 400.0,
			"events": events,
			"summary": {
				"victory": true,
				"elapsed": 700.0,
				"wave": 7,
				"route": str(run["route"]),
				"source": RunTelemetry.SOURCE_HUMAN,
				"combat_analysis": {
					"boss_total_damage": float(run["damage"]),
					"boss_duration_by_act": {"1": 34.0, "2": 36.0, "3": 38.0},
				},
			},
		})
	records.append({
		"schema": RunTelemetry.SCHEMA_VERSION,
		"mode": "standard",
		"source": RunTelemetry.SOURCE_HUMAN,
		"continuation": false,
		"duration_sec": 300.0,
		"combat_sec": 160.0,
		"events": [
			{"t": 90.0, "c": 45.0, "kind": "card", "data": {"id": "eldritch_void_echo"}},
			{"t": 260.0, "c": 150.0, "kind": "player_death", "data": {"survived": 150.0}},
			{"t": 300.0, "c": 160.0, "kind": "run_end", "data": {"victory": false}},
		],
		"summary": {
			"victory": false,
			"elapsed": 300.0,
			"wave": 5,
			"route": "深渊狂化",
			"source": RunTelemetry.SOURCE_HUMAN,
		},
	})
	var summary: Dictionary = TelemetryAnalyzer.summarize(records)
	check(is_equal_approx(float(summary.get("boss_ttk_p25", 0.0)), 105.0), "boss TTK P25 interpolates sorted samples")
	check(is_equal_approx(float(summary.get("boss_ttk_p50", 0.0)), 110.0), "boss TTK P50 reports the median")
	check(is_equal_approx(float(summary.get("boss_ttk_p75", 0.0)), 115.0), "boss TTK P75 interpolates sorted samples")
	check(str(summary.get("boss_ttk_p50_status", "")) == BalanceTargets.STATUS_IN_RANGE, "median boss TTK is classified against the target window")
	check(int(summary.get("combat_samples", 0)) == 4, "run pacing samples come from the real combat clock")
	check(is_equal_approx(float(summary.get("run_duration_p50", 0.0)), 400.0), "run duration P50 uses combat_sec instead of the scaled world clock")
	check(str(summary.get("run_duration_status", "")) == BalanceTargets.STATUS_IN_RANGE, "400s combat run lands inside the 6-8 minute target")
	var wave_stats: Dictionary = summary.get("wave_clear_stats", {})
	check(is_equal_approx(float(wave_stats.get("1", {}).get("p50", 0.0)), 30.0), "wave clear stats derive from wave_start to wave_clear on the combat clock")
	check(str(wave_stats.get("1", {}).get("status", "")) == BalanceTargets.STATUS_IN_RANGE, "normal wave clear is judged against the recalibrated window")
	check(bool(wave_stats.get("4", {}).get("is_elite", false)) and str(wave_stats.get("4", {}).get("status", "")) == BalanceTargets.STATUS_IN_RANGE, "elite wave clear uses the elite window")
	check(int(summary.get("boss_dps_samples", 0)) == 3, "victory runs with boss damage produce DPS samples")
	check(is_equal_approx(float(summary.get("boss_dps_p50", 0.0)), 42000.0 / 110.0), "boss DPS P50 derives from boss damage over TTK")
	check(is_equal_approx(float(summary.get("recommended_boss_hp", 0.0)), 40000.0), "recommended boss HP uses P50 DPS x target TTK")
	var act_stats: Dictionary = summary.get("boss_act_stats", {})
	check(is_equal_approx(float(act_stats.get("2", {}).get("p50", 0.0)), 36.0), "boss act durations report a median per act")
	check(str(act_stats.get("2", {}).get("status", "")) == BalanceTargets.STATUS_IN_RANGE, "boss act median is classified against the target window")
	var card_stats: Dictionary = summary.get("card_stats", {})
	var blade: Dictionary = card_stats.get("cyber_resonance_blade", {})
	var echo: Dictionary = card_stats.get("eldritch_void_echo", {})
	check(int(blade.get("picks", 0)) == 3 and is_equal_approx(float(blade.get("pick_share", 0.0)), 3.0 / 5.0), "card stats compute pick count and share")
	check(is_equal_approx(float(blade.get("win_rate", 0.0)), 1.0), "card stats compute win rate by runs that picked it")
	check(int(echo.get("runs", 0)) == 2 and is_equal_approx(float(echo.get("win_rate", 0.0)), 0.5), "card stats keep losses in win rate")
	var route_stats: Dictionary = summary.get("route_stats", {})
	check(int(route_stats.get("精密义体", {}).get("runs", 0)) == 3 and is_equal_approx(float(route_stats.get("精密义体", {}).get("win_rate", 0.0)), 1.0), "route stats report runs and win rate")
	check(is_equal_approx(float(route_stats.get("深渊狂化", {}).get("win_rate", 1.0)), 0.0), "route stats count defeats")
	var report: String = TelemetryAnalyzer.format_report(summary)
	check(report.contains("Boss TTK 分位") and report.contains("建议 Boss HP"), "report shows TTK percentiles and boss HP recommendation")
	check(report.contains("波次清场 P50"), "report shows per-wave pacing status")
	check(report.contains("整局目标 6–8 分钟") or report.contains("整局目标 6-8 分钟") or report.contains("整局目标"), "report shows the calibrated run duration target")


func _test_card_budget() -> void:
	check(CardBudget.classify(0.10) == CardBudget.STATUS_IN_BUDGET, "10% card gain is inside the 8-12% budget")
	check(CardBudget.classify(0.05) == CardBudget.STATUS_UNDER, "5% card gain is under budget")
	check(CardBudget.classify(0.20) == CardBudget.STATUS_OVER, "20% card gain is over budget")
	check(CardBudget.classify(0.01) == CardBudget.STATUS_UTILITY, "tiny direct gain is treated as utility")
	BalanceAnalyzer.make_reference_player(player)
	var rows: Array[Dictionary] = CardBudget.audit(player)
	check(rows.size() == GameData.UPGRADES.size(), "card budget audit covers every upgrade")
	var by_id: Dictionary = {}
	for row in rows:
		by_id[str(row.get("id", ""))] = row
		check(str(row.get("status", "")) != "", "every audited card has a budget status")
	check(str(by_id.get("cyber_parry_arc", {}).get("status", "")) == CardBudget.STATUS_UTILITY, "parry card is utility under the static model")
	check(float(by_id.get("eldritch_void_echo", {}).get("dps_gain", 0.0)) > 0.10, "direct damage card shows its DPS gain in the audit")
	print("### CARD BUDGET AUDIT\n" + CardBudget.format_table(rows))


func _fake_record(source: String, continuation: bool, victory: bool, duration: float, combat: float, events: Array) -> Dictionary:
	return {
		"schema": RunTelemetry.SCHEMA_VERSION,
		"mode": "standard",
		"source": source,
		"continuation": continuation,
		"duration_sec": duration,
		"combat_sec": combat,
		"events": events.duplicate(true),
		"summary": {
			"victory": victory,
			"elapsed": duration,
			"wave": 7,
			"route": "cyber",
			"source": source,
			"continuation": continuation,
		},
	}


func _test_body_overlap() -> void:
	const FRAME := 0.016
	const STUN := 3.0
	const FRAMES := 55
	arena.director.state = RunDirector.StageState.COMBAT
	arena.active = true
	for id in GameData.ENEMIES:
		arena._clear_entities()
		player.reset_for_run()
		player.invuln_timer = 0.0
		var enemy := arena._spawn_enemy(id, player.pos2d, 1.0)
		enemy.apply_stun(STUN)
		var initial_hp := player.hp
		for frame in range(FRAMES):
			player.pos2d = Vector2.ZERO
			enemy.pos2d = player.pos2d
			arena._process(FRAME)
		check(player.pos2d.distance_to(enemy.pos2d) > 0.0, "%s physically separates on overlap" % id)
		check(player.hp == initial_hp and player.san == PlayerActor.SAN_INITIAL, "%s sustained body overlap has no damage" % id)
	arena._clear_entities()


func _test_wave_five_swarm(report: Dictionary) -> void:
	arena._clear_entities()
	var director: RunDirector = arena.director
	director.jump_to_wave(5)
	director.state = RunDirector.StageState.COMBAT
	check(not director.current_wave_is_elite and int(report["elite_count"]) == 0, "the swarm is a normal wave without a scripted reaper")
	check(float(report["ranged_threat"]) == 0.0, "the swarm has no shooters or hazard casters")
	var spawned: int = 0
	var total_hp: float = 0.0
	for pack in range(4):
		var survivors: int = 0 if pack == 0 else 6
		if pack > 0:
			check(director.should_spawn_next_batch(1.0, survivors + 1).is_empty(), "the swarm waits until there is room for reinforcements")
		var batch: Dictionary = director.should_spawn_next_batch(0.25, survivors)
		check(not batch.is_empty(), "the next pack joins within a quarter second while six enemies remain")
		var pack_size: int = 0
		for spawn in batch.get("spawns", []):
			var count: int = int(spawn["count"])
			pack_size += count
			var hp: float = float(GameData.ENEMIES[spawn["id"]]["hp"]) * director.get_wave_hp_scale()
			check(hp <= GameData.ENEMIES.cyber_husk.hp, "each swarm enemy falls within a base husk's HP budget")
			total_hp += hp * count
		check(pack_size + survivors <= 13, "reinforcements keep the scripted swarm at thirteen or fewer live enemies")
		spawned += pack_size
	check(director.all_batches_spawned and spawned >= 26, "the swarm delivers dense packs without a trailing cleanup batch")
	check(is_equal_approx(total_hp, float(report["total_hp"])), "simulated swarm durability matches the director")
	check(spawned * director.get_kill_credits(false, false) == 168 and int(report["kill_credits"]) == 168, "base swarm kill income preserves the original 168 credits")
	check(director.get_kill_credits(false, true) == 24, "optional protocol elites keep their full reward")
	var husk: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2.ZERO, director.get_wave_difficulty())
	check(is_equal_approx(husk.max_hp, float(GameData.ENEMIES["cyber_husk"]["hp"])), "swarm husks spawn at base health")
	var credits_before: int = arena.shop_mgr.credits_earned
	arena._on_enemy_killed(husk)
	check(arena.shop_mgr.credits_earned - credits_before == 6, "a live swarm kill pays the reduced bounty")
	arena._clear_entities()
	director.advance_to_next_wave()
	check(is_equal_approx(director.get_wave_hp_scale(), 2.0) and director.get_kill_credits(false, false) == 8, "wave six restores normal durability and bounty")
	director.jump_to_boss_wave()
	check(is_equal_approx(director.get_wave_hp_scale(), 2.0) and director.get_kill_credits(false, false) == 8, "boss adds retain the capped health curve and standard bounty")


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
			check(str(data.get("source", "")) == RunTelemetry.SOURCE_HUMAN, "live run telemetry records the human source")
			check(is_equal_approx(float(data.get("combat_sec", -1.0)), arena.combat_seconds), "live run telemetry records the combat clock")
			check(float(summary.get("combat_sec", -1.0)) >= 0.0, "live run summary reports combat seconds")
			check(float(summary.get("survival_sec", -1.0)) >= 0.0, "live run summary reports survival seconds")
	check(str(RunTelemetry.default_source()) == RunTelemetry.SOURCE_HUMAN, "default_source stays human unless a tool overrides it")
	var summary: Dictionary = TelemetryAnalyzer.summarize_file(TEST_RUN_TELEMETRY)
	check(int(summary.get("runs", 0)) == 1, "telemetry analyzer reads finished runs")
	check(int(summary.get("victories", 0)) == 1 and is_equal_approx(float(summary.get("win_rate", 0.0)), 1.0), "telemetry analyzer computes win rate")
	check(float(summary.get("avg_duration_sec", 0.0)) >= 0.0, "telemetry analyzer reports duration")
	check(int(summary.get("combat_samples", 0)) == 1, "telemetry analyzer counts runs with a combat clock")
	check(int(summary.get("boss_ttk_samples", 0)) == 0, "a run without a boss kill contributes no boss TTK sample")
	check(str(summary.get("source_filter", "")) == RunTelemetry.SOURCE_HUMAN, "analyzer defaults to the human source filter")
	check(int(summary.get("excluded", -1)) == 0, "clean human run is not excluded by default")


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
