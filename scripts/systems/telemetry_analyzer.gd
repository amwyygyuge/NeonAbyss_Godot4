class_name TelemetryAnalyzer
extends RefCounted

## 真实对局遥测汇总：读取 RunTelemetry 的 JSONL，输出胜率、时长、路线、
## 波次与 Boss TTK。静态 BalanceAnalyzer 负责“模型”，本类负责“实机”。

static func summarize_file(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return summarize([])
	var records: Array[Dictionary] = []
	while not file.eof_reached():
		var line: String = file.get_line().strip_edges()
		if line.is_empty():
			continue
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary:
			records.append(parsed)
	file.close()
	return summarize(records)


static func summarize(records: Array[Dictionary]) -> Dictionary:
	var runs: int = records.size()
	if runs == 0:
		return {
			"runs": 0, "victories": 0, "win_rate": 0.0, "abandoned": 0,
			"avg_duration_sec": 0.0, "median_duration_sec": 0.0,
			"avg_wave": 0.0, "modes": {}, "routes": {},
			"boss_ttk_avg": 0.0, "boss_ttk_samples": 0,
		}
	var victories: int = 0
	var abandoned: int = 0
	var durations: Array[float] = []
	var waves: Array[float] = []
	var boss_times: Array[float] = []
	var modes: Dictionary = {}
	var routes: Dictionary = {}
	for record in records:
		var summary: Dictionary = record.get("summary", {})
		if bool(summary.get("victory", false)):
			victories += 1
		if bool(summary.get("abandoned", false)):
			abandoned += 1
		durations.append(float(summary.get("elapsed", record.get("duration_sec", 0.0))))
		waves.append(float(summary.get("wave", summary.get("wave_reached", 0))))
		var mode: String = str(record.get("mode", "unknown"))
		modes[mode] = int(modes.get(mode, 0)) + 1
		var route: String = str(summary.get("route", "unknown"))
		routes[route] = int(routes.get(route, 0)) + 1
		var boss_time: float = _boss_elapsed(record)
		if boss_time > 0.0:
			boss_times.append(boss_time)
	return {
		"runs": runs,
		"victories": victories,
		"win_rate": float(victories) / float(runs),
		"abandoned": abandoned,
		"avg_duration_sec": _average(durations),
		"median_duration_sec": _median(durations),
		"avg_wave": _average(waves),
		"modes": modes,
		"routes": routes,
		"boss_ttk_avg": _average(boss_times),
		"boss_ttk_samples": boss_times.size(),
	}


static func format_report(summary: Dictionary) -> String:
	return "\n".join([
		"真实对局：%d 局 / %d 胜利 / 胜率 %.1f%% / 放弃 %d" % [
			int(summary.get("runs", 0)),
			int(summary.get("victories", 0)),
			float(summary.get("win_rate", 0.0)) * 100.0,
			int(summary.get("abandoned", 0)),
		],
		"时长：平均 %.1f 分钟 / 中位 %.1f 分钟 | 平均波次 %.1f" % [
			float(summary.get("avg_duration_sec", 0.0)) / 60.0,
			float(summary.get("median_duration_sec", 0.0)) / 60.0,
			float(summary.get("avg_wave", 0.0)),
		],
		"Boss TTK：平均 %.1f 秒（%d 个样本）" % [
			float(summary.get("boss_ttk_avg", 0.0)),
			int(summary.get("boss_ttk_samples", 0)),
		],
	])


static func _boss_elapsed(record: Dictionary) -> float:
	var boss_start: float = -1.0
	var run_end: float = -1.0
	for event in record.get("events", []):
		var kind: String = str(event.get("kind", ""))
		if kind == "boss_start":
			boss_start = float(event.get("t", -1.0))
		elif kind == "run_end":
			run_end = float(event.get("t", -1.0))
	if boss_start >= 0.0 and run_end >= boss_start:
		return run_end - boss_start
	return 0.0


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
