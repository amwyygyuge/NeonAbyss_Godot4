class_name UpgradeDetailFormatter
extends RefCounted

## 奖励卡文案唯一出口：effect / san_delta → 结构化数值行。
## 卡面与构筑面板都从这里取字；GameData.UPGRADES 不再维护第二份 desc，
## 否则文案里的数字会与真正生效的 effect 漂移。

const _DEFAULT_DISPLAY_SIGN := 1.0
const _PERCENT_SCALE := 100.0
const _DECIMAL_STEP := 0.01
const _MECHANIC_WEAPON_KEY := "weapon_upgrade"
const _TRAILING_PERIOD := "。"
const _GAIN_SEPARATOR := " · "
const _COST_SEPARATOR := " · "
const _COST_PREFIX := "代价："
const _COST_INLINE_PREFIX := "｜代价："


class StatRow:
	var label: String
	var value_text: String
	var tone: int
	var note: String
	var compact_label: String

	func _init(p_label: String, p_value: String, p_tone: int, p_note: String = "", p_compact_label: String = "") -> void:
		label = p_label
		value_text = p_value
		tone = p_tone
		note = p_note
		compact_label = p_compact_label


class StatGroup:
	var header: String
	var rows: Array

	func _init(p_header: String) -> void:
		header = p_header
		rows = []


## 每张卡的数值行，按「先无分组 → 再触发窗口分组」排序；行序保持 effect 声明顺序。
static func groups_for(upgrade: Dictionary) -> Array:
	var eff: Dictionary = upgrade.get("effect", {})
	var loose := StatGroup.new("")
	var groups: Array = []
	var by_header: Dictionary = {}
	for key in eff.keys():
		var stat_key: String = str(key)
		var meta: Dictionary = UpgradeStatMeta.STATS.get(stat_key, {})
		if meta.is_empty():
			continue
		var row: StatRow = _row_for(stat_key, eff[key], meta)
		var header: String = _group_header(str(meta.get("group", "")))
		if header == "":
			loose.rows.append(row)
			continue
		if not by_header.has(header):
			var group := StatGroup.new(header)
			by_header[header] = group
			groups.append(group)
		by_header[header].rows.append(row)
	if not loose.rows.is_empty():
		groups.push_front(loose)
	return groups


## 理智只在这里出一次：卡面头部 chip 与构筑面板都调用它。
static func san_text(upgrade: Dictionary) -> String:
	var delta: float = float(upgrade.get("san_delta", 0.0))
	if is_zero_approx(delta):
		return "理智 ±0"
	return "理智 " + _signed("%d" % roundi(delta))


## 构筑面板的单行摘要：收益用 · 连接，代价统一收在 ｜代价： 之后。
static func compact_line(upgrade: Dictionary, stacks: int, status: String) -> String:
	var gains := PackedStringArray()
	var costs := PackedStringArray()
	for group in groups_for(upgrade):
		for row in group.rows:
			var base: String = row.compact_label if row.compact_label != "" else row.label
			var text: String = base if row.value_text == "" else "%s %s" % [base, row.value_text]
			if row.tone == UpgradeStatMeta.Tone.COST:
				costs.append(text)
			else:
				gains.append(text)
	var head: String = "[%s ×%d · %s] %s" % [
		str(upgrade.get("tag", "")),
		stacks,
		status,
		str(upgrade.get("name", "")),
	]
	var body: String = _GAIN_SEPARATOR.join(gains)
	if not costs.is_empty():
		body += (_COST_INLINE_PREFIX if body != "" else _COST_PREFIX) + _COST_SEPARATOR.join(costs)
	if body == "":
		return head
	return head + " — " + body


static func _row_for(stat_key: String, raw: Variant, meta: Dictionary) -> StatRow:
	var unit: int = int(meta.get("unit", UpgradeStatMeta.Unit.MECHANIC))
	if unit == UpgradeStatMeta.Unit.MECHANIC:
		return _mechanic_row(stat_key, raw)
	var shown: float = float(raw) * float(meta.get("display_sign", _DEFAULT_DISPLAY_SIGN))
	return StatRow.new(str(meta.get("label", stat_key)), _value_text(shown, unit), _tone_for(meta, shown))


static func _mechanic_row(stat_key: String, raw: Variant) -> StatRow:
	if stat_key != _MECHANIC_WEAPON_KEY:
		return StatRow.new(str(UpgradeStatMeta.STATS[stat_key].get("label", stat_key)), "", UpgradeStatMeta.Tone.MECHANIC)
	var wid: String = str(raw)
	var cfg: Dictionary = GameData.WEAPONS.get(wid, {})
	var summon: Dictionary = UpgradeStatMeta.WEAPON_SUMMONS.get(wid, {})
	var verb: String = str(summon.get("verb", "部署"))
	var unit_txt: String = str(summon.get("unit", ""))
	var label: String = "%s · %s（每层 +1 %s）" % [verb, str(cfg.get("name", wid)), unit_txt]
	var compact: String = "每层 +1 %s" % unit_txt
	var note: String = str(cfg.get("desc", ""))
	if note.ends_with(_TRAILING_PERIOD):
		note = note.left(note.length() - _TRAILING_PERIOD.length())
	return StatRow.new(label, "", UpgradeStatMeta.Tone.MECHANIC, note, compact)


static func _tone_for(meta: Dictionary, shown: float) -> int:
	if is_zero_approx(shown):
		return UpgradeStatMeta.Tone.MECHANIC
	var better: int = int(meta.get("better", UpgradeStatMeta.Better.HIGHER))
	var is_gain: bool = (shown > 0.0) == (better == UpgradeStatMeta.Better.HIGHER)
	return UpgradeStatMeta.Tone.BUFF if is_gain else UpgradeStatMeta.Tone.COST


static func _value_text(shown: float, unit: int) -> String:
	match unit:
		UpgradeStatMeta.Unit.PERCENT:
			return _signed("%d%%" % roundi(shown * _PERCENT_SCALE))
		UpgradeStatMeta.Unit.SECONDS:
			return _signed("%s 秒" % _decimal(shown))
		UpgradeStatMeta.Unit.SHOTS:
			return _signed("%d 发" % roundi(shown))
		UpgradeStatMeta.Unit.LAYERS:
			return _signed("%d 层" % roundi(shown))
		UpgradeStatMeta.Unit.FLAT:
			return _signed("%d" % roundi(shown))
	return ""


static func _group_header(group: String) -> String:
	match group:
		UpgradeStatMeta.GROUP_QUICKDRAW:
			return "切枪后 %s 秒窗口内" % _decimal(GameData.QUICKDRAW_WINDOW_SEC)
		UpgradeStatMeta.GROUP_POST_DASH:
			return "冲刺后 %s 秒内" % _decimal(GameData.DASH_HASTE_WINDOW_SEC)
	return ""


static func _signed(body: String) -> String:
	return body if body.begins_with("-") else "+" + body


static func _decimal(value: float) -> String:
	return str(snappedf(value, _DECIMAL_STEP))
