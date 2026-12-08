class_name RelicCatalog
extends RefCounted

## Old One relics only. Weapons use the original GameData definitions.

const RELIC_ORDER: Array[String] = [
	"relic_cthulhu_eye",
]

const RELICS: Dictionary = {
	"relic_cthulhu_eye": {
		"id": "relic_cthulhu_eye",
		"name": "克苏鲁梦核",
		"source": "第1章 · 克苏鲁",
		"color": Color(0.0, 0.94, 0.78, 1.0),
		"desc": "太刀第 3 段重斩 [J] 落点释放深海震荡水波（击退周围小怪并附加22点群体失衡）。",
	},
}


static func get_relic_cfg(relic_id: String) -> Dictionary:
	return RELICS.get(relic_id, {})
