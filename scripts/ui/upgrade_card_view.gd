class_name UpgradeCardView
extends PanelContainer

## 单张奖励芯片卡：只负责排版，数值语义全部来自 UpgradeDetailFormatter。
## 卡面结构：阵营标签 + 已装层数 → 理智 chip → 理智预测行 → 图标 → 名称 → 触发窗口分组行 → 收益行 → 代价行 → 选择按钮。
## 行内只放「名词 + 数值」，不再把一串数字塞进同一段说明。

const CARD_SIZE := Vector2(324, 512)
const ICON_SIZE := 104.0
const ICON_PAD := 4.0
const ICON_BORDER := 3
const BUTTON_SIZE := Vector2(246, 44)

const CARD_TEXTURE_CYBER := "res://assets/ui/ui_card_cyber.png"
const CARD_TEXTURE_ELDRITCH := "res://assets/ui/ui_card_eldritch.png"
const CARD_TEXTURE_MARGIN := 48.0
const CARD_TEXTURE_TOP_MARGIN := 56.0
const CARD_CONTENT_PAD_H := 34.0
const CARD_CONTENT_PAD_TOP := 60.0
const CARD_CONTENT_PAD_BOTTOM := 34.0

const FONT_TAG := 12
const FONT_SAN := 11
const FONT_NAME := 18
const FONT_GROUP := 11
const FONT_ROW := 13
const FONT_NOTE := 10
const FONT_PREVIEW := 12
const FONT_BUTTON := 14
const ROW_SEPARATION := 4
## 卡面贴图内窗比 content_margin 更窄：数值行再向内收，避免压在边框倒角上。
const STAT_INSET := 20.0

const BODY_TEXT := Color(0.88, 0.94, 0.99, 1.0)
const MUTED_TEXT := Color(0.62, 0.70, 0.80, 0.95)
const NOTE_TEXT := Color(0.56, 0.64, 0.74, 0.92)
const COST_PREFIX := "代价 · "

var pick_button: Button = null

var _upgrade: Dictionary = {}
var _accent: Color = Color.WHITE


## san_preview 来自 PlayerActor.preview_upgrade_san：预测 SAN / 路线 / 蓝紫芯片档位。
## 拿不到玩家时传空字典，卡面只显示原本的理智 chip。
func configure(upgrade: Dictionary, index: int, stacks: int, is_cyber: bool, san_preview: Dictionary = {}) -> void:
	_upgrade = upgrade
	_accent = GameData.COLOR_CYBER_CYAN if is_cyber else GameData.COLOR_ABYSS_PURPLE
	custom_minimum_size = CARD_SIZE
	pivot_offset = CARD_SIZE * 0.5
	add_theme_stylebox_override("panel", _make_frame_style(is_cyber))

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", ROW_SEPARATION)
	add_child(column)
	column.add_child(_inset(_build_tag_row(index, stacks)))
	column.add_child(_build_san_chip())
	var preview_lines: Array = _build_san_preview_lines(san_preview)
	for line in preview_lines:
		column.add_child(line)
	for synergy_line in san_preview.get("synergy", []):
		column.add_child(_build_preview_row(str(synergy_line), GameData.COLOR_GOLD, true))
	var icon := _build_icon()
	if icon != null:
		column.add_child(icon)
	column.add_child(_build_name_label())

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", ROW_SEPARATION)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	_fill_stat_rows(body)
	var body_wrap := _inset(body)
	body_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body_wrap)
	column.add_child(_build_pick_button(index))


func _inset(control: Control) -> MarginContainer:
	var wrap := MarginContainer.new()
	wrap.add_theme_constant_override("margin_left", int(STAT_INSET))
	wrap.add_theme_constant_override("margin_right", int(STAT_INSET))
	wrap.add_child(control)
	return wrap


func _build_tag_row(index: int, stacks: int) -> Control:
	var line := HBoxContainer.new()
	var tag := Label.new()
	tag.text = "[%d]  %s" % [index + 1, str(_upgrade.get("tag", ""))]
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(tag, FONT_TAG, _accent.lightened(0.18), 3)
	line.add_child(tag)
	if stacks > 0:
		var badge := Label.new()
		badge.text = "已装 %d/%d" % [stacks, int(_upgrade.get("max_stacks", 1))]
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_style_label(badge, FONT_TAG, MUTED_TEXT, 2)
		line.add_child(badge)
	return line


func _build_san_chip() -> Control:
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(_accent.r, _accent.g, _accent.b, 0.10)
	sb.border_color = Color(_accent.r, _accent.g, _accent.b, 0.55)
	sb.set_border_width_all(1)
	sb.corner_radius_top_left = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	chip.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = UpgradeDetailFormatter.san_text(_upgrade)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(lbl, FONT_SAN, _accent, 2)
	chip.add_child(lbl)
	return chip


## 预测区块：路线归属 + 蓝/紫芯片「当前→装载后」档位。只读预览数据，不碰玩家状态。
func _build_san_preview_lines(san_preview: Dictionary) -> Array:
	var lines: Array = []
	if san_preview.is_empty():
		return lines
	var predicted: float = float(san_preview.get("predicted_san", 0.0))
	var route_label: String = str(san_preview.get("route_label", ""))
	var route_color: Color = _route_color(int(san_preview.get("route", 0)))
	var moves_san: bool = not is_equal_approx(float(san_preview.get("delta", 0.0)), 0.0)
	# 不动理智的卡不重复一遍当前值，只留芯片档位那一行。
	if moves_san:
		lines.append(_build_preview_row(
			"→ 理智 %d · %s" % [int(round(predicted)), route_label],
			route_color,
			bool(san_preview.get("route_changed", false))
		))
	var impact: Array = san_preview.get("impact", [])
	if impact.is_empty():
		var chip_parts := PackedStringArray()
		for chip in san_preview["chips"]:
			chip_parts.append("%s %s" % [_faction_short(chip.faction), chip.after_text])
		lines.append(_build_preview_row("  ·  ".join(chip_parts), MUTED_TEXT, false))
	else:
		for part in impact:
			lines.append(_build_preview_row(part, MUTED_TEXT, false))
	return lines


func _build_preview_row(text: String, color: Color, emphasize: bool) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(lbl, FONT_PREVIEW, color.lightened(0.12) if emphasize else color, 1)
	return lbl


func _route_color(route: int) -> Color:
	if route == PlayerActor.SanRoute.CYBER_SYNC:
		return GameData.COLOR_CYBER_CYAN
	if route == PlayerActor.SanRoute.ABYSS_FRENZY:
		return GameData.COLOR_ABYSS_PURPLE
	return MUTED_TEXT


func _faction_short(faction: String) -> String:
	return "蓝" if faction == "cyber" else "紫"


func _build_icon() -> Control:
	var tex := _load_icon(str(_upgrade.get("icon_path", "")))
	if tex == null:
		return null
	var center := CenterContainer.new()
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.014, 0.018, 0.036, 1.0)
	sb.border_color = UIKit.INK_BLACK
	sb.set_border_width_all(ICON_BORDER)
	sb.corner_radius_top_left = 10
	sb.corner_radius_bottom_right = 10
	sb.corner_detail = 1
	sb.shadow_color = Color(_accent.r, _accent.g, _accent.b, 0.42)
	sb.shadow_size = 8
	sb.content_margin_left = ICON_PAD
	sb.content_margin_right = ICON_PAD
	sb.content_margin_top = ICON_PAD
	sb.content_margin_bottom = ICON_PAD
	frame.add_theme_stylebox_override("panel", sb)
	center.add_child(frame)
	var rect := TextureRect.new()
	rect.texture = tex
	rect.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(rect)
	return center


func _build_name_label() -> Label:
	var lbl := Label.new()
	lbl.text = str(_upgrade.get("name", ""))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIKit.style_display_label(lbl, FontLibrary.display_font(), FONT_NAME, Color.WHITE, 3)
	return lbl


## 收益行按 effect 声明顺序排列；代价行统一收在末尾，避免和收益混读。
func _fill_stat_rows(body: VBoxContainer) -> void:
	var costs: Array = []
	for group in UpgradeDetailFormatter.groups_for(_upgrade):
		var header_added: bool = false
		for row in group.rows:
			if row.tone == UpgradeStatMeta.Tone.COST:
				costs.append(row)
				continue
			if not header_added and group.header != "":
				body.add_child(_build_group_header(group.header))
				header_added = true
			body.add_child(_build_stat_row(row))
	for row in costs:
		body.add_child(_build_cost_row(row))


func _build_group_header(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(lbl, FONT_GROUP, MUTED_TEXT, 2)
	return lbl


func _build_stat_row(row) -> Control:
	if row.tone == UpgradeStatMeta.Tone.MECHANIC:
		return _build_mechanic_row(row)
	return _build_value_row(row.label, row.value_text, _tone_color(row.tone))


func _build_cost_row(row) -> Control:
	return _build_value_row(COST_PREFIX + row.label, row.value_text, GameData.COLOR_ABYSS_CRIMSON)


func _build_value_row(label_text: String, value_text: String, value_color: Color) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(lbl, FONT_ROW, BODY_TEXT, 2)
	line.add_child(lbl)
	var value := Label.new()
	value.text = value_text
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.size_flags_horizontal = Control.SIZE_SHRINK_END
	_style_label(value, FONT_ROW, value_color, 2)
	line.add_child(value)
	return line


func _build_mechanic_row(row) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var lbl := Label.new()
	lbl.text = row.label
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(lbl, FONT_ROW, MUTED_TEXT, 2)
	box.add_child(lbl)
	if row.note != "":
		var note := Label.new()
		note.text = row.note
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_label(note, FONT_NOTE, NOTE_TEXT, 1)
		box.add_child(note)
	return box


func _build_pick_button(index: int) -> Button:
	pick_button = UIKit.ActionButton.new(
		"按 [%d] 选择" % (index + 1),
		_accent,
		FontLibrary.ui_font(FontLibrary.Weight.BOLD),
		BUTTON_SIZE,
		FONT_BUTTON
	)
	pick_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pick_button.focus_mode = Control.FOCUS_NONE
	return pick_button


func _tone_color(tone: int) -> Color:
	match tone:
		UpgradeStatMeta.Tone.BUFF:
			return _accent
		UpgradeStatMeta.Tone.COST:
			return GameData.COLOR_ABYSS_CRIMSON
	return MUTED_TEXT


func _make_frame_style(is_cyber: bool) -> StyleBox:
	var path: String = CARD_TEXTURE_CYBER if is_cyber else CARD_TEXTURE_ELDRITCH
	var tex := _load_icon(path)
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = CARD_TEXTURE_MARGIN
		st.texture_margin_right = CARD_TEXTURE_MARGIN
		st.texture_margin_top = CARD_TEXTURE_TOP_MARGIN
		st.texture_margin_bottom = CARD_TEXTURE_TOP_MARGIN
		st.content_margin_left = CARD_CONTENT_PAD_H
		st.content_margin_right = CARD_CONTENT_PAD_H
		st.content_margin_top = CARD_CONTENT_PAD_TOP
		st.content_margin_bottom = CARD_CONTENT_PAD_BOTTOM
		return st
	return UIKit.make_panel_stylebox(_accent, 26.0, 24.0)


func _load_icon(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _style_label(lbl: Label, size: int, color: Color, outline_px: int = 2) -> void:
	UIKit.style_label(lbl, FontLibrary.ui_font(FontLibrary.Weight.BOLD), size, color, outline_px)
