class_name RelicModal
extends CanvasLayer

## Pre-run relic selection only; no weapon loadouts or weapon upgrades.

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


func _label(text: String, size_px: int, color: Color, wrap: bool = true) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	host._style_label(lbl, size_px, color, 2)
	return lbl


func _refresh() -> void:
	_refresh_pending = false
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)

	var title := _label("古神遗物", 22, GameData.COLOR_CYBER_CYAN, false)
	host._style_display_label(title, 24, GameData.COLOR_CYBER_CYAN, 3)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_btn := host._make_button("确认并返回 [ESC]", GameData.COLOR_CYBER_CYAN, Vector2(170, 38), 13)
	close_btn.focus_mode = Control.FOCUS_ALL
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	content.add_child(_label("通关解锁 · 武器固定为太刀与三副手 · 无配装/升阶", 12, Color(0.78, 0.88, 0.96)))

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(cols)

	_build_relic_col(cols)
	close_btn.grab_focus()


func _make_col(parent: HBoxContainer, heading: String, col_color: Color) -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.add_theme_constant_override("separation", 6)
	parent.add_child(sec)
	sec.add_child(_label(heading, 16, col_color, false))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sec.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	sc.add_child(list)
	return list


func _make_card(list: VBoxContainer, border_col: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.032, 0.044, 0.072, 0.96)
	st.border_color = border_col
	st.border_width_left = 4
	st.border_width_top = 2
	st.border_width_right = 2
	st.border_width_bottom = 2
	st.corner_radius_top_left = 8
	st.corner_radius_bottom_right = 8
	st.corner_detail = 1
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", st)
	list.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)
	return vb




func _build_relic_col(parent: HBoxContainer) -> void:
	var list := _make_col(parent, "古神遗物 (%d选1)" % RelicCatalog.RELIC_ORDER.size(), GameData.COLOR_ABYSS_PURPLE)
	for rid in RelicCatalog.RELIC_ORDER:
		var cfg: Dictionary = RelicCatalog.get_relic_cfg(rid)
		var unlocked: bool = SaveManager.is_relic_unlocked(rid)
		var equipped: bool = SaveManager.equipped_relic == rid
		var accent: Color = GameData.COLOR_GOLD if equipped else (cfg.get("color", GameData.COLOR_ABYSS_PURPLE) if unlocked else Color(0.42, 0.48, 0.56))
		var vb := _make_card(list, accent)
		var row := HBoxContainer.new()
		vb.add_child(row)
		var nm := _label(str(cfg.name), 14, accent)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		var btn := host._make_button("卸下" if equipped else ("装备" if unlocked else "未解锁"), accent, Vector2(88, 30), 11)
		btn.disabled = not unlocked
		btn.focus_mode = Control.FOCUS_ALL
		var cap_id: String = rid
		btn.pressed.connect(func() -> void:
			var next_id: String = "" if SaveManager.equipped_relic == cap_id else cap_id
			if SaveManager.set_equipped_relic(next_id):
				AudioSfx.play_ui("level_up", 0.04)
		)
		row.add_child(btn)
		vb.add_child(_label(str(cfg.desc) if unlocked else ("来源：击败 " + str(cfg.source)), 11, Color(0.76, 0.86, 0.94)))
