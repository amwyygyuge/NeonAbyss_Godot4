class_name Ch1BossActs
extends RefCounted

## 第一章首领三幕剧本（纯数据 · 单一调参入口）。
##
## 一幕 = 「血量区间 + 能力开关 + 节奏参数」的值对象：
## 谁开激光、谁开沉眠之眼、井潮多快、触手多久一次全在这张表里。
## `CthulhuBoss` 只查询能力开关与节奏，`Ch1CthulhuMechanics` 只查询井潮间隔，
## 两边都不再各自写一份 `phase == 2` 判断——改手感只改这里，改完跑
## `tests/boss_acts_suite.tscn`。

const ACT_COUNT: int = 3

## 七成血进第二幕（替代原来的一刀 50% 硬切），四成血进第三幕。
const ACTS: Array[Dictionary] = [
	{
		"act": 1,
		"id": "breach",
		"enter_ratio": 1.0,
		"title": "第一幕 // 破封",
		"banner": "第一幕 · 黄光横扫可 [L] 弹反破防",
		"laser_enabled": false,
		"eye_enabled": false,
		"tide_interval": 13.0,
		"pattern_cooldown": 1.45,
		"recovery_cd": 1.15,
		"tentacle_cd": 3.4,
		"laser_cd": 13.0,
		"move_mult": 1.05,
		"spiral_speed": 1.10,
	},
	{
		"act": 2,
		"id": "gaze",
		"enter_ratio": 0.70,
		"title": "第二幕 // 凝视",
		"banner": "第二幕 · 二连金扫可弹反，红光激光不可格挡，击破「沉眠之眼」重创首领",
		"laser_enabled": true,
		"eye_enabled": true,
		"tide_interval": 7.4,
		"pattern_cooldown": 1.15,
		"recovery_cd": 0.90,
		"tentacle_cd": 2.9,
		"laser_cd": 10.5,
		"move_mult": 1.24,
		"spiral_speed": 1.78,
	},
	{
		"act": 3,
		"id": "collapse",
		"enter_ratio": 0.40,
		"title": "第三幕 // 失控",
		"banner": "第三幕 · 金金红三连斩与激光交错，穿身绕背找收招窗口！",
		"laser_enabled": true,
		"eye_enabled": false,
		"tide_interval": 3.6,
		"pattern_cooldown": 0.90,
		"recovery_cd": 0.70,
		"tentacle_cd": 2.4,
		"laser_cd": 8.0,
		"move_mult": 1.35,
		"spiral_speed": 2.10,
	},
]

## 二阶段（贴图/灯光/炫光）切换点：七成血。视觉二阶段与幕推进同源，避免两套阈值。
const PHASE_TWO_RATIO: float = 0.70

## 古神协议「狂怒」在出生即二阶段时，幕内节奏再收紧一档（激光仍受幕开关限制）。
const FRENZY_RATE_BONUS: float = 1.10


static func index_for_ratio(ratio: float) -> int:
	var found: int = 0
	for i in range(ACTS.size()):
		if ratio <= float(ACTS[i]["enter_ratio"]):
			found = i
	return found


static func def_at(index: int) -> Dictionary:
	return ACTS[clampi(index, 0, ACTS.size() - 1)]


static func index_for_act(act: int) -> int:
	for i in range(ACTS.size()):
		if int(ACTS[i]["act"]) == act:
			return i
	return 0


static func act_number(index: int) -> int:
	return int(def_at(index)["act"])


static func tide_interval_for_ratio(ratio: float) -> float:
	return float(def_at(index_for_ratio(ratio))["tide_interval"])
