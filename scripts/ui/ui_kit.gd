class_name UIKit
extends RefCounted

## Commercial-grade Cyberpunk × Eldritch Comic UI System
## Replaces generic 1px neon-wireframe StyleBoxFlat boxes with bold black-inked
## chamfered industrial plates, skewed tactical gauges, and cinematic nav controls
## matching the game's hand-drawn dark comic art direction.

const INK_BLACK := Color(0.015, 0.018, 0.032, 0.98)
const PLATE_DARK := Color(0.045, 0.056, 0.088, 0.93)
const PLATE_DEEP := Color(0.024, 0.032, 0.055, 0.95)
const METAL_HIGHLIGHT := Color(0.68, 0.80, 0.92, 0.22)
const METAL_BEVEL := Color(0.22, 0.28, 0.38, 0.65)


static func play_hover(pitch_shift: float = 0.0) -> void:
	var ml := Engine.get_main_loop() as SceneTree
	if ml != null and ml.root != null:
		var sfx := ml.root.get_node_or_null("AudioSfx")
		if sfx != null and sfx.has_method("play_ui"):
			sfx.play_ui("ui_hover", 0.04, pitch_shift)


static func chamfer_polygon(rect: Rect2, cut_tl: float, cut_tr: float, cut_br: float, cut_bl: float) -> PackedVector2Array:
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = rect.end.x
	var y1: float = rect.end.y
	var pts := PackedVector2Array()
	if cut_tl > 0.5:
		pts.append(Vector2(x0 + cut_tl, y0))
	else:
		pts.append(Vector2(x0, y0))
	if cut_tr > 0.5:
		pts.append(Vector2(x1 - cut_tr, y0))
		pts.append(Vector2(x1, y0 + cut_tr))
	else:
		pts.append(Vector2(x1, y0))
	if cut_br > 0.5:
		pts.append(Vector2(x1, y1 - cut_br))
		pts.append(Vector2(x1 - cut_br, y1))
	else:
		pts.append(Vector2(x1, y1))
	if cut_bl > 0.5:
		pts.append(Vector2(x0 + cut_bl, y1))
		pts.append(Vector2(x0, y1 - cut_bl))
	else:
		pts.append(Vector2(x0, y1))
	if cut_tl > 0.5:
		pts.append(Vector2(x0, y0 + cut_tl))
	return pts


static func closed_loop(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	if not pts.is_empty():
		out.append(pts[0])
	return out


static func style_label(lbl: Label, font: Font, size: int, color: Color, outline_px: int = 3) -> void:
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.014, 0.028, 0.96))
	lbl.add_theme_constant_override("outline_size", outline_px)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)


static func style_display_label(lbl: Label, font: Font, size: int, color: Color, outline_px: int = 3) -> void:
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.014, 0.028, 0.96))
	lbl.add_theme_constant_override("outline_size", outline_px)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 3)


static func make_panel_stylebox(accent: Color = GameData.COLOR_CYBER_CYAN, pad_h: float = 24.0, pad_v: float = 18.0, bg_alpha: float = 0.94) -> StyleBoxFlat:
	## Clean armored slate surface for modals that require StyleBox (paired with ChamferPanel for bespoke plates)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.036, 0.044, 0.072, bg_alpha)
	sb.border_color = Color(0.01, 0.014, 0.026, 0.98)
	sb.border_width_left = 4
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 4
	sb.corner_radius_top_left = 10
	sb.corner_radius_bottom_right = 10
	sb.corner_radius_top_right = 2
	sb.corner_radius_bottom_left = 2
	sb.corner_detail = 1 # Crisp 45-degree chamfered industrial corners, NOT rounded web-UI pills!
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.68)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	# Subtle metallic accent strip via left border when explicitly highlighted
	if accent.a > 0.01:
		sb.border_color = Color(accent.r * 0.65, accent.g * 0.65, accent.b * 0.70, 0.82)
	return sb


## ============================================================================
## 1. ChamferPanel: Custom-drawn asymmetric industrial armored plate (0 wireframe!)
## ============================================================================
class ChamferPanel extends MarginContainer:
	var accent_color: Color = GameData.COLOR_CYBER_CYAN
	var fill_top: Color = Color(0.052, 0.066, 0.104, 0.94)
	var fill_bottom: Color = Color(0.022, 0.028, 0.048, 0.96)
	var cut_tl: float = 16.0
	var cut_tr: float = 4.0
	var cut_br: float = 16.0
	var cut_bl: float = 4.0
	var show_stripes: bool = true
	var show_left_bar: bool = true

	func _init(pad_h: int = 24, pad_v: int = 18, accent: Color = GameData.COLOR_CYBER_CYAN) -> void:
		accent_color = accent
		add_theme_constant_override("margin_left", pad_h)
		add_theme_constant_override("margin_right", pad_h)
		add_theme_constant_override("margin_top", pad_v)
		add_theme_constant_override("margin_bottom", pad_v)

	func set_accent(col: Color) -> void:
		if accent_color != col:
			accent_color = col
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 8.0 or r.size.y < 8.0:
			return
		# Drop shadow
		var sh_poly := UIKit.chamfer_polygon(Rect2(r.position + Vector2(3, 5), r.size), cut_tl, cut_tr, cut_br, cut_bl)
		draw_colored_polygon(sh_poly, Color(0.0, 0.0, 0.0, 0.56))

		# Outer thick comic black ink shell
		var outer := UIKit.chamfer_polygon(r, cut_tl, cut_tr, cut_br, cut_bl)
		draw_colored_polygon(outer, UIKit.INK_BLACK)

		# Inner forged dark titanium plate with smooth vertical gradient (no harsh horizontal cut!)
		var ir := r.grow(-3.0)
		var c_tl: float = maxf(cut_tl - 2.0, 0.0)
		var c_tr: float = maxf(cut_tr - 1.0, 0.0)
		var c_br: float = maxf(cut_br - 2.0, 0.0)
		var c_bl: float = maxf(cut_bl - 1.0, 0.0)
		var inner := UIKit.chamfer_polygon(ir, c_tl, c_tr, c_br, c_bl)
		var inner_cols := PackedColorArray()
		for pt in inner:
			var t_y: float = clampf((pt.y - ir.position.y) / maxf(ir.size.y, 1.0), 0.0, 1.0)
			inner_cols.append(fill_top.lerp(fill_bottom, t_y))
		draw_polygon(inner, inner_cols)

		# Crisp metallic top bevel highlight
		draw_line(
			Vector2(ir.position.x + c_tl, ir.position.y + 1.0),
			Vector2(ir.end.x - c_tr, ir.position.y + 1.0),
			Color(accent_color.r, accent_color.g, accent_color.b, 0.50),
			2.0,
			true
		)

		# Bold left-edge faction accent bar
		if show_left_bar and ir.size.y > 24.0:
			var bar_y0: float = ir.position.y + maxf(cut_tl, 6.0)
			var bar_y1: float = ir.end.y - maxf(cut_bl + 4.0, 8.0)
			if bar_y1 > bar_y0 + 6.0:
				var bar_pts := PackedVector2Array([
					Vector2(ir.position.x, bar_y0),
					Vector2(ir.position.x + 4.5, bar_y0 + 4.0),
					Vector2(ir.position.x + 4.5, bar_y1 - 4.0),
					Vector2(ir.position.x, bar_y1),
				])
				draw_colored_polygon(bar_pts, accent_color)

		# Subtle industrial hazard slashes at top-right corner
		if show_stripes and ir.size.x > 110.0:
			for si in range(3):
				var sx: float = ir.end.x - 16.0 - float(si) * 9.0
				var sy: float = ir.position.y + 4.0
				var slash := PackedVector2Array([
					Vector2(sx, sy),
					Vector2(sx + 4.5, sy),
					Vector2(sx - 1.5, sy + 7.5),
					Vector2(sx - 6.0, sy + 7.5),
				])
				draw_colored_polygon(slash, Color(accent_color.r, accent_color.g, accent_color.b, 0.45 - float(si) * 0.11))

		# Inner machined border hairline + outer comic ink crisp stroke
		draw_polyline(UIKit.closed_loop(inner), Color(0.32, 0.40, 0.54, 0.34), 1.0, true)
		draw_polyline(UIKit.closed_loop(outer), UIKit.INK_BLACK, 2.5, true)


## ============================================================================
## 2. SkewedGauge: Hand-crafted parallelogram combat bar with ticks & trail
## ============================================================================
class SkewedGauge extends Control:
	var value: float = 100.0:
		set(v):
			if not is_equal_approx(value, v):
				value = v
				queue_redraw()
	var max_value: float = 100.0:
		set(v):
			var safe_v: float = maxf(v, 0.0001)
			if not is_equal_approx(max_value, safe_v):
				max_value = safe_v
				queue_redraw()
	var trail_ratio: float = -1.0:
		set(v):
			if not is_equal_approx(trail_ratio, v):
				trail_ratio = v
				queue_redraw()
	var trail_color: Color = Color(1.0, 0.34, 0.38, 0.90)
	var color_left: Color = Color(0.08, 0.62, 0.34)
	var color_right: Color = Color(0.24, 1.0, 0.62)
	var bg_color: Color = Color(0.032, 0.042, 0.068, 0.94)
	var skew_px: float = 8.0
	var segment_count: int = 0 # e.g., 4 or 5 visual notch segments
	var thresholds: Array[Dictionary] = [] # [{"ratio": 0.35, "color": Color}, ...]
	var pulse_energy: float = 0.0:
		set(v):
			if not is_equal_approx(pulse_energy, v):
				pulse_energy = v
				queue_redraw()
	var symmetric_wings: bool = false # True for Boss bar (double tapered chevron!)

	func set_colors(c_l: Color, c_r: Color) -> void:
		color_left = c_l
		color_right = c_r
		queue_redraw()

	func _skew_quad(x0: float, x1: float, y0: float, y1: float, sk: float) -> PackedVector2Array:
		if symmetric_wings:
			var h_cut: float = minf((y1 - y0) * 0.45, sk)
			return PackedVector2Array([
				Vector2(x0 + h_cut, y0),
				Vector2(x1 - h_cut, y0),
				Vector2(x1, (y0 + y1) * 0.5),
				Vector2(x1 - h_cut, y1),
				Vector2(x0 + h_cut, y1),
				Vector2(x0, (y0 + y1) * 0.5),
			])
		return PackedVector2Array([
			Vector2(x0 + sk, y0),
			Vector2(x1 + sk, y0),
			Vector2(x1, y1),
			Vector2(x0, y1),
		])

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 4.0:
			return
		var sk: float = clampf(skew_px, 0.0, minf(h * 0.9, w * 0.14))
		var usable_w: float = w - sk if not symmetric_wings else w
		var ratio: float = clampf(value / maxf(max_value, 0.0001), 0.0, 1.0)

		# Grounded offset drop shadow
		var sh_pts := _skew_quad(2.0, usable_w + 2.0, 2.5, h + 2.5, sk)
		draw_colored_polygon(sh_pts, Color(0.0, 0.0, 0.0, 0.55))

		# Thick comic ink outer shell
		var outer_pts := _skew_quad(0.0, usable_w, 0.0, h, sk)
		draw_colored_polygon(outer_pts, UIKit.INK_BLACK)

		# Recessed dark trough
		var pad: float = 2.0
		var ix0: float = pad
		var ix1: float = usable_w - pad
		var iy0: float = pad
		var iy1: float = h - pad
		var iw: float = maxf(ix1 - ix0, 1.0)
		var inner_sk: float = maxf(sk - 1.0, 0.0)
		var trough := _skew_quad(ix0, ix1, iy0, iy1, inner_sk)
		draw_colored_polygon(trough, bg_color)

		# Subtle diagonal hatching inside empty trough for machined industrial texture
		var step_x: float = maxf(h * 0.95, 10.0)
		var gx: float = ix0 + step_x
		while gx < ix1 - 2.0:
			draw_line(
				Vector2(gx + inner_sk * 0.85, iy0 + 1.0),
				Vector2(gx - 2.0, iy1 - 1.0),
				Color(1.0, 1.0, 1.0, 0.045),
				1.0,
				true
			)
			gx += step_x

		# Damage delay trail (behind main fill)
		if trail_ratio > ratio + 0.004:
			var tx0: float = ix0 + iw * ratio
			var tx1: float = ix0 + iw * clampf(trail_ratio, 0.0, 1.0)
			if tx1 > tx0 + 1.0:
				var t_pts := PackedVector2Array([
					Vector2(tx0 + inner_sk, iy0),
					Vector2(tx1 + inner_sk, iy0),
					Vector2(tx1, iy1),
					Vector2(tx0, iy1),
				])
				draw_colored_polygon(t_pts, trail_color)

		# Main gradient fill (drawn with smooth 2-quad left->right color interpolation + top glossy slice)
		if ratio > 0.002:
			var fx1: float = ix0 + iw * ratio
			var c_end: Color = color_left.lerp(color_right, ratio)
			var c_boost: Color = c_end.lightened(clampf(pulse_energy * 0.35, 0.0, 0.45))
			var fill_pts: PackedVector2Array
			var fill_cols: PackedColorArray
			if symmetric_wings:
				var h_cut: float = minf((iy1 - iy0) * 0.45, inner_sk)
				var mid_y: float = (iy0 + iy1) * 0.5
				var right_top: float = maxf(ix0 + h_cut, fx1 - h_cut * ratio)
				fill_pts = PackedVector2Array([
					Vector2(ix0 + h_cut, iy0),
					Vector2(right_top, iy0),
					Vector2(fx1, mid_y),
					Vector2(right_top, iy1),
					Vector2(ix0 + h_cut, iy1),
					Vector2(ix0, mid_y),
				])
				fill_cols = PackedColorArray([color_left, c_boost, c_boost.lightened(0.22), c_boost, color_left, color_left])
			else:
				fill_pts = PackedVector2Array([
					Vector2(ix0 + inner_sk, iy0),
					Vector2(fx1 + inner_sk, iy0),
					Vector2(fx1, iy1),
					Vector2(ix0, iy1),
				])
				fill_cols = PackedColorArray([color_left, c_boost, c_boost.darkened(0.12), color_left.darkened(0.12)])
			draw_polygon(fill_pts, fill_cols)

			# Upper specular bevel slice (gives painted metallic volume, kills flat-color look)
			var gloss_y: float = lerpf(iy0, iy1, 0.38)
			if not symmetric_wings:
				var g_sk_top: float = inner_sk
				var g_sk_bot: float = inner_sk * 0.62
				var g_pts := PackedVector2Array([
					Vector2(ix0 + g_sk_top, iy0),
					Vector2(fx1 + g_sk_top, iy0),
					Vector2(fx1 + g_sk_bot, gloss_y),
					Vector2(ix0 + g_sk_bot, gloss_y),
				])
				draw_colored_polygon(g_pts, Color(1.0, 1.0, 1.0, 0.24))
				# Bright leading edge spark
				if ratio < 0.992:
					draw_line(
						Vector2(fx1 + inner_sk, iy0),
						Vector2(fx1, iy1),
						Color(1.0, 1.0, 1.0, 0.88),
						2.0,
						true
					)
			else:
				var h_cut2: float = minf((iy1 - iy0) * 0.45, inner_sk)
				draw_line(
					Vector2(ix0 + h_cut2, iy0 + 1.0),
					Vector2(maxf(ix0 + h_cut2, fx1 - h_cut2 * ratio), iy0 + 1.0),
					Color(1.0, 1.0, 1.0, 0.32),
					2.0,
					true
				)

		# Armor / meter notch dividers
		if segment_count > 1:
			for si in range(1, segment_count):
				var frac: float = float(si) / float(segment_count)
				var sx: float = ix0 + iw * frac
				draw_line(
					Vector2(sx + inner_sk, iy0),
					Vector2(sx, iy1),
					Color(0.015, 0.018, 0.032, 0.72),
					1.6,
					true
				)

		# Threshold pins (e.g., SAN 35% & 70%)
		for th in thresholds:
			var tr: float = clampf(float(th.get("ratio", 0.5)), 0.02, 0.98)
			var tc: Color = th.get("color", Color.WHITE)
			var tx: float = ix0 + iw * tr
			draw_line(Vector2(tx + inner_sk, iy0 - 2.0), Vector2(tx, iy1 + 2.0), UIKit.INK_BLACK, 4.0, true)
			draw_line(Vector2(tx + inner_sk, iy0 - 2.0), Vector2(tx, iy1 + 2.0), tc, 2.0, true)

		# Crisp outer comic outline
		draw_polyline(UIKit.closed_loop(outer_pts), UIKit.INK_BLACK, 2.2, true)


## ============================================================================
## 3. PortraitBadge: Dynamic 3-form Hero Bust with chamfered armor frame + LV tag
## ============================================================================
class PortraitBadge extends Control:
	var portrait_tex: Texture2D = null:
		set(v):
			if portrait_tex != v:
				portrait_tex = v
				queue_redraw()
	var accent_color: Color = GameData.COLOR_CYBER_CYAN:
		set(v):
			if accent_color != v:
				accent_color = v
				queue_redraw()
	var level_text: String = "1":
		set(v):
			if level_text != v:
				level_text = v
				queue_redraw()
	var xp_ratio: float = 0.0:
		set(v):
			if not is_equal_approx(xp_ratio, v):
				xp_ratio = clampf(v, 0.0, 1.0)
				queue_redraw()
	var font_ref: Font = null

	func _init() -> void:
		custom_minimum_size = Vector2(78, 84)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var box := Rect2(Vector2(2, 2), Vector2(72, 72))
		var outer := UIKit.chamfer_polygon(box, 12.0, 4.0, 12.0, 4.0)
		var sh := UIKit.chamfer_polygon(Rect2(box.position + Vector2(2, 4), box.size), 12.0, 4.0, 12.0, 4.0)
		draw_colored_polygon(sh, Color(0.0, 0.0, 0.0, 0.62))
		draw_colored_polygon(outer, UIKit.INK_BLACK)

		var inner_r := box.grow(-3.0)
		if portrait_tex != null:
			draw_texture_rect(portrait_tex, inner_r, false)
		else:
			draw_rect(inner_r, Color(0.06, 0.08, 0.14, 1.0))

		# Mask corners with thick chamfer armor bevels so image stays cleanly chamfered
		var c_tl := PackedVector2Array([box.position, box.position + Vector2(13, 0), box.position + Vector2(0, 13)])
		var c_br := PackedVector2Array([box.end, box.end + Vector2(-13, 0), box.end + Vector2(0, -13)])
		draw_colored_polygon(c_tl, UIKit.INK_BLACK)
		draw_colored_polygon(c_br, UIKit.INK_BLACK)

		# Crisp faction rim & top-left metallic corner bracket
		draw_polyline(UIKit.closed_loop(UIKit.chamfer_polygon(inner_r, 10.0, 3.0, 10.0, 3.0)), Color(accent_color.r, accent_color.g, accent_color.b, 0.85), 2.0, true)
		draw_polyline(UIKit.closed_loop(outer), UIKit.INK_BLACK, 2.8, true)

		# Integrated slim XP progress bar hugging the bottom edge of portrait
		var xp_bg := Rect2(Vector2(4, 77), Vector2(68, 5))
		draw_rect(xp_bg.grow(1.5), UIKit.INK_BLACK)
		draw_rect(xp_bg, Color(0.05, 0.07, 0.12, 0.95))
		if xp_ratio > 0.005:
			draw_rect(Rect2(xp_bg.position, Vector2(xp_bg.size.x * xp_ratio, xp_bg.size.y)), accent_color.lightened(0.15))

		# Solid skewed Level plate anchored at bottom-left corner
		var lv_r := Rect2(Vector2(0, 56), Vector2(30, 18))
		var lv_poly := UIKit.chamfer_polygon(lv_r, 0.0, 5.0, 0.0, 4.0)
		draw_colored_polygon(lv_poly, UIKit.INK_BLACK)
		draw_colored_polygon(UIKit.chamfer_polygon(lv_r.grow(-2.0), 0.0, 4.0, 0.0, 3.0), accent_color.darkened(0.22))
		if font_ref != null:
			draw_string(font_ref, Vector2(4, 69), "L" + level_text, HORIZONTAL_ALIGNMENT_LEFT, 26, 11, Color.WHITE)


## ============================================================================
## 4. TitleNavButton: Cinematic borderless chamfered menu row (Hades/Katana style)
## ============================================================================
class TitleNavButton extends Button:
	var accent_color: Color = GameData.COLOR_CYBER_CYAN
	var is_primary: bool = false
	var shortcut_tag: String = ""
	var _hover_t: float = 0.0
	var _font_ref: Font = null

	func _init(p_text: String, p_accent: Color, p_font: Font, p_primary: bool = false, p_tag: String = "") -> void:
		text = p_text
		accent_color = p_accent
		_font_ref = p_font
		is_primary = p_primary
		shortcut_tag = p_tag
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(348, 56) if p_primary else Vector2(246, 38)
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		if _font_ref != null:
			add_theme_font_override("font", _font_ref)
		add_theme_font_size_override("font_size", 20 if p_primary else 15)
		add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.94) if p_primary else Color(0.76, 0.84, 0.92, 0.90))
		add_theme_color_override("font_hover_color", Color.WHITE)
		add_theme_color_override("font_focus_color", Color.WHITE)
		add_theme_color_override("font_pressed_color", Color(0.85, 0.98, 1.0))
		# Draw text ourselves for crisp slide-out & shortcut badge alignment
		add_theme_color_override("font_color", Color(0, 0, 0, 0))
		add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
		add_theme_color_override("font_focus_color", Color(0, 0, 0, 0))
		add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
		mouse_entered.connect(func() -> void: UIKit.play_hover())

	func _process(delta: float) -> void:
		var active: bool = is_hovered() or has_focus()
		var target: float = 1.0 if active else 0.0
		if not is_equal_approx(_hover_t, target):
			_hover_t = move_toward(_hover_t, target, delta * 9.5)
			queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var shift_x: float = _hover_t * (10.0 if is_primary else 8.0)

		if is_primary:
			# Primary hero action plate: forged dark titanium with smooth vertical gradient & bottom energy edge
			var br := Rect2(Vector2(shift_x, 2), Vector2(w - 10.0, h - 4.0))
			var poly := UIKit.chamfer_polygon(br, 10.0, 2.0, 10.0, 2.0)
			var sh := UIKit.chamfer_polygon(Rect2(br.position + Vector2(2, 5), br.size), 10.0, 2.0, 10.0, 2.0)
			draw_colored_polygon(sh, Color(0.0, 0.0, 0.0, 0.68))
			draw_colored_polygon(poly, UIKit.INK_BLACK)

			var ir := br.grow(-3.0)
			var ipoly := UIKit.chamfer_polygon(ir, 8.0, 1.0, 8.0, 1.0)
			var top_c: Color = Color(
				0.07 + accent_color.r * (0.24 + _hover_t * 0.18),
				0.09 + accent_color.g * (0.28 + _hover_t * 0.20),
				0.14 + accent_color.b * (0.32 + _hover_t * 0.22),
				0.98
			)
			var bot_c: Color = Color(
				0.03 + accent_color.r * (0.10 + _hover_t * 0.10),
				0.05 + accent_color.g * (0.12 + _hover_t * 0.12),
				0.09 + accent_color.b * (0.16 + _hover_t * 0.14),
				0.98
			)
			var ipoly_cols := PackedColorArray()
			for pt in ipoly:
				var ty_g: float = clampf((pt.y - ir.position.y) / maxf(ir.size.y, 1.0), 0.0, 1.0)
				ipoly_cols.append(top_c.lerp(bot_c, ty_g))
			draw_polygon(ipoly, ipoly_cols)

			# Crisp top metallic hairline & solid glowing bottom bevel strip (no awkward left triangle!)
			draw_line(
				Vector2(ir.position.x + 8.0, ir.position.y + 1.0),
				Vector2(ir.end.x - 2.0, ir.position.y + 1.0),
				Color(1.0, 1.0, 1.0, 0.20 + _hover_t * 0.18),
				1.5,
				true
			)
			draw_line(
				Vector2(ir.position.x + 2.0, ir.end.y - 1.5),
				Vector2(ir.end.x - 8.0, ir.end.y - 1.5),
				accent_color.lightened(_hover_t * 0.22),
				3.0,
				true
			)
			draw_polyline(UIKit.closed_loop(poly), UIKit.INK_BLACK, 2.6, true)
		else:
			# Secondary nav item: completely frameless at rest -> crisp angled swipe highlight on hover!
			if _hover_t > 0.01:
				var hr := Rect2(Vector2(shift_x, 2), Vector2(w - 14.0, h - 4.0))
				var hpoly := UIKit.chamfer_polygon(hr, 8.0, 0.0, 10.0, 0.0)
				draw_colored_polygon(hpoly, Color(accent_color.r * 0.20, accent_color.g * 0.22, accent_color.b * 0.28, 0.78 * _hover_t))
				draw_line(
					Vector2(hr.position.x + 8.0, hr.end.y - 1.0),
					Vector2(hr.end.x - 10.0, hr.end.y - 1.0),
					Color(accent_color.r, accent_color.g, accent_color.b, 0.85 * _hover_t),
					2.0,
					true
				)
			# Minimal vertical anchor tick on the left
			var tick_h: float = lerpf(12.0, h - 10.0, _hover_t)
			var ty0: float = (h - tick_h) * 0.5
			draw_rect(Rect2(Vector2(shift_x + 2.0, ty0), Vector2(3.5, tick_h)), Color(accent_color.r, accent_color.g, accent_color.b, 0.45 + _hover_t * 0.55))

		if _font_ref != null:
			var fsz: int = 20 if is_primary else 15
			var tx: float = shift_x + (24.0 if is_primary else 16.0)
			var ty: float = h * 0.5 + float(fsz) * 0.36
			var txt_col: Color = Color.WHITE if (is_primary or _hover_t > 0.35) else Color(0.80, 0.87, 0.95, 0.90)
			draw_string_outline(_font_ref, Vector2(tx, ty), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 5, UIKit.INK_BLACK)
			draw_string(_font_ref, Vector2(tx, ty), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, txt_col)

			if shortcut_tag != "":
				var tag_w: float = float(shortcut_tag.length()) * 8.5 + 14.0
				var tag_r := Rect2(Vector2(w - tag_w - 18.0 + shift_x * 0.3, (h - 20.0) * 0.5), Vector2(tag_w, 20.0))
				var tpoly := UIKit.chamfer_polygon(tag_r, 4.0, 0.0, 4.0, 0.0)
				draw_colored_polygon(tpoly, Color(0.015, 0.020, 0.036, 0.86))
				draw_polyline(UIKit.closed_loop(tpoly), Color(accent_color.r, accent_color.g, accent_color.b, 0.35 + _hover_t * 0.55), 1.2, true)
				draw_string(_font_ref, Vector2(tag_r.position.x, tag_r.position.y + 14.0), shortcut_tag, HORIZONTAL_ALIGNMENT_CENTER, tag_w, 11, accent_color.lerp(Color.WHITE, 0.35))


## ============================================================================
## 5. ActionButton: Solid forged comic-industrial button (100% native Godot text!)
## ============================================================================
class ActionButton extends Button:
	var accent_color: Color = GameData.COLOR_CYBER_CYAN

	static func _make_box(bg: Color, border: Color, bottom_edge: Color, cut: int, pad_h: float, pad_v: float, pressed_shift: bool = false, glow_col: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 2 if pressed_shift else 4
		sb.corner_radius_top_left = cut
		sb.corner_radius_bottom_right = cut
		sb.corner_radius_top_right = 2
		sb.corner_radius_bottom_left = 2
		sb.corner_detail = 1 # Crisp 45-degree forged bevel corners
		sb.content_margin_left = pad_h
		sb.content_margin_right = pad_h
		sb.content_margin_top = pad_v + (2.0 if pressed_shift else 0.0)
		sb.content_margin_bottom = maxf(pad_v - (2.0 if pressed_shift else 0.0), 2.0)
		if glow_col.a > 0.01:
			sb.shadow_color = glow_col
			sb.shadow_size = 8
			sb.shadow_offset = Vector2(0, 2)
		else:
			sb.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
			sb.shadow_size = 4
			sb.shadow_offset = Vector2(0, 3)
		# Use bottom_edge color as crisp bottom highlight when highlighted
		if bottom_edge.a > 0.01:
			sb.border_color = bottom_edge
		return sb

	func _init(p_text: String, p_accent: Color, p_font: Font, min_sz: Vector2 = Vector2(200, 44), font_sz: int = 14) -> void:
		text = p_text
		accent_color = p_accent
		custom_minimum_size = min_sz
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var cut: int = clampi(int(round(min_sz.y * 0.20)), 5, 10)
		var pad_h: float = 14.0 if min_sz.x >= 120.0 else 8.0
		var pad_v: float = 6.0 if min_sz.y >= 36.0 else 3.0

		# Forged solid dark titanium + faction-tinted surface (clean, balanced, zero awkward wedges!)
		var bg_norm := Color(
			0.065 + accent_color.r * 0.14,
			0.078 + accent_color.g * 0.15,
			0.112 + accent_color.b * 0.17,
			0.97
		)
		var bg_hov := Color(
			0.095 + accent_color.r * 0.30,
			0.112 + accent_color.g * 0.32,
			0.155 + accent_color.b * 0.34,
			0.99
		)
		var bg_press := Color(
			0.045 + accent_color.r * 0.18,
			0.055 + accent_color.g * 0.20,
			0.085 + accent_color.b * 0.22,
			0.99
		)
		var bg_dis := Color(0.050, 0.056, 0.075, 0.78)

		var rim_norm := Color(accent_color.r * 0.58, accent_color.g * 0.62, accent_color.b * 0.68, 0.78)
		var rim_hov := accent_color.lightened(0.18)
		var rim_dis := Color(0.22, 0.26, 0.34, 0.45)

		add_theme_stylebox_override("normal", _make_box(bg_norm, UIKit.INK_BLACK, rim_norm, cut, pad_h, pad_v, false))
		add_theme_stylebox_override("hover", _make_box(bg_hov, UIKit.INK_BLACK, rim_hov, cut, pad_h, pad_v, false, Color(accent_color.r, accent_color.g, accent_color.b, 0.35)))
		add_theme_stylebox_override("pressed", _make_box(bg_press, UIKit.INK_BLACK, rim_hov, cut, pad_h, pad_v, true))
		add_theme_stylebox_override("focus", _make_box(bg_hov, UIKit.INK_BLACK, rim_hov, cut, pad_h, pad_v, false, Color(accent_color.r, accent_color.g, accent_color.b, 0.42)))
		add_theme_stylebox_override("disabled", _make_box(bg_dis, UIKit.INK_BLACK, rim_dis, cut, pad_h, pad_v, false))

		if p_font != null:
			add_theme_font_override("font", p_font)
		add_theme_font_size_override("font_size", font_sz)
		add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 1.0))
		add_theme_color_override("font_hover_color", Color.WHITE)
		add_theme_color_override("font_focus_color", Color.WHITE)
		add_theme_color_override("font_pressed_color", Color(0.86, 0.97, 1.0, 1.0))
		add_theme_color_override("font_disabled_color", Color(0.46, 0.52, 0.60, 0.78))
		add_theme_color_override("font_outline_color", UIKit.INK_BLACK)
		add_theme_constant_override("outline_size", 3)
		mouse_entered.connect(func() -> void: UIKit.play_hover())


## ============================================================================
## 6. WeaponSlotCard: Sleek chamfered sidearm badge (no wireframe box!)
## ============================================================================
class WeaponSlotCard extends Button:
	var accent_color: Color = GameData.COLOR_CYBER_CYAN
	var is_active_slot: bool = false
	var key_num: String = "1"
	var short_label: String = ""
	var weapon_tex: Texture2D = null
	var _font_ref: Font = null

	func _init(p_key: String, p_name: String, p_tex: Texture2D, p_accent: Color, p_active: bool, p_font: Font) -> void:
		key_num = p_key
		short_label = p_name
		weapon_tex = p_tex
		accent_color = p_accent
		is_active_slot = p_active
		_font_ref = p_font
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(78, 38)
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		mouse_entered.connect(func() -> void:
			UIKit.play_hover(-2.0)
			queue_redraw()
		)
		mouse_exited.connect(func() -> void: queue_redraw())

	func _draw() -> void:
		var y_off: float = -2.0 if is_active_slot else 0.0
		var r := Rect2(Vector2(0, y_off), Vector2(size.x, size.y))
		var poly := UIKit.chamfer_polygon(r, 7.0, 2.0, 7.0, 2.0)
		draw_colored_polygon(poly, UIKit.INK_BLACK)

		var ir := r.grow(-2.0)
		var ipoly := UIKit.chamfer_polygon(ir, 5.5, 1.0, 5.5, 1.0)
		var bg: Color
		if is_active_slot:
			bg = Color(accent_color.r * 0.24, accent_color.g * 0.28, accent_color.b * 0.34, 0.94)
		elif is_hovered():
			bg = Color(0.08, 0.11, 0.17, 0.88)
		else:
			bg = Color(0.025, 0.032, 0.056, 0.72)
		draw_colored_polygon(ipoly, bg)

		# Weapon silhouette icon
		if weapon_tex != null:
			var icon_r := Rect2(Vector2(14, y_off + 3), Vector2(size.x - 18, 20))
			var mod: Color = Color(1.12, 1.12, 1.16, 1.0) if is_active_slot else Color(0.68, 0.74, 0.82, 0.72)
			draw_texture_rect(weapon_tex, icon_r, false, mod)

		# Bottom active laser strip
		if is_active_slot:
			draw_line(
				Vector2(ir.position.x + 2.0, ir.end.y - 1.5),
				Vector2(ir.end.x - 6.0, ir.end.y - 1.5),
				accent_color,
				2.5,
				true
			)

		# Compact solid keycap badge at top-left
		var kr := Rect2(Vector2(2, y_off + 2), Vector2(14, 14))
		draw_rect(kr, accent_color if is_active_slot else Color(0.14, 0.18, 0.26, 0.90))
		if _font_ref != null:
			draw_string(_font_ref, Vector2(2, y_off + 13), key_num, HORIZONTAL_ALIGNMENT_CENTER, 14, 10, UIKit.INK_BLACK if is_active_slot else Color(0.75, 0.84, 0.94))
			draw_string(_font_ref, Vector2(4, y_off + 33), short_label, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8, 9, Color.WHITE if is_active_slot else Color(0.56, 0.64, 0.74))

		draw_polyline(UIKit.closed_loop(poly), UIKit.INK_BLACK, 2.0, true)
