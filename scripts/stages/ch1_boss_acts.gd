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

## 每幕除能力开关外还带一组「转幕演出」参数（强调色 / 震屏 / 顿帧 / 冲击帧强度）：
## 三幕读起来必须是三种不同的场面，而不是同一段特效播三遍。
## 七成血进第二幕（替代原来的一刀 50% 硬切），三成五血进第三幕。
const ACTS: Array[Dictionary] = [
	{
		"act": 1,
		"id": "breach",
		"enter_ratio": 1.0,
		"title": "第一幕 // 破封",
		"banner": "第一幕 · 黄光横扫可 [L] 弹反破防",
		"accent": Color(0.58, 0.22, 0.96, 1.0),
		"shift_shake": 12.0,
		"shift_zoom": 0.040,
		"shift_impact": 0.45,
		"laser_enabled": false,
		"eye_enabled": false,
		"tide_interval": 13.0,
		"pattern_cooldown": 1.45,
		"recovery_cd": 1.15,
		"tentacle_cd": 3.4,
		"laser_cd": 13.0,
		"laser_initial_delay": 3.0,
		"blink_cd": 0.0,
		"move_mult": 1.05,
		"spiral_speed": 1.10,
	},
	{
		"act": 2,
		"id": "gaze",
		"enter_ratio": 0.70,
		"title": "第二幕 // 凝视",
		"banner": "第二幕 · 二连金扫可弹反，红光激光不可格挡，击破「沉眠之眼」重创首领",
		"accent": Color(0.49, 1.0, 0.0, 1.0),
		"shift_shake": 16.0,
		"shift_zoom": 0.050,
		"shift_impact": 0.65,
		"laser_enabled": true,
		"eye_enabled": true,
		# P2 平衡：第二幕是「压迫」而非「连招锁死」，招式间保留稳定输出窗。
		"tide_interval": 9.5,
		"pattern_cooldown": 1.45,
		"recovery_cd": 1.35,
		"tentacle_cd": 4.0,
		"laser_cd": 14.0,
		"laser_initial_delay": 5.0,
		"blink_cd": 4.5,
		"move_mult": 1.24,
		"spiral_speed": 1.78,
	},
	{
		"act": 3,
		"id": "collapse",
		"enter_ratio": 0.35,
		"title": "第三幕 // 失控",
		"banner": "第三幕 · 金金红三连斩与激光交错，穿身绕背找收招窗口！",
		"accent": Color(1.0, 0.12, 0.26, 1.0),
		"shift_shake": 22.0,
		"shift_zoom": 0.065,
		"shift_impact": 0.90,
		"laser_enabled": true,
		"eye_enabled": false,
		"tide_interval": 3.6,
		# P2 平衡：真人样本第三幕 DPS 比前两幕低 30%~70%，适当放宽招式间隔与后摇，保留最密一幕的定位。
		"pattern_cooldown": 1.00,
		"recovery_cd": 0.85,
		"tentacle_cd": 2.4,
		"laser_cd": 8.0,
		"laser_initial_delay": 3.0,
		"blink_cd": 0.0,
		"move_mult": 1.35,
		"spiral_speed": 2.10,
	},
]

## 二阶段（贴图/灯光/炫光）切换点：七成血。视觉二阶段与幕推进同源，避免两套阈值。
const PHASE_TWO_RATIO: float = 0.70

## 转幕（转阶段）演出：首领停手并进入无敌，避免玩家在转场瞬间跳过新阶段节奏。
## 这段无敌窗口同时也是转幕演出的长度：沉眠之眼就在这段里「掀开眼睑」。
const PHASE_SHIFT_INVULN_SEC: float = 2.6
const PHASE_SHIFT_RECOVER_SEC: float = 0.25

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


## 幕强调色：转幕环形波、故障方块与横幅共用同一色，玩家一眼认出现在是第几幕。
static func accent_for(index: int) -> Color:
	var accent: Color = def_at(index).get("accent", Color(0.58, 0.22, 0.96, 1.0))
	return accent


static func tide_interval_for_ratio(ratio: float) -> float:
	return float(def_at(index_for_ratio(ratio))["tide_interval"])
