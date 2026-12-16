class_name WaveEventRules
extends RefCounted

## P2 波次随机异变：按「本局种子 + 波次」确定性抽取，不使用全局 RNG。
## 第 1 波（教学后首波）与首领波不异变；续跑按同一 seed 重算。
## 数值修正由 Arena / Player 消费，不在规则层改任何状态。

const EVENTS: Array[Dictionary] = [
	{
		"id": "bounty",
		"name": "悬赏猎令",
		"desc": "敌人生命 +12% · 击杀与清波深渊币 +35%",
		"color": Color(1.0, 0.80, 0.24, 1.0),
		"enemy_hp_mult": 1.12,
		"credit_mult": 1.35,
	},
	{
		"id": "overdrive",
		"name": "超频风暴",
		"desc": "超载获取 +40% · 敌人移速 +10%",
		"color": Color(0.0, 0.94, 1.0, 1.0),
		"enemy_speed_mult": 1.10,
		"overdrive_mult": 1.40,
	},
	{
		"id": "stagger",
		"name": "失衡浪潮",
		"desc": "削韧效率 +25% · 敌人生命 +8%",
		"color": Color(0.72, 0.34, 1.0, 1.0),
		"enemy_hp_mult": 1.08,
		"stagger_mult": 1.25,
	},
	{
		"id": "parry",
		"name": "弹反试炼",
		"desc": "弹反窗口 +0.02 秒 · 击杀得分 +25% · 敌人移速 +6%",
		"color": Color(1.0, 0.74, 0.18, 1.0),
		"parry_add": 0.02,
		"score_mult": 1.25,
		"enemy_speed_mult": 1.06,
	},
]


static func _raw_index(run_seed: int, wave_number: int) -> int:
	var mixed: int = (absi(run_seed) % 2147483647) * 48271 + wave_number * 69621
	return posmod(mixed, EVENTS.size())


## 普通波 2..normal_wave_count 才有异变；Boss 波和首波返回空字典。
static func event_for_wave(run_seed: int, wave_number: int, normal_wave_count: int) -> Dictionary:
	if wave_number < 2 or wave_number > normal_wave_count:
		return {}
	var idx: int = _raw_index(run_seed, wave_number)
	if wave_number > 2 and idx == _raw_index(run_seed, wave_number - 1):
		idx = (idx + 1) % EVENTS.size()
	return (EVENTS[idx] as Dictionary).duplicate(true)


static func event_by_id(event_id: String) -> Dictionary:
	for event in EVENTS:
		if str(event.get("id", "")) == event_id:
			return event.duplicate(true)
	return {}


static func label_for(event: Dictionary) -> String:
	if event.is_empty():
		return ""
	return "%s：%s" % [str(event.get("name", "")), str(event.get("desc", ""))]
