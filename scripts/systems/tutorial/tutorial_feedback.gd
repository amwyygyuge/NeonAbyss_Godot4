extends RefCounted

## 训练舱时机反馈的纯规则层：只做「按早 / 按晚 / 朝向 / 距离」归因、提示节流与文案，
## 不碰节点与真实战斗结算，便于无头回归直接覆盖边界值。

## 红条落下前仍算「来得及」的提前量：冲刺无敌 0.18s + 操作容错。
const DODGE_EARLY_GRACE: float = 0.34
## 白闪之后仍算「按键太晚」的判定窗，覆盖训练机偶一次突进。
const LATE_GRACE: float = 0.50
## 同一课目最多提示次数 / 两条提示之间的最小间隔（训练时钟秒）。
const MAX_FEEDBACK_PER_LESSON: int = 6
const FEEDBACK_COOLDOWN: float = 1.6

const CODE_PARRY_EARLY := "parry_early"
const CODE_PARRY_LATE := "parry_late"
const CODE_PARRY_FACING := "parry_facing"
const CODE_PARRY_FAR := "parry_far"
const CODE_PARRY_MISSED := "parry_missed"
const CODE_PARRY_HOLDING := "parry_holding"

const CODE_DODGE_EARLY := "dodge_early"
const CODE_DODGE_LATE := "dodge_late"
const CODE_DODGE_MISSED := "dodge_missed"
const CODE_DODGE_OK := "dodge_ok"

const CODE_EXEC_READY := "exec_ready"
const CODE_EXEC_FAR := "exec_far"
const CODE_EXEC_LOST := "exec_lost"

const TEXT: Dictionary = {
	CODE_PARRY_EARLY: "太早了 · 先松开 [L]，下次闪白时再按",
	CODE_PARRY_LATE: "太晚了 · 看到白闪就按 [L]",
	CODE_PARRY_FACING: "方向不对 · 盾面要对着训练机偶再按 [L]",
	CODE_PARRY_FAR: "太远 · 白闪前贴近到一步之内再按 [L]",
	CODE_PARRY_MISSED: "这一下没挡 · 白闪亮起就按一下 [L]",
	CODE_PARRY_HOLDING: "按住 [L] 只是普通格挡 · 白闪闪起要重新按一下",
	CODE_DODGE_EARLY: "太早 · 红条落下的瞬间再按 [K]，冲刺无敌很短",
	CODE_DODGE_LATE: "太晚 · 红条一落就要按 [K]，别等它撞上来",
	CODE_DODGE_MISSED: "红光挡不住 · 红条落下的瞬间按 [K] 冲刺",
	CODE_DODGE_OK: "",
	CODE_EXEC_READY: "金色锁环亮起 · 现在按 [U] / [Y] 瞬闪处决",
	CODE_EXEC_FAR: "太远 · 先贴近金色锁环再按 [U] / [Y]",
	CODE_EXEC_LOST: "机偶已恢复 · 再用 [J] / [X] 打出失衡后按 [U] / [Y]",
}


static func text(code: String) -> String:
	return str(TEXT.get(code, ""))


## 弹反按键失败归因：成功与否由真实战斗结算，这里只解释「为什么没成」。
## 返回空串表示这次按键在几何与时序上都来得及，不额外提示。
static func judge_guard_press(
	t_press: float,
	parry_window: float,
	flash_at: float,
	strike_at: float,
	in_front_arc: bool,
	distance: float,
	reach: float
) -> String:
	if not in_front_arc:
		return CODE_PARRY_FACING
	if t_press > strike_at:
		return CODE_PARRY_LATE if t_press <= strike_at + LATE_GRACE else ""
	# 格挡窗在闪白之前就关了：按得太早，白闪来时窗口已经没了。
	if t_press + parry_window < flash_at:
		return CODE_PARRY_EARLY
	# 白闪拍点在射程外：窗口对得上，但扫不到。
	if distance > reach:
		return CODE_PARRY_FAR
	return ""


## 闪避按键归因：红条最后一段或突进中才算躲开；突进已经命中则只会是「太晚」。
static func judge_dodge_press(telegraph_remaining: float, lunge_active: bool, strike_landed: bool) -> String:
	if strike_landed:
		return CODE_DODGE_LATE
	if lunge_active:
		return CODE_DODGE_OK
	if telegraph_remaining <= 0.0:
		return CODE_DODGE_LATE
	if telegraph_remaining <= DODGE_EARLY_GRACE:
		return CODE_DODGE_OK
	return CODE_DODGE_EARLY


## 提示节流：每次机偶出手最多一条，课目总量与最小间隔兜底，避免教学刷屏。
static func allows_feedback(shown: int, cycle_used: bool, now: float, last_at: float) -> bool:
	if cycle_used or shown >= MAX_FEEDBACK_PER_LESSON:
		return false
	return now - last_at >= FEEDBACK_COOLDOWN
