class_name GameHUD
extends CanvasLayer

## Hand-Crafted Cyberpunk × Eldritch Comic UI Suite:
## - Cinematic frameless Title Screen with bespoke Chinese forged-metal logo & sliding nav blades
## - Zero-wireframe skewed tactical HUD with dynamic 3-form hero portrait (Liminal / Cyber / Abyss)
## - Bespoke hand-drawn Cyber/Eldritch upgrade cards & chamfered industrial modals

signal start_game_pressed()
signal restart_game_pressed()
signal boss_challenge_pressed()
signal daily_challenge_pressed()
signal continue_run_pressed()
signal training_pressed()
signal controls_pressed()
signal quality_cycle_pressed()
signal assist_toggled(enabled: bool)
signal fullscreen_toggled(enabled: bool)
signal resume_pressed()
signal title_requested()
signal quit_requested()
signal toggle_aim_pressed()
signal toggle_mute_pressed()
signal reduce_flash_toggled(enabled: bool)
signal upgrade_chosen(upgrade: Dictionary)
signal upgrade_reroll_requested()
signal upgrade_focus_changed(idx: int)
signal weapon_slot_clicked(slot_idx: int)

var _hud_root: Control = null
var _title_panel: Control = null
var _audio_modal: Control = null
var _audio_slider_bindings: Array[Dictionary] = []
var _upgrade_panel: Control = null
var _pause_panel: Control = null
var _result_panel: Control = null
var _title_logo_node: Control = null
var _logo_phase: float = 0.0

var _portrait_badge: UIKit.PortraitBadge = null
var _portrait_textures: Dictionary = {}

var _hp_bar: UIKit.SkewedGauge = null
var _hp_label: Label = null
var _hp_trail_ratio: float = 1.0
var _hp_trail_delay: float = 0.0
var _hp_last_ratio: float = 1.0
var _hp_hurt_flash: float = 0.0

var _san_bar: UIKit.SkewedGauge = null
var _san_label: Label = null
## 当前 SAN 路线标签（「边缘共振」/「精密义体」/「深渊狂化」），超频期间也保留。
var _san_route_name: String = "边缘共振"
var _san_value: float = PlayerActor.SAN_INITIAL
## 阈值针脚只在 max_san 变化时重建，凝视类高频 tick 不重复分配。
var _san_bar_max: float = -1.0
var _lvl_label: Label = null
var _wave_label: Label = null
var _stats_label: Label = null
var _weapons_box: HBoxContainer = null
var _weapon_dock_box: HBoxContainer = null
var _weapon_slot_buttons: Dictionary = {}
var _aim_button: Button = null
var _mute_button: Button = null

var _boss_box: VBoxContainer = null
var _boss_name_label: Label = null
var _boss_bar: UIKit.SkewedGauge = null
var _banner_panel: UIKit.ChamferPanel = null
var _banner_label: Label = null
var _banner_timer: float = 0.0

var _tutorial_panel: PanelContainer = null
var _tutorial_step_label: Label = null
var _tutorial_title_label: Label = null
var _tutorial_prompt_label: Label = null

## 情境教学提示：一次触发，淡入后自动淡出，不接输入。
const COACH_HOLD := 4.2
const COACH_FADE_IN := 6.0
const COACH_FADE_OUT := 2.2
const VERSION_FALLBACK := "dev"
var _coach_label: Label = null
var _coach_timer: float = 0.0
var _coach_fade: float = 0.0
var _opening_hint_visible: bool = false

var _minimap: _TacticalMinimap = null
var _chain_box: VBoxContainer = null
var _chain_label: Label = null
var _chain_bar: UIKit.SkewedGauge = null
var _style_panel: Control = null
var _style_grade_label: Label = null
var _style_title_label: Label = null
var _style_bar: UIKit.SkewedGauge = null
var _style_sub_label: Label = null

var _ammo_bar: UIKit.SkewedGauge = null
var _ammo_label: Label = null
var _guard_bar: UIKit.SkewedGauge = null
var _guard_label: Label = null
var _overdrive_bar: UIKit.SkewedGauge = null
var _overdrive_label: Label = null
var _exec_prompt_panel: UIKit.ChamferPanel = null
var _exec_prompt_label: Label = null
var _exec_pulse_t: float = 0.0
var _hostiles_count: int = 0

var _upgrade_cards_box: HBoxContainer = null
var _upgrade_cards: Array[PanelContainer] = []
var _upgrade_pick_btns: Array[Button] = []
var _upgrade_lock_lbl: Label = null
var _upgrade_lock_bar: UIKit.SkewedGauge = null
var _upgrade_reroll_btn: Button = null
var _upgrade_reroll_available: bool = false
var _upgrade_focus_idx: int = 1
var _upgrade_locked: bool = false
var _resonance_label: Label = null
var _resonance_stacks: int = 0
var _result_title: Label = null
var _result_body: Label = null
var _title_meta_label: Label = null
var _first_run_hint: Label = null
var _training_btn: Button = null

var shop_modal: InRunShopModal = null
var relic_modal: RelicModal = null
var protocol_modal: ProtocolModal = null
var controls_modal: ControlsModal = null
var _quality_btn: Button = null
var _assist_btn: Button = null
var _fullscreen_btn: Button = null
var _continue_btn: Button = null
var _pause_build_label: Label = null
var _pause_resume_btn: Button = null
var _result_again_btn: Button = null
var _credits_cached: int = 0
var _kills_cached: int = 0
var _score_cached: int = 0

# Cached UI Art Assets & Crisp CJK Bold System Font
var _tex_logo_cn: Texture2D = null
var _ui_font: Font = null
var _display_font: Font = null

## Latin rank ids stay internal for progression logic; display uses Chinese grades.
const STYLE_GRADE_TEXT: Dictionary = {
	"D": "丁", "C": "丙", "B": "乙", "A": "甲", "S": "特", "SS": "极", "ABYSS": "深渊",
}

const WEAPON_ICON_MAP: Dictionary = {
	"pulse_rifle": "res://assets/ui/icon_cyber_split_barrel.png",
	"arc_drone": "res://assets/ui/icon_cyber_unlock_drone.png",
	"rail_laser": "res://assets/ui/icon_cyber_unlock_laser.png",
	"abyss_tentacle": "res://assets/ui/icon_eldritch_tentacle.png",
}


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_font()
	_load_uikit_textures()
	_build_ui()
	shop_modal = InRunShopModal.new()
	shop_modal.host = self
	add_child(shop_modal)
	relic_modal = RelicModal.new()
	relic_modal.host = self
	add_child(relic_modal)
	protocol_modal = ProtocolModal.new()
	protocol_modal.host = self
	add_child(protocol_modal)
	controls_modal = ControlsModal.new()
	controls_modal.host = self
	add_child(controls_modal)


func _init_font() -> void:
	_ui_font = FontLibrary.ui_font(FontLibrary.Weight.BOLD)
	_display_font = FontLibrary.display_font()


func _load_uikit_textures() -> void:
	_tex_logo_cn = _safe_load_tex("res://assets/ui/title_logo_cn.png")
	_portrait_textures = {
		"liminal": _safe_load_tex("res://assets/ui/portrait_liminal.png"),
		"cyber": _safe_load_tex("res://assets/ui/portrait_cyber.png"),
		"abyss": _safe_load_tex("res://assets/ui/portrait_abyss.png"),
	}
	if _portrait_textures["liminal"] == null:
		_portrait_textures["liminal"] = _safe_load_tex("res://assets/sprites/player.png")


func _safe_load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner_panel.visible = false
		elif _banner_timer < 0.6:
			_banner_panel.modulate.a = _banner_timer / 0.6
	if _coach_label != null and not _opening_hint_visible:
		_coach_timer = maxf(0.0, _coach_timer - delta)
		_coach_fade = minf(1.0, _coach_fade + delta * COACH_FADE_IN) if _coach_timer > 0.0 else maxf(0.0, _coach_fade - delta * COACH_FADE_OUT)
		_coach_label.modulate.a = _coach_fade
	if _title_logo_node != null and _title_panel.visible:
		_logo_phase += delta * 1.9
		var glow: float = 1.0 + 0.05 * sin(_logo_phase)
		_title_logo_node.modulate = Color(glow, glow, glow, 1.0)
	if _exec_prompt_panel != null and _exec_prompt_panel.visible:
		_exec_pulse_t += delta * 13.0
		var p: float = 0.90 + 0.18 * sin(_exec_pulse_t)
		_exec_prompt_panel.modulate = Color(p, p, p, 1.0)
	if _overdrive_bar != null and _overdrive_bar.value >= 99.5:
		_overdrive_bar.pulse_energy = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.011)
	elif _overdrive_bar != null and _overdrive_bar.pulse_energy > 0.0:
		_overdrive_bar.pulse_energy = 0.0
	if _hp_bar != null:
		if _hp_hurt_flash > 0.0:
			_hp_hurt_flash = maxf(0.0, _hp_hurt_flash - delta * 3.8)
			_hp_bar.pulse_energy = _hp_hurt_flash
		else:
			_hp_bar.pulse_energy = 0.0
		if _hp_trail_ratio > _hp_last_ratio:
			if _hp_trail_delay > 0.0:
				_hp_trail_delay -= delta
			else:
				_hp_trail_ratio = maxf(_hp_last_ratio, _hp_trail_ratio - delta * 0.85)
			_hp_bar.trail_color = Color(1.0, 0.94, 0.94, 0.94) if _hp_hurt_flash > 0.25 else Color(1.0, 0.30, 0.36, 0.88)
			_hp_bar.trail_ratio = _hp_trail_ratio
		else:
			_hp_bar.trail_ratio = -1.0


# --- Unified Styling Factories (shared with child modals) ---

func _style_display_label(lbl: Label, size: int, color: Color, outline_px: int = 3) -> void:
	UIKit.style_display_label(lbl, _display_font, size, color, outline_px)


func _style_label(lbl: Label, size: int, color: Color, outline_px: int = 3) -> void:
	UIKit.style_label(lbl, _ui_font, size, color, outline_px)


func _make_subtle_hud_toggle(text: String, accent: Color, min_sz: Vector2) -> Button:
	## Low-profile borderless HUD toggle — stays unobtrusive during combat, crisp on hover
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _ui_font != null:
		btn.add_theme_font_override("font", _ui_font)
	btn.add_theme_font_size_override("font_size", 10)
	btn.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.82))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_outline_color", UIKit.INK_BLACK)
	btn.add_theme_constant_override("outline_size", 2)
	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.015, 0.020, 0.036, 0.56)
	sb_n.border_color = Color(accent.r, accent.g, accent.b, 0.28)
	sb_n.border_width_bottom = 2
	sb_n.corner_radius_top_left = 4
	sb_n.corner_radius_bottom_right = 4
	sb_n.corner_detail = 1
	sb_n.content_margin_left = 8
	sb_n.content_margin_right = 8
	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.04, 0.07, 0.12, 0.88)
	sb_h.border_color = accent
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	return btn


func _make_metal_panel_style(pad_h: float = 28.0, pad_v: float = 22.0, tint: Color = Color.WHITE) -> StyleBox:
	## Chamfered dark-titanium modal surface (replaces stretched 9-slice gray box across all modals)
	var acc: Color = GameData.COLOR_CYBER_CYAN
	if tint.r > tint.b * 1.15:
		acc = GameData.COLOR_ABYSS_CRIMSON
	return UIKit.make_panel_stylebox(acc, pad_h, pad_v, 0.95)


func _make_button(text: String, accent: Color, min_size: Vector2 = Vector2(220, 44), font_size: int = 15) -> Button:
	return UIKit.ActionButton.new(text, accent, _ui_font, min_size, font_size)


func _make_skew_gauge(c_left: Color, c_right: Color, width: float, height: float, skew_px: float = 8.0, segs: int = 0) -> UIKit.SkewedGauge:
	var g := UIKit.SkewedGauge.new()
	g.custom_minimum_size = Vector2(width, height)
	g.color_left = c_left
	g.color_right = c_right
	g.skew_px = skew_px
	g.segment_count = segs
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


# --- Main UI Assembly ---

func _build_ui() -> void:
	# 1. In-Game HUD Root (Zero Wireframe Boxes, Maximum Diorama Clarity)
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.visible = false
	add_child(_hud_root)

	# === TOP SOFT CINEMATIC SCRIM (frameless readability backing for top wave / boss HUD) ===
	var hud_top_grad := Gradient.new()
	hud_top_grad.colors = PackedColorArray([
		Color(0.004, 0.008, 0.018, 0.68),
		Color(0.004, 0.008, 0.018, 0.28),
		Color(0.004, 0.008, 0.018, 0.0),
	])
	hud_top_grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var hud_top_tex := GradientTexture2D.new()
	hud_top_tex.gradient = hud_top_grad
	hud_top_tex.fill_from = Vector2(0.5, 0.0)
	hud_top_tex.fill_to = Vector2(0.5, 1.0)
	hud_top_tex.width = 16
	hud_top_tex.height = 128
	var hud_top_scrim := TextureRect.new()
	hud_top_scrim.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hud_top_scrim.offset_bottom = 112
	hud_top_scrim.texture = hud_top_tex
	hud_top_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hud_top_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	hud_top_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(hud_top_scrim)

	# === TOP-LEFT: Dynamic 3-Form Portrait + Skewed HP / SAN Gauges + Compact Weapon Slots ===
	var tl_wrap := VBoxContainer.new()
	tl_wrap.position = Vector2(18, 16)
	tl_wrap.add_theme_constant_override("separation", 8)
	tl_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tl_wrap)

	var tl_hero_row := HBoxContainer.new()
	tl_hero_row.add_theme_constant_override("separation", 10)
	tl_hero_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_wrap.add_child(tl_hero_row)

	_portrait_badge = UIKit.PortraitBadge.new()
	_portrait_badge.font_ref = _ui_font
	_portrait_badge.portrait_tex = _portrait_textures.get("liminal", null)
	_portrait_badge.accent_color = GameData.COLOR_CYBER_CYAN
	tl_hero_row.add_child(_portrait_badge)

	var bars_col := VBoxContainer.new()
	bars_col.alignment = BoxContainer.ALIGNMENT_CENTER
	bars_col.add_theme_constant_override("separation", 6)
	bars_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_hero_row.add_child(bars_col)

	# HP row
	var hp_blk := VBoxContainer.new()
	hp_blk.add_theme_constant_override("separation", 2)
	hp_blk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars_col.add_child(hp_blk)

	var hp_hdr := HBoxContainer.new()
	hp_hdr.custom_minimum_size = Vector2(264.0, 0.0)
	hp_hdr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hp_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_blk.add_child(hp_hdr)
	_hp_label = Label.new()
	_hp_label.text = "生命  100 / 100"
	_style_label(_hp_label, 12, Color(0.32, 1.0, 0.64), 3)
	hp_hdr.add_child(_hp_label)

	var xp_spacer := Control.new()
	xp_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_hdr.add_child(xp_spacer)

	_lvl_label = Label.new()
	_lvl_label.text = "LV.1  0/75"
	_style_label(_lvl_label, 10, Color(0.68, 0.84, 0.94, 0.90), 2)
	hp_hdr.add_child(_lvl_label)

	_hp_bar = _make_skew_gauge(Color(0.06, 0.60, 0.32), Color(0.26, 1.0, 0.62), 264.0, 16.0, 10.0, 4)
	hp_blk.add_child(_hp_bar)

	# SAN row (with dual-route threshold pins at Abyss entry & Cyber entry)
	var san_blk := VBoxContainer.new()
	san_blk.add_theme_constant_override("separation", 2)
	san_blk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars_col.add_child(san_blk)

	_san_label = Label.new()
	_san_label.text = "理智 %d · 边缘共振" % int(round(PlayerActor.SAN_INITIAL))
	_style_label(_san_label, 11, Color(0.76, 0.88, 0.98), 2)
	san_blk.add_child(_san_label)

	_san_bar = _make_skew_gauge(Color(0.30, 0.16, 0.68), GameData.COLOR_ABYSS_PURPLE, 224.0, 12.0, 8.0, 0)
	var san_max: float = maxf(PlayerActor.SAN_INITIAL, 1.0)
	_san_bar.thresholds = [
		{"ratio": PlayerActor.SAN_ABYSS_ENTER / san_max, "color": Color(1.0, 0.24, 0.54, 0.96)},
		{"ratio": PlayerActor.SAN_CYBER_ENTER / san_max, "color": Color(0.14, 0.98, 1.0, 0.96)},
	]
	san_blk.add_child(_san_bar)

	# Compact Sidearm Dock [1-3] tucked seamlessly beneath Portrait + Vitals
	_weapon_dock_box = HBoxContainer.new()
	_weapon_dock_box.add_theme_constant_override("separation", 6)
	_weapon_dock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_wrap.add_child(_weapon_dock_box)

	_weapons_box = HBoxContainer.new()
	_weapons_box.add_theme_constant_override("separation", 5)
	_weapons_box.visible = false
	tl_wrap.add_child(_weapons_box)
	update_weapons({"pulse_rifle": 1})

	# === TOP-CENTER: Frameless Minimalist Sector Strip + Double-Winged Boss Health Bar ===
	var tc_wrap := VBoxContainer.new()
	tc_wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tc_wrap.offset_left = -260
	tc_wrap.offset_right = 260
	tc_wrap.offset_top = 12
	tc_wrap.offset_bottom = 148
	tc_wrap.add_theme_constant_override("separation", 4)
	tc_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tc_wrap)

	_wave_label = Label.new()
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.text = "第 01 区 · 敌人 0   00:00"
	_style_display_label(_wave_label, 16, Color(1.0, 0.92, 0.64), 3)
	tc_wrap.add_child(_wave_label)

	# Razor thin gradient underline accent (replaces rectangular golden wireframe box)
	var wave_line_wrap := CenterContainer.new()
	wave_line_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc_wrap.add_child(wave_line_wrap)
	var line_grad := Gradient.new()
	line_grad.colors = PackedColorArray([Color(0, 0.88, 1, 0), Color(1.0, 0.84, 0.34, 0.85), Color(0, 0.88, 1, 0)])
	line_grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var line_tex := GradientTexture2D.new()
	line_tex.gradient = line_grad
	line_tex.width = 280
	line_tex.height = 2
	var wave_line := TextureRect.new()
	wave_line.texture = line_tex
	wave_line.custom_minimum_size = Vector2(280, 2)
	wave_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave_line_wrap.add_child(wave_line)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.text = "¢0  ·  击杀 0  ·  000000"
	_style_label(_stats_label, 11, Color(0.76, 0.88, 0.96, 0.90), 2)
	tc_wrap.add_child(_stats_label)

	# Frameless Double-Winged Boss Bar
	_boss_box = VBoxContainer.new()
	_boss_box.visible = false
	_boss_box.add_theme_constant_override("separation", 4)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc_wrap.add_child(_boss_box)

	_boss_name_label = Label.new()
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(_boss_name_label, 15, GameData.COLOR_ABYSS_CRIMSON, 4)
	_boss_box.add_child(_boss_name_label)

	var boss_bar_wrap := CenterContainer.new()
	boss_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(boss_bar_wrap)
	_boss_bar = _make_skew_gauge(Color(0.56, 0.04, 0.24), Color(1.0, 0.16, 0.36), 440.0, 16.0, 10.0, 0)
	_boss_bar.symmetric_wings = true
	_boss_bar.thresholds = [{"ratio": 0.50, "color": Color(1.0, 0.85, 0.35, 0.90)}]
	boss_bar_wrap.add_child(_boss_bar)

	# === TOP-RIGHT: Subtle Frameless Toggles + Bold Floating Style Grade ===
	var tr_box := VBoxContainer.new()
	tr_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_box.offset_left = -220
	tr_box.offset_right = -18
	tr_box.offset_top = 14
	tr_box.offset_bottom = 160
	tr_box.add_theme_constant_override("separation", 8)
	tr_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tr_box)

	var toggle_row := HBoxContainer.new()
	toggle_row.alignment = BoxContainer.ALIGNMENT_END
	toggle_row.add_theme_constant_override("separation", 6)
	tr_box.add_child(toggle_row)

	_aim_button = _make_subtle_hud_toggle("软锁·最近 [Tab]", GameData.COLOR_CYBER_CYAN, Vector2(96, 22))
	_aim_button.pressed.connect(func() -> void: toggle_aim_pressed.emit())
	toggle_row.add_child(_aim_button)

	_mute_button = _make_subtle_hud_toggle("音效 [M]", Color(0.55, 0.82, 0.98), Vector2(68, 22))
	_mute_button.pressed.connect(func() -> void: toggle_mute_pressed.emit())
	toggle_row.add_child(_mute_button)

	# Frameless floating Style Rank cluster (no dark box!)
	var st_vb := VBoxContainer.new()
	st_vb.alignment = BoxContainer.ALIGNMENT_END
	st_vb.size_flags_horizontal = Control.SIZE_SHRINK_END
	st_vb.add_theme_constant_override("separation", 3)
	st_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_box.add_child(st_vb)
	_style_panel = st_vb

	var st_top := HBoxContainer.new()
	st_top.alignment = BoxContainer.ALIGNMENT_END
	st_top.add_theme_constant_override("separation", 8)
	st_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st_vb.add_child(st_top)

	var st_meta := VBoxContainer.new()
	st_meta.alignment = BoxContainer.ALIGNMENT_CENTER
	st_meta.add_theme_constant_override("separation", 1)
	st_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st_top.add_child(st_meta)

	_style_title_label = Label.new()
	_style_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_title_label.text = "漂移"
	_style_display_label(_style_title_label, 12, Color(0.84, 0.90, 0.98), 3)
	st_meta.add_child(_style_title_label)

	_style_sub_label = Label.new()
	_style_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_sub_label.text = "弹反 0 · 斩杀 0"
	_style_label(_style_sub_label, 10, Color(1.0, 0.84, 0.36), 2)
	st_meta.add_child(_style_sub_label)

	_style_grade_label = Label.new()
	_style_grade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_grade_label.text = "丁"
	_style_display_label(_style_grade_label, 34, Color(0.62, 0.72, 0.84), 5)
	st_top.add_child(_style_grade_label)

	_style_bar = _make_skew_gauge(Color(0.32, 0.42, 0.56), Color(0.64, 0.76, 0.88), 140.0, 6.0, 5.0, 0)
	_style_bar.max_value = 1.0
	_style_bar.value = 0.04
	st_vb.add_child(_style_bar)

	# === MID-LEFT: Minimalist Chain Counter ===
	_chain_box = VBoxContainer.new()
	_chain_box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_chain_box.offset_left = 22
	_chain_box.offset_right = 210
	_chain_box.offset_top = -36
	_chain_box.offset_bottom = 36
	_chain_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chain_box.visible = false
	_hud_root.add_child(_chain_box)

	_chain_label = Label.new()
	_chain_label.text = "×2 连斩"
	_style_display_label(_chain_label, 32, Color(1.0, 0.78, 0.24), 4)
	_chain_box.add_child(_chain_label)

	_chain_bar = _make_skew_gauge(Color(0.85, 0.42, 0.08), Color(1.0, 0.82, 0.26), 148.0, 6.0, 6.0, 0)
	_chain_bar.max_value = 1.0
	_chain_bar.value = 1.0
	_chain_box.add_child(_chain_bar)

	# === CENTER ALERT BANNER (Chamfered Armored Banner) ===
	var banner_center := CenterContainer.new()
	banner_center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_center.offset_left = -300
	banner_center.offset_right = 300
	banner_center.offset_top = 134
	banner_center.offset_bottom = 188
	banner_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(banner_center)

	_banner_panel = UIKit.ChamferPanel.new(28, 10, GameData.COLOR_CYBER_CYAN)
	_banner_panel.cut_tl = 14.0
	_banner_panel.cut_br = 14.0
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.visible = false
	banner_center.add_child(_banner_panel)

	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_display_label(_banner_label, 20, GameData.COLOR_CYBER_CYAN, 3)
	_banner_panel.add_child(_banner_label)

	# === TUTORIAL OBJECTIVE CARD (persistent, above the arena) ===
	var tutorial_center := CenterContainer.new()
	tutorial_center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tutorial_center.offset_left = 18
	tutorial_center.offset_right = 458
	tutorial_center.offset_top = 206
	tutorial_center.offset_bottom = 346
	tutorial_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tutorial_center)

	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.custom_minimum_size = Vector2(430, 0)
	_tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_theme_stylebox_override(
		"panel",
		_make_metal_panel_style(26.0, 16.0, GameData.COLOR_CYBER_CYAN)
	)
	_tutorial_panel.visible = false
	tutorial_center.add_child(_tutorial_panel)

	var tutorial_vb := VBoxContainer.new()
	tutorial_vb.add_theme_constant_override("separation", 5)
	tutorial_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_child(tutorial_vb)

	_tutorial_step_label = Label.new()
	_tutorial_step_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_tutorial_step_label, 11, GameData.COLOR_CYBER_CYAN, 2)
	tutorial_vb.add_child(_tutorial_step_label)

	_tutorial_title_label = Label.new()
	_tutorial_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(_tutorial_title_label, 19, GameData.COLOR_GOLD, 3)
	tutorial_vb.add_child(_tutorial_title_label)

	_tutorial_prompt_label = Label.new()
	_tutorial_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_tutorial_prompt_label, 13, Color(0.92, 0.96, 1.0), 2)
	tutorial_vb.add_child(_tutorial_prompt_label)

	var skip_hint := Label.new()
	skip_hint.text = "[R] / 手柄 [Back] 跳过训练"
	skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(skip_hint, 12, GameData.COLOR_CYBER_CYAN, 2)
	tutorial_vb.add_child(skip_hint)

	# === BOTTOM-LEFT: Compact Frameless Tactical Meters (AMMO [I] / GUARD [L] / OVERDRIVE [O]) ===
	# Leaves entire bottom-center battlefield completely unobstructed!
	var bl_wrap := VBoxContainer.new()
	bl_wrap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl_wrap.offset_left = 20
	bl_wrap.offset_right = 240
	bl_wrap.offset_top = -126
	bl_wrap.offset_bottom = -16
	bl_wrap.alignment = BoxContainer.ALIGNMENT_END
	bl_wrap.add_theme_constant_override("separation", 6)
	bl_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(bl_wrap)

	var ammo_blk := VBoxContainer.new()
	ammo_blk.add_theme_constant_override("separation", 2)
	ammo_blk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl_wrap.add_child(ammo_blk)
	_ammo_label = Label.new()
	_ammo_label.text = "弹药 [I] 100%  剑气 0/3"
	_style_label(_ammo_label, 10, Color(1.0, 0.80, 0.30), 2)
	ammo_blk.add_child(_ammo_label)
	_ammo_bar = _make_skew_gauge(Color(0.75, 0.34, 0.08), Color(1.0, 0.80, 0.24), 192.0, 9.0, 7.0, 3)
	ammo_blk.add_child(_ammo_bar)

	var guard_blk := VBoxContainer.new()
	guard_blk.add_theme_constant_override("separation", 2)
	guard_blk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl_wrap.add_child(guard_blk)
	_guard_label = Label.new()
	_guard_label.text = "护盾 [L] 100%"
	_style_label(_guard_label, 10, GameData.COLOR_CYBER_CYAN, 2)
	guard_blk.add_child(_guard_label)
	_guard_bar = _make_skew_gauge(Color(0.06, 0.44, 0.74), GameData.COLOR_CYBER_CYAN, 178.0, 9.0, 7.0, 0)
	guard_blk.add_child(_guard_bar)

	var od_blk := VBoxContainer.new()
	od_blk.add_theme_constant_override("separation", 2)
	od_blk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl_wrap.add_child(od_blk)
	_overdrive_label = Label.new()
	_overdrive_label.text = "超载 [O] 0%"
	_style_label(_overdrive_label, 10, GameData.COLOR_ABYSS_PURPLE, 2)
	od_blk.add_child(_overdrive_label)
	_overdrive_bar = _make_skew_gauge(Color(0.46, 0.10, 0.78), GameData.COLOR_CYBER_MAGENTA, 198.0, 10.0, 7.0, 0)
	od_blk.add_child(_overdrive_bar)
	_resonance_label = Label.new()
	_resonance_label.text = ""
	_style_label(_resonance_label, 10, Color(0.72, 0.86, 1.0, 0.95), 2)
	od_blk.add_child(_resonance_label)

	# === BOTTOM-CENTER: Pure Unobstructed Zone — Only [U] Execute Blade & Contextual Coach Hint ===
	_coach_label = Label.new()
	_coach_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_coach_label.offset_left = -420
	_coach_label.offset_right = 420
	_coach_label.offset_top = -108
	_coach_label.offset_bottom = -74
	_coach_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coach_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_coach_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_display_label(_coach_label, 17, GameData.COLOR_GOLD, 3)
	_coach_label.modulate.a = 0.0
	_hud_root.add_child(_coach_label)

	var exec_center := CenterContainer.new()
	exec_center.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	exec_center.offset_left = -280
	exec_center.offset_right = 280
	exec_center.offset_top = -66
	exec_center.offset_bottom = -20
	exec_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(exec_center)

	_exec_prompt_panel = UIKit.ChamferPanel.new(22, 7, GameData.COLOR_GOLD)
	_exec_prompt_panel.fill_top = Color(0.32, 0.03, 0.10, 0.94)
	_exec_prompt_panel.fill_bottom = Color(0.16, 0.015, 0.055, 0.96)
	_exec_prompt_panel.cut_tl = 12.0
	_exec_prompt_panel.cut_br = 12.0
	_exec_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exec_prompt_panel.visible = false
	exec_center.add_child(_exec_prompt_panel)

	_exec_prompt_label = Label.new()
	_exec_prompt_label.text = "[U / Y] 瞬闪处决 · 再按可追击，最多三连"
	_style_display_label(_exec_prompt_label, 14, GameData.COLOR_GOLD, 3)
	_exec_prompt_panel.add_child(_exec_prompt_label)

	update_primary_weapon(GameData.SIDEARM_ORDER[0], GameData.SIDEARM_ORDER)

	# 2. Cinematic Title Screen
	_build_title_screen()
	# 3. Upgrade 3-Choice Modal
	_build_upgrade_screen()
	# 4. Pause Screen
	_build_pause_screen()
	# 5. Result Screen
	_build_result_screen()


func _build_title_screen() -> void:
	_title_panel = Control.new()
	_title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title_panel)

	# Left cinematic shadow scrim — lets the live 3D rainy helipad vista own the right 62% of the screen!
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.006, 0.010, 0.022, 0.90),
		Color(0.008, 0.014, 0.028, 0.62),
		Color(0.008, 0.014, 0.028, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.36, 0.66])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0.0, 0.5)
	grad_tex.fill_to = Vector2(1.0, 0.5)
	grad_tex.width = 512
	grad_tex.height = 16
	var scrim := TextureRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.texture = grad_tex
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_panel.add_child(scrim)

	# Subtle top/bottom cinematic letterbox vignette
	var v_grad := Gradient.new()
	v_grad.colors = PackedColorArray([
		Color(0.004, 0.008, 0.018, 0.52),
		Color(0.004, 0.008, 0.018, 0.0),
		Color(0.004, 0.008, 0.018, 0.0),
		Color(0.004, 0.008, 0.018, 0.62),
	])
	v_grad.offsets = PackedFloat32Array([0.0, 0.14, 0.82, 1.0])
	var v_tex := GradientTexture2D.new()
	v_tex.gradient = v_grad
	v_tex.fill_from = Vector2(0.5, 0.0)
	v_tex.fill_to = Vector2(0.5, 1.0)
	v_tex.width = 16
	v_tex.height = 256
	var v_scrim := TextureRect.new()
	v_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	v_scrim.texture = v_tex
	v_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	v_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	v_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_panel.add_child(v_scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 38)
	margin.add_theme_constant_override("margin_bottom", 34)
	_title_panel.add_child(margin)

	var left_col := VBoxContainer.new()
	left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_col.add_theme_constant_override("separation", 10)
	margin.add_child(left_col)

	# Bespoke Hand-Painted Chinese Forged-Metal Logo ("霓虹深渊")
	if _tex_logo_cn != null:
		var logo_rect := TextureRect.new()
		logo_rect.texture = _tex_logo_cn
		logo_rect.custom_minimum_size = Vector2(448, 136)
		logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left_col.add_child(logo_rect)
		_title_logo_node = logo_rect
	else:
		var fallback_lbl := Label.new()
		fallback_lbl.text = "霓 虹 深 渊"
		_style_display_label(fallback_lbl, 76, GameData.COLOR_CYBER_CYAN, 7)
		left_col.add_child(fallback_lbl)
		_title_logo_node = fallback_lbl

	# Razor-thin dual-faction energy rule (Cyber Cyan -> Abyss Crimson fade)
	var rule_grad := Gradient.new()
	rule_grad.colors = PackedColorArray([
		GameData.COLOR_CYBER_CYAN,
		Color(0.55, 0.20, 0.96, 0.85),
		Color(0.95, 0.16, 0.42, 0.0),
	])
	rule_grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	var rule_tex := GradientTexture2D.new()
	rule_tex.gradient = rule_grad
	rule_tex.width = 410
	rule_tex.height = 3
	var rule_rect := TextureRect.new()
	rule_rect.texture = rule_tex
	rule_rect.custom_minimum_size = Vector2(410, 3)
	rule_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(rule_rect)

	_title_meta_label = Label.new()
	_title_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_label(_title_meta_label, 12, Color(0.66, 0.80, 0.92, 0.88), 2)
	left_col.add_child(_title_meta_label)

	var gap_top := Control.new()
	gap_top.custom_minimum_size = Vector2(0, 14)
	gap_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(gap_top)

	# Primary Hero Action Blade (clean, iconic focal point)
	var start_btn := UIKit.TitleNavButton.new("潜 入 深 渊", GameData.COLOR_CYBER_CYAN, _display_font, true, "J / 回车")
	start_btn.pressed.connect(func() -> void: start_game_pressed.emit())
	var start_row := HBoxContainer.new()
	left_col.add_child(start_row)
	start_row.add_child(start_btn)
	_training_btn = _make_subtle_hud_toggle("[V] 重温训练", GameData.COLOR_CYBER_CYAN, Vector2(96, 30))
	_training_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_training_btn.focus_mode = Control.FOCUS_ALL
	_training_btn.pressed.connect(func() -> void: training_pressed.emit())
	start_row.add_child(_training_btn)

	_first_run_hint = Label.new()
	_first_run_hint.text = "首次进入战斗训练 · 可按 [R] / 手柄 [Back] 跳过"
	_first_run_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_first_run_hint.custom_minimum_size = Vector2(0, 14)
	_style_label(_first_run_hint, 11, Color(0.64, 0.82, 0.94, 0.88), 2)
	left_col.add_child(_first_run_hint)

	_continue_btn = UIKit.TitleNavButton.new("继续本局", GameData.COLOR_GOLD, _ui_font, false, "存档")
	_continue_btn.visible = false
	_continue_btn.pressed.connect(func() -> void: continue_run_pressed.emit())
	left_col.add_child(_continue_btn)

	var gap_mid := Control.new()
	gap_mid.custom_minimum_size = Vector2(0, 6)
	gap_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(gap_mid)

	var toggle_audio_cb := func() -> void:
		AudioSfx.play_ui("ui_click", 0.04)
		if _audio_modal != null:
			_sync_audio_sliders()
			_audio_modal.visible = not _audio_modal.visible

	# Clean Frameless Vertical Menu Stack (Hades / Katana ZERO pacing — NO button wall, NO tutorial box!)
	var nav_items: Array[Dictionary] = [
		{"label": "古神遗物", "accent": GameData.COLOR_GOLD, "tag": "G", "cb": func() -> void: relic_modal.open()},
		{"label": "古神协议", "accent": GameData.COLOR_ABYSS_CRIMSON, "tag": "P", "cb": func() -> void: protocol_modal.open()},
		{"label": "今日挑战", "accent": GameData.COLOR_ABYSS_GREEN, "tag": "T", "cb": func() -> void: daily_challenge_pressed.emit()},
		{"label": "首领试炼", "accent": GameData.COLOR_ABYSS_PURPLE, "tag": "Y", "cb": func() -> void: boss_challenge_pressed.emit()},
		{"label": "操作指南", "accent": Color(0.56, 0.84, 1.0), "tag": "H", "cb": func() -> void: controls_pressed.emit()},
		{"label": "音频设置", "accent": Color(0.56, 0.84, 1.0), "tag": "", "cb": toggle_audio_cb},
	]
	for item in nav_items:
		var nb := UIKit.TitleNavButton.new(str(item["label"]), item["accent"], _ui_font, false, str(item["tag"]))
		nb.pressed.connect(item["cb"])
		left_col.add_child(nb)

	if not OS.has_feature("web"):
		var quit_btn := UIKit.TitleNavButton.new("退出游戏", Color(0.62, 0.56, 0.68), _ui_font, false, "")
		quit_btn.pressed.connect(func() -> void: quit_requested.emit())
		left_col.add_child(quit_btn)

	var version_lbl := Label.new()
	version_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	version_lbl.offset_left = -240
	version_lbl.offset_top = -44
	version_lbl.offset_right = -28
	version_lbl.offset_bottom = -20
	version_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var version_text := "v%s" % str(ProjectSettings.get_setting("application/config/version", VERSION_FALLBACK))
	if OS.has_feature("web"):
		version_text += " · WEB"
	version_lbl.text = version_text
	_style_label(version_lbl, 11, Color(0.52, 0.68, 0.80, 0.88), 2)
	_title_panel.add_child(version_lbl)

	_build_title_audio_modal()


func _build_upgrade_screen() -> void:
	_upgrade_panel = ColorRect.new()
	_upgrade_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_upgrade_panel.color = Color(0.010, 0.014, 0.030, 0.86)
	_upgrade_panel.visible = false
	add_child(_upgrade_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_upgrade_panel.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)

	# Frameless floating header — lets the 3 bespoke hand-painted cards command 100% of attention!
	var hdr_vb := VBoxContainer.new()
	hdr_vb.add_theme_constant_override("separation", 5)
	vbox.add_child(hdr_vb)

	var hdr := Label.new()
	hdr.text = "神经接口进化"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(hdr, 30, GameData.COLOR_CYBER_WHITE, 5)
	hdr_vb.add_child(hdr)

	var hint := Label.new()
	hint.text = "理智 ≥%d 进入精密义体  ·  理智 ≤%d 进入深渊狂化  ·  边缘共振双系半效" % [PlayerActor.SAN_CYBER_ENTER, PlayerActor.SAN_ABYSS_ENTER]
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(hint, 12, Color(0.74, 0.86, 0.96, 0.92), 2)
	hdr_vb.add_child(hint)

	_upgrade_lock_lbl = Label.new()
	_upgrade_lock_lbl.text = "防误触锁定中…"
	_upgrade_lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_upgrade_lock_lbl, 11, GameData.COLOR_GOLD, 2)
	hdr_vb.add_child(_upgrade_lock_lbl)

	var lock_wrap := CenterContainer.new()
	hdr_vb.add_child(lock_wrap)
	_upgrade_lock_bar = _make_skew_gauge(Color(0.75, 0.56, 0.12), GameData.COLOR_GOLD, 380.0, 6.0, 5.0, 0)
	_upgrade_lock_bar.max_value = 1.0
	_upgrade_lock_bar.value = 0.0
	lock_wrap.add_child(_upgrade_lock_bar)
	var reroll_wrap := CenterContainer.new()
	hdr_vb.add_child(reroll_wrap)
	_upgrade_reroll_btn = _make_button("重选本组 [R]", GameData.COLOR_CYBER_CYAN, Vector2(260, 32), 12)
	_upgrade_reroll_btn.disabled = true
	_upgrade_reroll_btn.focus_mode = Control.FOCUS_NONE
	_upgrade_reroll_btn.pressed.connect(func() -> void:
		if not _upgrade_locked and _upgrade_reroll_available:
			upgrade_reroll_requested.emit()
	)
	reroll_wrap.add_child(_upgrade_reroll_btn)

	_upgrade_cards_box = HBoxContainer.new()
	_upgrade_cards_box.add_theme_constant_override("separation", 26)
	_upgrade_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_upgrade_cards_box)


func _build_title_audio_modal() -> void:
	_audio_modal = ColorRect.new()
	_audio_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_audio_modal.color = Color(0.008, 0.012, 0.026, 0.82)
	_audio_modal.visible = false
	_title_panel.add_child(_audio_modal)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_audio_modal.add_child(center)

	var card := UIKit.ChamferPanel.new(34, 26, GameData.COLOR_CYBER_CYAN)
	card.custom_minimum_size = Vector2(490, 320)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = "音频混音台"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(hdr, 22, GameData.COLOR_CYBER_CYAN, 3)
	vb.add_child(hdr)

	vb.add_child(_build_audio_mixer_box())

	var close_btn := _make_button("确认并关闭", GameData.COLOR_CYBER_CYAN, Vector2(220, 42), 14)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(func() -> void:
		AudioSfx.play_ui("ui_click", 0.04)
		_audio_modal.visible = false
	)
	vb.add_child(close_btn)


func _build_audio_mixer_box() -> VBoxContainer:
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)

	var specs: Array[Dictionary] = [
		{"key": "master",   "label": "总音量",  "col": GameData.COLOR_CYBER_WHITE},
		{"key": "bgm",      "label": "背景音乐", "col": GameData.COLOR_CYBER_CYAN},
		{"key": "sfx",      "label": "战斗音效", "col": Color(1.0, 0.78, 0.28)},
		{"key": "ambience", "label": "雨夜环境", "col": GameData.COLOR_ABYSS_PURPLE},
	]
	for sp in specs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		inner.add_child(row)

		var lbl := Label.new()
		lbl.text = str(sp["label"])
		lbl.custom_minimum_size = Vector2(104, 22)
		_style_label(lbl, 12, sp["col"], 2)
		row.add_child(lbl)

		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 100.0
		sl.step = 1.0
		sl.custom_minimum_size = Vector2(180, 22)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.focus_mode = Control.FOCUS_NONE
		row.add_child(sl)

		var pct := Label.new()
		pct.custom_minimum_size = Vector2(44, 22)
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_style_label(pct, 12, sp["col"], 2)
		row.add_child(pct)

		var k: String = str(sp["key"])
		sl.value_changed.connect(func(val: float) -> void:
			pct.text = "%d%%" % int(round(val))
			var lin: float = val / 100.0
			match k:
				"master": AudioSfx.set_master_volume(lin)
				"bgm": AudioSfx.set_bgm_volume(lin)
				"sfx": AudioSfx.set_sfx_volume(lin)
				"ambience": AudioSfx.set_ambience_volume(lin)
		)
		_audio_slider_bindings.append({"key": k, "slider": sl, "pct": pct})

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	inner.add_child(actions)

	var test_btn := _make_subtle_hud_toggle("试听音效", GameData.COLOR_CYBER_CYAN, Vector2(84, 26))
	test_btn.pressed.connect(func() -> void: AudioSfx.play_ui("pick_cyber", 0.03))
	actions.add_child(test_btn)

	var reset_btn := _make_subtle_hud_toggle("恢复默认", Color(0.75, 0.85, 0.96), Vector2(84, 26))
	reset_btn.pressed.connect(func() -> void:
		AudioSfx.reset_audio_defaults()
		_sync_audio_sliders()
		update_mute(AudioSfx.muted)
		AudioSfx.play_ui("ui_click", 0.04)
	)
	actions.add_child(reset_btn)

	var wrap := VBoxContainer.new()
	wrap.add_child(inner)
	_sync_audio_sliders()
	return wrap


func _sync_audio_sliders() -> void:
	for item in _audio_slider_bindings:
		var k: String = str(item["key"])
		var sl: HSlider = item["slider"]
		var pct: Label = item["pct"]
		if not is_instance_valid(sl):
			continue
		var v: float = 1.0
		match k:
			"master": v = AudioSfx.master_volume
			"bgm": v = AudioSfx.bgm_volume
			"sfx": v = AudioSfx.sfx_volume
			"ambience": v = AudioSfx.ambience_volume
		sl.set_value_no_signal(round(v * 100.0))
		if is_instance_valid(pct):
			pct.text = "%d%%" % int(round(v * 100.0))


func _build_pause_screen() -> void:
	_pause_panel = ColorRect.new()
	_pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.color = Color(0.010, 0.014, 0.030, 0.84)
	_pause_panel.visible = false
	add_child(_pause_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.add_child(center)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	center.add_child(columns)

	var card := UIKit.ChamferPanel.new(32, 24, GameData.COLOR_CYBER_CYAN)
	card.custom_minimum_size = Vector2(496, 624)
	columns.add_child(card)

	var build_card := UIKit.ChamferPanel.new(24, 22, GameData.COLOR_GOLD)
	build_card.custom_minimum_size = Vector2(396, 624)
	columns.add_child(build_card)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	build_card.add_child(scroll)
	_pause_build_label = Label.new()
	_pause_build_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_build_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_pause_build_label, 14, GameData.COLOR_CYBER_WHITE, 2)
	scroll.add_child(_pause_build_label)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 11)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var title := Label.new()
	title.text = "战斗暂停"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(title, 26, GameData.COLOR_CYBER_CYAN, 4)
	vbox.add_child(title)

	vbox.add_child(_build_audio_mixer_box())

	var flash_btn := _make_button("强冲击帧：开" if not SaveManager.reduce_flash else "强冲击帧：已降低（光敏）", GameData.COLOR_CYBER_CYAN, Vector2(340, 36), 13)
	flash_btn.toggle_mode = true
	flash_btn.button_pressed = not SaveManager.reduce_flash
	flash_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	flash_btn.toggled.connect(func(on: bool) -> void:
		flash_btn.text = "强冲击帧：开" if on else "强冲击帧：已降低（光敏）"
		reduce_flash_toggled.emit(not on)
	)
	vbox.add_child(flash_btn)

	var settings_row := HBoxContainer.new()
	settings_row.alignment = BoxContainer.ALIGNMENT_CENTER
	settings_row.add_theme_constant_override("separation", 10)
	vbox.add_child(settings_row)

	_quality_btn = _make_button("画质：%s" % GraphicsQuality.level_name(SaveManager.graphics_quality), GameData.COLOR_CYBER_CYAN, Vector2(165, 36), 13)
	_quality_btn.pressed.connect(func() -> void: quality_cycle_pressed.emit())
	settings_row.add_child(_quality_btn)

	if not OS.has_feature("web"):
		_fullscreen_btn = _make_button("全屏：开" if SaveManager.fullscreen else "全屏：关", Color(0.56, 0.84, 1.0), Vector2(165, 36), 13)
		_fullscreen_btn.toggle_mode = true
		_fullscreen_btn.set_pressed_no_signal(SaveManager.fullscreen)
		_fullscreen_btn.toggled.connect(_on_fullscreen_button_toggled)
		settings_row.add_child(_fullscreen_btn)

	_assist_btn = _make_button("", GameData.COLOR_GOLD, Vector2(340, 36), 12)
	_assist_btn.toggle_mode = true
	_assist_btn.set_pressed_no_signal(SaveManager.assist_mode)
	_assist_btn.toggled.connect(_on_assist_button_toggled)
	_assist_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_assist_btn(SaveManager.assist_mode)
	vbox.add_child(_assist_btn)

	var help_btn := _make_button("操作指南 [H]", Color(0.56, 0.84, 1.0), Vector2(340, 34), 13)
	help_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	help_btn.pressed.connect(func() -> void: controls_pressed.emit())
	vbox.add_child(help_btn)

	var btn_resume := _make_button("继续战斗 [ESC]", GameData.COLOR_CYBER_CYAN, Vector2(340, 46), 15)
	_pause_resume_btn = btn_resume
	btn_resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_resume.pressed.connect(func() -> void: resume_pressed.emit())
	vbox.add_child(btn_resume)

	var btn_restart := _make_button("重新开始本局", GameData.COLOR_CYBER_MAGENTA, Vector2(340, 44), 15)
	btn_restart.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_restart.pressed.connect(func() -> void: restart_game_pressed.emit())
	vbox.add_child(btn_restart)

	var exit_row := HBoxContainer.new()
	exit_row.alignment = BoxContainer.ALIGNMENT_CENTER
	exit_row.add_theme_constant_override("separation", 10)
	vbox.add_child(exit_row)

	var btn_title := _make_button("返回主界面", Color(0.58, 0.76, 0.92), Vector2(165, 38), 13)
	btn_title.pressed.connect(func() -> void: title_requested.emit())
	exit_row.add_child(btn_title)

	if not OS.has_feature("web"):
		var btn_quit := _make_button("退出游戏", Color(0.72, 0.48, 0.56), Vector2(165, 38), 13)
		btn_quit.pressed.connect(func() -> void: quit_requested.emit())
		exit_row.add_child(btn_quit)


func _on_assist_button_toggled(enabled: bool) -> void:
	_style_assist_btn(enabled)
	assist_toggled.emit(enabled)


func _on_fullscreen_button_toggled(enabled: bool) -> void:
	set_fullscreen_label(enabled)
	fullscreen_toggled.emit(enabled)


func _style_assist_btn(enabled: bool) -> void:
	if _assist_btn == null:
		return
	var losses: int = SaveManager.assist_defeats if enabled else 0
	var reduction: int = int(round((1.0 - SaveManager.assist_damage_mult_for(losses)) * 100.0))
	_assist_btn.text = "辅助模式：%s（受击 -%d%% · 弹反窗 +0.03）" % ["开" if enabled else "关", reduction]


func set_quality_level(level: int) -> void:
	if _quality_btn != null:
		_quality_btn.text = "画质：%s" % GraphicsQuality.level_name(level)


func set_assist_label(enabled: bool) -> void:
	if _assist_btn != null:
		_assist_btn.set_pressed_no_signal(enabled)
	_style_assist_btn(enabled)


func set_fullscreen_label(enabled: bool) -> void:
	if _fullscreen_btn == null:
		return
	_fullscreen_btn.set_pressed_no_signal(enabled)
	_fullscreen_btn.text = "全屏：开" if enabled else "全屏：关"


func _sync_settings_buttons() -> void:
	set_quality_level(SaveManager.graphics_quality)
	set_assist_label(SaveManager.assist_mode)
	set_fullscreen_label(SaveManager.fullscreen)


func _build_result_screen() -> void:
	_result_panel = ColorRect.new()
	_result_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_panel.color = Color(0.010, 0.014, 0.030, 0.88)
	_result_panel.visible = false
	add_child(_result_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_panel.add_child(center)

	var card := UIKit.ChamferPanel.new(40, 32, GameData.COLOR_CYBER_CYAN)
	card.custom_minimum_size = Vector2(580, 390)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(_result_title, 36, GameData.COLOR_ABYSS_GREEN, 5)
	vbox.add_child(_result_title)

	_result_body = Label.new()
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_body.custom_minimum_size = Vector2(520, 0)
	_style_label(_result_body, 15, Color(0.88, 0.94, 1.0), 2)
	vbox.add_child(_result_body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	var btn_again := _make_button("再来一局", GameData.COLOR_CYBER_CYAN, Vector2(240, 52), 17)
	_result_again_btn = btn_again
	btn_again.pressed.connect(func() -> void: restart_game_pressed.emit())
	btn_row.add_child(btn_again)

	var btn_title := _make_button("返回主界面", Color(0.58, 0.76, 0.92), Vector2(196, 52), 15)
	btn_title.pressed.connect(func() -> void: title_requested.emit())
	btn_row.add_child(btn_title)

	_result_again_btn.focus_neighbor_left = _result_again_btn.get_path_to(btn_title)
	_result_again_btn.focus_neighbor_right = _result_again_btn.get_path_to(btn_title)
	btn_title.focus_neighbor_left = btn_title.get_path_to(_result_again_btn)
	btn_title.focus_neighbor_right = btn_title.get_path_to(_result_again_btn)
	_result_again_btn.focus_next = _result_again_btn.get_path_to(btn_title)
	_result_again_btn.focus_previous = _result_again_btn.get_path_to(btn_title)
	btn_title.focus_next = btn_title.get_path_to(_result_again_btn)
	btn_title.focus_previous = btn_title.get_path_to(_result_again_btn)


# --- State Switches & Live Updates ---

func _release_focus() -> void:
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()


func show_title() -> void:
	_refresh_title_meta()
	_release_focus()
	hide_tutorial_step()
	_title_panel.visible = true
	_hud_root.visible = false
	_upgrade_panel.visible = false
	_pause_panel.visible = false
	_result_panel.visible = false
	_boss_box.visible = false


func _refresh_title_meta() -> void:
	if _title_meta_label == null:
		return
	var relic_unlocked: int = 0
	for relic_id in RelicCatalog.RELIC_ORDER:
		if SaveManager.is_relic_unlocked(relic_id):
			relic_unlocked += 1
	var protocol_state: String = "协议已解锁" if SaveManager.is_protocols_unlocked() else "协议待首通"
	var daily_entry: Dictionary = SaveManager.get_daily_best(SaveManager.today_key())
	var daily_score: int = int(daily_entry.get("score", 0))
	_title_meta_label.text = "最高 %d · 通关 %d · 今日 %d · 遗物 %d/%d · %s" % [
		SaveManager.best_score,
		SaveManager.runs_cleared,
		daily_score,
		relic_unlocked,
		RelicCatalog.RELIC_ORDER.size(),
		protocol_state,
	]
	if _continue_btn != null:
		_continue_btn.visible = SaveManager.has_run_checkpoint()
		if _continue_btn.visible:
			_continue_btn.text = "继续第 %d 波" % int(SaveManager.run_checkpoint.get("wave", 1))
			_continue_btn.queue_redraw()
	if _first_run_hint != null:
		_first_run_hint.visible = SaveManager.needs_combat_tutorial()
		_training_btn.visible = not _first_run_hint.visible


func show_gameplay() -> void:
	_release_focus()
	show_opening_hint("")
	hide_tutorial_step()
	_title_panel.visible = false
	if _audio_modal != null:
		_audio_modal.visible = false
	_hud_root.visible = true
	_upgrade_panel.visible = false
	_pause_panel.visible = false
	_result_panel.visible = false
	_boss_box.visible = false


func set_pause_visible(v: bool) -> void:
	_pause_panel.visible = v
	if v:
		_sync_audio_sliders()
		_sync_settings_buttons()
		if _pause_resume_btn != null:
			_pause_resume_btn.grab_focus()
	else:
		_release_focus()


func show_upgrade_choices(choices: Array[Dictionary], upgrade_stacks: Dictionary = {}, player_ref: PlayerActor = null) -> void:
	for c in _upgrade_cards_box.get_children():
		_upgrade_cards_box.remove_child(c)
		c.queue_free()
	_upgrade_cards.clear()
	_upgrade_pick_btns.clear()
	_upgrade_locked = true
	_upgrade_focus_idx = 1 if choices.size() >= 2 else 0

	for idx in range(choices.size()):
		var upg: Dictionary = choices[idx]
		var is_cyber: bool = str(upg["faction"]) == "cyber"
		var stacks: int = int(upgrade_stacks.get(str(upg["id"]), 0))
		var card := UpgradeCardView.new()
		card.configure(upg, idx, stacks, is_cyber, _san_preview_for(player_ref, upg, upgrade_stacks))
		_upgrade_cards_box.add_child(card)
		_upgrade_cards.append(card)

		var cap_idx: int = idx
		card.mouse_entered.connect(func() -> void:
			if not _upgrade_locked and _upgrade_focus_idx != cap_idx:
				AudioSfx.play_ui("ui_hover", 0.05, -1.0)
				set_upgrade_focus(cap_idx)
				upgrade_focus_changed.emit(cap_idx)
		)

		var captured_upg: Dictionary = upg
		var pick_btn: Button = card.pick_button
		pick_btn.pressed.connect(func() -> void:
			if _upgrade_locked:
				return
			if _upgrade_focus_idx != cap_idx:
				set_upgrade_focus(cap_idx)
				upgrade_focus_changed.emit(cap_idx)
			else:
				upgrade_chosen.emit(captured_upg)
		)
		_upgrade_pick_btns.append(pick_btn)

	_upgrade_panel.visible = true
	set_upgrade_focus(_upgrade_focus_idx)


## 卡面预测：拿不到玩家（标题预热/菜单）时返回空字典，卡面退化为不上预测。
func _san_preview_for(player_ref: PlayerActor, upg: Dictionary, upgrade_stacks: Dictionary) -> Dictionary:
	if player_ref == null or not is_instance_valid(player_ref):
		return {}
	return player_ref.preview_upgrade_san(upg, upgrade_stacks)


func set_upgrade_lock_progress(progress: float, focus_idx: int) -> void:
	var p: float = clampf(progress, 0.0, 1.0)
	_upgrade_locked = p < 0.999
	if _upgrade_lock_bar != null:
		_upgrade_lock_bar.value = p
		if not _upgrade_locked:
			_upgrade_lock_bar.set_colors(Color(0.06, 0.56, 0.78), GameData.COLOR_CYBER_CYAN)
		else:
			_upgrade_lock_bar.set_colors(Color(0.75, 0.56, 0.12), GameData.COLOR_GOLD)
	if _upgrade_lock_lbl != null:
		if _upgrade_locked:
			_upgrade_lock_lbl.text = "防误触锁定中…"
			_upgrade_lock_lbl.add_theme_color_override("font_color", GameData.COLOR_GOLD)
		else:
			_upgrade_lock_lbl.text = "A / D 切换  ·  回车装载  ·  R 重选本组"
			_upgrade_lock_lbl.add_theme_color_override("font_color", GameData.COLOR_CYBER_CYAN)
	if _upgrade_reroll_btn != null:
		_upgrade_reroll_btn.disabled = _upgrade_locked or not _upgrade_reroll_available
	set_upgrade_focus(focus_idx)


func set_upgrade_reroll_state(free_remaining: int, paid_cost: int, can_afford_paid: bool) -> void:
	var has_free: bool = free_remaining > 0
	_upgrade_reroll_available = has_free or can_afford_paid
	if _upgrade_reroll_btn == null:
		return
	if has_free:
		_upgrade_reroll_btn.text = "重选本组 [R] · 免费剩 %d" % free_remaining
	elif can_afford_paid:
		_upgrade_reroll_btn.text = "重选本组 [R] · ¢%d" % paid_cost
	else:
		_upgrade_reroll_btn.text = "重选本组 [R] · ¢%d（深渊币不足）" % paid_cost
	_upgrade_reroll_btn.disabled = _upgrade_locked or not _upgrade_reroll_available


func set_upgrade_focus(focus_idx: int) -> void:
	_upgrade_focus_idx = focus_idx
	for i in range(_upgrade_cards.size()):
		var card: PanelContainer = _upgrade_cards[i]
		if not is_instance_valid(card):
			continue
		var is_sel: bool = (i == focus_idx)
		var target_scale: Vector2 = Vector2(1.06, 1.06) if is_sel else Vector2(0.94, 0.94)
		var target_mod: Color = Color(1.14, 1.14, 1.18, 1.0) if is_sel else Color(0.68, 0.72, 0.80, 0.88)
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.set_parallel(true)
		tw.tween_property(card, "scale", target_scale, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "modulate", target_mod, 0.13)
		if i < _upgrade_pick_btns.size() and is_instance_valid(_upgrade_pick_btns[i]):
			var btn: Button = _upgrade_pick_btns[i]
			if _upgrade_locked:
				btn.text = "锁定中…" if is_sel else "等待解锁 [%d]" % (i + 1)
			else:
				btn.text = "装载芯片 [回车]" if is_sel else "预览 [%d]" % (i + 1)


func hide_upgrade_choices() -> void:
	_upgrade_panel.visible = false


func show_result(victory: bool, elapsed: float, kills: int, score: int, level: int, san: float, parries: int = 0, executions: int = 0, room_reached: int = 1, total_rooms: int = 7, run_summary: Dictionary = {}) -> void:
	_upgrade_panel.visible = false
	_pause_panel.visible = false
	if shop_modal != null and shop_modal.is_open():
		shop_modal.close()
	_result_panel.visible = true
	if _result_again_btn != null:
		_result_again_btn.grab_focus()
	if victory:
		_result_title.text = "深渊已净化"
		_style_display_label(_result_title, 36, GameData.COLOR_ABYSS_GREEN, 5)
	else:
		_result_title.text = "神经链路崩溃"
		_style_display_label(_result_title, 36, GameData.COLOR_ABYSS_CRIMSON, 5)

	var mins: int = int(elapsed) / 60
	var secs: int = int(elapsed) % 60
	var c_earned: int = int(run_summary.get("credits_earned", 0))
	var c_spent: int = int(run_summary.get("credits_spent", 0))
	var s_mult: float = float(run_summary.get("score_mult", 1.0))
	var heat_lv: int = int(run_summary.get("heat", 0))
	var grade_label: String = str(run_summary.get("grade_label", ""))
	var best_before: int = int(run_summary.get("best_before", 0))
	var record_line: String = ""
	if bool(run_summary.get("new_best", false)):
		record_line = "  ★ 新纪录 +%d" % maxi(score - best_before, 0)
	elif bool(run_summary.get("daily_new_best", false)):
		record_line = "  ★ 今日新纪录"
	var grade_line: String = "评价 %s%s\n" % [grade_label, record_line]
	var mode_note: String = " · 挑战模式不计入最高分" if str(run_summary.get("run_mode", "")) == "boss" else ""
	var progress_line: String = "波次 %d/%d · %02d:%02d · 等级 %d\n" % [room_reached, total_rooms, mins, secs, level]
	var unlock_line: String = ""
	if bool(run_summary.get("first_clear", false)):
		var unlock_names: PackedStringArray = PackedStringArray()
		for relic_id in run_summary.get("new_unlocks", []):
			var cfg: Dictionary = RelicCatalog.get_relic_cfg(str(relic_id))
			unlock_names.append(str(cfg.get("name", relic_id)))
		var reward_text: String = "、".join(unlock_names) if not unlock_names.is_empty() else "古神遗物"
		unlock_line = "\n★ 首通解锁：%s · 古神协议已开放（返回主界面装备）" % reward_text
	var analysis: Dictionary = run_summary.get("combat_analysis", {})
	var analysis_text: String = ""
	if not analysis.is_empty():
		var src_lines: Array[String] = CombatLedger.format_source_lines(
			analysis.get("damage_by_source", {}), float(analysis.get("total_damage", 0.0)), 2
		)
		if not src_lines.is_empty():
			analysis_text += "\n伤害构成：" + "  ·  ".join(src_lines)
		var boss_sec: float = float(analysis.get("boss_total_sec", -1.0))
		if boss_sec >= 0.0:
			var acts: Dictionary = analysis.get("boss_duration_by_act", {})
			analysis_text += "\n首领 %.1f 秒（一幕 %.1f / 二幕 %.1f / 三幕 %.1f）· 处决 %d 次" % [
				boss_sec,
				float(acts.get("1", 0.0)),
				float(acts.get("2", 0.0)),
				float(acts.get("3", 0.0)),
				int(analysis.get("boss_executions", 0)),
			]
		var combo_count: int = int(analysis.get("arena_combo_count", 0))
		var env_kills: int = int(analysis.get("environment_kills", 0))
		if combo_count > 0 or env_kills > 0:
			analysis_text += "\n场地连锁 %d 次 · 环境击杀 %d · 额外赏金 ¢%d" % [
				combo_count, env_kills, int(analysis.get("arena_combo_bonus_credits", 0))
			]
		var archetypes: Array = analysis.get("archetypes", [])
		if not archetypes.is_empty():
			var arch_names := PackedStringArray()
			for arch_line in archetypes:
				arch_names.append(str(arch_line).get_slice("：", 0))
			analysis_text += "\n流派：" + " / ".join(arch_names)
	_result_body.text = (
		grade_line +
		progress_line +
		"击杀 %d · 弹反 %d · 斩杀 %d\n" % [kills, parries, executions] +
		"得分 %d (×%.2f) · 理智 %d%s\n" % [score, s_mult, int(round(san)), mode_note] +
		"本局黑市经济：赚 ¢%d / 花 ¢%d · 最高分 %d · 通关 %d 次%s" % [c_earned, c_spent, SaveManager.best_score, SaveManager.runs_cleared, (" · 热力 %d" % heat_lv) if heat_lv > 0 else ""] +
		analysis_text +
		unlock_line
	)


func update_hp(hp: float, max_hp: float) -> void:
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	var r: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if r < _hp_last_ratio - 0.002:
		_hp_trail_ratio = maxf(_hp_trail_ratio, _hp_last_ratio)
		_hp_trail_delay = 0.24
		_hp_hurt_flash = 1.0
	elif r > _hp_last_ratio:
		_hp_trail_ratio = maxf(_hp_trail_ratio, r)
	_hp_last_ratio = r
	var col: Color = Color(0.24, 1.0, 0.62) if r > 0.60 else (Color(1.0, 0.80, 0.22) if r > 0.35 else GameData.COLOR_ABYSS_CRIMSON)
	_hp_label.text = ("生命垂危  %d / %d" if r <= 0.35 else "生命  %d / %d") % [int(ceil(hp)), int(round(max_hp))]
	_hp_label.add_theme_color_override("font_color", col)
	_hp_bar.set_colors(col.darkened(0.42), col)


func update_san(san: float, max_san: float, state_name: String) -> void:
	_san_bar.max_value = max_san
	_san_bar.value = san
	_san_value = san
	if not is_equal_approx(_san_bar_max, max_san):
		_san_bar_max = max_san
		var safe_max: float = maxf(max_san, 1.0)
		_san_bar.thresholds = [
			{"ratio": clampf(PlayerActor.SAN_ABYSS_ENTER / safe_max, 0.0, 1.0), "color": Color(1.0, 0.24, 0.54, 0.96)},
			{"ratio": clampf(PlayerActor.SAN_CYBER_ENTER / safe_max, 0.0, 1.0), "color": Color(0.14, 0.98, 1.0, 0.96)},
		]
	# 超频状态串里没有路线名：记住最后一次真实路线，避免超频期间把深渊打法染成青色。
	for route_name in ["精密义体", "深渊狂化", "边缘共振"]:
		if state_name.contains(route_name):
			_san_route_name = route_name
			break
	var is_cyber: bool = _san_route_name == "精密义体"
	var is_abyss: bool = _san_route_name == "深渊狂化"
	_san_label.text = "理智 %d · %s" % [int(round(san)), state_name]
	_refresh_resonance_label()
	var col: Color = GameData.COLOR_CYBER_CYAN if is_cyber else (GameData.COLOR_ABYSS_CRIMSON if is_abyss else Color(0.70, 0.82, 0.96))
	_san_label.add_theme_color_override("font_color", col)
	_san_bar.set_colors(col.darkened(0.45), col)
	if _portrait_badge != null:
		var form_key: String = "cyber" if is_cyber else ("abyss" if is_abyss else "liminal")
		var ptex: Texture2D = _portrait_textures.get(form_key, _portrait_textures.get("liminal", null))
		if ptex != null:
			_portrait_badge.portrait_tex = ptex
		_portrait_badge.accent_color = col


func update_xp(xp: int, xp_next: int, level: int) -> void:
	if _lvl_label != null:
		_lvl_label.text = "LV.%d  %d/%d" % [level, xp, xp_next]
	if _portrait_badge != null:
		_portrait_badge.level_text = str(level)
		_portrait_badge.xp_ratio = float(xp) / maxf(float(xp_next), 1.0)


func update_combat_meters(
	ammo: float, max_ammo: float,
	guard_e: float, max_guard: float,
	overdrive: float, overdrive_active: bool,
	wave_charges: int, exec_available: bool, is_cyber_ult: bool
) -> void:
	if _ammo_bar != null:
		_ammo_bar.max_value = max_ammo
		_ammo_bar.value = ammo
	if _ammo_label != null:
		var wave_tag: String = "剑气满!" if wave_charges >= 3 else ("剑气 %d/3" % wave_charges)
		_ammo_label.text = "弹药 [I] %d/%d  %s" % [roundi(ammo), roundi(max_ammo), wave_tag]
		_ammo_label.add_theme_color_override("font_color", GameData.COLOR_GOLD if wave_charges >= 3 else Color(1.0, 0.78, 0.28))

	if _guard_bar != null:
		_guard_bar.max_value = max_guard
		_guard_bar.value = guard_e
	if _guard_label != null:
		_guard_label.text = "护盾 [L] %d/%d" % [roundi(guard_e), roundi(max_guard)]

	if _overdrive_bar != null:
		_overdrive_bar.max_value = 100.0
		_overdrive_bar.value = overdrive
	if _overdrive_label != null:
		if is_cyber_ult:
			_overdrive_bar.set_colors(Color(0.06, 0.48, 0.76), GameData.COLOR_CYBER_CYAN)
		else:
			_overdrive_bar.set_colors(Color(0.46, 0.10, 0.78), GameData.COLOR_CYBER_MAGENTA)
		if overdrive_active:
			_overdrive_label.text = "战术超频中!" if is_cyber_ult else "深渊降临中!"
			_overdrive_label.add_theme_color_override("font_color", GameData.COLOR_CYBER_CYAN if is_cyber_ult else GameData.COLOR_CYBER_MAGENTA)
		elif overdrive >= 100.0:
			_overdrive_label.text = "[O] 战术超频就绪" if is_cyber_ult else "[O] 深渊降临就绪"
			_overdrive_label.add_theme_color_override("font_color", GameData.COLOR_CYBER_CYAN if is_cyber_ult else GameData.COLOR_GOLD)
		else:
			_overdrive_label.text = "超载 [O] %d%%" % int(round(overdrive))
			_overdrive_label.add_theme_color_override("font_color", GameData.COLOR_CYBER_CYAN if is_cyber_ult else GameData.COLOR_ABYSS_PURPLE)

	if _exec_prompt_panel != null:
		_exec_prompt_panel.visible = exec_available


func update_style_rank(rank_id: String, rank_title: String, rank_color: Color, rank_ratio: float, parries: int, executions: int) -> void:
	if _style_grade_label != null:
		_style_grade_label.text = str(STYLE_GRADE_TEXT.get(rank_id, rank_id))
		var sz: int = 24 if rank_id == "ABYSS" else (36 if (rank_id == "S" or rank_id == "SS") else 32)
		_style_display_label(_style_grade_label, sz, rank_color, 5)
	if _style_title_label != null:
		_style_title_label.text = rank_title
		_style_title_label.add_theme_color_override("font_color", rank_color.lightened(0.20))
	if _style_bar != null:
		_style_bar.value = clampf(rank_ratio, 0.03, 1.0)
		_style_bar.set_colors(rank_color.darkened(0.42), rank_color)
	if _style_sub_label != null:
		_style_sub_label.text = "弹反 %d · 斩杀 %d" % [parries, executions]


func update_weapons(weapon_levels: Dictionary) -> void:
	if _weapons_box == null:
		return
	for c in _weapons_box.get_children():
		c.queue_free()
	for wid in ["pulse_rifle", "arc_drone", "rail_laser", "abyss_tentacle"]:
		var lv: int = int(weapon_levels.get(wid, 0))
		if lv <= 0:
			continue
		var wtex := _safe_load_tex(str(WEAPON_ICON_MAP.get(wid, "")))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		_weapons_box.add_child(hb)
		if wtex != null:
			var ir := TextureRect.new()
			ir.texture = wtex
			ir.custom_minimum_size = Vector2(22, 22)
			ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			hb.add_child(ir)
		var lbl := Label.new()
		lbl.text = "%d" % lv
		_style_label(lbl, 11, Color.WHITE, 2)
		hb.add_child(lbl)


func update_aim_mode(is_forward: bool) -> void:
	var accent: Color = GameData.COLOR_CYBER_MAGENTA if is_forward else GameData.COLOR_CYBER_CYAN
	_aim_button.text = "软锁·朝向 [Tab]" if is_forward else "软锁·最近 [Tab]"
	_aim_button.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.88))


func update_mute(is_muted: bool) -> void:
	_mute_button.text = "静音 [M]" if is_muted else "音效 [M]"


func update_primary_weapon(active_id: String, weapon_order: Array[String]) -> void:
	if _weapon_dock_box == null:
		return
	for c in _weapon_dock_box.get_children():
		c.queue_free()
	_weapon_slot_buttons.clear()

	for i in range(weapon_order.size()):
		var wid: String = weapon_order[i]
		var cfg: Dictionary = GameData.PRIMARY_WEAPONS[wid]
		var is_active: bool = (wid == active_id)
		var accent: Color = cfg.get("color", GameData.COLOR_CYBER_CYAN)
		var wtex := _safe_load_tex(str(cfg.get("texture_path", "")))
		var short_nm: String = str(cfg.get("short_name", cfg["name"]))

		var slot := UIKit.WeaponSlotCard.new(str(i + 1), short_nm, wtex, accent, is_active, _ui_font)
		var captured_i: int = i
		slot.pressed.connect(func() -> void: weapon_slot_clicked.emit(captured_i))
		_weapon_dock_box.add_child(slot)
		_weapon_slot_buttons[wid] = slot


func update_wave(wave_title: String, elapsed: float, kills: int, score: int) -> void:
	_kills_cached = kills
	_score_cached = score
	var mins: int = int(elapsed) / 60
	var secs: int = int(elapsed) % 60
	var clean_title: String = wave_title.replace(" // ", " · ")
	_wave_label.text = "%s · 敌人 %d   %02d:%02d" % [clean_title, _hostiles_count, mins, secs]
	_refresh_stats_strip()


func update_credits(credits: int) -> void:
	_credits_cached = credits
	_refresh_stats_strip()


func _refresh_stats_strip() -> void:
	if _stats_label != null:
		_stats_label.text = "¢%d  ·  击杀 %d  ·  得分 %06d" % [_credits_cached, _kills_cached, _score_cached]


func update_chain(chain_count: int, chain_ratio: float) -> void:
	if _chain_box == null:
		return
	if chain_count < 2 or chain_ratio <= 0.0:
		_chain_box.visible = false
		return
	_chain_box.visible = true
	_chain_label.text = "×%d 连斩" % chain_count
	var col: Color = Color(1.0, 0.78, 0.26) if chain_count < 10 else GameData.COLOR_CYBER_MAGENTA
	_style_display_label(_chain_label, 30 if chain_count < 10 else 36, col, 4)
	if _chain_bar != null:
		_chain_bar.value = clampf(chain_ratio, 0.0, 1.0)
		_chain_bar.set_colors(col.darkened(0.45), col)


func update_radar(player_pos: Vector2, player_angle: float, enemy_points: Array, hostiles_count: int) -> void:
	_hostiles_count = hostiles_count
	if _minimap != null:
		_minimap.set_radar_data(player_pos, player_angle, enemy_points)


func update_radar_layout(half_size: Vector2, solid_walls: Array[Rect2], interactable_points: Array) -> void:
	if _minimap != null:
		_minimap.set_room_layout(half_size, solid_walls, interactable_points)


func show_boss_bar(boss_name: String, hp: float, max_hp: float) -> void:
	_boss_box.visible = true
	_boss_name_label.text = boss_name.replace(" // ", " · ")
	_boss_bar.max_value = max_hp
	_boss_bar.value = hp
	_boss_bar.set_colors(Color(0.56, 0.04, 0.24), Color(1.0, 0.16, 0.36))


func update_boss_bar(hp: float, max_hp: float, phase: int) -> void:
	_boss_bar.max_value = max_hp
	_boss_bar.value = hp
	if phase >= 2:
		_boss_name_label.text = "深渊主机 · 二阶段超载"
		_style_display_label(_boss_name_label, 15, GameData.COLOR_ABYSS_PURPLE, 4)
		_boss_bar.set_colors(Color(0.42, 0.05, 0.68), GameData.COLOR_ABYSS_CRIMSON)


func show_banner(text: String, color: Color) -> void:
	var clean: String = text.replace(" // ", " · ")
	_banner_label.text = clean
	_style_display_label(_banner_label, 20, color, 3)
	if _banner_panel != null:
		_banner_panel.set_accent(color)
		_banner_panel.modulate.a = 1.0
		_banner_panel.visible = true
	_banner_timer = 2.6


func show_tutorial_step(step: int, total: int, title: String, prompt: String) -> void:
	if _tutorial_panel == null:
		return
	_tutorial_step_label.text = "战斗训练  %02d / %02d" % [step, total]
	_tutorial_title_label.text = title
	_tutorial_prompt_label.text = prompt
	_tutorial_panel.visible = true


func hide_tutorial_step() -> void:
	if _tutorial_panel != null:
		_tutorial_panel.visible = false


func set_pause_build_summary(summary: Dictionary) -> void:
	if _pause_build_label != null:
		_pause_build_label.text = BuildSummaryFormatter.format_summary(summary)


func update_resonance(stacks: int) -> void:
	_resonance_stacks = stacks
	_refresh_resonance_label()


func _refresh_resonance_label() -> void:
	if _resonance_label == null:
		return
	if _san_route_name == "边缘共振":
		_resonance_label.text = "边缘共振 %d/%d · 三态积蓄" % [_resonance_stacks, PlayerActor.RESONANCE_MAX_STACKS]
		_resonance_label.add_theme_color_override("font_color", Color(0.72, 0.86, 1.0, 0.95))
	else:
		_resonance_label.text = ""


## 首波短窗口即时显示，离开射程或动作完成后才让出提示位。
func show_opening_hint(text: String) -> void:
	_opening_hint_visible = not text.is_empty()
	_coach_timer = 0.0
	_coach_fade = 1.0 if _opening_hint_visible else 0.0
	_coach_label.modulate.a = _coach_fade
	_coach_label.text = text


func show_coach_hint(text: String) -> void:
	if _opening_hint_visible or _coach_label == null or text == "":
		return
	_coach_label.text = text
	_coach_timer = COACH_HOLD


class _TacticalMinimap extends Control:
	var _p_pos: Vector2 = Vector2.ZERO
	var _p_ang: float = 0.0
	var _enemies: Array = []
	var _room_half: Vector2 = GameData.ARENA_HALF_SIZE
	var _walls: Array[Rect2] = []
	var _interactables: Array = []

	func set_radar_data(p_pos: Vector2, p_ang: float, enemies: Array) -> void:
		_p_pos = p_pos
		_p_ang = p_ang
		_enemies = enemies
		queue_redraw()

	func set_room_layout(half_size: Vector2, solid_walls: Array[Rect2], interactables: Array) -> void:
		_room_half = half_size
		_walls = solid_walls.duplicate()
		_interactables = interactables.duplicate()
		queue_redraw()
