class_name RoomOverlayUI
extends CanvasLayer

## Mode C+ Boutique Arena Overlay Suite:
## - Title-Screen Chapter Stage Selector (with live 3D arena preview & per-stage clear badges!)
## - Context-Aware Holographic Interact Prompt ([F] Inter-Wave Cyber/Eldritch Choice Terminals)
## - In-Run Build & Live Stats Inspector ([B])
## - DevTools Panel ([F1]) with WebGL2 Lighting Preview, Wave Skip & Instant Stage Switch

signal dev_action_requested(action: String, arg: Variant)
signal stage_selected(stage_id: String)

var _fade_rect: ColorRect = null
var _stage_selector_panel: PanelContainer = null
var _stage_btns: Dictionary = {}
var _stage_desc_lbl: Label = null
var _selected_stage_id: String = "stage_cyber_ward"

var _prompt_panel: PanelContainer = null
var _prompt_title: Label = null
var _prompt_sub: Label = null
var _prompt_sb: StyleBoxFlat = null
var _prompt_pulse: float = 0.0

var _build_panel: PanelContainer = null
var _build_stats_lbl: Label = null
var _build_list_box: VBoxContainer = null

var _dev_panel: PanelContainer = null
var _dev_god_btn: Button = null
var _dev_web_btn: Button = null
var _font: Font = null


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = FontLibrary.ui_font(FontLibrary.Weight.BOLD)
	_selected_stage_id = SaveManager.last_selected_stage
	_build_transition_curtain()
	_build_stage_selector()
	_build_interact_prompt()
	_build_inspector_panel()
	_build_dev_panel()


func _process(delta: float) -> void:
	if _prompt_panel != null and _prompt_panel.visible:
		_prompt_pulse += delta * 6.0
		var s: float = 0.94 + 0.08 * sin(_prompt_pulse)
		_prompt_panel.modulate = Color(s, s, s, 1.0)


func _style_lbl(lbl: Label, sz: int, col: Color) -> void:
	if _font != null:
		lbl.add_theme_font_override("font", _font)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.03, 0.96))
	lbl.add_theme_constant_override("outline_size", 2)


func _make_btn(text: String, accent: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	if _font != null:
		b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r * 0.16, accent.g * 0.18, accent.b * 0.24, 0.90)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(accent.r * 0.30, accent.g * 0.34, accent.b * 0.44, 0.96)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	return b


func _build_transition_curtain() -> void:
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.01, 0.014, 0.025, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	add_child(_fade_rect)


func _build_stage_selector() -> void:
	_stage_selector_panel = PanelContainer.new()
	_stage_selector_panel.anchor_left = 0.5
	_stage_selector_panel.anchor_right = 0.5
	_stage_selector_panel.anchor_top = 1.0
	_stage_selector_panel.anchor_bottom = 1.0
	_stage_selector_panel.offset_left = -390
	_stage_selector_panel.offset_right = 390
	_stage_selector_panel.offset_top = -124
	_stage_selector_panel.offset_bottom = -14
	_stage_selector_panel.visible = true

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.018, 0.028, 0.058, 0.88)
	sb.border_color = Color(0.0, 0.86, 0.98, 0.72)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_stage_selector_panel.add_theme_stylebox_override("panel", sb)
	add_child(_stage_selector_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_stage_selector_panel.add_child(vb)

	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.text = "SELECT BOUTIQUE ARENA // 选择章节竞技场（单图 6 波 + 关底 Boss）"
	_style_lbl(hdr, 12, GameData.COLOR_CYBER_CYAN)
	vb.add_child(hdr)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)

	for sid in RoomLibrary.STAGE_ORDER:
		var st: RoomData = RoomLibrary.get_stage(sid)
		var theme: Dictionary = RoomLibrary.get_theme(st.theme_id)
		var acc: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)
		var b := _make_btn("", acc)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(220, 34)
		var captured: String = sid
		b.pressed.connect(func() -> void:
			AudioSfx.play_ui("ui_click", 0.04)
			set_selected_stage(captured)
			stage_selected.emit(captured)
		)
		hb.add_child(b)
		_stage_btns[sid] = b

	_stage_desc_lbl = Label.new()
	_stage_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_lbl(_stage_desc_lbl, 11, Color(0.84, 0.90, 0.98, 1.0))
	vb.add_child(_stage_desc_lbl)

	refresh_stage_selector()


func set_stage_selector_visible(vis: bool) -> void:
	if _stage_selector_panel != null:
		_stage_selector_panel.visible = vis
		if vis:
			refresh_stage_selector()


func set_selected_stage(stage_id: String) -> void:
	_selected_stage_id = stage_id
	refresh_stage_selector()


func refresh_stage_selector() -> void:
	for sid in RoomLibrary.STAGE_ORDER:
		var btn: Button = _stage_btns.get(sid, null)
		if btn == null:
			continue
		var st: RoomData = RoomLibrary.get_stage(sid)
		var cleared: bool = SaveManager.is_stage_cleared(sid)
		var best_w: int = SaveManager.get_stage_best_wave(sid)
		var badge: String = "★ " if cleared else ""
		var prog: String = " [通关]" if cleared else ((" [W%d]" % best_w) if best_w > 0 else "")
		var is_sel: bool = (sid == _selected_stage_id)
		var short_name: String = st.display_name.replace("STAGE 0", "0").split(" // ")[-1]
		btn.text = ("%s▶ %s%s" if is_sel else "%s%s%s") % [badge, short_name, prog]
		var theme: Dictionary = RoomLibrary.get_theme(st.theme_id)
		var acc: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(acc.r * 0.28, acc.g * 0.30, acc.b * 0.38, 0.96) if is_sel else Color(0.03, 0.045, 0.08, 0.85)
		sb.border_color = acc if is_sel else Color(0.28, 0.36, 0.48, 0.65)
		sb.set_border_width_all(2 if is_sel else 1)
		sb.set_corner_radius_all(5)
		btn.add_theme_stylebox_override("normal", sb)
	if _stage_desc_lbl != null:
		var sel_st: RoomData = RoomLibrary.get_stage(_selected_stage_id)
		_stage_desc_lbl.text = "%s  |  %s：%s" % [sel_st.subtitle, sel_st.gimmick_name, sel_st.gimmick_desc]


func _build_interact_prompt() -> void:
	_prompt_panel = PanelContainer.new()
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -280
	_prompt_panel.offset_right = 280
	_prompt_panel.offset_top = -172
	_prompt_panel.offset_bottom = -112
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.visible = false

	_prompt_sb = StyleBoxFlat.new()
	_prompt_sb.bg_color = Color(0.02, 0.035, 0.07, 0.92)
	_prompt_sb.border_color = GameData.COLOR_CYBER_CYAN
	_prompt_sb.set_border_width_all(2)
	_prompt_sb.set_corner_radius_all(6)
	_prompt_sb.content_margin_left = 14
	_prompt_sb.content_margin_right = 14
	_prompt_sb.content_margin_top = 8
	_prompt_sb.content_margin_bottom = 8
	_prompt_panel.add_theme_stylebox_override("panel", _prompt_sb)
	add_child(_prompt_panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 3)
	_prompt_panel.add_child(vb)

	_prompt_title = Label.new()
	_prompt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_lbl(_prompt_title, 16, GameData.COLOR_CYBER_CYAN)
	vb.add_child(_prompt_title)

	_prompt_sub = Label.new()
	_prompt_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_prompt_sub, 11, Color(0.84, 0.90, 0.98, 1.0))
	vb.add_child(_prompt_sub)


func _build_inspector_panel() -> void:
	_build_panel = PanelContainer.new()
	_build_panel.anchor_left = 0.5
	_build_panel.anchor_right = 0.5
	_build_panel.anchor_top = 0.5
	_build_panel.anchor_bottom = 0.5
	_build_panel.offset_left = -310
	_build_panel.offset_right = 310
	_build_panel.offset_top = -230
	_build_panel.offset_bottom = 230
	_build_panel.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.022, 0.032, 0.064, 0.95)
	sb.border_color = GameData.COLOR_CYBER_CYAN
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	_build_panel.add_theme_stylebox_override("panel", sb)
	add_child(_build_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_build_panel.add_child(vb)

	var head := Label.new()
	head.text = "NEURAL BUILD INSPECTOR // 局内构筑与实时属性 [B 关闭]"
	_style_lbl(head, 16, GameData.COLOR_CYBER_CYAN)
	vb.add_child(head)

	_build_stats_lbl = Label.new()
	_build_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_build_stats_lbl, 12, Color(0.90, 0.95, 1.0, 1.0))
	vb.add_child(_build_stats_lbl)

	vb.add_child(HSeparator.new())

	var sub_h := Label.new()
	sub_h.text = "已装载芯片与古神契约："
	_style_lbl(sub_h, 13, GameData.COLOR_GOLD)
	vb.add_child(sub_h)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)

	_build_list_box = VBoxContainer.new()
	_build_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_list_box.add_theme_constant_override("separation", 5)
	sc.add_child(_build_list_box)


func _build_dev_panel() -> void:
	_dev_panel = PanelContainer.new()
	_dev_panel.position = Vector2(14, 178)
	_dev_panel.custom_minimum_size = Vector2(274, 0)
	_dev_panel.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.025, 0.055, 0.92)
	sb.border_color = GameData.COLOR_GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_dev_panel.add_theme_stylebox_override("panel", sb)
	add_child(_dev_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	_dev_panel.add_child(vb)

	var hdr := Label.new()
	hdr.text = "⚙ ARENA DEV TOOLS [F1 开关]"
	_style_lbl(hdr, 13, GameData.COLOR_GOLD)
	vb.add_child(hdr)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 4)
	vb.add_child(row1)
	var b_clear := _make_btn("清波升终端", GameData.COLOR_CYBER_CYAN)
	b_clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_clear.pressed.connect(func() -> void: dev_action_requested.emit("clear_wave", null))
	row1.add_child(b_clear)
	var b_next := _make_btn("跳下一波", GameData.COLOR_CYBER_CYAN)
	b_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_next.pressed.connect(func() -> void: dev_action_requested.emit("next_wave", null))
	row1.add_child(b_next)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 4)
	vb.add_child(row2)
	var b_boss := _make_btn("直通Boss波", GameData.COLOR_ABYSS_CRIMSON)
	b_boss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_boss.pressed.connect(func() -> void: dev_action_requested.emit("jump_boss", null))
	row2.add_child(b_boss)
	var b_refill := _make_btn("满血/超载", Color(0.24, 1.0, 0.56, 1.0))
	b_refill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_refill.pressed.connect(func() -> void: dev_action_requested.emit("refill", null))
	row2.add_child(b_refill)

	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 4)
	vb.add_child(row3)
	_dev_god_btn = _make_btn("无敌: 关", GameData.COLOR_GOLD)
	_dev_god_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dev_god_btn.pressed.connect(func() -> void: dev_action_requested.emit("toggle_god", null))
	row3.add_child(_dev_god_btn)
	_dev_web_btn = _make_btn("Web光照: 关", GameData.COLOR_CYBER_CYAN)
	_dev_web_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dev_web_btn.pressed.connect(func() -> void: dev_action_requested.emit("toggle_web", null))
	row3.add_child(_dev_web_btn)

	var row_san := HBoxContainer.new()
	row_san.add_theme_constant_override("separation", 4)
	vb.add_child(row_san)
	for pair in [["SAN90", 90.0, GameData.COLOR_CYBER_CYAN], ["SAN55", 55.0, Color(0.7, 0.8, 0.9)], ["SAN15", 15.0, GameData.COLOR_ABYSS_PURPLE]]:
		var b_s := _make_btn(str(pair[0]), pair[2])
		b_s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var s_val: float = float(pair[1])
		b_s.pressed.connect(func() -> void: dev_action_requested.emit("set_san", s_val))
		row_san.add_child(b_s)

	var bp_lbl := Label.new()
	bp_lbl.text = "切换精品章节竞技场："
	_style_lbl(bp_lbl, 11, Color(0.78, 0.86, 0.96, 1.0))
	vb.add_child(bp_lbl)

	for sid in RoomLibrary.STAGE_ORDER:
		var st: RoomData = RoomLibrary.get_stage(sid)
		var b_st := _make_btn(st.display_name, Color(0.45, 0.72, 0.96, 1.0))
		var captured_id: String = sid
		b_st.pressed.connect(func() -> void: dev_action_requested.emit("switch_stage", captured_id))
		vb.add_child(b_st)


func set_transition_alpha(alpha: float) -> void:
	if _fade_rect == null:
		return
	_fade_rect.visible = alpha > 0.005
	_fade_rect.color.a = clampf(alpha, 0.0, 1.0)


func update_interact_prompt(is_visible: bool, title: String, subtitle: String, color: Color) -> void:
	if _prompt_panel == null:
		return
	_prompt_panel.visible = is_visible
	if not is_visible:
		return
	_prompt_title.text = title
	_prompt_sub.text = subtitle
	_style_lbl(_prompt_title, 16, color)
	if _prompt_sb != null:
		_prompt_sb.border_color = color


func show_build_inspector(summary: Dictionary) -> void:
	if _build_panel == null:
		return
	_build_panel.visible = true
	_build_stats_lbl.text = (
		"HP: %d/%d   |   SAN: %d (%s)   |   同步等级: LV.%d\n" % [
			int(ceil(float(summary.get("hp", 100)))),
			int(round(float(summary.get("max_hp", 100)))),
			int(round(float(summary.get("san", 60)))),
			str(summary.get("san_state", "")),
			int(summary.get("level", 1)),
		] +
		"伤害倍率: %.0f%%   |   攻速: %.0f%%   |   移速: %d\n" % [
			float(summary.get("damage_mult", 1.0)) * 100.0,
			float(summary.get("attack_speed", 1.0)) * 100.0,
			int(round(float(summary.get("move_speed", 318.0)))),
		] +
		"暴击率: %.0f%% (×%.2f)   |   削韧: %.0f%%   |   弹反窗口: %.2fs   |   闪避CD: %.2fs" % [
			float(summary.get("crit_chance", 0.14)) * 100.0,
			float(summary.get("crit_mult", 1.70)),
			float(summary.get("stagger_mult", 1.0)) * 100.0,
			float(summary.get("parry_window", 0.18)),
			float(summary.get("dash_cd", 0.95)),
		]
	)
	for c in _build_list_box.get_children():
		c.queue_free()
	var stacks: Dictionary = summary.get("upgrade_stacks", {})
	if stacks.is_empty():
		var empty_l := Label.new()
		empty_l.text = "尚未装载核心芯片 — 清完当前波次前往中央终端选择路线！"
		_style_lbl(empty_l, 12, Color(0.62, 0.70, 0.80, 1.0))
		_build_list_box.add_child(empty_l)
		return
	for upg in GameData.UPGRADES:
		var uid: String = str(upg["id"])
		var cnt: int = int(stacks.get(uid, 0))
		if cnt <= 0:
			continue
		var is_cyber: bool = str(upg.get("faction", "cyber")) == "cyber"
		var l := Label.new()
		l.text = "[%s ×%d] %s — %s" % [str(upg.get("tag", "")), cnt, str(upg["name"]), str(upg["desc"])]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_lbl(l, 11, GameData.COLOR_CYBER_CYAN if is_cyber else GameData.COLOR_ABYSS_PURPLE)
		_build_list_box.add_child(l)


func hide_build_inspector() -> void:
	if _build_panel != null:
		_build_panel.visible = false


func is_build_inspector_visible() -> bool:
	return _build_panel != null and _build_panel.visible


func toggle_dev_panel() -> bool:
	if _dev_panel == null:
		return false
	_dev_panel.visible = not _dev_panel.visible
	return _dev_panel.visible


func set_dev_god_label(enabled: bool) -> void:
	if _dev_god_btn != null:
		_dev_god_btn.text = "无敌: 开" if enabled else "无敌: 关"


func set_dev_web_label(enabled: bool) -> void:
	if _dev_web_btn != null:
		_dev_web_btn.text = "Web光照: 开" if enabled else "Web光照: 关"
