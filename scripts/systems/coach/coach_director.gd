class_name CoachDirector
extends Node

## 情境内教学导演：把「第一次遇到」变成一条可读提示，而不是独立教学房。
##
## 规则是数据（`RULES`），事件由战斗代码喂进来：黄光/红光前摇、失衡锁定、
## 弹药耗尽、收容井潮汐。每条规则只提示一次；`RETRY_DELAY` 秒内没做对动作
## 再给一条更直接的二次提示。已读状态写进存档，二周目不再啰嗦。

signal hint_requested(text: String)
signal opening_hint_changed(text: String)

const OPENING_EXECUTE := "锁环亮起 · 按 [U] / 手柄 [Y] 瞬闪处决"
const OPENING_OVERDRIVE := "敌人已靠近 · 按 [O] / 手柄 [B] 释放超载"
const OPENING_HOLD := 3.5

const RETRY_DELAY: float = 6.0
const KIND_GOLD: String = "parryable"
const KIND_CRIMSON: String = "unblockable"

## `success` 是解除二次提示的成功事件 id，由 `notice_success()` 命中。
const RULES: Dictionary = {
	"parry": {
		"trigger": "gold_telegraph",
		"text": "黄光转白时按 [L] 弹反破防",
		"retry": "面向敌人，等黄光闪白再按 [L]",
		"success": ["parry"],
	},
	"dodge": {
		"trigger": "crimson_telegraph",
		"text": "红光不可格挡 · 按 [K] 冲刺闪避",
		"retry": "红光挡不住！按 [K] 冲出去",
		"success": ["dodge"],
	},
	"execute": {
		"trigger": "enemy_executable",
		"text": "失衡锁定 · 按 [U] / 手柄 [Y] 瞬闪处决回资源",
		"retry": "红金锁环亮起时按 [U] / 手柄 [Y]",
		"success": ["execute"],
	},
	"ammo": {
		"trigger": "ammo_empty",
		"text": "弹药耗尽 · [J] 近战或弹反回弹",
		"retry": "没子弹就贴上去 [J]，命中回弹",
		"success": ["ammo_refilled"],
	},
	"tide": {
		"trigger": "pit_surge",
		"text": "收容井泄漏 · 预警圈不可格挡：按 [K] 穿环或躲锚柱",
		"retry": "冲出圈外，或按 [K] 穿过去",
		"success": ["tide_survived"],
	},
	"basics": {
		"trigger": "run_start",
		"text": "先记：WASD 移动 · J 连斩 · K 闪避 · L 格挡/弹反 · F 交互",
		"success": [],
	},
}

var enabled: bool = true
var _execution_shown: bool = false
var _overdrive_shown: bool = false
var _opening_hint: String = ""
var _opening_timer: float = 0.0
var _seen: Dictionary = {}
## rule_id -> 距离二次提示的剩余秒数
var _pending: Dictionary = {}


func reset() -> void:
	enabled = true
	_pending.clear()
	_execution_shown = false
	_overdrive_shown = false
	_set_opening_hint("")


## 第一局单独引导，不受挑战模式已读状态影响。只在首个可操作的处决窗口请求慢动作。
func update_opening(can_execute: bool, can_burst: bool) -> bool:
	if can_execute and not _execution_shown:
		_execution_shown = true
		# 急迫的处决窗口可打断超载提示，窗口结束后仍须重新确认敌人距离和能量。
		if _opening_hint == OPENING_OVERDRIVE:
			_overdrive_shown = false
		_mark_seen("execute")
		_set_opening_hint(OPENING_EXECUTE)
		return true
	if _opening_hint == OPENING_EXECUTE and not can_execute:
		_set_opening_hint("")
	if _opening_hint == OPENING_OVERDRIVE and not can_burst:
		_set_opening_hint("")
	if can_burst and not _overdrive_shown and _opening_hint.is_empty():
		_overdrive_shown = true
		_set_opening_hint(OPENING_OVERDRIVE)
	return false


func _set_opening_hint(text: String) -> void:
	if _opening_hint == text:
		return
	_opening_hint = text
	_opening_timer = OPENING_HOLD
	opening_hint_changed.emit(text)


## 绑定存档里的已读表（Dictionary 是引用类型，命中即写回）。
func bind_seen(seen: Dictionary) -> void:
	_seen = seen


func is_seen(rule_id: String) -> bool:
	return bool(_seen.get(rule_id, false))


func notice_telegraph(kind: String, _pos: Vector2) -> void:
	if kind == KIND_GOLD:
		_fire("parry")
	elif kind == KIND_CRIMSON:
		_fire("dodge")


func notice_executable() -> void:
	_fire("execute")


func notice_ammo(ammo: float) -> void:
	if ammo <= 0.0:
		_fire("ammo")
	else:
		notice_success("ammo_refilled")


func notice_pit_surge() -> void:
	_fire("tide")


func notice_run_start() -> void:
	_fire("basics")



## 成功事件：解除该规则待补的二次提示（每帧调用时零成本早退）。
func notice_success(success_id: String) -> void:
	if _pending.is_empty():
		return
	for rule_id in RULES:
		if success_id in (RULES[rule_id]["success"] as Array):
			_pending.erase(rule_id)


func step(delta: float) -> void:
	if not _opening_hint.is_empty():
		_opening_timer -= delta
		if _opening_timer <= 0.0:
			_set_opening_hint("")
		return
	if _pending.is_empty():
		return
	for rule_id in _pending.keys():
		var remaining: float = float(_pending[rule_id]) - delta
		if remaining > 0.0:
			_pending[rule_id] = remaining
			continue
		_pending.erase(rule_id)
		hint_requested.emit(str(RULES[rule_id]["retry"]))


func _mark_seen(rule_id: String) -> void:
	# _seen 通常与存档引用同一张表，先让存档执行首次写入。
	SaveManager.mark_tutorial_seen(rule_id)
	_seen[rule_id] = true


func _fire(rule_id: String) -> void:
	if not enabled or not _opening_hint.is_empty() or is_seen(rule_id) or _pending.has(rule_id):
		return
	_mark_seen(rule_id)
	hint_requested.emit(str(RULES[rule_id]["text"]))
	if (RULES[rule_id] as Dictionary).has("retry"):
		_pending[rule_id] = RETRY_DELAY
