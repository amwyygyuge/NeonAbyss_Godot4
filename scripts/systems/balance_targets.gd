class_name BalanceTargets
extends RefCounted

## 单局节奏契约：所有调参与报告都以这组时间窗为准，不再凭手感各自调数。
## 参考哈迪斯的「小房间短、Boss 有固定窗口」节奏，按本项目 6 波 + Boss 体量缩放。
## 注意：这是目标区间，不是断言；静态模型与实机遥测都用同一份区间判定。
## 时长口径统一为未缩放实战时钟（combat_sec）：世界时钟受 SAN 流速/子弹时间影响，不参与判定。

## 依据两局真人样本（普通波实测 14–51s、中位约 38s）把普通波目标从 15–30s 校准到 25–45s。
const NORMAL_WAVE_CLEAR_MIN_SEC: float = 25.0
const NORMAL_WAVE_CLEAR_MAX_SEC: float = 45.0
const ELITE_WAVE_CLEAR_MIN_SEC: float = 35.0
const ELITE_WAVE_CLEAR_MAX_SEC: float = 55.0
const BOSS_TTK_MIN_SEC: float = 90.0
const BOSS_TTK_MAX_SEC: float = 120.0
const BOSS_ACT_MIN_SEC: float = 30.0
const BOSS_ACT_MAX_SEC: float = 40.0
## 依据两局真人样本（真实战斗 5.3–5.7 分钟）把整局目标从 10–15 分钟校准到 6–8 分钟。
const RUN_DURATION_MIN_SEC: float = 360.0
const RUN_DURATION_MAX_SEC: float = 480.0

## Boss HP 校准落点：按 P50 实测 DPS × 目标 TTK 反推，再取整到 500，
## 避免手调大数时出现拍脑袋值。
const BOSS_TTK_TARGET_SEC: float = 105.0
const BOSS_HP_ROUND_STEP: float = 500.0

const STATUS_TOO_FAST: String = "too_fast"
const STATUS_IN_RANGE: String = "in_range"
const STATUS_TOO_SLOW: String = "too_slow"


static func wave_clear_window(is_elite: bool) -> Vector2:
	if is_elite:
		return Vector2(ELITE_WAVE_CLEAR_MIN_SEC, ELITE_WAVE_CLEAR_MAX_SEC)
	return Vector2(NORMAL_WAVE_CLEAR_MIN_SEC, NORMAL_WAVE_CLEAR_MAX_SEC)


static func boss_ttk_window() -> Vector2:
	return Vector2(BOSS_TTK_MIN_SEC, BOSS_TTK_MAX_SEC)


static func boss_act_window() -> Vector2:
	return Vector2(BOSS_ACT_MIN_SEC, BOSS_ACT_MAX_SEC)


static func run_duration_window() -> Vector2:
	return Vector2(RUN_DURATION_MIN_SEC, RUN_DURATION_MAX_SEC)


static func classify(seconds: float, window: Vector2) -> String:
	if seconds <= 0.0:
		return STATUS_TOO_FAST
	if seconds < window.x:
		return STATUS_TOO_FAST
	if seconds > window.y:
		return STATUS_TOO_SLOW
	return STATUS_IN_RANGE


static func wave_clear_status(seconds: float, is_elite: bool) -> String:
	return classify(seconds, wave_clear_window(is_elite))


static func boss_ttk_status(seconds: float) -> String:
	return classify(seconds, boss_ttk_window())


static func boss_act_status(seconds: float) -> String:
	return classify(seconds, boss_act_window())


static func run_duration_status(seconds: float) -> String:
	return classify(seconds, run_duration_window())


## 实测 DPS 反推目标 Boss HP；median_dps <= 0 表示样本不足。
static func boss_hp_for_ttk(median_dps: float, target_ttk_sec: float = BOSS_TTK_TARGET_SEC) -> float:
	if median_dps <= 0.0 or target_ttk_sec <= 0.0:
		return 0.0
	var raw: float = median_dps * target_ttk_sec
	return round(raw / BOSS_HP_ROUND_STEP) * BOSS_HP_ROUND_STEP
