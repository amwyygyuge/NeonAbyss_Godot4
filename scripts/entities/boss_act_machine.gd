class_name BossActMachine
extends RefCounted

## 首领幕状态机：只吃血量比例，单向推进，每幕只进入一次。
##
## 数据与阈值在 `Ch1BossActs`；这层只负责「现在第几幕」和「刚换幕了吗」，
## 不碰招式、不碰表现。首领脚本用它决定能力开关，章节机制用它决定井潮节奏，
## 因此两边读到的永远是同一幕。

var _index: int = 0


func reset() -> void:
	_index = 0


## 返回 true 表示本次调用跨过了幕边界，调用方据此播一次转幕演出。
func step(hp_ratio: float) -> bool:
	var next_index: int = Ch1BossActs.index_for_ratio(hp_ratio)
	if next_index <= _index:
		return false
	_index = next_index
	return true


func index() -> int:
	return _index


func act_number() -> int:
	return Ch1BossActs.act_number(_index)


func def() -> Dictionary:
	return Ch1BossActs.def_at(_index)


func is_enabled(capability: String) -> bool:
	return bool(def().get(capability, false))


func set_act(act: int) -> void:
	_index = Ch1BossActs.index_for_act(act)
