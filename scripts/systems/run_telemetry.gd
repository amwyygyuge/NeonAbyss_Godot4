class_name RunTelemetry
extends RefCounted

## 局内平衡遥测：只记录可序列化的标量，不依赖 UI / 场景节点。
## 生产写 user://balance_runs.jsonl；测试可改 write_path 后直接读取。
## 设计原则：记录“发生了什么”，不在记录阶段做平衡判断。

const SCHEMA_VERSION: int = 1
const DEFAULT_PATH: String = "user://balance_runs.jsonl"
const MAX_EVENTS: int = 512

var enabled: bool = true
var write_path: String = DEFAULT_PATH
## 可选游戏时钟（通常为 arena.elapsed）；为空时退回真实墙钟。
var clock: Callable = Callable()
var _run: Dictionary = {}
var _events: Array[Dictionary] = []
var _started_msec: int = 0


func begin_run(info: Dictionary) -> void:
	_run = {
		"schema": SCHEMA_VERSION,
		"started_unix": int(Time.get_unix_time_from_system()),
		"mode": str(info.get("mode", "standard")),
		"seed": int(info.get("seed", 0)),
		"stage_id": str(info.get("stage_id", "")),
		"protocols": info.get("protocols", []).duplicate(),
		"protocol_heat": int(info.get("protocol_heat", 0)),
		"assist": bool(info.get("assist", false)),
	}
	_events.clear()
	_started_msec = Time.get_ticks_msec()


func record(kind: String, data: Dictionary = {}) -> void:
	if not enabled:
		return
	if _events.size() >= MAX_EVENTS:
		return
	_events.append({
		"t": elapsed(),
		"kind": kind,
		"data": data.duplicate(true),
	})


func elapsed() -> float:
	if clock.is_valid():
		return float(clock.call())
	return float(Time.get_ticks_msec() - _started_msec) / 1000.0


func finalize(summary: Dictionary) -> Dictionary:
	var out: Dictionary = _run.duplicate(true)
	out["duration_sec"] = elapsed()
	out["events"] = _events.duplicate(true)
	out["summary"] = summary.duplicate(true)
	return out


## 追加一行 JSONL；目录不存在时直接失败并返回 false，不阻塞战斗。
func commit(summary: Dictionary) -> bool:
	var record: Dictionary = finalize(summary)
	return append_record(record)


func append_record(record: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(write_path, FileAccess.READ_WRITE)
	file = file if file != null else FileAccess.open(write_path, FileAccess.WRITE)
	if file == null:
		return false
	file.seek_end()
	file.store_line(JSON.stringify(record))
	file.close()
	return true
