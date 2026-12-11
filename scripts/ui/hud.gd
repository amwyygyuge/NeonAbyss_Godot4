class_name GameHUD
extends CanvasLayer

## Full commercial-grade Cyberpunk-Eldritch UI suite:
## Key-art Title Screen with bespoke metallic NEON ABYSS logo, 9-slice armored metal panels,
## sculpted bevel tactical buttons, bespoke Cyber/Eldritch textured upgrade cards,
## armored HUD with hero portrait badge, weapon icon slots, and metallic gradient bars.

signal start_game_pressed()
signal restart_game_pressed()
signal boss_challenge_pressed()
signal daily_challenge_pressed()
signal continue_run_pressed()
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
signal upgrade_focus_changed(idx: int)
signal weapon_slot_clicked(slot_idx: int)

var _hud_root: Control = null
var _title_panel: Control = null
var _audio_modal: Control = null
var _audio_slider_bindings: Array[Dictionary] = []
var _upgrade_panel: Control = null
var _pause_panel: Control = null
var _result_panel: Control = null
var _title_logo_lbl: Label = null
var _logo_phase: float = 0.0

var _hp_bar: ProgressBar = null
var _hp_fill_grad: Gradient = null
var _hp_label: Label = null
var _hp_trail_rect: ColorRect = null
var _hp_trail_ratio: float = 1.0
var _hp_trail_delay: float = 0.0
var _hp_last_ratio: float = 1.0
var _hp_hurt_flash: float = 0.0
var _san_bar: ProgressBar = null
var _san_label: Label = null
var _san_fill_grad: Gradient = null
var _xp_bar: ProgressBar = null
var _lvl_label: Label = null
var _wave_label: Label = null
var _stats_label: Label = null
var _weapons_box: HBoxContainer = null
var _weapon_dock_box: HBoxContainer = null
var _weapon_slot_buttons: Dictionary = {}
var _aim_button: Button = null
var _mute_button: Button = null
var _boss_box: PanelContainer = null
var _boss_name_label: Label = null
var _boss_bar: ProgressBar = null
var _banner_panel: PanelContainer = null
var _banner_label: Label = null
var _banner_timer: float = 0.0
## 情境教学提示：一次触发，淡入后自动淡出，不接输入。
const COACH_HOLD := 2.6
const COACH_FADE_IN := 6.0
const COACH_FADE_OUT := 2.2
var _coach_label: Label = null
var _coach_timer: float = 0.0
var _coach_fade: float = 0.0
var _minimap: _TacticalMinimap = null
var _chain_box: VBoxContainer = null
var _chain_label: Label = null
var _chain_bar: ColorRect = null
var _style_panel: PanelContainer = null
var _style_grade_label: Label = null
var _style_title_label: Label = null
var _style_bar: ColorRect = null
var _style_sub_label: Label = null
var _ammo_bar: ProgressBar = null
var _ammo_label: Label = null
var _guard_bar: ProgressBar = null
var _guard_label: Label = null
var _overdrive_bar: ProgressBar = null
var _overdrive_label: Label = null
var _exec_prompt_panel: PanelContainer = null
var _exec_prompt_label: Label = null
var _exec_pulse_t: float = 0.0
var _hostiles_count: int = 0

var _upgrade_cards_box: HBoxContainer = null
var _upgrade_cards: Array[PanelContainer] = []
var _upgrade_pick_btns: Array[Button] = []
var _upgrade_card_accents: Array[Color] = []
var _upgrade_lock_lbl: Label = null
var _upgrade_lock_bar: ColorRect = null
var _upgrade_focus_idx: int = 1
var _upgrade_locked: bool = false
var _result_title: Label = null
var _result_body: Label = null
var _title_meta_label: Label = null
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

# Cached UI Kit Textures & Crisp CJK Bold System Font
var _tex_panel: Texture2D = null
var _tex_btn_cyan: Texture2D = null
var _tex_btn_magenta: Texture2D = null
var _tex_card_cyber: Texture2D = null
var _tex_card_eldritch: Texture2D = null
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
	_tex_panel = _safe_load_tex("res://assets/ui/ui_panel_frame.png")
	_tex_btn_cyan = _safe_load_tex("res://assets/ui/ui_btn_cyan.png")
	_tex_btn_magenta = _safe_load_tex("res://assets/ui/ui_btn_magenta.png")
	_tex_card_cyber = _safe_load_tex("res://assets/ui/ui_card_cyber.png")
	_tex_card_eldritch = _safe_load_tex("res://assets/ui/ui_card_eldritch.png")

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
	if _coach_label != null:
		_coach_timer = maxf(0.0, _coach_timer - delta)
		_coach_fade = minf(1.0, _coach_fade + delta * COACH_FADE_IN) if _coach_timer > 0.0 else maxf(0.0, _coach_fade - delta * COACH_FADE_OUT)
		_coach_label.modulate.a = _coach_fade
	if _title_logo_lbl != null and _title_panel.visible:
		_logo_phase += delta * 2.1
		var glow: float = 1.0 + 0.06 * sin(_logo_phase)
		_title_logo_lbl.modulate = Color(glow, glow, glow, 1.0)
	if _exec_prompt_panel != null and _exec_prompt_panel.visible:
		_exec_pulse_t += delta * 14.0
		var p: float = 0.88 + 0.24 * sin(_exec_pulse_t)
		_exec_prompt_panel.modulate = Color(p, p, p, 1.0)
	if _hp_trail_rect != null and _hp_bar != null:
		if _hp_hurt_flash > 0.0:
			_hp_hurt_flash = maxf(0.0, _hp_hurt_flash - delta * 3.8)
			_hp_bar.modulate = Color(1.0 + _hp_hurt_flash * 0.9, 1.0 - _hp_hurt_flash * 0.35, 1.0 - _hp_hurt_flash * 0.35, 1.0)
		else:
			_hp_bar.modulate = Color.WHITE
		if _hp_trail_ratio > _hp_last_ratio:
			if _hp_trail_delay > 0.0:
				_hp_trail_delay -= delta
			else:
				_hp_trail_ratio = maxf(_hp_last_ratio, _hp_trail_ratio - delta * 0.85)
			var w: float = _hp_bar.size.x
			var h: float = _hp_bar.size.y
			_hp_trail_rect.visible = true
			_hp_trail_rect.position = Vector2(w * _hp_last_ratio, 0.0)
			_hp_trail_rect.size = Vector2(maxf(0.0, w * (_hp_trail_ratio - _hp_last_ratio)), h)
			_hp_trail_rect.color = Color(1.0, 0.94, 0.94, 0.92) if _hp_hurt_flash > 0.25 else Color(1.0, 0.30, 0.36, 0.85)
		else:
			_hp_trail_rect.visible = false

# --- High-Craft Textured StyleBox Factories ---

func _style_display_label(lbl: Label, size: int, color: Color, outline_px: int = 3) -> void:
	if _display_font != null:
		lbl.add_theme_font_override("font", _display_font)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.035, 0.96))
	lbl.add_theme_constant_override("outline_size", outline_px)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 3)

func _style_label(lbl: Label, size: int, color: Color, outline_px: int = 3) -> void:
	if _ui_font != null:
		lbl.add_theme_font_override("font", _ui_font)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.035, 0.96))
	lbl.add_theme_constant_override("outline_size", outline_px)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)

func _make_tactical_glass_btn(text: String, accent: Color, min_sz: Vector2, font_sz: int = 11) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_NONE
	if _ui_font != null:
		btn.add_theme_font_override("font", _ui_font)
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.35))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.025, 0.055, 0.085, 0.72)
	sb_n.border_color = Color(accent.r, accent.g, accent.b, 0.52)
	sb_n.set_border_width_all(1)
	sb_n.set_corner_radius_all(3)
	sb_n.content_margin_left = 6
	sb_n.content_margin_right = 6
	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.05, 0.12, 0.18, 0.86)
	sb_h.border_color = accent
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	return btn

func _make_metal_panel_style(pad_h: float = 28.0, pad_v: float = 22.0, tint: Color = Color.WHITE) -> StyleBox:
	if _tex_panel != null:
		var st := StyleBoxTexture.new()
		st.texture = _tex_panel
		st.texture_margin_left = 44.0
		st.texture_margin_right = 44.0
		st.texture_margin_top = 28.0
		st.texture_margin_bottom = 28.0
		st.content_margin_left = pad_h
		st.content_margin_right = pad_h
		st.content_margin_top = pad_v
		st.content_margin_bottom = pad_v
		st.modulate_color = tint
		return st
	var fb := StyleBoxFlat.new()
	fb.bg_color = Color(0.04, 0.06, 0.11, 0.92)
	fb.border_color = GameData.COLOR_CYBER_CYAN
	fb.set_border_width_all(2)
	fb.set_corner_radius_all(8)
	fb.content_margin_left = pad_h
	fb.content_margin_right = pad_h
	fb.content_margin_top = pad_v
	fb.content_margin_bottom = pad_v
	return fb

func _make_card_style(is_cyber: bool, tint: Color = Color.WHITE) -> StyleBox:
	var tex: Texture2D = _tex_card_cyber if is_cyber else _tex_card_eldritch
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 48.0
		st.texture_margin_right = 48.0
		st.texture_margin_top = 56.0
		st.texture_margin_bottom = 56.0
		st.content_margin_left = 34.0
		st.content_margin_right = 34.0
		st.content_margin_top = 52.0
		st.content_margin_bottom = 36.0
		st.modulate_color = tint
		return st
	return _make_metal_panel_style(26.0, 24.0, tint)

func _make_button_style(use_magenta: bool, tint: Color, pad_h: float = 24.0, pad_v: float = 10.0) -> StyleBox:
	var tex: Texture2D = _tex_btn_magenta if use_magenta else _tex_btn_cyan
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 44.0
		st.texture_margin_right = 44.0
		st.texture_margin_top = 18.0
		st.texture_margin_bottom = 18.0
		st.content_margin_left = pad_h
		st.content_margin_right = pad_h
		st.content_margin_top = pad_v
		st.content_margin_bottom = pad_v
		st.modulate_color = tint
		return st
	var fb := StyleBoxFlat.new()
	fb.bg_color = Color(0.08, 0.11, 0.19, 0.95) * tint
	fb.border_color = GameData.COLOR_CYBER_MAGENTA if use_magenta else GameData.COLOR_CYBER_CYAN
	fb.set_border_width_all(2)
	fb.set_corner_radius_all(6)
	return fb

func _make_focus_style(accent: Color) -> StyleBoxFlat:
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(accent.r, accent.g, accent.b, 0.16)
	fsb.border_color = accent
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(6)
	return fsb

func _make_button(text: String, accent: Color, min_size: Vector2 = Vector2(220, 48), font_size: int = 16) -> Button:
	var use_magenta: bool = (accent.r > 0.55 and accent.g < 0.45)
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _ui_font != null:
		btn.add_theme_font_override("font", _ui_font)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.82, 0.96, 1.0))
	btn.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.04, 0.95))
	btn.add_theme_constant_override("outline_size", 3)
	btn.add_theme_stylebox_override("normal", _make_button_style(use_magenta, Color(0.96, 0.98, 1.0, 0.98)))
	btn.add_theme_stylebox_override("hover", _make_button_style(use_magenta, Color(1.20, 1.22, 1.26, 1.0)))
	btn.add_theme_stylebox_override("pressed", _make_button_style(use_magenta, Color(0.76, 0.80, 0.88, 1.0)))
	btn.add_theme_stylebox_override("focus", _make_focus_style(accent))
	btn.mouse_entered.connect(func() -> void: AudioSfx.play_ui("ui_hover", 0.04))
	return btn

func _make_gradient_bar(c_left: Color, c_right: Color, height: float = 15.0, width: float = 230.0) -> Dictionary:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(width, height)

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.04, 0.08, 0.96)
	bg.border_color = Color(0.28, 0.36, 0.50, 0.92)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(4)
	bg.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	bg.shadow_size = 2

	var grad := Gradient.new()
	grad.colors = PackedColorArray([c_left, c_right, c_right.lightened(0.28)])
	grad.offsets = PackedFloat32Array([0.0, 0.78, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 256
	gtex.height = 16
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)

	var fill := StyleBoxTexture.new()
	fill.texture = gtex
	fill.content_margin_left = 2
	fill.content_margin_right = 2
	fill.content_margin_top = 2
	fill.content_margin_bottom = 2

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return {"bar": bar, "grad": grad}

# --- Main UI Assembly ---

func _build_ui() -> void:
	# 1. In-game HUD root
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.visible = false
	add_child(_hud_root)

	# Top-Left: Hero Portrait, Level/XP, Sidearm Weapons Dock [1-3] & Build Icons
	var tl_panel := PanelContainer.new()
	tl_panel.position = Vector2(14, 12)
	var tl_sb := StyleBoxFlat.new()
	tl_sb.bg_color = Color(0.025, 0.045, 0.075, 0.68)
	tl_sb.border_color = Color(0.0, 0.86, 0.96, 0.48)
	tl_sb.border_width_left = 3
	tl_sb.border_width_top = 1
	tl_sb.border_width_right = 1
	tl_sb.border_width_bottom = 1
	tl_sb.set_corner_radius_all(4)
	tl_sb.content_margin_left = 8
	tl_sb.content_margin_right = 10
	tl_sb.content_margin_top = 6
	tl_sb.content_margin_bottom = 6
	tl_panel.add_theme_stylebox_override("panel", tl_sb)
	_hud_root.add_child(tl_panel)

	var tl_main := VBoxContainer.new()
	tl_main.add_theme_constant_override("separation", 6)
	tl_panel.add_child(tl_main)

	var tl_top_row := HBoxContainer.new()
	tl_top_row.add_theme_constant_override("separation", 8)
	tl_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_main.add_child(tl_top_row)

	var hero_tex := _safe_load_tex("res://assets/sprites/player.png")
	if hero_tex != null:
		var portrait_frame := PanelContainer.new()
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color(0.025, 0.045, 0.09, 0.90)
		psb.border_color = GameData.COLOR_CYBER_CYAN
		psb.set_border_width_all(1)
		psb.set_corner_radius_all(4)
		psb.content_margin_left = 2
		psb.content_margin_right = 2
		psb.content_margin_top = 2
		psb.content_margin_bottom = 2
		portrait_frame.add_theme_stylebox_override("panel", psb)
		portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tl_top_row.add_child(portrait_frame)

		var p_rect := TextureRect.new()
		p_rect.texture = hero_tex
		p_rect.custom_minimum_size = Vector2(36, 36)
		p_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait_frame.add_child(p_rect)

	var lvl_col := VBoxContainer.new()
	lvl_col.alignment = BoxContainer.ALIGNMENT_CENTER
	lvl_col.add_theme_constant_override("separation", 3)
	tl_top_row.add_child(lvl_col)

	_lvl_label = Label.new()
	_lvl_label.text = "等级 1   经验 0 / 75"
	_style_label(_lvl_label, 11, GameData.COLOR_CYBER_CYAN, 2)
	lvl_col.add_child(_lvl_label)

	var xp_pack := _make_gradient_bar(Color(0.0, 0.52, 0.85), GameData.COLOR_CYBER_CYAN, 6.0, 218.0)
	_xp_bar = xp_pack["bar"]
	lvl_col.add_child(_xp_bar)

	# Sidearm Weapons Dock [1-3 / Q·E] neatly positioned in Top-Left
	_weapon_dock_box = HBoxContainer.new()
	_weapon_dock_box.add_theme_constant_override("separation", 5)
	tl_main.add_child(_weapon_dock_box)

	# Compact support build icons
	_weapons_box = HBoxContainer.new()
	_weapons_box.add_theme_constant_override("separation", 5)
	tl_main.add_child(_weapons_box)
	_weapons_box.visible = false
	update_weapons({"pulse_rifle": 1})

	# Top-Center: Razor-Slim Reference-Style Lockdown Strip (keeps north blast door & walls unobstructed!)
	var tc_wrap := VBoxContainer.new()
	tc_wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tc_wrap.offset_left = -245
	tc_wrap.offset_right = 245
	tc_wrap.offset_top = 12
	tc_wrap.offset_bottom = 140
	tc_wrap.add_theme_constant_override("separation", 6)
	tc_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tc_wrap)

	var wave_panel := PanelContainer.new()
	var wave_sb := StyleBoxFlat.new()
	wave_sb.bg_color = Color(0.03, 0.055, 0.08, 0.80)
	wave_sb.border_color = Color(0.88, 0.72, 0.24, 0.72)
	wave_sb.border_width_top = 1
	wave_sb.border_width_bottom = 2
	wave_sb.border_width_left = 2
	wave_sb.border_width_right = 2
	wave_sb.set_corner_radius_all(3)
	wave_sb.content_margin_left = 14
	wave_sb.content_margin_right = 14
	wave_sb.content_margin_top = 5
	wave_sb.content_margin_bottom = 5
	wave_panel.add_theme_stylebox_override("panel", wave_sb)
	wave_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc_wrap.add_child(wave_panel)

	var wave_vb := VBoxContainer.new()
	wave_vb.add_theme_constant_override("separation", 1)
	wave_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave_panel.add_child(wave_vb)

	_wave_label = Label.new()
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.text = "封锁中 · 第 01 区 · 敌人 0"
	_style_label(_wave_label, 14, Color(1.0, 0.90, 0.56), 2)
	wave_vb.add_child(_wave_label)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.text = "击杀: 0   得分: 000000"
	_style_label(_stats_label, 10, Color(0.68, 0.86, 0.96, 0.88), 2)
	wave_vb.add_child(_stats_label)

	# Sleek Translucent Boss Health Strip (matches unified tactical glass HUD!)
	_boss_box = PanelContainer.new()
	_boss_box.visible = false
	var boss_sb := StyleBoxFlat.new()
	boss_sb.bg_color = Color(0.08, 0.015, 0.045, 0.82)
	boss_sb.border_color = Color(1.0, 0.18, 0.42, 0.85)
	boss_sb.border_width_left = 3
	boss_sb.border_width_right = 3
	boss_sb.border_width_top = 1
	boss_sb.border_width_bottom = 2
	boss_sb.set_corner_radius_all(3)
	boss_sb.content_margin_left = 14
	boss_sb.content_margin_right = 14
	boss_sb.content_margin_top = 6
	boss_sb.content_margin_bottom = 6
	_boss_box.add_theme_stylebox_override("panel", boss_sb)
	tc_wrap.add_child(_boss_box)

	var boss_vb := VBoxContainer.new()
	boss_vb.add_theme_constant_override("separation", 4)
	_boss_box.add_child(boss_vb)

	_boss_name_label = Label.new()
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_boss_name_label, 14, GameData.COLOR_ABYSS_CRIMSON, 3)
	boss_vb.add_child(_boss_name_label)

	var boss_pack := _make_gradient_bar(Color(0.55, 0.04, 0.25), Color(1.0, 0.16, 0.36), 14.0, 380.0)
	_boss_bar = boss_pack["bar"]
	boss_vb.add_child(_boss_bar)

	# Top-Right: Ultra-Clean Compact Toggles + Frameless Minimalist Style Badge (no bulky minimap or heavy box!)
	var tr_box := VBoxContainer.new()
	tr_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_box.offset_left = -212
	tr_box.offset_right = -14
	tr_box.offset_top = 12
	tr_box.offset_bottom = 148
	tr_box.add_theme_constant_override("separation", 6)
	tr_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tr_box)

	var toggle_row := HBoxContainer.new()
	toggle_row.alignment = BoxContainer.ALIGNMENT_END
	toggle_row.add_theme_constant_override("separation", 5)
	tr_box.add_child(toggle_row)

	_aim_button = _make_tactical_glass_btn("软锁·最近 [Tab]", GameData.COLOR_CYBER_CYAN, Vector2(104, 24), 10)
	_aim_button.pressed.connect(func() -> void: toggle_aim_pressed.emit())
	toggle_row.add_child(_aim_button)

	_mute_button = _make_tactical_glass_btn("音效 [M]", Color(0.42, 0.76, 0.96), Vector2(76, 24), 10)
	_mute_button.pressed.connect(func() -> void: toggle_mute_pressed.emit())
	toggle_row.add_child(_mute_button)

	# Compact Frameless Style Strip tucked right under Top-Right toggles (frees entire right viewport!)
	_style_panel = PanelContainer.new()
	var st_sb := StyleBoxFlat.new()
	st_sb.bg_color = Color(0.02, 0.035, 0.065, 0.42)
	st_sb.border_color = Color(0.75, 0.32, 1.0, 0.45)
	st_sb.border_width_right = 3
	st_sb.border_width_top = 0
	st_sb.border_width_left = 0
	st_sb.border_width_bottom = 0
	st_sb.set_corner_radius_all(3)
	st_sb.content_margin_left = 8
	st_sb.content_margin_right = 10
	st_sb.content_margin_top = 4
	st_sb.content_margin_bottom = 5
	_style_panel.add_theme_stylebox_override("panel", st_sb)
	_style_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	tr_box.add_child(_style_panel)

	var st_vb := VBoxContainer.new()
	st_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	st_vb.add_theme_constant_override("separation", 2)
	st_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel.add_child(st_vb)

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
	_style_display_label(_style_title_label, 11, Color(0.78, 0.88, 0.96), 2)
	st_meta.add_child(_style_title_label)

	_style_sub_label = Label.new()
	_style_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_sub_label.text = "弹反 0 · 斩杀 0"
	_style_label(_style_sub_label, 10, Color(1.0, 0.82, 0.34), 2)
	st_meta.add_child(_style_sub_label)

	_style_grade_label = Label.new()
	_style_grade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_grade_label.text = "D"
	_style_display_label(_style_grade_label, 30, Color(0.55, 0.65, 0.78), 3)
	st_top.add_child(_style_grade_label)

	var st_bar_bg := ColorRect.new()
	st_bar_bg.custom_minimum_size = Vector2(132, 3)
	st_bar_bg.color = Color(0.14, 0.16, 0.24, 0.70)
	st_vb.add_child(st_bar_bg)

	_style_bar = ColorRect.new()
	_style_bar.size = Vector2(4, 3)
	_style_bar.color = Color(0.55, 0.65, 0.78, 0.95)
	st_bar_bg.add_child(_style_bar)

	# Mid-Left: Minimalist Diorama Chain Counter (×N CHAIN + glowing decay line)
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
	_style_label(_chain_label, 30, Color(1.0, 0.76, 0.24), 3)
	_chain_box.add_child(_chain_label)

	var chain_bg := ColorRect.new()
	chain_bg.custom_minimum_size = Vector2(146, 3)
	chain_bg.color = Color(0.18, 0.14, 0.08, 0.65)
	_chain_box.add_child(chain_bg)

	_chain_bar = ColorRect.new()
	_chain_bar.size = Vector2(146, 3)
	_chain_bar.color = Color(1.0, 0.78, 0.26, 0.96)
	chain_bg.add_child(_chain_bar)

	# Center Alert Banner (Sleek Translucent Tactical Glass Strip — unobstructed diorama read!)
	_banner_panel = PanelContainer.new()
	_banner_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_panel.offset_left = -260
	_banner_panel.offset_right = 260
	_banner_panel.offset_top = 150
	_banner_panel.offset_bottom = 194
	var ban_sb := StyleBoxFlat.new()
	ban_sb.bg_color = Color(0.02, 0.045, 0.075, 0.78)
	ban_sb.border_color = Color(0.0, 0.88, 1.0, 0.72)
	ban_sb.border_width_left = 3
	ban_sb.border_width_right = 3
	ban_sb.border_width_top = 1
	ban_sb.border_width_bottom = 1
	ban_sb.set_corner_radius_all(3)
	ban_sb.content_margin_left = 18
	ban_sb.content_margin_right = 18
	ban_sb.content_margin_top = 6
	ban_sb.content_margin_bottom = 6
	_banner_panel.add_theme_stylebox_override("panel", ban_sb)
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.visible = false
	_hud_root.add_child(_banner_panel)

	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_display_label(_banner_label, 20, GameData.COLOR_CYBER_CYAN, 3)
	_banner_panel.add_child(_banner_label)

	# Bottom-Center: [U] Flash-Execute Alert + Hero Vitals Dashboard anchored cleanly at very bottom!
	var dock_wrap := VBoxContainer.new()
	dock_wrap.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dock_wrap.offset_left = -380
	dock_wrap.offset_right = 380
	dock_wrap.offset_top = -152
	dock_wrap.offset_bottom = -6
	dock_wrap.alignment = BoxContainer.ALIGNMENT_END
	dock_wrap.add_theme_constant_override("separation", 4)
	dock_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(dock_wrap)

	_coach_label = Label.new()
	_coach_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_coach_label.offset_left = -420
	_coach_label.offset_right = 420
	_coach_label.offset_top = -196
	_coach_label.offset_bottom = -160
	_coach_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coach_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_coach_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_display_label(_coach_label, 17, GameData.COLOR_GOLD, 3)
	_coach_label.modulate.a = 0.0
	_hud_root.add_child(_coach_label)

	_exec_prompt_panel = PanelContainer.new()
	_exec_prompt_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var ex_sb := StyleBoxFlat.new()
	ex_sb.bg_color = Color(0.32, 0.02, 0.10, 0.92)
	ex_sb.border_color = GameData.COLOR_GOLD
	ex_sb.set_border_width_all(2)
	ex_sb.set_corner_radius_all(6)
	ex_sb.content_margin_left = 18
	ex_sb.content_margin_right = 18
	ex_sb.content_margin_top = 4
	ex_sb.content_margin_bottom = 4
	_exec_prompt_panel.add_theme_stylebox_override("panel", ex_sb)
	_exec_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exec_prompt_panel.visible = false
	dock_wrap.add_child(_exec_prompt_panel)

	_exec_prompt_label = Label.new()
	_exec_prompt_label.text = "◆ [U] 瞬闪处决（≤20%血斩杀 · 高血重创晕眩）"
	_style_label(_exec_prompt_label, 14, GameData.COLOR_GOLD, 3)
	_exec_prompt_panel.add_child(_exec_prompt_label)

	# Golden-Sightline Bottom-Center Hero Vitals Dashboard (9-Slice Armored Cyber Metal Frame)
	var vitals_panel := PanelContainer.new()
	vitals_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v_style: StyleBox = _make_metal_panel_style(24.0, 14.0, Color(0.88, 0.96, 1.0, 0.88))
	if v_style is StyleBoxTexture:
		var vt := v_style as StyleBoxTexture
		vt.texture_margin_left = 34.0
		vt.texture_margin_right = 34.0
		vt.texture_margin_top = 20.0
		vt.texture_margin_bottom = 20.0
	vitals_panel.add_theme_stylebox_override("panel", v_style)
	vitals_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_wrap.add_child(vitals_panel)

	var vitals_vb := VBoxContainer.new()
	vitals_vb.add_theme_constant_override("separation", 5)
	vitals_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_panel.add_child(vitals_vb)

	# Row 1: Bold HP Bar (310px) + Compact SAN Gauge (165px)
	var row_hp_san := HBoxContainer.new()
	row_hp_san.add_theme_constant_override("separation", 14)
	row_hp_san.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_vb.add_child(row_hp_san)

	var hp_col := VBoxContainer.new()
	hp_col.add_theme_constant_override("separation", 2)
	hp_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_hp_san.add_child(hp_col)
	_hp_label = Label.new()
	_hp_label.text = "生命  100 / 100"
	_style_label(_hp_label, 12, Color(0.32, 1.0, 0.62), 2)
	hp_col.add_child(_hp_label)
	var hp_pack := _make_gradient_bar(Color(0.06, 0.65, 0.34), Color(0.24, 1.0, 0.62), 12.0, 306.0)
	_hp_bar = hp_pack["bar"]
	_hp_fill_grad = hp_pack["grad"]
	_hp_trail_rect = ColorRect.new()
	_hp_trail_rect.color = Color(1.0, 0.92, 0.92, 0.90)
	_hp_trail_rect.visible = false
	_hp_trail_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar.add_child(_hp_trail_rect)
	hp_col.add_child(_hp_bar)

	var san_col := VBoxContainer.new()
	san_col.add_theme_constant_override("separation", 2)
	san_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_hp_san.add_child(san_col)
	_san_label = Label.new()
	_san_label.text = "理智 60 · 边缘共振"
	_style_label(_san_label, 11, Color(0.76, 0.88, 0.98), 2)
	san_col.add_child(_san_label)
	var san_pack := _make_gradient_bar(Color(0.28, 0.14, 0.68), GameData.COLOR_ABYSS_PURPLE, 12.0, 174.0)
	_san_bar = san_pack["bar"]
	_san_fill_grad = san_pack["grad"]
	san_col.add_child(_san_bar)

	# Dual-Route Threshold Ticks on SAN Bar: 35 (Abyss Frenzy Purple) & 70 (Cyber Sync Cyan)
	var tick_frenzy := ColorRect.new()
	tick_frenzy.color = Color(1.0, 0.25, 0.55, 0.92)
	tick_frenzy.position = Vector2(174.0 * 0.35 - 1.0, -1.0)
	tick_frenzy.size = Vector2(2.0, 14.0)
	tick_frenzy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_san_bar.add_child(tick_frenzy)

	var tick_cyber := ColorRect.new()
	tick_cyber.color = Color(0.10, 0.98, 1.0, 0.95)
	tick_cyber.position = Vector2(174.0 * 0.70 - 1.0, -1.0)
	tick_cyber.size = Vector2(2.0, 14.0)
	tick_cyber.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_san_bar.add_child(tick_cyber)

	# Row 2: Side-by-side Combat Meters (AMMO [I] | GUARD [L] | OVERDRIVE [O])
	var row_meters := HBoxContainer.new()
	row_meters.add_theme_constant_override("separation", 12)
	row_meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_vb.add_child(row_meters)

	var ammo_col := VBoxContainer.new()
	ammo_col.add_theme_constant_override("separation", 2)
	ammo_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_meters.add_child(ammo_col)
	_ammo_label = Label.new()
	_ammo_label.text = "弹药 [I] 100  ◆0/3"
	_style_label(_ammo_label, 10, Color(1.0, 0.76, 0.26), 2)
	ammo_col.add_child(_ammo_label)
	var ammo_pack := _make_gradient_bar(Color(0.75, 0.32, 0.08), Color(1.0, 0.78, 0.22), 7.0, 158.0)
	_ammo_bar = ammo_pack["bar"]
	ammo_col.add_child(_ammo_bar)

	var guard_col := VBoxContainer.new()
	guard_col.add_theme_constant_override("separation", 2)
	guard_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_meters.add_child(guard_col)
	_guard_label = Label.new()
	_guard_label.text = "护盾 [L] 100%"
	_style_label(_guard_label, 10, GameData.COLOR_CYBER_CYAN, 2)
	guard_col.add_child(_guard_label)
	var guard_pack := _make_gradient_bar(Color(0.06, 0.45, 0.75), GameData.COLOR_CYBER_CYAN, 7.0, 154.0)
	_guard_bar = guard_pack["bar"]
	guard_col.add_child(_guard_bar)

	var od_col := VBoxContainer.new()
	od_col.add_theme_constant_override("separation", 2)
	od_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_meters.add_child(od_col)
	_overdrive_label = Label.new()
	_overdrive_label.text = "超载 [O] 0%"
	_style_label(_overdrive_label, 10, GameData.COLOR_ABYSS_PURPLE, 2)
	od_col.add_child(_overdrive_label)
	var od_pack := _make_gradient_bar(Color(0.45, 0.10, 0.78), GameData.COLOR_CYBER_MAGENTA, 7.0, 158.0)
	_overdrive_bar = od_pack["bar"]
	od_col.add_child(_overdrive_bar)

	var dock_hint := Label.new()
	dock_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dock_hint.text = "[WASD]移动 [J]三段斩 [K]闪避 [L]弹反 [U]斩杀 [I]副手([1-3/Q·E]切枪) [O]超载"
	_style_label(dock_hint, 10, Color(0.76, 0.90, 0.98, 0.88), 2)
	dock_wrap.add_child(dock_hint)

	update_primary_weapon(GameData.SIDEARM_ORDER[0], GameData.SIDEARM_ORDER)

	# 2. Title Screen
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

	# Live 3D Rainy Helipad Vista shines directly through the right side!
	# Smooth dark cinematic scrim on left so Logo + Tactical Panel pop with razor contrast
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.008, 0.014, 0.032, 0.88), Color(0.010, 0.016, 0.036, 0.56), Color(0.010, 0.016, 0.036, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.44, 0.72])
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

	# Subtle top/bottom letterbox atmospheric gradient framing the live 3D helipad vista
	var v_grad := Gradient.new()
	v_grad.colors = PackedColorArray([Color(0.006, 0.010, 0.024, 0.46), Color(0.006, 0.010, 0.024, 0.0), Color(0.006, 0.010, 0.024, 0.0), Color(0.006, 0.010, 0.024, 0.52)])
	v_grad.offsets = PackedFloat32Array([0.0, 0.16, 0.84, 1.0])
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

	# Top-right live surveillance feed badge anchoring the 3D rainy rooftop scene
	var feed_badge := PanelContainer.new()
	feed_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	feed_badge.offset_left = -318
	feed_badge.offset_right = -24
	feed_badge.offset_top = 20
	feed_badge.offset_bottom = 54
	var fb_sb := StyleBoxFlat.new()
	fb_sb.bg_color = Color(0.015, 0.030, 0.056, 0.62)
	fb_sb.border_color = Color(0.0, 0.88, 1.0, 0.55)
	fb_sb.border_width_left = 3
	fb_sb.border_width_top = 1
	fb_sb.border_width_right = 1
	fb_sb.border_width_bottom = 1
	fb_sb.set_corner_radius_all(3)
	fb_sb.content_margin_left = 12
	fb_sb.content_margin_right = 12
	fb_sb.content_margin_top = 4
	fb_sb.content_margin_bottom = 4
	feed_badge.add_theme_stylebox_override("panel", fb_sb)
	feed_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_panel.add_child(feed_badge)

	var feed_lbl := Label.new()
	feed_lbl.text = "● 实时监控 · SECTOR-09 零九收容井 · 暴雨警戒"
	feed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_label(feed_lbl, 11, Color(0.55, 0.94, 1.0, 0.92), 2)
	feed_badge.add_child(feed_lbl)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	_title_panel.add_child(margin)

	var left_col := VBoxContainer.new()
	left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_col.add_theme_constant_override("separation", 14)
	margin.add_child(left_col)

	# Text-drawn Chinese logo emblem (display face + neon glow) replaces the English key art
	_title_logo_lbl = Label.new()
	_title_logo_lbl.text = "霓 虹 深 渊"
	_title_logo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_display_label(_title_logo_lbl, 82, GameData.COLOR_CYBER_CYAN, 8)
	left_col.add_child(_title_logo_lbl)

	var cn_sub := Label.new()
	cn_sub.text = "黑暗赛博 × 克苏鲁 · 2.5D 弹幕肉鸽"
	cn_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_label(cn_sub, 14, GameData.COLOR_ABYSS_GREEN, 3)
	left_col.add_child(cn_sub)

	_title_meta_label = Label.new()
	_title_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_label(_title_meta_label, 12, Color(0.66, 0.82, 0.94), 2)
	left_col.add_child(_title_meta_label)

	# Armored 9-Slice Tactical Terminal Panel for briefing & controls
	var info_card := PanelContainer.new()
	info_card.custom_minimum_size = Vector2(540, 186)
	info_card.add_theme_stylebox_override("panel", _make_metal_panel_style(36.0, 28.0, Color(0.95, 0.98, 1.0, 0.94)))
	left_col.add_child(info_card)

	var info_vb := VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 10)
	info_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	info_card.add_child(info_vb)

	var desc := Label.new()
	desc.text = "• 太刀 [J] 充能副手弹药，重斩劈弹攒剑气，霰弹轰飞自爆虫。\n• 金光 [L] 弹反，红光 [K] 闪避，破防 [U] 重创晕眩（≤20%血一击斩杀）。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(desc, 13, Color(0.92, 0.96, 1.0), 2)
	info_vb.add_child(desc)

	var controls := Label.new()
	controls.text = "WASD 移动 · J 三段斩 · K 闪避 · L 弹反 · U 斩杀 · I 副手\n1-3/Q·E 切枪 · O 超载 · ESC 暂停 · Tab 切换朝向\nB 构筑 · G 遗物 · P 协议 · M 静音 · H 操作说明"
	_style_label(controls, 12, Color(1.0, 0.72, 0.36), 2)
	info_vb.add_child(controls)

	# Heavy Beveled Metallic Start Button + Audio Settings Toggle
	var title_btn_row := HBoxContainer.new()
	title_btn_row.add_theme_constant_override("separation", 12)
	left_col.add_child(title_btn_row)

	var start_btn := _make_button("▶  潜 入 霓 虹 深 渊   [J / 回车]", GameData.COLOR_CYBER_CYAN, Vector2(360, 64), 18)
	start_btn.pressed.connect(func() -> void: start_game_pressed.emit())
	title_btn_row.add_child(start_btn)

	var audio_btn := _make_button("≡  音频设置", Color(0.56, 0.84, 1.0), Vector2(168, 64), 15)
	audio_btn.pressed.connect(func() -> void:
		AudioSfx.play_ui("ui_click", 0.04)
		if _audio_modal != null:
			_sync_audio_sliders()
			_audio_modal.visible = not _audio_modal.visible
	)
	title_btn_row.add_child(audio_btn)

	var prep_row := HBoxContainer.new()
	prep_row.add_theme_constant_override("separation", 12)
	left_col.add_child(prep_row)

	var relic_btn := _make_button("古神遗物 [G]", GameData.COLOR_GOLD, Vector2(170, 44), 14)
	relic_btn.pressed.connect(func() -> void: relic_modal.open())
	prep_row.add_child(relic_btn)

	var protocol_btn := _make_button("古神协议 [P]", GameData.COLOR_ABYSS_CRIMSON, Vector2(170, 44), 14)
	protocol_btn.pressed.connect(func() -> void: protocol_modal.open())
	prep_row.add_child(protocol_btn)

	var help_btn := _make_button("操作说明 [H]", Color(0.56, 0.84, 1.0), Vector2(176, 44), 14)
	help_btn.pressed.connect(func() -> void: controls_pressed.emit())
	prep_row.add_child(help_btn)

	var challenge_row := HBoxContainer.new()
	challenge_row.add_theme_constant_override("separation", 12)
	left_col.add_child(challenge_row)

	var daily_btn := _make_button("今日挑战 [T]", GameData.COLOR_ABYSS_GREEN, Vector2(168, 44), 14)
	daily_btn.pressed.connect(func() -> void: daily_challenge_pressed.emit())
	challenge_row.add_child(daily_btn)

	var boss_btn := _make_button("Boss 挑战 [Y]", GameData.COLOR_ABYSS_CRIMSON, Vector2(168, 44), 14)
	boss_btn.pressed.connect(func() -> void: boss_challenge_pressed.emit())
	challenge_row.add_child(boss_btn)

	_continue_btn = _make_button("继续本局", GameData.COLOR_GOLD, Vector2(168, 44), 14)
	_continue_btn.visible = false
	_continue_btn.pressed.connect(func() -> void: continue_run_pressed.emit())
	challenge_row.add_child(_continue_btn)

	if not OS.has_feature("web"):
		var quit_row := HBoxContainer.new()
		quit_row.add_theme_constant_override("separation", 12)
		left_col.add_child(quit_row)
		var quit_btn := _make_button("退出游戏", Color(0.58, 0.52, 0.62), Vector2(140, 34), 12)
		quit_btn.pressed.connect(func() -> void: quit_requested.emit())
		quit_row.add_child(quit_btn)
	_build_title_audio_modal()

func _build_upgrade_screen() -> void:
	_upgrade_panel = ColorRect.new()
	_upgrade_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_upgrade_panel.color = Color(0.015, 0.018, 0.04, 0.84)
	_upgrade_panel.visible = false
	add_child(_upgrade_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_upgrade_panel.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)

	var hdr_panel := PanelContainer.new()
	hdr_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hdr_panel.add_theme_stylebox_override("panel", _make_metal_panel_style(42.0, 22.0, Color(0.95, 0.98, 1.0, 0.96)))
	vbox.add_child(hdr_panel)

	var hdr_vb := VBoxContainer.new()
	hdr_vb.add_theme_constant_override("separation", 4)
	hdr_panel.add_child(hdr_vb)

	var hdr := Label.new()
	hdr.text = "神经接口升级 // 选择 1 项义体模组或旧日赐福"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(hdr, 26, GameData.COLOR_CYBER_WHITE, 4)
	hdr_vb.add_child(hdr)

	var hint := Label.new()
	hint.text = "◆ 理智 ≥70【精密义体】蓝卡满效·紫卡休眠     ◇ 理智 ≤35【深渊狂化】紫卡满效·蓝卡休眠     ○ 中段半效50%"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(hint, 13, Color(0.76, 0.88, 0.98), 2)
	hdr_vb.add_child(hint)

	_upgrade_lock_lbl = Label.new()
	_upgrade_lock_lbl.text = "■ 锁定中… 即将可选"
	_upgrade_lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_upgrade_lock_lbl, 12, GameData.COLOR_GOLD, 2)
	hdr_vb.add_child(_upgrade_lock_lbl)

	var lock_track := ColorRect.new()
	lock_track.custom_minimum_size = Vector2(420, 4)
	lock_track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lock_track.color = Color(0.14, 0.18, 0.26, 0.80)
	hdr_vb.add_child(lock_track)

	_upgrade_lock_bar = ColorRect.new()
	_upgrade_lock_bar.size = Vector2(0, 4)
	_upgrade_lock_bar.color = GameData.COLOR_GOLD
	lock_track.add_child(_upgrade_lock_bar)

	_upgrade_cards_box = HBoxContainer.new()
	_upgrade_cards_box.add_theme_constant_override("separation", 24)
	_upgrade_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_upgrade_cards_box)

func _build_title_audio_modal() -> void:
	_audio_modal = ColorRect.new()
	_audio_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_audio_modal.color = Color(0.01, 0.015, 0.03, 0.78)
	_audio_modal.visible = false
	_title_panel.add_child(_audio_modal)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_audio_modal.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(490, 340)
	card.add_theme_stylebox_override("panel", _make_metal_panel_style(36.0, 26.0))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = "音频设置 // 混音台"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(hdr, 22, GameData.COLOR_CYBER_CYAN, 3)
	vb.add_child(hdr)

	vb.add_child(_build_audio_mixer_box())

	var close_btn := _make_button("√  确认并关闭", GameData.COLOR_CYBER_CYAN, Vector2(220, 44), 15)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(func() -> void:
		AudioSfx.play_ui("ui_click", 0.04)
		_audio_modal.visible = false
	)
	vb.add_child(close_btn)


func _build_audio_mixer_box() -> VBoxContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.075, 0.78)
	sb.border_color = Color(0.0, 0.85, 1.0, 0.42)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	panel.add_child(inner)

	var specs: Array[Dictionary] = [
		{"key": "master",   "label": "总音量", "col": GameData.COLOR_CYBER_WHITE},
		{"key": "bgm",      "label": "背景音乐",  "col": GameData.COLOR_CYBER_CYAN},
		{"key": "sfx",      "label": "战斗音效",  "col": Color(1.0, 0.76, 0.28)},
		{"key": "ambience", "label": "雨夜环境",  "col": GameData.COLOR_ABYSS_PURPLE},
	]
	for sp in specs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		inner.add_child(row)

		var lbl := Label.new()
		lbl.text = str(sp["label"])
		lbl.custom_minimum_size = Vector2(126, 22)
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
				"master":
					AudioSfx.set_master_volume(lin)
				"bgm":
					AudioSfx.set_bgm_volume(lin)
				"sfx":
					AudioSfx.set_sfx_volume(lin)
				"ambience":
					AudioSfx.set_ambience_volume(lin)
		)
		_audio_slider_bindings.append({"key": k, "slider": sl, "pct": pct})

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	inner.add_child(actions)

	var test_btn := _make_tactical_glass_btn("试听音效", GameData.COLOR_CYBER_CYAN, Vector2(88, 26), 11)
	test_btn.pressed.connect(func() -> void: AudioSfx.play_ui("pick_cyber", 0.03))
	actions.add_child(test_btn)

	var reset_btn := _make_tactical_glass_btn("恢复默认", Color(0.75, 0.85, 0.96), Vector2(88, 26), 11)
	reset_btn.pressed.connect(func() -> void:
		AudioSfx.reset_audio_defaults()
		_sync_audio_sliders()
		update_mute(AudioSfx.muted)
		AudioSfx.play_ui("ui_click", 0.04)
	)
	actions.add_child(reset_btn)

	var wrap := VBoxContainer.new()
	wrap.add_child(panel)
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
			"master":
				v = AudioSfx.master_volume
			"bgm":
				v = AudioSfx.bgm_volume
			"sfx":
				v = AudioSfx.sfx_volume
			"ambience":
				v = AudioSfx.ambience_volume
		sl.set_value_no_signal(round(v * 100.0))
		if is_instance_valid(pct):
			pct.text = "%d%%" % int(round(v * 100.0))


func _build_pause_screen() -> void:
	_pause_panel = ColorRect.new()
	_pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.color = Color(0.015, 0.018, 0.04, 0.80)
	_pause_panel.visible = false
	add_child(_pause_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(510, 640)
	card.add_theme_stylebox_override("panel", _make_metal_panel_style(36.0, 26.0))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	center.add_child(columns)
	columns.add_child(card)
	var build_card := PanelContainer.new()
	build_card.custom_minimum_size = Vector2(390, 640)
	build_card.add_theme_stylebox_override("panel", _make_metal_panel_style(22.0, 24.0))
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
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var title := Label.new()
	title.text = "系统暂停 // 神经挂起"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_display_label(title, 22, GameData.COLOR_CYBER_CYAN, 3)
	vbox.add_child(title)

	var pause_hint := Label.new()
	pause_hint.text = "Tab / 方向键 选择 · Enter 确认"
	pause_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(pause_hint, 12, Color(0.66, 0.82, 0.94), 2)
	vbox.add_child(pause_hint)

	vbox.add_child(_build_audio_mixer_box())

	var flash_btn := _make_button("强冲击帧：开" if not SaveManager.reduce_flash else "强冲击帧：已降低（光敏）", GameData.COLOR_CYBER_CYAN, Vector2(330, 38), 13)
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

	_quality_btn = _make_button("画质：%s" % GraphicsQuality.level_name(SaveManager.graphics_quality), GameData.COLOR_CYBER_CYAN, Vector2(160, 36), 13)
	_quality_btn.pressed.connect(func() -> void: quality_cycle_pressed.emit())
	settings_row.add_child(_quality_btn)

	if not OS.has_feature("web"):
		_fullscreen_btn = _make_button("全屏：开" if SaveManager.fullscreen else "全屏：关", Color(0.56, 0.84, 1.0), Vector2(160, 36), 13)
		_fullscreen_btn.toggle_mode = true
		_fullscreen_btn.set_pressed_no_signal(SaveManager.fullscreen)
		_fullscreen_btn.toggled.connect(_on_fullscreen_button_toggled)
		settings_row.add_child(_fullscreen_btn)

	_assist_btn = _make_button("", GameData.COLOR_GOLD, Vector2(330, 36), 13)
	_assist_btn.toggle_mode = true
	_assist_btn.set_pressed_no_signal(SaveManager.assist_mode)
	_assist_btn.toggled.connect(_on_assist_button_toggled)
	_style_assist_btn(SaveManager.assist_mode)
	vbox.add_child(_assist_btn)

	var help_btn := _make_button("操作说明 [H]", Color(0.56, 0.84, 1.0), Vector2(330, 34), 13)
	help_btn.pressed.connect(func() -> void: controls_pressed.emit())
	vbox.add_child(help_btn)

	var btn_resume := _make_button("▶  继续战斗 (ESC)", GameData.COLOR_CYBER_CYAN, Vector2(330, 48), 15)
	_pause_resume_btn = btn_resume
	btn_resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_resume.pressed.connect(func() -> void: resume_pressed.emit())
	vbox.add_child(btn_resume)

	var btn_restart := _make_button("→  重新开始本局", GameData.COLOR_CYBER_MAGENTA, Vector2(330, 46), 15)
	btn_restart.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_restart.pressed.connect(func() -> void: restart_game_pressed.emit())
	vbox.add_child(btn_restart)

	var exit_row := HBoxContainer.new()
	exit_row.alignment = BoxContainer.ALIGNMENT_CENTER
	exit_row.add_theme_constant_override("separation", 10)
	vbox.add_child(exit_row)

	var btn_title := _make_button("←  返回标题", Color(0.58, 0.76, 0.92), Vector2(160, 38), 13)
	btn_title.pressed.connect(func() -> void: title_requested.emit())
	exit_row.add_child(btn_title)

	if not OS.has_feature("web"):
		var btn_quit := _make_button("退出游戏", Color(0.72, 0.48, 0.56), Vector2(160, 38), 13)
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
	_assist_btn.text = "辅助模式：开（受击 -30% · 弹反窗 +0.03）" if enabled else "辅助模式：关（受击 -30% · 弹反窗 +0.03）"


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
	_result_panel.color = Color(0.015, 0.018, 0.04, 0.86)
	_result_panel.visible = false
	add_child(_result_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_panel.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580, 390)
	card.add_theme_stylebox_override("panel", _make_metal_panel_style(40.0, 32.0))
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
	_style_label(_result_body, 17, Color(0.88, 0.94, 1.0), 2)
	vbox.add_child(_result_body)

	var result_hint := Label.new()
	result_hint.text = "Tab / 方向键 选择 · Enter 确认 · ESC 返回标题"
	result_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(result_hint, 12, Color(0.66, 0.82, 0.94), 2)
	vbox.add_child(result_hint)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	var btn_again := _make_button("→  再来一局", GameData.COLOR_CYBER_CYAN, Vector2(260, 58), 18)
	_result_again_btn = btn_again
	btn_again.pressed.connect(func() -> void: restart_game_pressed.emit())
	btn_row.add_child(btn_again)

	var btn_title := _make_button("←  返回标题", Color(0.58, 0.76, 0.92), Vector2(200, 58), 16)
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

# --- State switches & updates ---

func _release_focus() -> void:
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()


func show_title() -> void:
	_refresh_title_meta()
	_release_focus()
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
	_title_meta_label.text = "最高分 %d · 通关 %d 次 · 今日 %d · 遗物 %d/%d · %s" % [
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

func show_gameplay() -> void:
	_release_focus()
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

func show_upgrade_choices(choices: Array[Dictionary]) -> void:
	for c in _upgrade_cards_box.get_children():
		_upgrade_cards_box.remove_child(c)
		c.queue_free()
	_upgrade_cards.clear()
	_upgrade_pick_btns.clear()
	_upgrade_card_accents.clear()
	_upgrade_locked = true
	_upgrade_focus_idx = 1 if choices.size() >= 2 else 0

	for idx in range(choices.size()):
		var upg: Dictionary = choices[idx]
		var is_cyber: bool = str(upg["faction"]) == "cyber"
		var accent: Color = GameData.COLOR_CYBER_CYAN if is_cyber else GameData.COLOR_ABYSS_PURPLE

		# Textured Cyber Armor or Eldritch Relic Card Frame
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(326, 476)
		card.pivot_offset = Vector2(163, 238)
		card.add_theme_stylebox_override("panel", _make_card_style(is_cyber))
		_upgrade_cards_box.add_child(card)
		_upgrade_cards.append(card)
		_upgrade_card_accents.append(accent)

		# Mouse hover syncs keyboard focus seamlessly (after lockout)
		var cap_idx: int = idx
		card.mouse_entered.connect(func() -> void:
			if not _upgrade_locked and _upgrade_focus_idx != cap_idx:
				AudioSfx.play_ui("ui_hover", 0.05, -1.0)
				set_upgrade_focus(cap_idx)
				upgrade_focus_changed.emit(cap_idx)
		)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 10)
		card.add_child(vb)

		var tag_lbl := Label.new()
		var san_d: float = float(upg.get("san_delta", 0.0))
		var san_txt: String = ("理智 +" + str(int(san_d))) if san_d >= 0.0 else ("理智 " + str(int(san_d)))
		tag_lbl.text = "[%d]  %s   ·   %s" % [idx + 1, str(upg["tag"]), san_txt]
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_style_label(tag_lbl, 13, accent.lightened(0.15), 3)
		vb.add_child(tag_lbl)

		# Heroic 132x132 Skill Artwork inside Beveled Neon Frame
		var icon_path: String = str(upg.get("icon_path", ""))
		var icon_tex := _safe_load_tex(icon_path)
		if icon_tex != null:
			var icon_center := CenterContainer.new()
			vb.add_child(icon_center)

			var icon_frame := PanelContainer.new()
			var fsb := StyleBoxFlat.new()
			fsb.bg_color = Color(0.015, 0.02, 0.05, 1.0)
			fsb.border_color = accent
			fsb.set_border_width_all(2)
			fsb.set_corner_radius_all(10)
			fsb.shadow_color = Color(accent.r, accent.g, accent.b, 0.45)
			fsb.shadow_size = 6
			fsb.content_margin_left = 4
			fsb.content_margin_right = 4
			fsb.content_margin_top = 4
			fsb.content_margin_bottom = 4
			icon_frame.add_theme_stylebox_override("panel", fsb)
			icon_center.add_child(icon_frame)

			var icon_rect := TextureRect.new()
			icon_rect.texture = icon_tex
			icon_rect.custom_minimum_size = Vector2(132, 132)
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			icon_frame.add_child(icon_rect)

		var name_lbl := Label.new()
		name_lbl.text = str(upg["name"])
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_label(name_lbl, 19, Color.WHITE, 3)
		vb.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(upg["desc"])
		desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_label(desc_lbl, 13, Color(0.86, 0.92, 0.98), 2)
		vb.add_child(desc_lbl)

		var pick_btn := _make_button("按 [%d] 聚焦" % (idx + 1), accent, Vector2(252, 48), 14)
		pick_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var captured_upg: Dictionary = upg
		pick_btn.focus_mode = Control.FOCUS_NONE
		pick_btn.pressed.connect(func() -> void:
			if _upgrade_locked:
				return
			if _upgrade_focus_idx != cap_idx:
				set_upgrade_focus(cap_idx)
				upgrade_focus_changed.emit(cap_idx)
			else:
				upgrade_chosen.emit(captured_upg)
		)
		vb.add_child(pick_btn)
		_upgrade_pick_btns.append(pick_btn)

	_upgrade_panel.visible = true
	set_upgrade_focus(_upgrade_focus_idx)

func set_upgrade_lock_progress(progress: float, focus_idx: int) -> void:
	var p: float = clampf(progress, 0.0, 1.0)
	_upgrade_locked = p < 0.999
	if _upgrade_lock_bar != null:
		_upgrade_lock_bar.size.x = 420.0 * p
		_upgrade_lock_bar.color = GameData.COLOR_CYBER_CYAN if not _upgrade_locked else GameData.COLOR_GOLD
	if _upgrade_lock_lbl != null:
		if _upgrade_locked:
			_upgrade_lock_lbl.text = "■ 锁定中… 即将可选（J/K/L 防误触）"
			_upgrade_lock_lbl.add_theme_color_override("font_color", GameData.COLOR_GOLD)
		else:
			_upgrade_lock_lbl.text = "[A/D 或 ←/→] 切换 · [回车/空格] 装载 · [1-3] 聚焦/再按确认"
			_upgrade_lock_lbl.add_theme_color_override("font_color", GameData.COLOR_CYBER_CYAN)
	set_upgrade_focus(focus_idx)

func set_upgrade_focus(focus_idx: int) -> void:
	_upgrade_focus_idx = focus_idx
	for i in range(_upgrade_cards.size()):
		var card: PanelContainer = _upgrade_cards[i]
		if not is_instance_valid(card):
			continue
		var is_sel: bool = (i == focus_idx)
		var target_scale: Vector2 = Vector2(1.06, 1.06) if is_sel else Vector2(0.95, 0.95)
		var target_mod: Color = Color(1.16, 1.16, 1.22, 1.0) if is_sel else Color(0.68, 0.72, 0.80, 0.88)
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.set_parallel(true)
		tw.tween_property(card, "scale", target_scale, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "modulate", target_mod, 0.13)
		if i < _upgrade_pick_btns.size() and is_instance_valid(_upgrade_pick_btns[i]):
			var btn: Button = _upgrade_pick_btns[i]
			if _upgrade_locked:
				btn.text = "■ 锁定中…" if is_sel else "等待解锁 [%d]" % (i + 1)
			else:
				btn.text = "▶ 装载 [回车/空格]" if is_sel else "按 [%d] 预览" % (i + 1)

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
		_result_title.text = "净化完成 // 深渊已净化"
		_style_label(_result_title, 34, GameData.COLOR_ABYSS_GREEN, 4)
	else:
		_result_title.text = "信号中断 // 神经链路崩溃"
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
		unlock_line = "\n★ 首通解锁：%s · 古神协议已开放（返回标题装备）" % reward_text
	_result_body.text = (
		grade_line +
		progress_line +
		"击杀 %d · 弹反 %d · 斩杀 %d\n" % [kills, parries, executions] +
		"得分 %d (×%.2f) · 理智 %d%s\n" % [score, s_mult, int(round(san)), mode_note] +
		"本局黑市经济：赚 ¢%d / 花 ¢%d · 最高分 %d · 通关 %d 次%s" % [c_earned, c_spent, SaveManager.best_score, SaveManager.runs_cleared, (" · 热力 %d" % heat_lv) if heat_lv > 0 else ""] +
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
	_hp_label.text = ("※ 生命垂危  %d / %d" if r <= 0.35 else "生命  %d / %d") % [int(ceil(hp)), int(round(max_hp))]
	_hp_label.add_theme_color_override("font_color", col)
	if _hp_fill_grad != null:
		_hp_fill_grad.set_color(0, col.darkened(0.45))
		_hp_fill_grad.set_color(1, col)
		_hp_fill_grad.set_color(2, col.lightened(0.28))

func update_san(san: float, max_san: float, state_name: String) -> void:
	_san_bar.max_value = max_san
	_san_bar.value = san
	var is_cyber: bool = state_name.begins_with("精密义体") or state_name.begins_with("战术超频")
	var is_abyss: bool = state_name.begins_with("深渊狂化") or state_name.begins_with("深渊降临")
	var badge: String = "◆" if is_cyber else ("◇" if is_abyss else "○")
	_san_label.text = "%s 理智 %d · %s" % [badge, int(round(san)), state_name]
	var col: Color = GameData.COLOR_CYBER_CYAN if is_cyber else (GameData.COLOR_ABYSS_CRIMSON if is_abyss else Color(0.68, 0.80, 0.96))
	_san_label.add_theme_color_override("font_color", col)
	if _san_fill_grad != null:
		_san_fill_grad.set_color(0, col.darkened(0.45))
		_san_fill_grad.set_color(1, col)
		_san_fill_grad.set_color(2, col.lightened(0.25))

func update_xp(xp: int, xp_next: int, level: int) -> void:
	_xp_bar.max_value = xp_next
	_xp_bar.value = xp
	_lvl_label.text = "等级 %d   经验 %d / %d" % [level, xp, xp_next]

func update_combat_meters(
	ammo: float, max_ammo: float,
	guard_e: float, max_guard: float,
	overdrive: float, overdrive_active: bool,
	wave_charges: int, exec_available: bool
) -> void:
	if _ammo_bar != null:
		_ammo_bar.max_value = max_ammo
		_ammo_bar.value = ammo
	if _ammo_label != null:
		var wave_tag: String = "◆剑气满!" if wave_charges >= 3 else ("◆%d/3" % wave_charges)
		_ammo_label.text = "弹药 [I] %d%%  %s" % [int(round(ammo)), wave_tag]
		_ammo_label.add_theme_color_override("font_color", GameData.COLOR_GOLD if wave_charges >= 3 else Color(1.0, 0.76, 0.26))

	if _guard_bar != null:
		_guard_bar.max_value = max_guard
		_guard_bar.value = guard_e
	if _guard_label != null:
		_guard_label.text = "护盾 [L] %d%%" % int(round(guard_e))

	if _overdrive_bar != null:
		_overdrive_bar.max_value = 100.0
		_overdrive_bar.value = overdrive
	if _overdrive_label != null:
		var is_cyber_ult: bool = (_san_label != null and (_san_label.text.contains("精密义体") or _san_label.text.contains("战术超频"))) or (_san_bar != null and _san_bar.value >= 70.0)
		if overdrive_active:
			_overdrive_label.text = "◆ 战术超频中!" if is_cyber_ult else "◇ 深渊降临中!"
			_overdrive_label.add_theme_color_override("font_color", GameData.COLOR_CYBER_CYAN if is_cyber_ult else GameData.COLOR_CYBER_MAGENTA)
		elif overdrive >= 99.5:
			_overdrive_label.text = "◆ [O] 战术超频!" if is_cyber_ult else "◆ [O] 深渊降临!"
			_overdrive_label.add_theme_color_override("font_color", GameData.COLOR_CYBER_CYAN if is_cyber_ult else GameData.COLOR_GOLD)
		else:
			_overdrive_label.text = "超载 [O] %d%%" % int(round(overdrive))
			_overdrive_label.add_theme_color_override("font_color", GameData.COLOR_CYBER_CYAN if is_cyber_ult else GameData.COLOR_ABYSS_PURPLE)

	if _exec_prompt_panel != null:
		_exec_prompt_panel.visible = exec_available

func update_style_rank(rank_id: String, rank_title: String, rank_color: Color, rank_ratio: float, parries: int, executions: int) -> void:
	if _style_grade_label != null:
		_style_grade_label.text = str(STYLE_GRADE_TEXT.get(rank_id, rank_id))
		var sz: int = 20 if rank_id == "ABYSS" else (30 if (rank_id == "S" or rank_id == "SS") else 26)
		_style_display_label(_style_grade_label, sz, rank_color, 3)
	if _style_title_label != null:
		_style_title_label.text = rank_title
		_style_title_label.add_theme_color_override("font_color", rank_color.lightened(0.2))
	if _style_bar != null:
		_style_bar.size.x = maxf(4.0, 132.0 * clampf(rank_ratio, 0.0, 1.0))
		_style_bar.color = rank_color
	if _style_sub_label != null:
		_style_sub_label.text = "弹反 %d · 斩杀 %d" % [parries, executions]

func update_weapons(weapon_levels: Dictionary) -> void:
	if _weapons_box == null:
		return
	for c in _weapons_box.get_children():
		c.queue_free()
	for wid in ["pulse_rifle", "arc_drone", "rail_laser", "abyss_tentacle"]:
		var lv: int = int(weapon_levels.get(wid, 0))
		var is_eldritch: bool = wid == "abyss_tentacle"
		var accent: Color = GameData.COLOR_ABYSS_PURPLE if is_eldritch else GameData.COLOR_CYBER_CYAN
		var slot := PanelContainer.new()
		var ssb := StyleBoxFlat.new()
		ssb.bg_color = Color(0.025, 0.035, 0.075, 0.94) if lv > 0 else Color(0.02, 0.025, 0.05, 0.55)
		ssb.border_color = accent if lv > 0 else Color(0.22, 0.28, 0.38, 0.50)
		ssb.set_border_width_all(2 if lv > 0 else 1)
		ssb.set_corner_radius_all(6)
		ssb.content_margin_left = 4
		ssb.content_margin_right = 6
		ssb.content_margin_top = 3
		ssb.content_margin_bottom = 3
		slot.add_theme_stylebox_override("panel", ssb)
		_weapons_box.add_child(slot)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		slot.add_child(hb)

		var wtex := _safe_load_tex(str(WEAPON_ICON_MAP.get(wid, "")))
		if wtex != null:
			var ir := TextureRect.new()
			ir.texture = wtex
			ir.custom_minimum_size = Vector2(26, 26)
			ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			ir.modulate = Color.WHITE if lv > 0 else Color(0.35, 0.38, 0.45, 0.65)
			hb.add_child(ir)

		var lbl := Label.new()
		lbl.text = ("%d 级" % lv) if lv > 0 else "--"
		_style_label(lbl, 11, Color.WHITE if lv > 0 else Color(0.42, 0.48, 0.56), 2)
		hb.add_child(lbl)

func update_aim_mode(is_forward: bool) -> void:
	var accent: Color = GameData.COLOR_CYBER_MAGENTA if is_forward else GameData.COLOR_CYBER_CYAN
	_aim_button.text = "软锁·朝向 [Tab]" if is_forward else "软锁·最近 [Tab]"
	_aim_button.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.32))
	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.025, 0.055, 0.085, 0.72)
	sb_n.border_color = Color(accent.r, accent.g, accent.b, 0.56)
	sb_n.set_border_width_all(1)
	sb_n.set_corner_radius_all(3)
	sb_n.content_margin_left = 6
	sb_n.content_margin_right = 6
	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.05, 0.12, 0.18, 0.86)
	sb_h.border_color = accent
	_aim_button.add_theme_stylebox_override("normal", sb_n)
	_aim_button.add_theme_stylebox_override("hover", sb_h)
	_aim_button.add_theme_stylebox_override("pressed", sb_h)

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

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(92, 48)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(accent.r * 0.16, accent.g * 0.18, accent.b * 0.24, 0.94) if is_active else Color(0.03, 0.04, 0.08, 0.84)
		sb.border_color = accent if is_active else Color(0.24, 0.32, 0.44, 0.65)
		sb.set_border_width_all(2 if is_active else 1)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		btn.add_theme_stylebox_override("normal", sb)
		var hover_sb := sb.duplicate() as StyleBoxFlat
		hover_sb.border_color = accent
		hover_sb.bg_color = Color(accent.r * 0.22, accent.g * 0.24, accent.b * 0.30, 0.96)
		btn.add_theme_stylebox_override("hover", hover_sb)
		btn.add_theme_stylebox_override("pressed", hover_sb)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var captured_i: int = i
		btn.pressed.connect(func() -> void: weapon_slot_clicked.emit(captured_i))
		btn.mouse_entered.connect(func() -> void: AudioSfx.play_ui("ui_hover", 0.04, -2.0))
		_weapon_dock_box.add_child(btn)
		_weapon_slot_buttons[wid] = btn

		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 1)
		btn.add_child(vb)

		var wtex := _safe_load_tex(str(cfg.get("texture_path", "")))
		if wtex != null:
			var icon_r := TextureRect.new()
			icon_r.texture = wtex
			icon_r.custom_minimum_size = Vector2(68, 22)
			icon_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_r.modulate = Color(1.08, 1.08, 1.12, 1.0) if is_active else Color(0.70, 0.76, 0.85, 0.80)
			vb.add_child(icon_r)

		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.text = "[%d]%s" % [i + 1, str(cfg.get("short_name", cfg["name"]))]
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_style_label(lbl, 9, Color.WHITE if is_active else Color(0.62, 0.72, 0.84), 2)
		vb.add_child(lbl)

func update_wave(wave_title: String, elapsed: float, kills: int, score: int) -> void:
	_kills_cached = kills
	_score_cached = score
	var mins: int = int(elapsed) / 60
	var secs: int = int(elapsed) % 60
	_wave_label.text = "%s · 敌人 %d   %02d:%02d" % [wave_title, _hostiles_count, mins, secs]
	_refresh_stats_strip()

func update_credits(credits: int) -> void:
	_credits_cached = credits
	_refresh_stats_strip()

func _refresh_stats_strip() -> void:
	if _stats_label != null:
		_stats_label.text = "¢%d · 击杀 %d · 得分 %06d   [F]交互 [B]构筑 [ESC]暂停" % [_credits_cached, _kills_cached, _score_cached]

func update_chain(chain_count: int, chain_ratio: float) -> void:
	if _chain_box == null:
		return
	if chain_count < 2 or chain_ratio <= 0.0:
		_chain_box.visible = false
		return
	_chain_box.visible = true
	_chain_label.text = "×%d 连斩" % chain_count
	var col: Color = Color(1.0, 0.78, 0.26) if chain_count < 10 else GameData.COLOR_CYBER_MAGENTA
	_style_label(_chain_label, 30 if chain_count < 10 else 34, col, 3)
	if _chain_bar != null:
		_chain_bar.size.x = 146.0 * clampf(chain_ratio, 0.0, 1.0)
		_chain_bar.color = col

func update_radar(player_pos: Vector2, player_angle: float, enemy_points: Array, hostiles_count: int) -> void:
	_hostiles_count = hostiles_count
	if _minimap != null:
		_minimap.set_radar_data(player_pos, player_angle, enemy_points)

func update_radar_layout(half_size: Vector2, solid_walls: Array[Rect2], interactable_points: Array) -> void:
	if _minimap != null:
		_minimap.set_room_layout(half_size, solid_walls, interactable_points)

func show_boss_bar(boss_name: String, hp: float, max_hp: float) -> void:
	_boss_box.visible = true
	_boss_name_label.text = boss_name
	_boss_bar.max_value = max_hp
	_boss_bar.value = hp

func update_boss_bar(hp: float, max_hp: float, phase: int) -> void:
	_boss_bar.max_value = max_hp
	_boss_bar.value = hp
	if phase >= 2:
		_boss_name_label.text = "深渊主机 · 二阶段超载"
		_style_label(_boss_name_label, 15, GameData.COLOR_ABYSS_PURPLE, 3)

func show_banner(text: String, color: Color) -> void:
	_banner_label.text = text
	_style_label(_banner_label, 22, color, 3)
	_banner_panel.modulate.a = 1.0
	_banner_panel.visible = true
	_banner_timer = 2.6


## 底部情境教学条：文案由 `CoachDirector` 决定，HUD 只负责淡入淡出。
func show_coach_hint(text: String) -> void:
	if _coach_label == null or text == "":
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

	func _map_pt(world_2d: Vector2, center: Vector2, scale_v: Vector2, tilt: float) -> Vector2:
		var rel := Vector2(world_2d.x * scale_v.x, world_2d.y * scale_v.y)
		return center + rel.rotated(tilt)

	func _draw() -> void:
		var sz := size
		var center := sz * 0.5
		var half: Vector2 = _room_half
		var tilt: float = -0.22 # Signature slight tilted tactical blueprint angle!
		var scale_v := Vector2((sz.x * 0.36) / maxf(half.x, 1.0), (sz.y * 0.36) / maxf(half.y, 1.0))

		# Subtle tactical grid
		for gx in range(1, 5):
			var x: float = sz.x * (float(gx) / 5.0)
			draw_line(Vector2(x, 4), Vector2(x, sz.y - 4), Color(0.18, 0.45, 0.52, 0.14), 1.0)
		for gy in range(1, 4):
			var y: float = sz.y * (float(gy) / 4.0)
			draw_line(Vector2(4, y), Vector2(sz.x - 4, y), Color(0.18, 0.45, 0.52, 0.14), 1.0)

		# Tilted dynamic room outline
		var c0 := _map_pt(Vector2(-half.x, -half.y), center, scale_v, tilt)
		var c1 := _map_pt(Vector2(half.x, -half.y), center, scale_v, tilt)
		var c2 := _map_pt(Vector2(half.x, half.y), center, scale_v, tilt)
		var c3 := _map_pt(Vector2(-half.x, half.y), center, scale_v, tilt)
		var poly := PackedVector2Array([c0, c1, c2, c3])
		draw_colored_polygon(poly, Color(0.08, 0.22, 0.24, 0.45))
		draw_polyline(PackedVector2Array([c0, c1, c2, c3, c0]), Color(0.42, 0.86, 0.88, 0.85), 1.8)

		# Solid interior pillars & barriers on tactical blueprint
		for r in _walls:
			var w0 := _map_pt(r.position, center, scale_v, tilt)
			var w1 := _map_pt(Vector2(r.end.x, r.position.y), center, scale_v, tilt)
			var w2 := _map_pt(r.end, center, scale_v, tilt)
			var w3 := _map_pt(Vector2(r.position.x, r.end.y), center, scale_v, tilt)
			draw_colored_polygon(PackedVector2Array([w0, w1, w2, w3]), Color(0.28, 0.52, 0.62, 0.72))

		# Active room interactables (Reward Terminals, Sanctuary Medbay/Altar, Exit Doors)
		for it in _interactables:
			var ip := _map_pt(it["pos"], center, scale_v, tilt)
			var icol: Color = it.get("color", GameData.COLOR_CYBER_CYAN)
			var ikind: String = str(it.get("kind", ""))
			if ikind == "exit_door":
				draw_circle(ip, 5.2, Color(icol.r, icol.g, icol.b, 0.40))
				draw_circle(ip, 3.0, icol)
			else:
				draw_circle(ip, 4.4, Color(icol.r, icol.g, icol.b, 0.92))

		# Hostile dots (Executable targets glow bright GOLD!)
		for e in _enemies:
			var ep := _map_pt(e["pos"], center, scale_v, tilt)
			if bool(e.get("boss", false)):
				draw_circle(ep, 6.0, Color(0.75, 0.20, 1.0, 0.45))
				draw_circle(ep, 3.8, Color(1.0, 0.18, 0.42, 1.0))
			elif bool(e.get("exec", false)):
				draw_circle(ep, 4.2, Color(1.0, 0.84, 0.22, 0.98))
			elif bool(e.get("elite", false)):
				draw_circle(ep, 3.6, Color(1.0, 0.35, 0.18, 0.95))
			else:
				draw_circle(ep, 2.5, Color(1.0, 0.32, 0.44, 0.92))

		# Player white directional arrow
		var pp := _map_pt(_p_pos, center, scale_v, tilt)
		var fwd := Vector2.from_angle(_p_ang + tilt)
		var right := Vector2(-fwd.y, fwd.x)
		var arrow := PackedVector2Array([
			pp + fwd * 6.5,
			pp - fwd * 4.2 + right * 4.0,
			pp - fwd * 2.2,
			pp - fwd * 4.2 - right * 4.0,
		])
		draw_colored_polygon(arrow, Color(0.96, 1.0, 1.0, 1.0))



func set_pause_build_summary(summary: Dictionary) -> void:
	_pause_build_label.text = BuildSummaryFormatter.format_summary(summary)
