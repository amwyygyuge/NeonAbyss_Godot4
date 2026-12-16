class_name TutorialSequence
extends RefCounted

## 训练舱课目状态机：与节点/场景解耦，便于无头回归直接验证。
## 四节课依次通过后，玩家才允许进入正式零九区。

const LESSONS: Array[Dictionary] = [
	{
		"id": "attack",
		"title": "基础连斩",
		"event": "hit",
		"required": 3,
		"prompt": "WASD 移动 · 贴近训练机偶，按 [J] 连斩命中 3 次",
		"dummy_hp": 100000.0,
		"dummy_stagger": 100000.0,
	},
	{
		"id": "parry",
		"title": "精准弹反",
		"event": "parry",
		"prompt": "面向机偶，等黄光变成白闪时按一下 [L] 弹反",
		"dummy_hp": 100000.0,
		"dummy_stagger": 100000.0,
	},
	{
		"id": "dodge",
		"title": "红光闪避",
		"event": "dodge",
		"prompt": "红光不可格挡 · 红条落下的瞬间按 [K] 冲刺闪避（冲刺全程无敌）",
		"dummy_hp": 100000.0,
		"dummy_stagger": 100000.0,
	},
	{
		"id": "execute",
		"title": "破防斩杀",
		"event": "execute",
		"prompt": "用 [J] 累积失衡，金色锁环亮起时按 [U] 重创机偶",
		"dummy_hp": 100000.0,
		"dummy_stagger": 48.0,
	},
]

var index: int = 0
var hits: int = 0


func current_lesson() -> Dictionary:
	return LESSONS[clampi(index, 0, LESSONS.size() - 1)]


func step_number() -> int:
	return mini(index + 1, LESSONS.size())


func total_steps() -> int:
	return LESSONS.size()


func is_complete() -> bool:
	return index >= LESSONS.size()


## 返回 true 表示本课目已达成并推进；错误事件或次数不足返回 false。
func record(event: String) -> bool:
	if is_complete():
		return false
	var lesson: Dictionary = current_lesson()
	if event != str(lesson["event"]):
		return false
	if event == "hit":
		hits += 1
		if hits < int(lesson["required"]):
			return false
	index += 1
	hits = 0
	return true
