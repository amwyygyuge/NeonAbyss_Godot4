class_name VfxLayer
extends Node2D

## Multi-layered high-impact VFX engine:
## - Ground decals (cyber-blood splatters, scorch marks, rain ripples)
## - Additive Bloom Glow layer (directional streak sparks, glitch cubes, arc lightning, muzzle flashes, shockwaves, neon lights, lasers, tentacles, cyber-katana slash arcs, real sprite dash afterimages)
## - Crisp foreground pop-in damage numbers

var _sparks: Array[Dictionary] = []
var _glitch_cubes: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _whips: Array[Dictionary] = []
var _slashes: Array[Dictionary] = []
var _afterimages: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _arcs: Array[Dictionary] = []
var _glows: Array[Dictionary] = []
var _decals: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []
var _texts: Array[Dictionary] = []

var _font: Font = null
var _decal_node: _VfxDecalCanvas = null
var _glow_node: _VfxAdditiveCanvas = null
var _ripple_timer: float = 0.0

func _ready() -> void:
	z_index = 48
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "Noto Sans CJK SC", "Arial"])
	sf.font_weight = 800
	_font = sf

	_decal_node = _VfxDecalCanvas.new()
	_decal_node.owner_layer = self
	_decal_node.z_index = -18
	_decal_node.z_as_relative = false
	add_child(_decal_node)

	_glow_node = _VfxAdditiveCanvas.new()
	_glow_node.owner_layer = self
	_glow_node.z_index = 42
	_glow_node.z_as_relative = false
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow_node.material = add_mat
	add_child(_glow_node)

func clear_all() -> void:
	_sparks.clear()
	_glitch_cubes.clear()
	_rings.clear()
	_beams.clear()
	_whips.clear()
	_slashes.clear()
	_afterimages.clear()
	_flashes.clear()
	_arcs.clear()
	_glows.clear()
	_decals.clear()
	_ripples.clear()
	_texts.clear()
	_redraw_all()

func spawn_burst(pos: Vector2, color: Color, count: int = 10, speed_min: float = 90.0, speed_max: float = 300.0, size: float = 4.0) -> void:
	if _sparks.size() > 520:
		return
	for i in range(count):
		var ang: float = randf() * TAU
		var spd: float = randf_range(speed_min, speed_max)
		var life: float = randf_range(0.18, 0.44)
		_sparks.append({
			"pos": pos,
			"vel": Vector2.from_angle(ang) * spd,
			"color": color,
			"life": life,
			"max_life": life,
			"size": randf_range(size * 0.7, size * 1.4),
			"streak": randf_range(1.6, 3.2),
		})

func spawn_directional_sparks(pos: Vector2, dir: Vector2, color: Color, count: int = 10, spread: float = 0.65, speed_min: float = 180.0, speed_max: float = 460.0) -> void:
	if _sparks.size() > 540:
		return
	var base_ang: float = dir.angle()
	for i in range(count):
		var ang: float = base_ang + randf_range(-spread, spread)
		var spd: float = randf_range(speed_min, speed_max)
		var life: float = randf_range(0.14, 0.34)
		_sparks.append({
			"pos": pos,
			"vel": Vector2.from_angle(ang) * spd,
			"color": color,
			"life": life,
			"max_life": life,
			"size": randf_range(2.2, 4.4),
			"streak": randf_range(2.6, 4.8),
		})

func spawn_glitch_cubes(pos: Vector2, color: Color, count: int = 8) -> void:
	if _glitch_cubes.size() > 200:
		return
	for i in range(count):
		var ang: float = randf() * TAU
		var spd: float = randf_range(70.0, 260.0)
		var life: float = randf_range(0.22, 0.52)
		_glitch_cubes.append({
			"pos": pos + Vector2(randf_range(-8, 8), randf_range(-8, 8)),
			"vel": Vector2.from_angle(ang) * spd,
			"color": color,
			"life": life,
			"max_life": life,
			"size": randf_range(4.0, 10.0),
			"rot": randf() * TAU,
		})

func spawn_muzzle_flash(pos: Vector2, dir: Vector2, color: Color, scale_mult: float = 1.0) -> void:
	_flashes.append({
		"pos": pos,
		"angle": dir.angle(),
		"color": color,
		"scale": scale_mult,
		"life": 0.085,
		"max_life": 0.085,
	})
	spawn_glow(pos, color, 44.0 * scale_mult, 0.10, 0.45)

func spawn_arc_lightning(from_pos: Vector2, to_pos: Vector2, color: Color, segments: int = 7, jitter: float = 18.0, duration: float = 0.16) -> void:
	var pts := PackedVector2Array()
	pts.append(from_pos)
	var diff: Vector2 = to_pos - from_pos
	var perp: Vector2 = Vector2(-diff.y, diff.x).normalized()
	for i in range(1, segments):
		var u: float = float(i) / float(segments)
		var mid: Vector2 = from_pos.lerp(to_pos, u) + perp * randf_range(-jitter, jitter)
		pts.append(mid)
	pts.append(to_pos)
	_arcs.append({
		"pts": pts,
		"color": color,
		"life": duration,
		"max_life": duration,
	})

func spawn_glow(pos: Vector2, color: Color, radius: float, duration: float = 0.25, alpha: float = 0.35) -> void:
	if _glows.size() > 90:
		_glows.pop_front()
	_glows.append({
		"pos": pos,
		"color": color,
		"radius": radius,
		"alpha": alpha,
		"life": duration,
		"max_life": duration,
	})

func spawn_decal(pos: Vector2, color: Color, radius: float = 22.0) -> void:
	if _decals.size() > 55:
		_decals.pop_front()
	var blobs: Array[Dictionary] = []
	for i in range(5):
		blobs.append({
			"off": Vector2.from_angle(randf() * TAU) * randf_range(0.0, radius * 0.72),
			"r": randf_range(radius * 0.28, radius * 0.78),
		})
	_decals.append({
		"pos": pos,
		"color": color,
		"blobs": blobs,
		"life": 12.0,
		"max_life": 12.0,
	})

func spawn_ring(pos: Vector2, start_r: float, end_r: float, color: Color, duration: float = 0.28, width: float = 4.0) -> void:
	_rings.append({
		"pos": pos,
		"r0": start_r,
		"r1": end_r,
		"color": color,
		"life": duration,
		"max_life": duration,
		"width": width,
	})

func spawn_beam(from_pos: Vector2, to_pos: Vector2, color: Color, width: float = 22.0, duration: float = 0.26) -> void:
	_beams.append({
		"a": from_pos,
		"b": to_pos,
		"color": color,
		"width": width,
		"life": duration,
		"max_life": duration,
	})
	spawn_arc_lightning(from_pos, to_pos, GameData.COLOR_CYBER_CYAN, 14, 22.0, duration * 0.85)
	spawn_glow(from_pos, color, 90.0, duration, 0.55)
	spawn_glow(from_pos.lerp(to_pos, 0.5), color, 110.0, duration, 0.32)

func spawn_tentacle_whip(from_pos: Vector2, to_pos: Vector2, color: Color, duration: float = 0.28) -> void:
	var mid: Vector2 = (from_pos + to_pos) * 0.5
	var dir: Vector2 = (to_pos - from_pos).normalized()
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var bend: float = randf_range(-62.0, 62.0)
	_whips.append({
		"a": from_pos,
		"c": mid + perp * bend,
		"b": to_pos,
		"color": color,
		"life": duration,
		"max_life": duration,
	})
	spawn_glow(to_pos, GameData.COLOR_ABYSS_GREEN, 58.0, 0.22, 0.45)

func spawn_slash_arc(
	center: Vector2,
	angle: float,
	radius: float,
	arc_rad: float,
	swing_sign: float,
	color: Color,
	accent: Color = Color(1.0, 0.18, 0.62, 1.0),
	duration: float = 0.22
) -> void:
	_slashes.append({
		"pos": center,
		"angle": angle,
		"radius": radius,
		"arc": arc_rad,
		"sign": swing_sign,
		"color": color,
		"accent": accent,
		"life": duration,
		"max_life": duration,
	})
	spawn_glow(center + Vector2.from_angle(angle) * (radius * 0.55), color, radius * 0.9, duration, 0.42)

func spawn_afterimage(pos: Vector2, angle: float, color: Color, sprite_snap: Dictionary = {}) -> void:
	_afterimages.append({
		"pos": pos,
		"angle": angle,
		"color": color,
		"snap": sprite_snap,
		"life": 0.24,
		"max_life": 0.24,
	})
	spawn_glitch_cubes(pos, color, 2)

func spawn_text(pos: Vector2, text: String, color: Color, is_crit: bool = false) -> void:
	if _texts.size() > 75:
		_texts.pop_front()
	_texts.append({
		"pos": pos + Vector2(randf_range(-14.0, 14.0), -18.0),
		"vel": Vector2(randf_range(-24.0, 24.0), -78.0 if is_crit else -52.0),
		"text": text,
		"color": color,
		"size": 26 if is_crit else 16,
		"life": 0.68 if is_crit else 0.50,
		"max_life": 0.68 if is_crit else 0.50,
		"crit": is_crit,
	})

func spawn_ambient_rain_ripple(center: Vector2) -> void:
	if _ripples.size() > 26:
		return
	var p: Vector2 = center + Vector2(randf_range(-560.0, 560.0), randf_range(-340.0, 340.0))
	var c: Color = GameData.COLOR_CYBER_CYAN if randf() < 0.65 else GameData.COLOR_ABYSS_PURPLE
	_ripples.append({"pos": p, "r": 2.0, "max_r": randf_range(12.0, 24.0), "color": c, "life": 0.42, "max_life": 0.42})

func step_vfx(delta: float, cam_center: Vector2) -> void:
	_ripple_timer -= delta
	if _ripple_timer <= 0.0:
		_ripple_timer = 0.075
		spawn_ambient_rain_ripple(cam_center)

	for i in range(_sparks.size() - 1, -1, -1):
		var p: Dictionary = _sparks[i]
		p["life"] = float(p["life"]) - delta
		if float(p["life"]) <= 0.0:
			_sparks.remove_at(i)
		else:
			p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * delta
			p["vel"] = Vector2(p["vel"]) * (1.0 - minf(delta * 5.8, 0.92))

	for i in range(_glitch_cubes.size() - 1, -1, -1):
		var g: Dictionary = _glitch_cubes[i]
		g["life"] = float(g["life"]) - delta
		if float(g["life"]) <= 0.0:
			_glitch_cubes.remove_at(i)
		else:
			g["pos"] = Vector2(g["pos"]) + Vector2(g["vel"]) * delta
			g["vel"] = Vector2(g["vel"]) * (1.0 - minf(delta * 4.2, 0.9))

	for arr in [_rings, _beams, _whips, _slashes, _afterimages, _flashes, _arcs, _glows, _decals, _ripples]:
		for i in range(arr.size() - 1, -1, -1):
			var item: Dictionary = arr[i]
			item["life"] = float(item["life"]) - delta
			if float(item["life"]) <= 0.0:
				arr.remove_at(i)

	for i in range(_texts.size() - 1, -1, -1):
		var t: Dictionary = _texts[i]
		t["life"] = float(t["life"]) - delta
		if float(t["life"]) <= 0.0:
			_texts.remove_at(i)
		else:
			t["pos"] = Vector2(t["pos"]) + Vector2(t["vel"]) * delta
			t["vel"] = Vector2(t["vel"]) * (1.0 - minf(delta * 3.5, 0.85))

	_redraw_all()

func _redraw_all() -> void:
	queue_redraw()
	if _decal_node != null:
		_decal_node.queue_redraw()
	if _glow_node != null:
		_glow_node.queue_redraw()

func _draw() -> void:
	if _font == null:
		return
	for item in _texts:
		var life: float = float(item["life"])
		var max_life: float = float(item["max_life"])
		var age: float = max_life - life
		var t: float = clampf(life / max_life, 0.0, 1.0)
		var col: Color = item["color"]
		col.a = minf(t * 1.6, 1.0)
		var pop: float = 1.38 if (bool(item["crit"]) and age < 0.09) else 1.0
		var sz: int = int(float(item["size"]) * pop)
		var pos: Vector2 = item["pos"]
		var txt: String = str(item["text"])
		draw_string(_font, pos + Vector2(2.0, 2.0), txt, HORIZONTAL_ALIGNMENT_CENTER, -1, sz, Color(0.0, 0.0, 0.0, col.a * 0.92))
		draw_string(_font, pos + Vector2(-1.5, -1.5), txt, HORIZONTAL_ALIGNMENT_CENTER, -1, sz, Color(0.0, 0.0, 0.0, col.a * 0.7))
		draw_string(_font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, -1, sz, col)

func _draw_decals(canvas: CanvasItem) -> void:
	for d in _decals:
		var t: float = clampf(float(d["life"]) / float(d["max_life"]), 0.0, 1.0)
		var alpha: float = minf(t * 2.5, 1.0) * 0.34
		var col: Color = d["color"]
		var base_p: Vector2 = d["pos"]
		for b in d["blobs"]:
			canvas.draw_circle(base_p + Vector2(b["off"]), float(b["r"]), Color(col.r * 0.55, col.g * 0.55, col.b * 0.65, alpha))
	for rp in _ripples:
		var t: float = 1.0 - float(rp["life"]) / float(rp["max_life"])
		var r: float = lerpf(2.0, float(rp["max_r"]), t)
		var c: Color = rp["color"]
		c.a = (1.0 - t) * 0.26
		canvas.draw_arc(rp["pos"], r, 0.0, TAU, 18, c, 1.2)

func _draw_additive(canvas: CanvasItem) -> void:
	# 1. Soft radial neon lights
	for gl in _glows:
		var t: float = clampf(float(gl["life"]) / float(gl["max_life"]), 0.0, 1.0)
		var c: Color = gl["color"]
		var rad: float = float(gl["radius"]) * (0.75 + 0.35 * t)
		var a: float = float(gl["alpha"]) * t
		canvas.draw_circle(gl["pos"], rad, Color(c.r, c.g, c.b, a * 0.22))
		canvas.draw_circle(gl["pos"], rad * 0.58, Color(c.r, c.g, c.b, a * 0.42))
		canvas.draw_circle(gl["pos"], rad * 0.25, Color(1.0, 1.0, 1.0, a * 0.45))

	# 2. Dash afterimages (real dash silhouette ghost when snapshot available!)
	for a in _afterimages:
		var t: float = float(a["life"]) / float(a["max_life"])
		var col: Color = a["color"]
		var pos: Vector2 = a["pos"]
		var snap: Dictionary = a.get("snap", {})
		if not snap.is_empty() and snap.get("texture") != null:
			var tex: Texture2D = snap["texture"] as Texture2D
			var hf: int = maxi(int(snap.get("hframes", 1)), 1)
			var vf: int = maxi(int(snap.get("vframes", 1)), 1)
			var fr: int = int(snap.get("frame", 0))
			var cw: float = float(tex.get_width()) / float(hf)
			var ch: float = float(tex.get_height()) / float(vf)
			var src_rect := Rect2(float(fr % hf) * cw, float(fr / hf) * ch, cw, ch)
			var sc: Vector2 = snap.get("scale", Vector2.ONE)
			var off: Vector2 = snap.get("offset", Vector2.ZERO)
			var draw_w: float = cw * sc.x
			var draw_h: float = ch * sc.y
			var flip_h: bool = bool(snap.get("flip_h", false))
			var dst_rect := Rect2(pos + off - Vector2(draw_w * 0.5, draw_h * 0.5), Vector2(draw_w, draw_h))
			if flip_h:
				dst_rect.position.x += draw_w
				dst_rect.size.x = -draw_w
			canvas.draw_texture_rect_region(tex, dst_rect, src_rect, Color(col.r, col.g, col.b, t * 0.52))
		else:
			canvas.draw_circle(pos, 26.0 * (0.65 + 0.35 * t), Color(col.r, col.g, col.b, t * 0.25))
			canvas.draw_arc(pos, 18.0 * (1.2 - 0.3 * t), 0.0, TAU, 20, Color(col.r, col.g, col.b, t * 0.72), 2.5)

	# 2b. Cyber Katana Neon Slash Arcs (multi-layered crescent sweep)
	for sl in _slashes:
		var t: float = clampf(float(sl["life"]) / float(sl["max_life"]), 0.0, 1.0)
		var prog: float = 1.0 - t
		var pos: Vector2 = sl["pos"]
		var ang: float = float(sl["angle"])
		var rad: float = float(sl["radius"]) * (0.86 + 0.22 * prog)
		var half_arc: float = float(sl["arc"]) * 0.5
		var col: Color = sl["color"]
		var acc: Color = sl["accent"]
		var a0: float = ang - half_arc
		var a1: float = ang + half_arc
		var segs: int = 20
		var outer_pts := PackedVector2Array()
		var inner_pts := PackedVector2Array()
		var core_pts := PackedVector2Array()
		for i in range(segs + 1):
			var u: float = float(i) / float(segs)
			var cur_a: float = lerpf(a0, a1, u)
			var taper: float = sin(u * PI)
			var thick: float = (34.0 * taper) * (0.45 + 0.65 * t)
			var dir_v := Vector2.from_angle(cur_a)
			outer_pts.append(pos + dir_v * (rad + thick * 0.35))
			inner_pts.append(pos + dir_v * maxf(rad - thick * 0.85, 8.0))
			core_pts.append(pos + dir_v * rad)
		var poly := PackedVector2Array()
		for p in outer_pts:
			poly.append(p)
		for i in range(inner_pts.size() - 1, -1, -1):
			poly.append(inner_pts[i])
		canvas.draw_colored_polygon(poly, Color(acc.r, acc.g, acc.b, 0.34 * t))
		canvas.draw_polyline(core_pts, Color(col.r, col.g, col.b, 0.90 * t), 13.0 * t)
		canvas.draw_polyline(core_pts, Color(1.0, 1.0, 1.0, 0.96 * t), 4.2 * t)

	# 3. Muzzle flashes (starburst + directional cone)
	for fl in _flashes:
		var t: float = float(fl["life"]) / float(fl["max_life"])
		var pos: Vector2 = fl["pos"]
		var dir: Vector2 = Vector2.from_angle(float(fl["angle"]))
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var sc: float = float(fl["scale"]) * (0.6 + 0.55 * t)
		var col: Color = fl["color"]
		canvas.draw_circle(pos, 20.0 * sc, Color(col.r, col.g, col.b, 0.42 * t))
		canvas.draw_line(pos - dir * 8.0 * sc, pos + dir * 32.0 * sc, Color(col.r, col.g, col.b, 0.9 * t), 6.0 * sc)
		canvas.draw_line(pos - perp * 16.0 * sc, pos + perp * 16.0 * sc, Color(1.0, 1.0, 1.0, 0.9 * t), 3.2 * sc)
		canvas.draw_circle(pos + dir * 4.0 * sc, 7.0 * sc, Color(1.0, 1.0, 1.0, t))

	# 4. Rail lasers (3-layer intense bloom)
	for b in _beams:
		var t: float = float(b["life"]) / float(b["max_life"])
		var col: Color = b["color"]
		var w: float = float(b["width"]) * (0.35 + 0.65 * t)
		canvas.draw_line(b["a"], b["b"], Color(col.r, col.g, col.b, 0.28 * t), w * 3.1)
		canvas.draw_line(b["a"], b["b"], Color(col.r, col.g, col.b, 0.85 * t), w * 1.25)
		canvas.draw_line(b["a"], b["b"], Color(1.0, 1.0, 1.0, t), maxf(w * 0.42, 3.0))

	# 5. Eldritch tentacle whips
	for w in _whips:
		var t: float = float(w["life"]) / float(w["max_life"])
		var col: Color = w["color"]
		var pa: Vector2 = w["a"]
		var pc: Vector2 = w["c"]
		var pb: Vector2 = w["b"]
		var pts := PackedVector2Array()
		for s in range(11):
			var u: float = float(s) / 10.0
			pts.append(pa.lerp(pc, u).lerp(pc.lerp(pb, u), u))
		canvas.draw_polyline(pts, Color(col.r, col.g, col.b, 0.36 * t), 18.0 * t)
		canvas.draw_polyline(pts, Color(col.r, col.g, col.b, 0.95 * t), 7.5 * t)
		canvas.draw_polyline(pts, Color(0.49, 1.0, 0.0, 0.75 * t), 2.5 * t)
		canvas.draw_circle(pb, 16.0 * t, Color(0.49, 1.0, 0.0, 0.75 * t))

	# 6. Jagged arc lightning bolts
	for arc in _arcs:
		var t: float = float(arc["life"]) / float(arc["max_life"])
		var c: Color = arc["color"]
		var pts: PackedVector2Array = arc["pts"]
		canvas.draw_polyline(pts, Color(c.r, c.g, c.b, 0.42 * t), 7.5 * t)
		canvas.draw_polyline(pts, Color(1.0, 1.0, 1.0, 0.95 * t), 2.4 * t)

	# 7. Expanding neon shockwaves
	for r in _rings:
		var t: float = 1.0 - float(r["life"]) / float(r["max_life"])
		var rad: float = lerpf(float(r["r0"]), float(r["r1"]), 1.0 - pow(1.0 - t, 2.4))
		var col: Color = r["color"]
		var a: float = (1.0 - t)
		canvas.draw_arc(r["pos"], rad, 0.0, TAU, 36, Color(col.r, col.g, col.b, a * 0.35), float(r["width"]) * 2.4 * a)
		canvas.draw_arc(r["pos"], rad, 0.0, TAU, 36, Color(col.r, col.g, col.b, a * 0.95), float(r["width"]) * a)

	# 8. Directional streak sparks
	for p in _sparks:
		var t: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var col: Color = p["color"]
		var pos: Vector2 = p["pos"]
		var vel: Vector2 = p["vel"]
		var sz: float = float(p["size"]) * (0.35 + 0.65 * t)
		var streak_vec: Vector2 = vel * 0.022 * float(p["streak"])
		if streak_vec.length() > 38.0:
			streak_vec = streak_vec.normalized() * 38.0
		canvas.draw_line(pos, pos - streak_vec, Color(col.r, col.g, col.b, t * 0.85), sz * 1.4)
		canvas.draw_line(pos, pos - streak_vec * 0.55, Color(1.0, 1.0, 1.0, t * 0.95), maxf(sz * 0.55, 1.2))
		canvas.draw_circle(pos, sz * 0.65, Color(1.0, 1.0, 1.0, t))

	# 9. Glitch pixel cubes
	for g in _glitch_cubes:
		var t: float = clampf(float(g["life"]) / float(g["max_life"]), 0.0, 1.0)
		var col: Color = g["color"]
		var sz: float = float(g["size"]) * (0.4 + 0.6 * t)
		var pos: Vector2 = g["pos"]
		canvas.draw_rect(Rect2(pos - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), Color(col.r, col.g, col.b, t * 0.85))
		canvas.draw_rect(Rect2(pos - Vector2(sz * 0.25, sz * 0.25), Vector2(sz * 0.5, sz * 0.5)), Color(1.0, 1.0, 1.0, t * 0.8))

class _VfxDecalCanvas extends Node2D:
	var owner_layer: VfxLayer = null
	func _draw() -> void:
		if owner_layer != null:
			owner_layer._draw_decals(self)

class _VfxAdditiveCanvas extends Node2D:
	var owner_layer: VfxLayer = null
	func _draw() -> void:
		if owner_layer != null:
			owner_layer._draw_additive(self)
