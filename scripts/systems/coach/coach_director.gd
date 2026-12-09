class_name CoachDirector
extends Node

## 情境内教学导演：把「第一次遇到」变成一条可读提示，而不是独立教学房。
##
## 规则是数据（`RULES`），事件由战斗代码喂进来：黄光/红光前摇、失衡锁定、
## 弹药耗尽、收容井潮汐。每条规则只提示一次；`RETRY_DELAY` 秒内没做对动作
## 再给一条更直接的二次提示。已读状态写进存档，二周目不再啰嗦。

signal hint_requested(text: String)

const RETRY_DELAY: float = 6.0
const KIND_GOLD: String = "parryable"
const KIND_CRIMSON: String = "unblockable"

## `success` 是解除二次提示的成功事件 id，由 `notice_success()` 命中。
const RULES: Dictionary = {
	"parry": {
		"trigger": "gold_telegraph",
		"text": "黄光前摇 · 正面按 [L] 精准弹反（直接破防可斩杀）",
		"retry": "现在按 [L]！黄光一闪就按，晚了只是普通格挡",
		"success": ["parry"],
	},
	"dodge": {
		"trigger": "crimson_telegraph",
		"text": "红光不可格挡 · 按 [K] 极限闪避进入子弹时间",
		"retry": "红光挡不住！按 [K] 冲出去",
		"success": ["perfect_dodge"],
	},
	"execute": {
		"trigger": "enemy_executable",
		"text": "失衡锁定 · 按 [U] 瞬闪斩杀（回弹药/护盾/超载）",
		"retry": "红金锁环亮着时按 [U] 处决",
		"success": ["execute"],
	},
	"ammo": {
		"trigger": "ammo_empty",
		"text": "弹药耗尽 · [J] 近战命中与弹反都能回弹",
		"retry": "没子弹也能打：贴上去 [J]，命中就回弹",
		"success": ["ammo_refilled"],
	},
	"tide": {
		"trigger": "pit_surge",
		"text": "收容井泄漏 · 预警圈不可格挡，按 [K] 穿环或躲到锚柱后",
		"retry": "跑出圈外，或者按 [K] 直接穿过它",
		"success": ["tide_survived"],
	},
}

var _seen: Dictionary = {}
## rule_id -> 距离二次提示的剩余秒数
var _pending: Dictionary = {}


func reset() -> void:
	_pending.clear()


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



## 成功事件：解除该规则待补的二次提示（每帧调用时零成本早退）。
func notice_success(success_id: String) -> void:
	if _pending.is_empty():
		return
	for rule_id in RULES:
		if success_id in (RULES[rule_id]["success"] as Array):
			_pending.erase(rule_id)


func step(delta: float) -> void:
	if _pending.is_empty():
		return
	for rule_id in _pending.keys():
		var remaining: float = float(_pending[rule_id]) - delta
		if remaining > 0.0:
			_pending[rule_id] = remaining
			continue
		_pending.erase(rule_id)
		hint_requested.emit(str(RULES[rule_id]["retry"]))


func _fire(rule_id: String) -> void:
	if is_seen(rule_id) or _pending.has(rule_id):
		return
	_seen[rule_id] = true
	SaveManager.mark_tutorial_seen(rule_id)
	hint_requested.emit(str(RULES[rule_id]["text"]))
	_pending[rule_id] = RETRY_DELAY
