class_name ProtocolModal
extends CanvasLayer

## Pre-run 古神协议 checklist (M5): each active pact raises heat, which scales the
## run's abyss-credit gain and the final score multiplier. Writes go through
## `SaveManager.set_protocol_active`, the only writer of `active_protocols`.

signal closed()

var host: GameHUD
var root: ColorRect
var content: VBoxContainer
var _refresh_pending: bool = false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = ColorRect.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.color = Color(0.008, 0.015, 0.032, 0.94)
	root.visible = false
	add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 36)
	for edge in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 26)
	root.add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", host._make_metal_panel_style(26.0, 20.0))
	margin.add_child(panel)

	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	SaveManager.profile_updated.connect(_schedule_refresh)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("pause_game"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_J, KEY_K, KEY_L, KEY_U, KEY_I, KEY_O]:
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return root != null and root.visible


func open() -> void:
	root.visible = true
	_refresh()
	var close_btn: Button = content.get_meta("close_btn", null)
	if close_btn != null:
		close_btn.grab_focus()


func close() -> void:
	if not is_open():
		return
	root.visible = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()
	closed.emit()


func _schedule_refresh() -> void:
	if is_open() and not _refresh_pending:
		_refresh_pending = true
		call_deferred("_refresh")


func _refresh() -> void:
	_refresh_pending = false
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

	var unlocked: bool = SaveManager.is_protocols_unlocked()
	var heat: int = SaveManager.get_protocol_heat()

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)

	var title := _label("古神协议", 22, GameData.COLOR_ABYSS_CRIMSON, false)
	host._style_display_label(title, 24, GameData.COLOR_ABYSS_CRIMSON, 3)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_btn := host._make_button("确认并返回 [ESC]", GameData.COLOR_CYBER_CYAN, Vector2(170, 38), 13)
	close_btn.focus_mode = Control.FOCUS_ALL
	close_btn.pressed.connect(close)
	header.add_child(close_btn)
	content.set_meta("close_btn", close_btn)

	content.add_child(_label(
		"通关解锁 · 每级热力：深渊币 +15%% / 得分 +25%% · 当前热力 %d（×%.2f / ×%.2f）"
		% [heat, SaveManager.get_credit_multiplier(), SaveManager.get_score_multiplier()],
		12,
		GameData.COLOR_GOLD if unlocked else Color(0.66, 0.72, 0.80)
	))

	var list := VBoxContainer.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	content.add_child(list)

	for protocol_id in GameData.PROTOCOL_ORDER:
		_add_row(list, protocol_id, unlocked)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	content.add_child(footer)
	var reset_btn := host._make_button("清空全部协议", Color(0.62, 0.70, 0.80), Vector2(160, 34), 12)
	reset_btn.disabled = not unlocked or heat == 0
	reset_btn.focus_mode = Control.FOCUS_ALL
	reset_btn.pressed.connect(func() -> void: SaveManager.clear_protocols())
	footer.add_child(reset_btn)
	close_btn.grab_focus()


func _add_row(list: VBoxContainer, protocol_id: String, unlocked: bool) -> void:
	var cfg: Dictionary = GameData.PROTOCOL_DEFS[protocol_id]
	var active: bool = protocol_id in SaveManager.active_protocols
	var accent: Color = GameData.COLOR_ABYSS_CRIMSON if active else Color(0.55, 0.62, 0.72)

	var row := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.032, 0.044, 0.072, 0.96) if not active else Color(0.11, 0.034, 0.048, 0.96)
	sb.border_color = accent
	sb.border_width_left = 4
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_detail = 1
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", sb)
	list.add_child(row)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	row.add_child(hb)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	hb.add_child(info)

	var head := Label.new()
	head.text = "%s  ·  热力 +%d" % [str(cfg["name"]), int(cfg["heat"])]
	host._style_label(head, 14, accent, 2)
	info.add_child(head)
	info.add_child(_label(str(cfg["desc"]), 11, Color(0.78, 0.86, 0.94)))

	var toggle := host._make_button("已启用" if active else "启用", accent, Vector2(96, 32), 12)
	toggle.disabled = not unlocked
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.pressed.connect(func() -> void:
		if SaveManager.set_protocol_active(protocol_id, not (protocol_id in SaveManager.active_protocols)):
			AudioSfx.play_ui("ui_click", 0.04)
	)
	hb.add_child(toggle)


func _label(text: String, size_px: int, color: Color, wrap: bool = true) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	host._style_label(lbl, size_px, color, 2)
	return lbl
