class_name TutorialSequence
extends RefCounted

## 训练舱课目状态机：与节点/场景解耦，便于无头回归直接验证。
## 只有四节课依次通过才算完成，主动跳过不修改课目进度。

const LESSONS: Array[Dictionary] = [
	{
		"id": "attack",
		"title": "基础连斩",
		"event": "hit",
		"required": 3,
		"prompt": "WASD / 左摇杆移动 · 贴近机偶按 [J] / [X] 连斩 3 次",
		"dummy_hp": 100000.0,
		"dummy_stagger": 100000.0,
	},
	{
		"id": "parry",
		"title": "精准弹反",
		"event": "parry",
		"prompt": "面向机偶，等黄光变成白闪时按一下 [L] / [LB] 弹反",
		"dummy_hp": 100000.0,
		"dummy_stagger": 100000.0,
	},
	{
		"id": "dodge",
		"title": "红光闪避",
		"event": "dodge",
		"prompt": "红光不可格挡 · 红条落下时按 [K] / [A] 无敌冲刺",
		"dummy_hp": 100000.0,
		"dummy_stagger": 100000.0,
	},
	{
		"id": "execute",
		"title": "破防斩杀",
		"event": "execute",
		"prompt": "用 [J] / [X] 累积失衡，锁环亮起时按 [U] / [Y] 处决",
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
