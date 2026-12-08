class_name RelicCatalog
extends RefCounted

## Old One relics only. Weapons use the original GameData definitions.

const RELIC_ORDER: Array[String] = [
	"relic_cthulhu_eye",
	"relic_pale_mask",
	"relic_fertile_gland",
	"relic_chronos_shard",
]

const RELICS: Dictionary = {
	"relic_cthulhu_eye": {
		"id": "relic_cthulhu_eye",
		"name": "克苏鲁梦核",
		"source": "第1章 · 克苏鲁",
		"color": Color(0.0, 0.94, 0.78, 1.0),
		"desc": "太刀第 3 段重斩 [J] 落点释放深海震荡水波（击退周围小怪并附加22点群体失衡）。",
	},
	"relic_pale_mask": {
		"id": "relic_pale_mask",
		"name": "苍白舞台面具",
		"source": "第2章 · 哈斯塔",
		"color": Color(1.0, 0.84, 0.24, 1.0),
		"desc": "风格评级达到 特 / 极 / 深渊 时，金光反击态伤害额外 +35%。",
	},
	"relic_fertile_gland": {
		"id": "relic_fertile_gland",
		"name": "丰饶母巢腺体",
		"source": "第3章 · 黑山羊",
		"color": Color(0.95, 0.22, 0.46, 1.0),
		"desc": "[U] 瞬闪斩杀回血冷却 -2.0 秒，溢出治疗转化为最多 25 点临时血肉护盾。",
	},
	"relic_chronos_shard": {
		"id": "relic_chronos_shard",
		"name": "全知时空碎片",
		"source": "第4章 · 犹格",
		"color": Color(0.45, 0.85, 1.0, 1.0),
		"desc": "[K] 极限闪避触发子弹时间时，在起点留下 3.5 秒青色慢速时泡（敌弹减速 65%）。",
	},
}


static func get_relic_cfg(relic_id: String) -> Dictionary:
	return RELICS.get(relic_id, {})
