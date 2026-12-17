class_name TelemetryAnalyzer
extends RefCounted

## 真实对局遥测汇总：读取 RunTelemetry 的 JSONL，输出胜率、时长、路线、
## 波次与 Boss TTK。静态 BalanceAnalyzer 负责“模型”，本类负责“实机”。
##
## 口径（与 RunTelemetry 的注释一一对应）：
## - 世界时长 duration_sec：arena.elapsed，受子弹时间/慢动作缩放，是“游戏内时间”。
## - 实战时长 combat_sec：arena.combat_seconds，未缩放的真实秒数，只含 COMBAT/BOSS_FIGHT，
##   暂停/商店/升级/终端选卡一律不计。
## - Boss TTK：boss_start → boss_kill（胜利时真正的击杀帧），不是 boss_start → run_end。
##   旧记录没有 boss_kill，只用 run_end 兜底，单独计数（会高估）且不进干净均值。
## - 败局存活 survival_sec：player_death 时的未暂停存活秒数；败局的 Boss 存活另算 boss_start → 死亡。
## - 默认只汇总 source=human 且非续跑（continuation）的局；bot/debug/unknown 会被排除，
##   可用 source_filter = "bot" / "debug" / "unknown" / "all" 分别查看。

const FILTER_ALL: String = "all"

static func summarize_file(path: String, source_filter: String = RunTelemetry.SOURCE_HUMAN) -> Dictionary:
	var records: Array[Dictionary] = []
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return summarize(records, source_filter)
	while not file.eof_reached():
		var line: String = file.get_line().strip_edges()
		if line.is_empty():
			continue
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary:
			records.append(parsed)
	file.close()
	return summarize(records, source_filter)


static func summarize(records: Array[Dictionary], source_filter: String = RunTelemetry.SOURCE_HUMAN) -> Dictionary:
	var filtered: Array[Dictionary] = []
	var sources: Dictionary = {}
	var continuation_runs: int = 0
	for record in records:
		var record_source: String = source_of(record)
		sources[record_source] = int(sources.get(record_source, 0)) + 1
		if is_continuation(record):
			continuation_runs += 1
		if matches_filter(record, source_filter):
			filtered.append(record)

	var victories: int = 0
	var abandoned: int = 0
	var durations: Array[float] = []
	var combat_times: Array[float] = []
	var pacing_times: Array[float] = []
	var survival_times: Array[float] = []
	var waves: Array[float] = []
	var wave_clear_samples: Dictionary = {}
	var boss_ttk_active: Array[float] = []
	var boss_ttk_world: Array[float] = []
	var boss_ttk_legacy: Array[float] = []
	var boss_survival: Array[float] = []
	var boss_dps_samples: Array[float] = []
	var boss_act_samples: Dictionary = {}
	var boss_fights: int = 0
	var modes: Dictionary = {}
	var routes: Dictionary = {}
	var card_stats: Dictionary = {}
	var route_stats: Dictionary = {}
	for record in filtered:
		var summary: Dictionary = record.get("summary", {})
		var victory: bool = bool(summary.get("victory", false))
		var was_abandoned: bool = bool(summary.get("abandoned", false))
		if victory:
			victories += 1
		if was_abandoned:
			abandoned += 1
		durations.append(float(summary.get("elapsed", record.get("duration_sec", 0.0))))
		var combat: float = record_combat(record)
		if combat >= 0.0:
			combat_times.append(combat)
			pacing_times.append(combat)
		else:
			# 旧记录没有实战时钟：退回世界时长，仅作兼容兜底。
			pacing_times.append(float(summary.get("elapsed", record.get("duration_sec", 0.0))))
		_collect_wave_clears(wave_clear_samples, record)
		# 主动放弃不是败局：没有死亡时刻，独立于败局存活统计。
		if not victory and not was_abandoned:
			var survival: float = defeat_survival(record, summary)
			if survival >= 0.0:
				survival_times.append(survival)
		waves.append(float(summary.get("wave", summary.get("wave_reached", 0))))
		var mode: String = str(record.get("mode", summary.get("mode", "unknown")))
		modes[mode] = int(modes.get(mode, 0)) + 1
		var route: String = str(summary.get("route", "unknown"))
		routes[route] = int(routes.get(route, 0)) + 1
		_record_route_stats(route_stats, route, victory)
		_record_card_stats(card_stats, record, victory)

		var timing: Dictionary = boss_timing(record)
		if bool(timing.get("start", false)):
			boss_fights += 1
			var ttk_active: float = _span(timing, "start_c", "kill_c")
			var ttk_world: float = _span(timing, "start_t", "kill_t")
			if ttk_active > 0.0:
				boss_ttk_active.append(ttk_active)
				if victory:
					var dps: float = _boss_dps(record, summary, ttk_active)
					if dps > 0.0:
						boss_dps_samples.append(dps)
			if ttk_world > 0.0:
				boss_ttk_world.append(ttk_world)
			if victory:
				_collect_boss_acts(boss_act_samples, summary)
			var has_kill: bool = float(timing.get("kill_t", -1.0)) >= 0.0 or float(timing.get("kill_c", -1.0)) >= 0.0
			if not victory:
				var survived_boss: float = _span(timing, "start_c", "death_c")
				if survived_boss <= 0.0:
					survived_boss = _span(timing, "start_t", "death_t")
				if survived_boss <= 0.0:
					survived_boss = _span(timing, "start_t", "run_end_t")
				if survived_boss > 0.0:
					boss_survival.append(survived_boss)
			elif not has_kill:
				# 旧记录只有 boss_start + run_end：按旧口径兜底，单独计数，避免污染干净的 TTK。
				var legacy: float = _span(timing, "start_t", "run_end_t")
				if legacy > 0.0:
					boss_ttk_legacy.append(legacy)

	var runs: int = filtered.size()
	var boss_dps_p50: float = _percentile(boss_dps_samples, 0.5)
	var boss_ttk_p50: float = _percentile(boss_ttk_active, 0.5)
	var run_pacing_p50: float = _percentile(pacing_times, 0.5)
	var total_card_picks: int = 0
	for card_id in card_stats.keys():
		total_card_picks += int((card_stats[card_id] as Dictionary).get("picks", 0))
	return {
		"runs": runs,
		"victories": victories,
		"defeats": runs - victories,
		"win_rate": float(victories) / float(runs) if runs > 0 else 0.0,
		"abandoned": abandoned,
		"avg_duration_sec": _average(durations),
		"median_duration_sec": _median(durations),
		"duration_p25": _percentile(durations, 0.25),
		"duration_p50": _percentile(durations, 0.5),
		"duration_p75": _percentile(durations, 0.75),
		"avg_combat_sec": _average(combat_times),
		"median_combat_sec": _median(combat_times),
		"combat_p25": _percentile(combat_times, 0.25),
		"combat_p50": _percentile(combat_times, 0.5),
		"combat_p75": _percentile(combat_times, 0.75),
		"combat_samples": combat_times.size(),
		"run_duration_p25": _percentile(pacing_times, 0.25),
		"run_duration_p50": run_pacing_p50,
		"run_duration_p75": _percentile(pacing_times, 0.75),
		"run_duration_status": BalanceTargets.run_duration_status(run_pacing_p50) if pacing_times.size() > 0 else "",
		"wave_clear_stats": _finalize_wave_clears(wave_clear_samples),
		"avg_survival_sec": _average(survival_times),
		"survival_samples": survival_times.size(),
		"avg_wave": _average(waves),
		"modes": modes,
		"routes": routes,
		"route_stats": _finalize_route_stats(route_stats),
		"card_stats": _finalize_card_stats(card_stats, total_card_picks),
		"boss_fights": boss_fights,
		"boss_ttk_avg": _average(boss_ttk_active),
		"boss_ttk_p25": _percentile(boss_ttk_active, 0.25),
		"boss_ttk_p50": boss_ttk_p50,
		"boss_ttk_p75": _percentile(boss_ttk_active, 0.75),
		"boss_ttk_samples": boss_ttk_active.size(),
		"boss_ttk_world_avg": _average(boss_ttk_world),
		"boss_ttk_world_p50": _percentile(boss_ttk_world, 0.5),
		"boss_ttk_world_samples": boss_ttk_world.size(),
		"boss_ttk_legacy_avg": _average(boss_ttk_legacy),
		"boss_ttk_legacy_samples": boss_ttk_legacy.size(),
		"boss_survival_avg": _average(boss_survival),
		"boss_survival_samples": boss_survival.size(),
		"boss_dps_samples": boss_dps_samples.size(),
		"boss_dps_p25": _percentile(boss_dps_samples, 0.25),
		"boss_dps_p50": boss_dps_p50,
		"boss_dps_p75": _percentile(boss_dps_samples, 0.75),
		"recommended_boss_hp": BalanceTargets.boss_hp_for_ttk(boss_dps_p50),
		"boss_ttk_p50_status": BalanceTargets.boss_ttk_status(boss_ttk_p50) if boss_ttk_active.size() > 0 else "",
		"boss_act_stats": _finalize_boss_acts(boss_act_samples),
		"source_filter": source_filter,
		"sources": sources,
		"continuation_runs": continuation_runs,
		"excluded": records.size() - runs,
	}


static func format_report(summary: Dictionary) -> String:
	var sources: Dictionary = summary.get("sources", {})
	return "\n".join([
		"真实对局：%d 局 / %d 胜利 / 胜率 %.1f%% / 放弃 %d（筛选 %s，排除 %d）" % [
			int(summary.get("runs", 0)),
			int(summary.get("victories", 0)),
			float(summary.get("win_rate", 0.0)) * 100.0,
			int(summary.get("abandoned", 0)),
			str(summary.get("source_filter", RunTelemetry.SOURCE_HUMAN)),
			int(summary.get("excluded", 0)),
		],
		"世界时长（仅展示，受 SAN 流速/子弹时间影响，不参与判定）：平均 %.1f 分钟 / 中位 %.1f 分钟 | 平均波次 %.1f" % [
			float(summary.get("avg_duration_sec", 0.0)) / 60.0,
			float(summary.get("median_duration_sec", 0.0)) / 60.0,
			float(summary.get("avg_wave", 0.0)),
		],
		"实战时长：平均 %.1f 分钟 / 中位 %.1f 分钟 / P25 %.1f / P50 %.1f / P75 %.1f 分钟（%d 局，未缩放）| 整局目标 %.0f–%.0f 分钟：%s" % [
			float(summary.get("avg_combat_sec", 0.0)) / 60.0,
			float(summary.get("median_combat_sec", 0.0)) / 60.0,
			float(summary.get("run_duration_p25", 0.0)) / 60.0,
			float(summary.get("run_duration_p50", 0.0)) / 60.0,
			float(summary.get("run_duration_p75", 0.0)) / 60.0,
			int(summary.get("combat_samples", 0)),
			BalanceTargets.RUN_DURATION_MIN_SEC / 60.0,
			BalanceTargets.RUN_DURATION_MAX_SEC / 60.0,
			_status_label(str(summary.get("run_duration_status", ""))),
		],
		_wave_clear_report(summary.get("wave_clear_stats", {})),
		"败局存活：平均 %.1f 分钟（%d 局）" % [
			float(summary.get("avg_survival_sec", 0.0)) / 60.0,
			int(summary.get("survival_samples", 0)),
		],
		"Boss TTK：平均 %.1f 秒（%d 样本 / 实战时钟）| 世界时钟 %.1f 秒（%d）| 旧记录兜底 %.1f 秒（%d）" % [
			float(summary.get("boss_ttk_avg", 0.0)),
			int(summary.get("boss_ttk_samples", 0)),
			float(summary.get("boss_ttk_world_avg", 0.0)),
			int(summary.get("boss_ttk_world_samples", 0)),
			float(summary.get("boss_ttk_legacy_avg", 0.0)),
			int(summary.get("boss_ttk_legacy_samples", 0)),
		],
		"Boss TTK 分位：P25 %.1f / P50 %.1f / P75 %.1f 秒（目标 90–120 秒，%s）" % [
			float(summary.get("boss_ttk_p25", 0.0)),
			float(summary.get("boss_ttk_p50", 0.0)),
			float(summary.get("boss_ttk_p75", 0.0)),
			_status_label(str(summary.get("boss_ttk_p50_status", ""))),
		],
		"Boss DPS 分位：P25 %.1f / P50 %.1f / P75 %.1f（%d 样本）→ 建议 Boss HP %.0f（P50 × 目标 105s）" % [
			float(summary.get("boss_dps_p25", 0.0)),
			float(summary.get("boss_dps_p50", 0.0)),
			float(summary.get("boss_dps_p75", 0.0)),
			int(summary.get("boss_dps_samples", 0)),
			float(summary.get("recommended_boss_hp", 0.0)),
		],
		"败局 Boss 存活：平均 %.1f 秒（%d 样本，boss_start 到死亡）" % [
			float(summary.get("boss_survival_avg", 0.0)),
			int(summary.get("boss_survival_samples", 0)),
		],
		"来源：human %d / bot %d / debug %d / unknown %d | 续跑 %d" % [
			int(sources.get(RunTelemetry.SOURCE_HUMAN, 0)),
			int(sources.get(RunTelemetry.SOURCE_BOT, 0)),
			int(sources.get(RunTelemetry.SOURCE_DEBUG, 0)),
			int(sources.get(RunTelemetry.SOURCE_UNKNOWN, 0)),
			int(summary.get("continuation_runs", 0)),
		],
	])


## 记录来源；旧版本没有 source 字段 → unknown（来源不可考，默认不计入人类汇总）。
static func source_of(record: Dictionary) -> String:
	var raw: String = str(record.get("source", ""))
	if raw == "":
		var summary: Dictionary = record.get("summary", {})
		raw = str(summary.get("source", ""))
	if raw == "":
		return RunTelemetry.SOURCE_UNKNOWN
	return RunTelemetry.normalize_source(raw)


static func is_continuation(record: Dictionary) -> bool:
	if bool(record.get("continuation", false)):
		return true
	var summary: Dictionary = record.get("summary", {})
	return bool(summary.get("continuation", false))


static func matches_filter(record: Dictionary, source_filter: String) -> bool:
	if source_filter == FILTER_ALL:
		return true
	var record_source: String = source_of(record)
	if source_filter == RunTelemetry.SOURCE_HUMAN:
		# 默认人类汇总：真人、非续跑；bot/debug/unknown 一律排除。
		return record_source == RunTelemetry.SOURCE_HUMAN and not is_continuation(record)
	return record_source == source_filter


## 实战时钟（未缩放）的整局时长；-1 表示该记录没有实战时钟（旧数据）。
static func record_combat(record: Dictionary) -> float:
	var top: float = float(record.get("combat_sec", -1.0))
	if top >= 0.0:
		return top
	var summary: Dictionary = record.get("summary", {})
	return float(summary.get("combat_sec", -1.0))


## 败局存活：player_death.survived（未暂停存活秒数）优先，其次死亡时的实战时钟，最后退回世界时长。
static func defeat_survival(record: Dictionary, summary: Dictionary) -> float:
	for raw in record.get("events", []):
		if not (raw is Dictionary):
			continue
		var event: Dictionary = raw
		if str(event.get("kind", "")) != "player_death":
			continue
		var data: Dictionary = event.get("data", {})
		var survived: float = float(data.get("survived", -1.0))
		if survived >= 0.0:
			return survived
		var combat: float = float(event.get("c", -1.0))
		if combat >= 0.0:
			return combat
	return float(summary.get("elapsed", record.get("duration_sec", -1.0)))


## 解析 Boss 时间线：取最后一次 boss_start，之后首次 boss_kill（或带 boss=true 的 kill）、
## 首次 player_death、run_end。t=世界时钟，c=实战时钟。
static func boss_timing(record: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"start": false,
		"start_t": -1.0, "start_c": -1.0,
		"kill_t": -1.0, "kill_c": -1.0,
		"death_t": -1.0, "death_c": -1.0,
		"run_end_t": -1.0, "run_end_c": -1.0,
	}
	for raw in record.get("events", []):
		if not (raw is Dictionary):
			continue
		var event: Dictionary = raw
		var kind: String = str(event.get("kind", ""))
		var event_t: float = float(event.get("t", -1.0))
		var event_c: float = float(event.get("c", -1.0))
		if kind == "boss_start":
			out["start"] = true
			out["start_t"] = event_t
			out["start_c"] = event_c
			out["kill_t"] = -1.0
			out["kill_c"] = -1.0
			out["death_t"] = -1.0
			out["death_c"] = -1.0
			continue
		if kind == "boss_kill" or (kind == "kill" and bool((event.get("data", {}) as Dictionary).get("boss", false))):
			if bool(out["start"]) and float(out["kill_t"]) < 0.0:
				out["kill_t"] = event_t
				out["kill_c"] = event_c
			continue
		if kind == "player_death" and float(out["death_t"]) < 0.0:
			out["death_t"] = event_t
			out["death_c"] = event_c
			continue
		if kind == "run_end":
			out["run_end_t"] = event_t
			out["run_end_c"] = event_c
	return out


static func _span(timing: Dictionary, from_key: String, to_key: String) -> float:
	var start: float = float(timing.get(from_key, -1.0))
	var end: float = float(timing.get(to_key, -1.0))
	if start < 0.0 or end < start:
		return 0.0
	return end - start


static func _average(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value in values:
		total += value
	return total / float(values.size())


static func _median(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	var mid: int = sorted.size() / 2
	if sorted.size() % 2 == 0:
		return (sorted[mid - 1] + sorted[mid]) * 0.5
	return sorted[mid]


static func _percentile(values: Array[float], q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	if sorted.size() == 1:
		return sorted[0]
	var pos: float = clampf(q, 0.0, 1.0) * float(sorted.size() - 1)
	var lo: int = int(floor(pos))
	var hi: int = int(ceil(pos))
	return lerpf(sorted[lo], sorted[hi], pos - float(lo))


static func _boss_dps(record: Dictionary, summary: Dictionary, ttk_active: float) -> float:
	if ttk_active <= 0.0:
		return 0.0
	var analysis: Dictionary = summary.get("combat_analysis", {})
	var damage: float = float(analysis.get("boss_total_damage", 0.0))
	if damage <= 0.0:
		var by_source: Dictionary = analysis.get("boss_damage_by_source", {})
		for key in by_source.keys():
			damage += float(by_source[key])
	if damage <= 0.0:
		damage = _last_boss_start_hp(record)
	if damage <= 0.0:
		return 0.0
	return damage / ttk_active


static func _last_boss_start_hp(record: Dictionary) -> float:
	var hp: float = 0.0
	for raw in record.get("events", []):
		if not (raw is Dictionary):
			continue
		var event: Dictionary = raw
		if str(event.get("kind", "")) != "boss_start":
			continue
		var data: Dictionary = event.get("data", {})
		hp = float(data.get("max_hp", 0.0))
	return hp


static func _collect_boss_acts(samples: Dictionary, summary: Dictionary) -> void:
	var analysis: Dictionary = summary.get("combat_analysis", {})
	var durations: Dictionary = analysis.get("boss_duration_by_act", {})
	for key in CombatLedger.BOSS_ACT_KEYS:
		var seconds: float = float(durations.get(key, 0.0))
		if seconds <= 0.0:
			continue
		var bucket: Array = samples.get(key, [])
		bucket.append(seconds)
		samples[key] = bucket


static func _finalize_boss_acts(samples: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in CombatLedger.BOSS_ACT_KEYS:
		var bucket: Array = samples.get(key, [])
		var values: Array[float] = []
		for raw in bucket:
			values.append(float(raw))
		var p50: float = _percentile(values, 0.5)
		out[key] = {
			"samples": values.size(),
			"p50": p50,
			"status": BalanceTargets.boss_act_status(p50) if bucket.size() > 0 else "",
		}
	return out


static func _record_route_stats(stats: Dictionary, route: String, victory: bool) -> void:
	var entry: Dictionary = stats.get(route, {"runs": 0, "victories": 0})
	entry["runs"] = int(entry.get("runs", 0)) + 1
	if victory:
		entry["victories"] = int(entry.get("victories", 0)) + 1
	stats[route] = entry


static func _record_card_stats(stats: Dictionary, record: Dictionary, victory: bool) -> void:
	var picked: Dictionary = {}
	for raw in record.get("events", []):
		if not (raw is Dictionary):
			continue
		var event: Dictionary = raw
		if str(event.get("kind", "")) != "card":
			continue
		var data: Dictionary = event.get("data", {})
		var card_id: String = str(data.get("id", ""))
		if card_id == "":
			continue
		var entry: Dictionary = stats.get(card_id, {"picks": 0, "runs": 0, "wins": 0})
		entry["picks"] = int(entry.get("picks", 0)) + 1
		stats[card_id] = entry
		picked[card_id] = true
	for card_id in picked.keys():
		var entry: Dictionary = stats.get(card_id, {"picks": 0, "runs": 0, "wins": 0})
		entry["runs"] = int(entry.get("runs", 0)) + 1
		if victory:
			entry["wins"] = int(entry.get("wins", 0)) + 1
		stats[card_id] = entry


static func _event_pacing_clock(event: Dictionary) -> float:
	var combat: float = float(event.get("c", -1.0))
	if combat >= 0.0:
		return combat
	return float(event.get("t", -1.0))


static func _collect_wave_clears(samples: Dictionary, record: Dictionary) -> void:
	var starts: Dictionary = {}
	for raw in record.get("events", []):
		if not (raw is Dictionary):
			continue
		var event: Dictionary = raw
		var kind: String = str(event.get("kind", ""))
		var data: Dictionary = event.get("data", {})
		if kind == "wave_start":
			var start_wave: int = int(data.get("wave", 0))
			if start_wave > 0:
				starts[start_wave] = _event_pacing_clock(event)
		elif kind == "wave_clear":
			var clear_wave: int = int(data.get("wave", 0))
			if clear_wave <= 0 or not starts.has(clear_wave):
				continue
			var elapsed: float = _event_pacing_clock(event) - float(starts[clear_wave])
			if elapsed < 0.0:
				continue
			var entry: Dictionary = samples.get(clear_wave, {"is_elite": bool(data.get("elite", false)), "values": []})
			var values: Array = entry.get("values", [])
			values.append(elapsed)
			entry["values"] = values
			entry["is_elite"] = bool(data.get("elite", entry.get("is_elite", false)))
			samples[clear_wave] = entry


static func _finalize_wave_clears(samples: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for wave_key in samples.keys():
		var entry: Dictionary = samples[wave_key]
		var values: Array[float] = []
		for raw in entry.get("values", []):
			values.append(float(raw))
		var is_elite: bool = bool(entry.get("is_elite", false))
		var p50: float = _percentile(values, 0.5)
		out[str(wave_key)] = {
			"samples": values.size(),
			"is_elite": is_elite,
			"p25": _percentile(values, 0.25),
			"p50": p50,
			"p75": _percentile(values, 0.75),
			"status": BalanceTargets.wave_clear_status(p50, is_elite) if values.size() > 0 else "",
		}
	return out


static func _wave_clear_report(stats_raw: Variant) -> String:
	if not (stats_raw is Dictionary):
		return "波次清场 P50：无样本"
	var stats: Dictionary = stats_raw
	if stats.is_empty():
		return "波次清场 P50：无样本"
	var order: Array[int] = []
	for key in stats.keys():
		order.append(int(key))
	order.sort()
	var parts: PackedStringArray = []
	for wave in order:
		var entry: Dictionary = stats.get(str(wave), {})
		parts.append("W%d %s %.1fs(%s)" % [
			wave,
			"精英" if bool(entry.get("is_elite", false)) else "普通",
			float(entry.get("p50", 0.0)),
			_status_label(str(entry.get("status", ""))),
		])
	return "波次清场 P50：" + " | ".join(parts)


static func _finalize_route_stats(stats: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for route in stats.keys():
		var entry: Dictionary = stats[route]
		var runs: int = int(entry.get("runs", 0))
		var victories: int = int(entry.get("victories", 0))
		out[route] = {
			"runs": runs,
			"victories": victories,
			"win_rate": float(victories) / float(runs) if runs > 0 else 0.0,
		}
	return out


static func _finalize_card_stats(stats: Dictionary, total_picks: int) -> Dictionary:
	var out: Dictionary = {}
	for card_id in stats.keys():
		var entry: Dictionary = stats[card_id]
		var picks: int = int(entry.get("picks", 0))
		var runs: int = int(entry.get("runs", 0))
		var wins: int = int(entry.get("wins", 0))
		out[card_id] = {
			"picks": picks,
			"pick_share": float(picks) / float(total_picks) if total_picks > 0 else 0.0,
			"runs": runs,
			"wins": wins,
			"win_rate": float(wins) / float(runs) if runs > 0 else 0.0,
		}
	return out


static func _status_label(status: String) -> String:
	match status:
		BalanceTargets.STATUS_TOO_FAST:
			return "过快"
		BalanceTargets.STATUS_TOO_SLOW:
			return "过慢"
		BalanceTargets.STATUS_IN_RANGE:
			return "区间内"
	return "无样本"
