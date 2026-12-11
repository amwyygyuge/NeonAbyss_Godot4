class_name ControlsModal
extends CanvasLayer

## 全量操作说明：标题页与暂停页共用。只读展示，不接玩法输入。

const ROWS: Array[Dictionary] = [
	{"keys": "WASD / 左摇杆", "action": "移动"},
	{"keys": "J / X", "action": "太刀三段斩（点按，长按不连发）"},
	{"keys": "K / A", "action": "闪避；命中红光/预警圈时触发极限闪避子弹时间"},
	{"keys": "L（按住）/ LB", "action": "弧盾格挡；前摇金光时按下为精准弹反"},
	{"keys": "U / Y", "action": "瞬闪斩杀（仅失衡/残血目标）"},
	{"keys": "I / RB", "action": "副手开火（消耗太刀命中的弹药）"},
	{"keys": "1-3 / Q·E / 十字键", "action": "切换副手"},
	{"keys": "O / B", "action": "双形态超载大招"},
	{"keys": "F / A", "action": "与终端、黑市交互"},
	{"keys": "Tab / 右键 / 右摇杆按下", "action": "切换软锁朝向模式"},
	{"keys": "B · G · P · M · H", "action": "构筑档案 · 遗物 · 协议 · 静音 · 操作说明"},
	{"keys": "ESC / Start", "action": "暂停"},
]

signal closed()

var host: GameHUD
var root: ColorRect
var _close_btn: Button = null


func _ready() -> void:
	layer = 31
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = ColorRect.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.color = Color(0.008, 0.015, 0.032, 0.94)
	root.visible = false
	add_child(root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(660, 600)
	card.add_theme_stylebox_override("panel", host._make_metal_panel_style(34.0, 24.0))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "操作说明 // 纯键盘 · 手柄兼容"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._style_display_label(hdr, 24, GameData.COLOR_CYBER_CYAN, 3)
	vbox.add_child(hdr)

	var hint := Label.new()
	hint.text = "键鼠与手柄可混用；Q·E / 十字键切换副手，L 需按住维持弧盾。"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._style_label(hint, 12, Color(0.66, 0.82, 0.94), 2)
	vbox.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)

	for row in ROWS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		rows.add_child(line)
		var key_lbl := Label.new()
		key_lbl.text = str(row["keys"])
		key_lbl.custom_minimum_size = Vector2(236, 22)
		host._style_label(key_lbl, 13, GameData.COLOR_GOLD, 2)
		line.add_child(key_lbl)
		var act_lbl := Label.new()
		act_lbl.text = str(row["action"])
		act_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		host._style_label(act_lbl, 13, Color(0.90, 0.95, 1.0), 2)
		line.add_child(act_lbl)

	_close_btn = host._make_button("√  关闭 (ESC / H)", GameData.COLOR_CYBER_CYAN, Vector2(240, 44), 15)
	_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close_btn.pressed.connect(close)
	vbox.add_child(_close_btn)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("pause_game"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_H:
		close()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return root != null and root.visible


func open() -> void:
	if root == null:
		return
	root.visible = true
	if _close_btn != null:
		_close_btn.grab_focus()


func close() -> void:
	if not is_open():
		return
	root.visible = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()
	closed.emit()
