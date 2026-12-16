class_name RunTelemetry
extends RefCounted

## 局内平衡遥测：只记录可序列化的标量，不依赖 UI / 场景节点。
## 生产写 user://balance_runs.jsonl；测试可改 write_path 后直接读取。
## 设计原则：记录“发生了什么”，不在记录阶段做平衡判断。
##
## 两套时钟（都靠 arena 的 PROCESS_MODE_PAUSABLE 自动排除菜单/升级/商店暂停）：
## - 世界时钟 clock（arena.elapsed）：按世界缩放推进，子弹时间/慢动作会变慢，是“游戏内时间”。
## - 实战时钟 combat_clock（arena.combat_seconds）：未缩放的真实秒数，只累积 COMBAT/BOSS_FIGHT 帧，
##   停下看结算、终端选卡、波间整备都不计入。Boss TTK / 死亡存活都按它算。
##
## 数据来源 source 决定这局是否进入默认（人类）汇总：
## - human：真人正常开局；bot：autoplay_bot 驱动；debug：局内用过调试钩子（跳波/跳 Boss/无敌等）；
## - unknown：旧版本没有 source 字段的遗留记录。continuation=true 表示从存档检查点续跑。
## 默认人类汇总排除 bot / debug / unknown / continuation，可用 summarize(records, "all") 看全部。

const SCHEMA_VERSION: int = 2
const DEFAULT_PATH: String = "user://balance_runs.jsonl"
const MAX_EVENTS: int = 512

const SOURCE_HUMAN: String = "human"
const SOURCE_BOT: String = "bot"
const SOURCE_DEBUG: String = "debug"
const SOURCE_UNKNOWN: String = "unknown"
const SOURCES: Array[String] = [SOURCE_HUMAN, SOURCE_BOT, SOURCE_DEBUG, SOURCE_UNKNOWN]

## 结算关键事件不受 MAX_EVENTS 限制：小怪击杀刷屏后仍必须留下 Boss 击破/死亡/结束时间。
const CRITICAL_KINDS: Array[String] = ["boss_start", "boss_kill", "player_death", "revive_triggered", "run_end", "abandon"]

## 进程级落盘路径覆盖：测试/探针把遥测隔离到独立文件，避免污染生产 JSONL。
static var path_override: String = ""
## 进程级来源覆盖：autoplay_bot 启动时设为 bot，测试可设 debug；begin_run 未显式传 source 时使用。
static var source_override: String = ""

var enabled: bool = true
var write_path: String = DEFAULT_PATH
## 可选游戏时钟（通常为 arena.elapsed）；为空时退回真实墙钟。
var clock: Callable = Callable()
## 可选未缩放实战时钟（通常为 arena.combat_seconds）；为空时事件不带 c 字段、实战时长记 -1。
var combat_clock: Callable = Callable()

var source: String = SOURCE_UNKNOWN
var continuation: bool = false
var _run: Dictionary = {}
var _events: Array[Dictionary] = []
var _dropped_events: int = 0
var _started_msec: int = 0


static func is_known_source(value: String) -> bool:
	return SOURCES.has(value)


## 归一化来源标签：未知/空值一律记 unknown（旧记录即“来源不可考”）。
static func normalize_source(value: Variant) -> String:
	var text: String = str(value)
	return text if SOURCES.has(text) else SOURCE_UNKNOWN


## 新局默认来源：进程覆盖优先，否则按真人局处理。
static func default_source() -> String:
	return source_override if is_known_source(source_override) else SOURCE_HUMAN


func begin_run(info: Dictionary) -> void:
	if path_override != "" and write_path == DEFAULT_PATH:
		write_path = path_override
	var explicit: String = str(info.get("source", ""))
	source = normalize_source(explicit) if explicit != "" else default_source()
	continuation = bool(info.get("continuation", false))
	_run = {
		"schema": SCHEMA_VERSION,
		"started_unix": int(Time.get_unix_time_from_system()),
		"mode": str(info.get("mode", "standard")),
		"seed": int(info.get("seed", 0)),
		"stage_id": str(info.get("stage_id", "")),
		"protocols": info.get("protocols", []).duplicate(),
		"protocol_heat": int(info.get("protocol_heat", 0)),
		"assist": bool(info.get("assist", false)),
		"source": source,
		"continuation": continuation,
	}
	_events.clear()
	_dropped_events = 0
	_started_msec = Time.get_ticks_msec()


## 局内用过会改变战斗结果/跳过内容的调试钩子后调用：整局改标 debug，默认人类汇总会整局排除。
func mark_debug(reason: String = "") -> void:
	if _run.is_empty():
		return
	source = SOURCE_DEBUG
	_run["source"] = SOURCE_DEBUG
	record("debug", {"reason": reason})


func record(kind: String, data: Dictionary = {}) -> void:
	if not enabled:
		return
	if _events.size() >= MAX_EVENTS and not CRITICAL_KINDS.has(kind):
		_dropped_events += 1
		return
	var entry: Dictionary = {
		"t": elapsed(),
		"kind": kind,
		"data": data.duplicate(true),
	}
	var combat: float = combat_elapsed()
	if combat >= 0.0:
		entry["c"] = combat
	_events.append(entry)


func elapsed() -> float:
	if clock.is_valid():
		return float(clock.call())
	return float(Time.get_ticks_msec() - _started_msec) / 1000.0


## 未缩放的真实实战秒数；未接 combat_clock 时返回 -1（调用方按“不可考”处理，不要当成 0 秒）。
func combat_elapsed() -> float:
	if combat_clock.is_valid():
		return float(combat_clock.call())
	return -1.0


func finalize(summary: Dictionary) -> Dictionary:
	var out: Dictionary = _run.duplicate(true)
	out["source"] = source
	out["continuation"] = continuation
	out["duration_sec"] = elapsed()
	out["combat_sec"] = combat_elapsed()
	out["dropped_events"] = _dropped_events
	out["events"] = _events.duplicate(true)
	out["summary"] = summary.duplicate(true)
	return out


## 追加一行 JSONL；目录不存在时直接失败并返回 false，不阻塞战斗。
func commit(summary: Dictionary) -> bool:
	var record_out: Dictionary = finalize(summary)
	return append_record(record_out)


func append_record(record_out: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(write_path, FileAccess.READ_WRITE)
	file = file if file != null else FileAccess.open(write_path, FileAccess.WRITE)
	if file == null:
		return false
	file.seek_end()
	file.store_line(JSON.stringify(record_out))
	file.close()
	return true
