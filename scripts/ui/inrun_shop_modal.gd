class_name InRunShopModal
extends CanvasLayer

## In-run Black Market Shop modal (Plan A):
## Reuses GameHUD's 9-slice cyber metal style and supports keyboard/mouse shopping & refresh.

signal closed()
signal offer_buy_requested(index: int)
signal refresh_requested()
signal san_preset_selected(value: float)

var host: GameHUD
var shop_mgr: InRunShopManager
var player_ref: PlayerActor
var root: ColorRect
var content: VBoxContainer
var feedback: Label
var _feedback_text: String = "局内黑市 · [Tab/方向键] 选择 · [Enter] 购买 · [R] 刷新 · [ESC] 关闭"
var _refresh_pending: bool = false
var _offer_buttons: Array[Button] = []
var _offer_focus_index: int = -1
var _refresh_btn: Button = null

const OFFER_GRID_COLUMNS: int = 2
const ARROW_ACTIONS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]
const ARROW_STEPS: Array[int] = [-1, 1, -OFFER_GRID_COLUMNS, OFFER_GRID_COLUMNS]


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
		margin.add_theme_constant_override("margin_" + edge, 42)
	for edge in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 28)
	root.add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", host._make_metal_panel_style(28.0, 22.0))
	margin.add_child(panel)

	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("pause_game"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_R:
			_offer_focus_index = -1
			refresh_requested.emit()
			get_viewport().set_input_as_handled()
		elif kev.keycode in [KEY_J, KEY_K, KEY_L, KEY_U, KEY_I, KEY_O, KEY_F]:
			get_viewport().set_input_as_handled()
	for i in range(ARROW_ACTIONS.size()):
		if event.is_action_pressed(ARROW_ACTIONS[i]):
			if _move_offer_focus(ARROW_STEPS[i]):
				get_viewport().set_input_as_handled()
			break


func bind(p_shop: InRunShopManager, p_player: PlayerActor) -> void:
	if shop_mgr != null and shop_mgr.stock_changed.is_connected(_schedule_refresh):
		shop_mgr.stock_changed.disconnect(_schedule_refresh)
	if shop_mgr != null and shop_mgr.credits_changed.is_connected(_on_credits_changed):
		shop_mgr.credits_changed.disconnect(_on_credits_changed)
	shop_mgr = p_shop
	player_ref = p_player
	if shop_mgr != null:
		shop_mgr.stock_changed.connect(_schedule_refresh)
		shop_mgr.credits_changed.connect(_on_credits_changed)


func is_open() -> bool:
	return root != null and root.visible


func open(p_shop: InRunShopManager = null, p_player: PlayerActor = null) -> void:
	if p_shop != null or p_player != null:
		bind(p_shop, p_player)
	_feedback_text = "局内黑市 · [Tab/方向键] 选择 · [Enter] 购买 · [R] 刷新 · [ESC] 关闭"
	_offer_focus_index = -1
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


func set_feedback(msg: String, flash_panel: bool = false) -> void:
	_feedback_text = msg
	if feedback != null:
		feedback.text = msg
	if flash_panel and root != null:
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(root, "modulate", Color(1.22, 1.42, 1.48), 0.08)
		tw.tween_property(root, "modulate", Color.WHITE, 0.24)


func _on_credits_changed(_val: int) -> void:
	_schedule_refresh()


func _schedule_refresh() -> void:
	if is_open() and not _refresh_pending:
		_refresh_pending = true
		call_deferred("_refresh")


func _label(text: String, size_px: int, color: Color, wrap: bool = true) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	host._style_label(label, size_px, color, 2)
	return label


func _refresh() -> void:
	_refresh_pending = false
	if shop_mgr == null:
		return
	_offer_buttons.clear()
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)

	var title := _label("黑市商栈", 22, GameData.COLOR_GOLD, false)
	host._style_display_label(title, 24, GameData.COLOR_GOLD, 3)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var credits_lbl := _label("¢ %d" % shop_mgr.abyss_credits, 22, GameData.COLOR_CYBER_CYAN, false)
	header.add_child(credits_lbl)

	var refresh_btn := host._make_button("刷新 [R] · ¢%d" % shop_mgr.refresh_cost, GameData.COLOR_GOLD, Vector2(176, 38), 13)
	refresh_btn.disabled = shop_mgr.abyss_credits < shop_mgr.refresh_cost
	refresh_btn.focus_mode = Control.FOCUS_ALL
	_refresh_btn = refresh_btn
	refresh_btn.pressed.connect(func() -> void: refresh_requested.emit())
	header.add_child(refresh_btn)

	var close_btn := host._make_button("关闭 [ESC]", GameData.COLOR_CYBER_CYAN, Vector2(126, 40), 13)
	close_btn.focus_mode = Control.FOCUS_ALL
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	feedback = _label(_feedback_text, 13, Color(0.86, 0.94, 1.0))
	content.add_child(feedback)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = OFFER_GRID_COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)

	for i in range(shop_mgr.shelf.size()):
		_add_offer_card(grid, i, shop_mgr.shelf[i])

	if player_ref != null and player_ref.has_run_action("act_san_preset"):
		var san_bar := HBoxContainer.new()
		san_bar.alignment = BoxContainer.ALIGNMENT_END
		san_bar.add_theme_constant_override("separation", 10)
		content.add_child(san_bar)
		var san_caption := _label("理智神经校准仪（当前 %d）" % int(round(player_ref.san)), 14, GameData.COLOR_CYBER_WHITE, false)
		san_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		san_bar.add_child(san_caption)
		for value in [60.0, 80.0, 25.0]:
			var tag: String = "均衡" if value == 60.0 else ("精密义体" if value == 80.0 else "深渊狂化")
			var active_now: bool = absf(player_ref.san - value) < 1.0
			var btn := host._make_button(("● " if active_now else "○ ") + "%d %s" % [int(value), tag], GameData.COLOR_CYBER_CYAN if value >= 60.0 else GameData.COLOR_ABYSS_PURPLE, Vector2(150, 36), 13)
			btn.focus_mode = Control.FOCUS_ALL
			var captured_val: float = value
			btn.pressed.connect(func() -> void: san_preset_selected.emit(captured_val))
			san_bar.add_child(btn)

	_focus_offer_button()


func _move_offer_focus(step: int) -> bool:
	var focused: Control = get_viewport().gui_get_focus_owner()
	var current: int = _offer_buttons.find(focused)
	if current < 0:
		return false
	for offset in range(1, _offer_buttons.size() + 1):
		var idx: int = posmod(current + step * offset, _offer_buttons.size())
		var btn: Button = _offer_buttons[idx]
		if not btn.disabled:
			_offer_focus_index = idx
			btn.grab_focus()
			return true
	return false


func _focus_offer_button() -> void:
	if _offer_buttons.is_empty():
		if _refresh_btn != null and not _refresh_btn.disabled:
			_refresh_btn.grab_focus()
		return
	var start: int = _offer_focus_index if _offer_focus_index >= 0 and _offer_focus_index < _offer_buttons.size() else 0
	for offset in range(_offer_buttons.size()):
		var idx: int = posmod(start + offset, _offer_buttons.size())
		var btn: Button = _offer_buttons[idx]
		if not btn.disabled:
			_offer_focus_index = idx
			btn.grab_focus()
			return
	if _refresh_btn != null and not _refresh_btn.disabled:
		_refresh_btn.grab_focus()


func _set_offer_card_focus(style: StyleBoxFlat, base_border: Color, base_width: int, focused: bool) -> void:
	style.border_color = GameData.COLOR_GOLD if focused else base_border
	style.set_border_width_all(2 if focused else base_width)


func _add_offer_card(grid: GridContainer, index: int, offer: Dictionary) -> void:
	var sold: bool = bool(offer.get("sold", false))
	var sale: bool = bool(offer.get("sale", false))
	var price: int = int(offer.get("price", 0))
	var base_price: int = int(offer.get("base_price", price))
	var can_buy: bool = not sold and shop_mgr.abyss_credits >= price
	var cat: String = str(offer.get("category", "supply"))
	var cat_label: String = "动作战术模组" if cat == "action" else ("底盘强化插件" if cat == "chassis" else "战地即时补给")
	var cat_color: Color = GameData.COLOR_CYBER_CYAN if cat == "action" else (GameData.COLOR_GOLD if cat == "chassis" else Color(0.28, 1.0, 0.58))
	var accent: Color = GameData.COLOR_CYBER_CYAN if sold else (GameData.COLOR_GOLD if can_buy else Color(0.42, 0.48, 0.56))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.032, 0.044, 0.072, 0.96)
	style.border_color = GameData.COLOR_GOLD if (sale and not sold) else accent
	style.border_width_left = 4
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 8
	style.corner_radius_bottom_right = 8
	style.corner_detail = 1
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", style)
	grid.add_child(card)
	var base_border: Color = style.border_color
	var base_width: int = style.border_width_left

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var top_row := HBoxContainer.new()
	box.add_child(top_row)

	var badge_text: String = "[%s]" % cat_label
	if cat == "chassis":
		var lv: int = int(offer.get("level", 0))
		var mx: int = int(offer.get("max_level", 1))
		badge_text += "  等级 %d/%d" % [lv + (1 if sold else 0), mx]
	if sale and not sold:
		badge_text += "  ★ 特惠 -25%"
	var badge := _label(badge_text, 12, GameData.COLOR_GOLD if (sale and not sold) else cat_color, false)
	badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(badge)

	var mid_row := HBoxContainer.new()
	mid_row.add_theme_constant_override("separation", 10)
	box.add_child(mid_row)

	var name_lbl := _label(str(offer.get("name", "")), 16, accent)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_row.add_child(name_lbl)

	var price_txt: String = "已售罄" if sold else (("¢%d (原%d)" % [price, base_price]) if sale else "¢%d" % price)
	var btn := host._make_button(price_txt, accent, Vector2(138, 36), 12)
	btn.disabled = not can_buy
	btn.focus_mode = Control.FOCUS_ALL
	var cap_idx: int = index
	btn.pressed.connect(func() -> void: offer_buy_requested.emit(cap_idx))
	btn.focus_entered.connect(func() -> void:
		_offer_focus_index = cap_idx
		_set_offer_card_focus(style, base_border, base_width, true)
	)
	btn.focus_exited.connect(func() -> void: _set_offer_card_focus(style, base_border, base_width, false))
	mid_row.add_child(btn)
	_offer_buttons.append(btn)

	box.add_child(_label(str(offer.get("desc", "")), 12, Color(0.76, 0.86, 0.95)))
