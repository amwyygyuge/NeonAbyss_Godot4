class_name Vfx3DLayer
extends Node3D

## Full 2.5D Diorama VFX Engine:
## - Dynamic OmniLight3D pool (explosions, muzzle flashes, lasers truly illuminate wet PBR floor & smoke!)
## - Lit billowing volumetric smoke clouds (shaded Sprite3D catching warm explosion glow)
## - Persistent ground Decals (molten cracked scorch craters with cooling embers, splatter, wet footprints)
## - Bouncing 3D physical debris chunks that settle and remain scattered on the arena floor
## - 3D shockwave rings, sparks, glitch cubes, rail laser beams, eldritch whips, arc lightning & dash afterimages
## - Crisp 2D screen-projected floating combat damage text overlay

const S: float = Arena3DStage.WORLD_SCALE
const DECAL_MAX: int = 86
const DECAL_FADE_TIME: float = 0.6
const DEBRIS_MAX: int = 84
const DEBRIS_LINGER: float = 4.0
const DEBRIS_FADE_TIME: float = 0.7

## 爆炸/烟雾/光束是 overdraw 主力：数量封顶与无光照 smoke 共同换取
## 60fps 预算，视觉层次仍靠核心火焰、冲击环与碎片保留。
const EXPLOSION_FLAME_MIN: int = 3
const EXPLOSION_FLAME_MAX: int = 6
const EXPLOSION_SMOKE_MIN: int = 4
const EXPLOSION_SMOKE_MAX: int = 7
const SMOKE_HARD_CAP: int = 48
const BEAM_SHOCK_RING_COUNT: int = 3
const BEAM_ARC_STRANDS: int = 1

var camera_ref: Camera3D = null

var _tex_scorch: Texture2D = null
var _tex_scorch_em: Texture2D = null
var _tex_splatter: Texture2D = null
var _tex_footprint: Texture2D = null
var _tex_smoke: Texture2D = null
var _tex_flame: Texture2D = null
var _tex_debris: Texture2D = null
var _tex_muzzle_pulse: Texture2D = null
var _tex_muzzle_shotgun: Texture2D = null
var _tex_impact_star: Texture2D = null
var _tex_slash_brush: Texture2D = null

var _lights: Array[Dictionary] = []
## Web 用贴地光晕精灵替代临时 OmniLight：Compatibility 下每多一盏灯都是全场逐像素成本，
## 而且灯数变化会触发着色器变体编译（切枪/首次拾取那样的一顿）。
var _glow_sprites: Array[Dictionary] = []
var _glow_tex: Texture2D = null
var _glow_compat: bool = false
var _smokes: Array[Dictionary] = []
var _flames: Array[Dictionary] = []
var _decals: Array[Dictionary] = []
var _debris: Array[Dictionary] = []
var _shells: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _vrings: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _slashes: Array[Dictionary] = []
var _fx_sprites: Array[Dictionary] = []
var _cuts: Array[Dictionary] = []
var _ring_pool: Array[MeshInstance3D] = []
var _cut_pool: Array[MeshInstance3D] = []
var _beam_pool: Array[Dictionary] = []
var _decal_pool: Array[Decal] = []
var _light_pool: Array[OmniLight3D] = []
var _slash_mesh_cache: Dictionary = {}
var _afterimages: Array[Dictionary] = []
var _texts: Array[Dictionary] = []

var _line_mesh: ImmediateMesh = null
var _line_inst: MeshInstance3D = null
var _arcs: Array[Dictionary] = []
var _whips: Array[Dictionary] = []
var _tracers: Array[Dictionary] = []

var _spark_mm: MultiMeshInstance3D = null
var _shell_mesh: BoxMesh = null
var _debris_mesh_box: BoxMesh = null
var _debris_mesh_cyl: CylinderMesh = null
var _ring_mesh: TorusMesh = null
var _unit_box: BoxMesh = null
var _tint_mat: ShaderMaterial = null
var _slash_mat: ShaderMaterial = null
var _glow_mat: ShaderMaterial = null
var _shell_mats: Dictionary = {}
var _text_layer: CanvasLayer = null
var _text_canvas: _Vfx3DTextOverlay = null
var _font: Font = null


func _ready() -> void:
	_tex_scorch = _load_tex("res://assets/textures/vfx/decal_scorch.png")
	_tex_scorch_em = _load_tex("res://assets/textures/vfx/decal_scorch_emission.png")
	_tex_splatter = _load_tex("res://assets/textures/vfx/decal_splatter.png")
	_tex_footprint = _load_tex("res://assets/textures/vfx/decal_footprint.png")
	_tex_smoke = _load_tex("res://assets/textures/vfx/smoke_dark_puff.png")
	if _tex_smoke == null:
		_tex_smoke = _load_tex("res://assets/textures/vfx/smoke_puff.png")
	_tex_flame = _load_tex("res://assets/textures/vfx/flame_tongue.png")
	_tex_debris = _load_tex("res://assets/textures/vfx/debris_parts.png")
	_tex_muzzle_pulse = _load_tex("res://assets/textures/vfx/vfx_muzzle_pulse.png")
	_tex_muzzle_shotgun = _load_tex("res://assets/textures/vfx/vfx_muzzle_shotgun.png")
	_tex_impact_star = _load_tex("res://assets/textures/vfx/vfx_impact_star.png")
	_tex_slash_brush = _load_tex("res://assets/textures/vfx/vfx_slash_brush.png")

	_glow_compat = OS.has_feature("web") or RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_font = FontLibrary.ui_font(FontLibrary.Weight.BOLD)

	_debris_mesh_box = BoxMesh.new()
	_debris_mesh_box.size = Vector3(0.18, 0.08, 0.14)
	_debris_mesh_cyl = CylinderMesh.new()
	_debris_mesh_cyl.top_radius = 0.055
	_debris_mesh_cyl.bottom_radius = 0.055
	_debris_mesh_cyl.height = 0.22
	_shell_mesh = BoxMesh.new()
	_shell_mesh.size = Vector3(0.036, 0.036, 0.095)

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.88
	_ring_mesh.outer_radius = 1.0
	_ring_mesh.rings = 32
	_ring_mesh.ring_segments = 6

	# 所有环/斩线/光束共享一个加色材质与单位网格；每个实例用 instance tint 携带颜色。
	var tint_shader := load("res://shaders/vfx_tint_add.gdshader") as Shader
	if tint_shader != null:
		_tint_mat = ShaderMaterial.new()
		_tint_mat.shader = tint_shader
		_tint_mat.set_shader_parameter("textured", false)
		if _tex_slash_brush != null:
			_slash_mat = ShaderMaterial.new()
			_slash_mat.shader = tint_shader
			_slash_mat.set_shader_parameter("textured", true)
			_slash_mat.set_shader_parameter("albedo_tex", _tex_slash_brush)
	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3.ONE

	# ImmediateMesh for crisp 3D lightning arcs, eldritch tentacle whips & high-speed bullet tracers
	_line_mesh = ImmediateMesh.new()
	_line_inst = MeshInstance3D.new()
	_line_inst.mesh = _line_mesh
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.vertex_color_use_as_albedo = true
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_line_inst.material_override = lmat
	_line_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line_inst)

	# MultiMesh for up to 480 razor-sharp high-velocity spark needles & glitch cubes
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = 480
	mm.visible_instance_count = 0
	var b := BoxMesh.new()
	b.size = Vector3(0.022, 0.022, 0.24)
	mm.mesh = b
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.vertex_color_use_as_albedo = true
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_mm = MultiMeshInstance3D.new()
	_spark_mm.multimesh = mm
	_spark_mm.material_override = smat
	_spark_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spark_mm)

	# 2D crisp damage number overlay
	_text_layer = CanvasLayer.new()
	_text_layer.layer = 12
	add_child(_text_layer)
	_text_canvas = _Vfx3DTextOverlay.new()
	_text_canvas.owner_vfx = self
	_text_layer.add_child(_text_canvas)


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _set_tint(node: GeometryInstance3D, tint: Color) -> void:
	node.set_instance_shader_parameter("tint", tint)


func _take_ring_node() -> MeshInstance3D:
	if not _ring_pool.is_empty():
		var pooled: MeshInstance3D = _ring_pool.pop_back()
		move_child(pooled, get_child_count() - 1)
		pooled.rotation = Vector3.ZERO
		pooled.visible = true
		return pooled
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	mi.material_override = _tint_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _release_ring_node(mi: MeshInstance3D) -> void:
	if is_instance_valid(mi):
		mi.visible = false
		_ring_pool.append(mi)


func _take_cut_node() -> MeshInstance3D:
	if not _cut_pool.is_empty():
		var pooled: MeshInstance3D = _cut_pool.pop_back()
		move_child(pooled, get_child_count() - 1)
		pooled.visible = true
		return pooled
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_box
	mi.material_override = _tint_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _release_cut_node(mi: MeshInstance3D) -> void:
	if is_instance_valid(mi):
		mi.visible = false
		_cut_pool.append(mi)


func _take_beam_node() -> Dictionary:
	if not _beam_pool.is_empty():
		var pooled: Dictionary = _beam_pool.pop_back()
		(pooled["node"] as Node3D).visible = true
		return pooled
	var root := Node3D.new()
	var outer := MeshInstance3D.new()
	outer.mesh = _unit_box
	outer.material_override = _tint_mat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer)
	var core := MeshInstance3D.new()
	core.mesh = _unit_box
	core.material_override = _tint_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	add_child(root)
	return {"node": root, "outer": outer, "core": core}


func _release_beam_node(d: Dictionary) -> void:
	var root: Node3D = d["node"]
	if is_instance_valid(root):
		root.visible = false
		_beam_pool.append(d)


func _take_decal() -> Decal:
	if not _decal_pool.is_empty():
		var dec: Decal = _decal_pool.pop_back()
		# 复用节点移到末尾，复现 HEAD 中"新 decal 最后加入"的叠放顺序。
		move_child(dec, get_child_count() - 1)
		dec.visible = true
		return dec
	var dec := Decal.new()
	add_child(dec)
	return dec


func _release_decal(dec: Decal) -> void:
	if is_instance_valid(dec):
		dec.visible = false
		_decal_pool.append(dec)


func _take_light() -> OmniLight3D:
	if not _light_pool.is_empty():
		var l: OmniLight3D = _light_pool.pop_back()
		l.visible = true
		return l
	var l := OmniLight3D.new()
	add_child(l)
	return l


func _release_light(l: OmniLight3D) -> void:
	if is_instance_valid(l):
		l.light_energy = 0.0
		l.visible = false
		_light_pool.append(l)


func clear_all() -> void:
	for d in _lights:
		_release_light(d["node"])
	_lights.clear()
	for g in _glow_sprites:
		if is_instance_valid(g.get("node")):
			g["node"].queue_free()
	_glow_sprites.clear()
	for d in _smokes:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	_smokes.clear()
	for d in _flames:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	_flames.clear()
	for d in _decals:
		_release_decal(d["node"])
	_decals.clear()
	for d in _debris:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	_debris.clear()
	for d in _shells:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	_shells.clear()
	for d in _rings:
		_release_ring_node(d["node"])
	_rings.clear()
	for d in _vrings:
		_release_ring_node(d["node"])
	_vrings.clear()
	for d in _beams:
		_release_beam_node(d)
	_beams.clear()
	for d in _slashes:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	_slashes.clear()
	for d in _fx_sprites:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	_fx_sprites.clear()
	for d in _cuts:
		_release_cut_node(d["node"])
	_cuts.clear()
	for d in _afterimages:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	_afterimages.clear()
	_sparks.clear()
	_arcs.clear()
	_whips.clear()
	_tracers.clear()
	_texts.clear()
	if _spark_mm != null:
		_spark_mm.multimesh.visible_instance_count = 0
	if _line_mesh != null:
		_line_mesh.clear_surfaces()
	if _text_canvas != null:
		_text_canvas.queue_redraw()


# --- 4-Tier Reference-Grade Diorama Explosion (Charcoal Crater -> Fiery Flame Core -> Dark Smoke -> Inked Debris) ---
func spawn_explosion(pos: Vector2, radius_2d: float, col: Color, with_crater: bool = true, debris_count: int = 10) -> void:
	var flash_col: Color = col.lerp(Color(1.0, 0.50, 0.10), 0.78)
	# Tier 0: Crisp warm floor spill light (low fog scatter -> zero milky veil!) + shockwaves + ember burst
	spawn_glow(pos, flash_col, radius_2d * 2.8, 0.72, 1.35)
	spawn_ring(pos, 10.0, radius_2d * 1.42, flash_col, 0.32, 4.2)
	spawn_ring(pos, 6.0, radius_2d * 0.85, Color(1.0, 0.94, 0.72), 0.18, 2.4)
	spawn_burst(pos, flash_col, 24, 140.0, 440.0, 5.4)

	# Tier 1: Sharp deep-charcoal scorch crater with glowing molten orange cracks on wet tiles
	if with_crater:
		spawn_scorch_crater(pos, radius_2d * 1.80, flash_col)

	# Tier 2: Hand-drawn high-contrast fiery yellow/orange flame tongues right in the blast heart
	if _tex_flame != null:
		var flame_n: int = clampi(int(radius_2d / 22.0), EXPLOSION_FLAME_MIN, EXPLOSION_FLAME_MAX)
		for i in range(flame_n):
			var ang: float = (float(i) / float(flame_n)) * TAU + randf_range(-0.3, 0.3)
			var dist: float = randf_range(0.05, radius_2d * 0.36) * S
			var sp := Sprite3D.new()
			sp.texture = _tex_flame
			sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sp.shaded = false
			sp.transparent = true
			sp.pixel_size = randf_range(0.0048, 0.0078) * clampf(radius_2d / 78.0, 0.75, 1.55)
			sp.position = Arena3DStage.to_world(pos, randf_range(0.18, 0.42)) + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
			sp.modulate = Color(1.42, 1.12, 0.82, 0.96)
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(sp)
			var flife: float = randf_range(0.32, 0.54)
			_flames.append({
				"node": sp,
				"vel": Vector3(cos(ang) * randf_range(0.15, 0.55), randf_range(0.52, 1.18), sin(ang) * randf_range(0.15, 0.55)),
				"life": flife,
				"max_life": flife,
				"base_scale": randf_range(0.75, 1.15),
			})

	# Tier 3: Dark charcoal billowing smoke puffs on perimeter (keeps central lava cracks visible, zero whiteout!)
	# 无光照 + 数量封顶：烟幕仍是暗色体积层，但不再让整屏透明像素做逐灯计算。
	var smoke_n: int = clampi(int(radius_2d / 18.0), EXPLOSION_SMOKE_MIN, EXPLOSION_SMOKE_MAX)
	for i in range(smoke_n):
		var ang: float = (float(i) / float(smoke_n)) * TAU + randf_range(-0.25, 0.25)
		var dist: float = randf_range(radius_2d * 0.26, radius_2d * 0.72) * S
		var p3 := Arena3DStage.to_world(pos, randf_range(0.28, 0.65)) + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var sp := Sprite3D.new()
		sp.texture = _tex_smoke
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.transparent = true
		sp.pixel_size = randf_range(0.0065, 0.0102) * clampf(radius_2d / 78.0, 0.75, 1.55)
		sp.position = p3
		sp.modulate = Color(0.30, 0.26, 0.24, 0.82)
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sp)
		var life: float = randf_range(0.85, 1.45)
		_smokes.append({
			"node": sp,
			"vel": Vector3(cos(ang) * randf_range(0.45, 1.22), randf_range(0.42, 1.05), sin(ang) * randf_range(0.45, 1.22)),
			"life": life,
			"max_life": life,
			"base_scale": randf_range(0.72, 1.12),
		})

	# Tier 4: Ink-outlined hand-drawn 2.5D scrap debris flying & resting flat on floor!
	if debris_count > 0:
		spawn_debris(pos, col, debris_count, 1.28)


func spawn_smoke_puff(pos: Vector2, vel: Vector3, base_scale: float = 0.65, life: float = 0.48, tint: Color = Color(0.55, 0.52, 0.56, 0.72)) -> void:
	if _tex_smoke == null:
		return
	if _smokes.size() >= SMOKE_HARD_CAP:
		var old: Dictionary = _smokes.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()
	var sp := Sprite3D.new()
	sp.texture = _tex_smoke
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.transparent = true
	sp.pixel_size = 0.0082 * base_scale
	sp.position = Arena3DStage.to_world(pos, 0.56)
	sp.modulate = tint
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sp)
	_smokes.append({
		"node": sp,
		"vel": vel,
		"life": life,
		"max_life": maxf(life, 0.08),
		"base_scale": base_scale,
	})


func spawn_scorch_crater(pos: Vector2, radius_2d: float, ember_col: Color = Color(1.0, 0.46, 0.12)) -> void:
	if _tex_scorch == null:
		return
	_trim_decals(DECAL_MAX)
	var dec := _take_decal()
	dec.texture_albedo = _tex_scorch
	dec.texture_emission = _tex_scorch_em
	dec.emission_energy = 4.6 if _tex_scorch_em != null else 0.0
	var sz: float = clampf(radius_2d * S * 2.25, 1.2, 4.8)
	dec.size = Vector3(sz, 0.6, sz)
	dec.position = Arena3DStage.to_world(pos, 0.0)
	dec.rotation_degrees.y = randf_range(0.0, 360.0)
	dec.modulate = Color(1.0, 0.92, 0.85, 0.98)
	dec.albedo_mix = 0.98
	_decals.append({
		"node": dec,
		"age": 0.0,
		"max_age": 52.0,
		"ember_cool": 6.5,
		"base_em": 4.6,
		"ember_col": ember_col,
		"base_alpha": dec.modulate.a,
		"expiring": false,
		"fade": 0.0,
	})


func spawn_decal(pos: Vector2, color: Color, radius_2d: float) -> void:
	if _tex_splatter == null:
		return
	_trim_decals(DECAL_MAX)
	var dec := _take_decal()
	dec.texture_albedo = _tex_splatter
	dec.texture_emission = null
	dec.emission_energy = 0.0
	var sz: float = clampf(radius_2d * S * 2.4, 0.55, 3.2)
	dec.size = Vector3(sz, 0.5, sz)
	dec.position = Arena3DStage.to_world(pos, 0.0)
	dec.rotation_degrees.y = randf_range(0.0, 360.0)
	dec.modulate = Color(color.r * 0.65, color.g * 0.65, color.b * 0.65, 0.68)
	dec.albedo_mix = 0.88
	_decals.append({
		"node": dec,
		"age": 0.0,
		"max_age": 36.0,
		"ember_cool": 0.0,
		"base_em": 0.0,
		"base_alpha": dec.modulate.a,
		"expiring": false,
		"fade": 0.0,
	})


func spawn_footprint(pos: Vector2, move_dir: Vector2, is_right_foot: bool) -> void:
	if _tex_footprint == null:
		return
	_trim_decals(DECAL_MAX)
	var side := Vector2(-move_dir.y, move_dir.x) * (7.5 if is_right_foot else -7.5)
	var dec := _take_decal()
	dec.texture_albedo = _tex_footprint
	dec.texture_emission = null
	dec.emission_energy = 0.0
	dec.size = Vector3(0.24, 0.35, 0.34)
	dec.position = Arena3DStage.to_world(pos + side, 0.0)
	dec.rotation.y = -move_dir.angle() + PI * 0.5
	dec.modulate = Color(0.55, 0.68, 0.78, 0.42)
	dec.albedo_mix = 0.75
	_decals.append({
		"node": dec,
		"age": 0.0,
		"max_age": 14.0,
		"ember_cool": 0.0,
		"base_em": 0.0,
		"base_alpha": dec.modulate.a,
		"expiring": false,
		"fade": 0.0,
	})


func _trim_decals(max_keep: int) -> void:
	# 超上限时先标记最老的淡出，等它自然消失，避免整块 decal 瞬间弹出。
	var active: int = 0
	for d in _decals:
		if not bool(d.get("expiring", false)):
			active += 1
	for d in _decals:
		if active < max_keep:
			break
		if bool(d.get("expiring", false)):
			continue
		d["expiring"] = true
		d["fade"] = DECAL_FADE_TIME
		active -= 1


func _expire_oldest_debris(count: int) -> void:
	var marked: int = 0
	for d in _debris:
		if marked >= count:
			break
		if bool(d.get("expiring", false)):
			continue
		d["expiring"] = true
		d["fade"] = DEBRIS_FADE_TIME
		marked += 1


func spawn_debris(pos: Vector2, tint: Color, count: int = 8, impulse_scale: float = 1.0) -> void:
	var overflow: int = _debris.size() + count - DEBRIS_MAX
	if overflow > 0:
		_expire_oldest_debris(overflow)

	for i in range(count):
		var holder := Node3D.new()
		holder.position = Arena3DStage.to_world(pos, randf_range(0.18, 0.46))

		var sp := Sprite3D.new()
		sp.texture = _tex_debris
		sp.hframes = 2
		sp.vframes = 2
		sp.frame = randi() % 4
		sp.shaded = true
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.alpha_scissor_threshold = 0.35
		sp.double_sided = true
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		sp.pixel_size = randf_range(0.0025, 0.0042) * clampf(impulse_scale, 0.85, 1.35)
		if sp.frame == 2:
			# Crisp white shattered lab ceramic/glass shard like reference!
			sp.modulate = Color(0.96, 0.99, 1.0, 1.0)
		else:
			sp.modulate = Color(0.84, 0.88, 0.92).lerp(tint, 0.16)
		holder.add_child(sp)
		add_child(holder)

		var ang: float = randf() * TAU
		var spd: float = randf_range(1.6, 5.2) * impulse_scale
		_debris.append({
			"node": holder,
			"sprite": sp,
			"vel": Vector3(cos(ang) * spd, randf_range(2.6, 5.8) * impulse_scale, sin(ang) * spd),
			"spin": randf_range(-13.0, 13.0),
			"rest_y": randf_range(0.030, 0.048),
			"settled": false,
			"settled_age": 0.0,
			"age": 0.0,
			"expiring": false,
			"fade": 0.0,
		})


func spawn_glow(pos: Vector2, color: Color, radius_2d: float, duration: float = 0.25, alpha: float = 0.45) -> void:
	if _glow_compat:
		_spawn_glow_sprite(pos, color, radius_2d, duration, alpha)
		return
	if _lights.size() >= 18:
		var old: Dictionary = _lights.pop_front()
		_release_light(old["node"])
	var l := _take_light()
	l.position = Arena3DStage.to_world(pos, 0.72)
	l.light_color = color
	# Crisp localized warm spill illuminating wet tiles without fogging the mid-ground!
	var energy: float = clampf(alpha * 7.8, 0.8, 13.8)
	l.light_energy = energy
	l.omni_range = clampf(radius_2d * S * 2.6, 2.2, 10.5)
	l.omni_attenuation = 1.42
	l.light_volumetric_fog_energy = 0.42
	l.shadow_enabled = false
	_lights.append({
		"node": l,
		"life": duration,
		"max_life": maxf(duration, 0.05),
		"base_energy": energy,
	})


func _spawn_glow_sprite(pos: Vector2, color: Color, radius_2d: float, duration: float, alpha: float) -> void:
	if _glow_tex == null:
		_glow_tex = load("res://assets/textures/vfx/ground_glow.png") as Texture2D
	if _glow_tex == null:
		return
	if _glow_sprites.size() >= 24:
		var old: Dictionary = _glow_sprites.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()
	var sprite := Sprite3D.new()
	sprite.texture = _glow_tex
	sprite.shaded = false
	sprite.transparent = true
	sprite.rotation_degrees.x = -90.0
	sprite.position = Arena3DStage.to_world(pos, 0.035)
	sprite.pixel_size = clampf(radius_2d * S * 2.6, 0.6, 6.0) / maxf(float(_glow_tex.get_width()), 1.0)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _glow_mat == null and _tint_mat != null:
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = _tint_mat.shader
		_glow_mat.set_shader_parameter("textured", true)
		_glow_mat.set_shader_parameter("albedo_tex", _glow_tex)
	sprite.material_override = _glow_mat
	_set_tint(sprite, Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0)))
	add_child(sprite)
	_glow_sprites.append({
		"node": sprite,
		"color": color,
		"base_alpha": clampf(alpha, 0.0, 1.0),
		"life": duration,
		"max_life": maxf(duration, 0.05),
	})


## 雨夜湿地水花：脚步/落点共用，一个环 + 少量水珠火花。
func spawn_water_splash(pos: Vector2, scale_mult: float = 1.0) -> void:
	var s: float = clampf(scale_mult, 0.4, 1.6)
	var tint := Color(0.55, 0.86, 1.0)
	spawn_ring(pos, 2.0 * s, 20.0 * s, tint, 0.20, 1.0)
	spawn_burst(pos, tint, 4, 30.0, 110.0, 1.8)


## 纯环境雨滴涟漪：不产生火花，供高频雨点循环调用。
func spawn_rain_ripple(pos: Vector2, scale_mult: float = 1.0) -> void:
	var s: float = clampf(scale_mult, 0.4, 1.4)
	spawn_ring(pos, 1.2 * s, 11.0 * s, Color(0.42, 0.78, 1.0), 0.22, 1.0)


func spawn_burst(pos: Vector2, color: Color, count: int = 10, speed_min: float = 90.0, speed_max: float = 300.0, size: float = 4.0) -> void:
	for i in range(count):
		if _sparks.size() >= 460:
			break
		var ang: float = randf() * TAU
		var spd: float = randf_range(speed_min, speed_max) * S
		var life: float = randf_range(0.18, 0.46)
		_sparks.append({
			"pos": Arena3DStage.to_world(pos, randf_range(0.25, 0.6)),
			"vel": Vector3(cos(ang) * spd, randf_range(1.2, 4.2), sin(ang) * spd),
			"color": color,
			"life": life,
			"max_life": life,
			"size": randf_range(size * 0.16, size * 0.34),
			"cube": false,
		})


func spawn_directional_sparks(pos: Vector2, dir: Vector2, color: Color, count: int = 10, spread: float = 0.65, speed_min: float = 180.0, speed_max: float = 460.0) -> void:
	var base_ang: float = dir.angle()
	for i in range(count):
		if _sparks.size() >= 460:
			break
		var ang: float = base_ang + randf_range(-spread, spread)
		var spd: float = randf_range(speed_min, speed_max) * S
		var life: float = randf_range(0.14, 0.34)
		_sparks.append({
			"pos": Arena3DStage.to_world(pos, randf_range(0.3, 0.55)),
			"vel": Vector3(cos(ang) * spd, randf_range(0.8, 3.0), sin(ang) * spd),
			"color": color,
			"life": life,
			"max_life": life,
			"size": randf_range(0.75, 1.45),
			"cube": false,
		})


func spawn_glitch_cubes(pos: Vector2, color: Color, count: int = 8) -> void:
	for i in range(count):
		if _sparks.size() >= 460:
			break
		var ang: float = randf() * TAU
		var spd: float = randf_range(80.0, 260.0) * S
		var life: float = randf_range(0.24, 0.55)
		_sparks.append({
			"pos": Arena3DStage.to_world(pos, randf_range(0.25, 0.7)),
			"vel": Vector3(cos(ang) * spd, randf_range(1.4, 3.6), sin(ang) * spd),
			"color": color,
			"life": life,
			"max_life": life,
			"size": randf_range(1.4, 2.5),
			"cube": true,
		})


func spawn_muzzle_flash(pos: Vector2, dir: Vector2, color: Color, scale_mult: float = 1.0) -> void:
	spawn_muzzle_flash_typed(pos, dir, color, "pulse", scale_mult)


func spawn_muzzle_flash_typed(pos: Vector2, dir: Vector2, color: Color, weapon_type: String = "pulse", scale_mult: float = 1.0) -> void:
	var norm_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	spawn_glow(pos + norm_dir * 14.0, color.lerp(Color.WHITE, 0.30), 95.0 * scale_mult, 0.11, 0.95)

	if weapon_type == "shotgun":
		# 1. Comic 65-deg orange/magenta explosive blast cone anchored squarely at shotgun barrel height!
		_spawn_oriented_fx_sprite(
			pos + norm_dir * 4.0,
			norm_dir,
			_tex_muzzle_shotgun,
			Color(1.50, 1.32, 1.25, 1.0),
			0.0048 * scale_mult,
			0.12,
			0.78,
			0.56 * scale_mult
		)
		# 2. Vertical 3D air-compression shockwave ring blasting forward from barrel!
		spawn_vertical_ring(pos + norm_dir * 16.0, norm_dir, 6.0, 48.0 * scale_mult, Color(1.0, 0.45, 0.18), 0.18, 0.78)
		# 3. Lit gunpowder smoke puffs illuminated by the fiery muzzle flash!
		for i in range(3):
			var sp_dir: Vector2 = norm_dir.rotated(randf_range(-0.55, 0.55))
			spawn_smoke_puff(
				pos + sp_dir * randf_range(12.0, 32.0),
				Vector3(sp_dir.x * randf_range(0.6, 1.6), randf_range(0.5, 1.1), sp_dir.y * randf_range(0.6, 1.6)),
				randf_range(0.45, 0.80),
				randf_range(0.32, 0.52),
				Color(0.35, 0.24, 0.28, 0.62)
			)
		# 4. Dense wall of razor-sharp orange/magenta sparks + shell casing
		spawn_directional_sparks(pos + norm_dir * 8.0, norm_dir, Color(1.0, 0.62, 0.20), 14, 0.62, 260.0, 560.0)
		spawn_shell_casing(pos - norm_dir * 14.0, norm_dir, Color(1.0, 0.28, 0.52))
	elif weapon_type == "rail":
		# Explosive white-cyan comic starburst + vertical Mach ring squarely at rail barrel height!
		spawn_impact_star(pos + norm_dir * 10.0, Color(0.75, 0.98, 1.0), 1.65 * scale_mult, 0.095, 0.78)
		spawn_vertical_ring(pos + norm_dir * 14.0, norm_dir, 8.0, 62.0, Color(0.6, 0.98, 1.0), 0.24, 0.78)
		spawn_directional_sparks(pos + norm_dir * 10.0, norm_dir, Color(0.65, 0.98, 1.0), 16, 0.52, 280.0, 620.0)
	else:
		# Pulse rifle: crisp hand-drawn comic plasma spike burst + glowing ejected shell casing!
		_spawn_oriented_fx_sprite(
			pos + norm_dir * 4.0,
			norm_dir,
			_tex_muzzle_pulse,
			color.lerp(Color.WHITE, 0.35) * 1.50,
			0.0038 * scale_mult,
			0.090,
			0.78,
			0.38 * scale_mult
		)
		spawn_directional_sparks(pos + norm_dir * 8.0, norm_dir, color, 6, 0.36, 280.0, 520.0)
		spawn_shell_casing(pos - norm_dir * 12.0, norm_dir, Color(0.25, 0.95, 1.0))
		spawn_smoke_puff(
			pos + norm_dir * 16.0,
			Vector3(norm_dir.x * 0.5, 0.38, norm_dir.y * 0.5),
			0.42,
			0.30,
			Color(0.34, 0.38, 0.48, 0.42)
		)


func _spawn_oriented_fx_sprite(
	pos: Vector2,
	dir: Vector2,
	tex: Texture2D,
	col: Color,
	pixel_sz: float,
	duration: float,
	height_y: float = 0.58,
	forward_offset_m: float = 0.38
) -> void:
	if tex == null:
		return
	if _fx_sprites.size() >= 48:
		var old: Dictionary = _fx_sprites.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()
	var pivot := Node3D.new()
	pivot.position = Arena3DStage.to_world(pos, height_y)
	pivot.rotation.y = -dir.angle()
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.pixel_size = pixel_sz
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.flip_v = randf() > 0.5
	sp.rotation_degrees.x = -50.0
	sp.position = Vector3(forward_offset_m, 0.0, 0.0)
	sp.modulate = col
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(sp)
	add_child(pivot)
	_fx_sprites.append({
		"node": pivot,
		"sprite": sp,
		"color": col,
		"life": duration,
		"max_life": maxf(duration, 0.02),
		"base_scale": 1.0,
		"peak_pop": 1.28,
		"is_star": false,
	})


## 2-Frame Comic Impact Starburst (white hot core + bold ink rim for heavy hit / crit / rail / slash peak frames!)
func spawn_impact_star(pos: Vector2, color: Color, scale_mult: float = 1.0, duration: float = 0.068, height_y: float = 0.68) -> void:
	if _tex_impact_star == null:
		return
	if _fx_sprites.size() >= 48:
		var old: Dictionary = _fx_sprites.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()
	var pivot := Node3D.new()
	pivot.position = Arena3DStage.to_world(pos, height_y)
	pivot.rotation_degrees.x = -38.0
	pivot.rotation.z = randf() * TAU
	var sp := Sprite3D.new()
	sp.texture = _tex_impact_star
	sp.pixel_size = 0.0042 * scale_mult
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.modulate = color.lerp(Color.WHITE, 0.55) * 1.65
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(sp)
	add_child(pivot)
	_fx_sprites.append({
		"node": pivot,
		"sprite": sp,
		"color": color.lerp(Color.WHITE, 0.55) * 1.65,
		"life": duration,
		"max_life": maxf(duration, 0.02),
		"base_scale": 1.0,
		"peak_pop": 1.45,
		"is_star": true,
	})


## Anime / Cyber Katana "One-Flash" diagonal razor cut line on enemy hit or bullet deflection!
func spawn_cross_cut(pos: Vector2, angle: float, color: Color, length_2d: float = 115.0, duration: float = 0.14) -> void:
	if _cuts.size() >= 28:
		var old: Dictionary = _cuts.pop_front()
		_release_cut_node(old["node"])
	var length_3d: float = maxf(length_2d * S, 0.55)
	var mi := _take_cut_node()
	mi.scale = Vector3(length_3d, 0.032, 0.042)
	_set_tint(mi, color.lerp(Color.WHITE, 0.65) * 3.2)
	mi.position = Arena3DStage.to_world(pos, 0.64)
	mi.rotation.y = -angle
	mi.rotation.z = randf_range(-0.32, 0.32)
	_cuts.append({
		"node": mi,
		"color": color.lerp(Color.WHITE, 0.65),
		"base_len": length_3d,
		"life": duration,
		"max_life": maxf(duration, 0.04),
	})


## Vertical 3D air-compression / Mach shock ring perpendicular to the firing axis!
func spawn_vertical_ring(pos: Vector2, dir: Vector2, r_start: float, r_end: float, color: Color, duration: float = 0.22, height_y: float = 0.78) -> void:
	if _vrings.size() >= 36:
		var old: Dictionary = _vrings.pop_front()
		_release_ring_node(old["node"])
	var norm_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	var mi := _take_ring_node()
	mi.position = Arena3DStage.to_world(pos, height_y)
	# Orient torus normal along the 3D firing axis!
	mi.rotation = Vector3(0.0, -norm_dir.angle(), PI * 0.5)
	var rs: float = maxf(r_start * S, 0.05)
	mi.scale = Vector3(rs, 0.22, rs)
	var ring_col: Color = color.lerp(Color.WHITE, 0.35)
	_set_tint(mi, Color(ring_col.r * 2.5, ring_col.g * 2.5, ring_col.b * 2.5, 0.92))
	_vrings.append({
		"node": mi,
		"r_start": rs,
		"r_end": maxf(r_end * S, 0.18),
		"color": color.lerp(Color.WHITE, 0.35),
		"life": duration,
		"max_life": maxf(duration, 0.05),
	})


## Physical bouncing glowing energy shell casing ejected from firearm breach!
func _shell_material(color: Color) -> StandardMaterial3D:
	var key: String = color.to_html(false)
	if _shell_mats.has(key):
		return _shell_mats[key] as StandardMaterial3D
	if _shell_mats.size() >= 16:
		_shell_mats.clear()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.20, 0.26)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.4
	mat.metallic = 0.85
	mat.roughness = 0.25
	_shell_mats[key] = mat
	return mat


func spawn_shell_casing(pos: Vector2, dir: Vector2, color: Color) -> void:
	if _shells.size() >= 36:
		var old: Dictionary = _shells.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = _shell_mesh
	mi.material_override = _shell_material(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Arena3DStage.to_world(pos, 0.62)
	add_child(mi)
	var eject_2d: Vector2 = (-dir.normalized()).rotated(randf_range(0.55, 1.15) * (1.0 if randf() > 0.5 else -1.0))
	var spd: float = randf_range(1.4, 2.6)
	_shells.append({
		"node": mi,
		"vel": Vector3(eject_2d.x * spd, randf_range(2.2, 3.4), eject_2d.y * spd),
		"rot_vel": Vector3(randf_range(-16, 16), randf_range(-16, 16), randf_range(-16, 16)),
		"life": 0.95,
		"max_life": 0.95,
	})


## Ultra-fast high-velocity tracer line drawn via shared ImmediateMesh (zero node overhead!)
func spawn_bullet_tracer(from_pos: Vector2, to_pos: Vector2, color: Color, duration: float = 0.055) -> void:
	if _tracers.size() >= 64:
		_tracers.pop_front()
	_tracers.append({
		"pts": [Arena3DStage.to_world(from_pos, 0.54), Arena3DStage.to_world(to_pos, 0.54)],
		"color": color.lerp(Color.WHITE, 0.45),
		"life": duration,
		"max_life": maxf(duration, 0.02),
	})


func spawn_ring(pos: Vector2, r_start: float, r_end: float, color: Color, duration: float = 0.28, _width: float = 3.0) -> void:
	if _rings.size() >= 36:
		var old: Dictionary = _rings.pop_front()
		_release_ring_node(old["node"])
	var mi := _take_ring_node()
	mi.position = Arena3DStage.to_world(pos, 0.06)
	var rs: float = maxf(r_start * S, 0.05)
	mi.scale = Vector3(rs, 0.14, rs)
	_set_tint(mi, Color(color.r * 2.2, color.g * 2.2, color.b * 2.2, 0.88))
	_rings.append({
		"node": mi,
		"r_start": rs,
		"r_end": maxf(r_end * S, 0.15),
		"color": color,
		"life": duration,
		"max_life": maxf(duration, 0.05),
	})


## Upgraded Rail Cannon Composite Beam:
## - Dual-layer (White-Hot Swelling Impact Core + Electric Cyan Sheath) with 1.8x 2-frame expansion pop!
## - 5 Vertical 3D Mach Shock Rings evenly spaced along firing trajectory!
## - 2 Helical High-Voltage 3D Plasma Arcs coiling around the beam + floor scorch decals!
func spawn_beam(from_pos: Vector2, to_pos: Vector2, color: Color, width: float = 20.0, duration: float = 0.32) -> void:
	var diff := to_pos - from_pos
	var norm_dir: Vector2 = diff.normalized() if diff.length_squared() > 0.01 else Vector2.RIGHT
	var length_3d: float = maxf(diff.length() * S, 0.1)
	var mid_2d := (from_pos + to_pos) * 0.5

	var outer_y: float = width * S * 0.55
	var outer_z: float = width * S * 1.10
	var core_y: float = width * S * 0.36
	var core_z: float = width * S * 0.58
	var beam_nodes: Dictionary = _take_beam_node()
	var root: Node3D = beam_nodes["node"]
	var outer: MeshInstance3D = beam_nodes["outer"]
	var core: MeshInstance3D = beam_nodes["core"]
	root.position = Arena3DStage.to_world(mid_2d, 0.78)
	root.rotation.y = -norm_dir.angle()
	outer.scale = Vector3(length_3d, outer_y, outer_z)
	_set_tint(outer, color * 2.5)
	core.scale = Vector3(length_3d, core_y, core_z)
	_set_tint(core, Color(3.6, 3.6, 3.8, 1.0))
	_beams.append({
		"node": root,
		"outer": outer,
		"core": core,
		"length": length_3d,
		"outer_y": outer_y,
		"outer_z": outer_z,
		"core_y": core_y,
		"core_z": core_z,
		"color": color,
		"life": duration,
		"max_life": maxf(duration, 0.05),
	})

	# 3 Vertical 3D Mach Shock Rings along the rail beam!
	for k in range(BEAM_SHOCK_RING_COUNT):
		var u: float = (float(k) + 1.0) / float(BEAM_SHOCK_RING_COUNT + 1)
		var r_pos: Vector2 = from_pos.lerp(to_pos, u)
		var r_max: float = lerpf(46.0, 26.0, u)
		spawn_vertical_ring(r_pos, norm_dir, 6.0, r_max, color, 0.24 + float(k) * 0.015)

	# Coiling 3D Helical High-Voltage Plasma Arc spiraling along the beam!
	var perp := Vector2(-norm_dir.y, norm_dir.x)
	for strand in range(BEAM_ARC_STRANDS):
		var pts: Array[Vector3] = []
		var phase: float = float(strand) * PI
		var segs: int = 24
		for i in range(segs + 1):
			var u: float = float(i) / float(segs)
			var ang: float = u * TAU * 4.5 + phase
			var rad_amp: float = 18.0 * sin(u * PI * 0.9 + 0.1)
			var p2: Vector2 = from_pos.lerp(to_pos, u) + perp * (cos(ang) * rad_amp)
			var py: float = 0.54 + sin(ang) * (rad_amp * S)
			pts.append(Arena3DStage.to_world(p2, maxf(py, 0.10)))
		_arcs.append({"pts": pts, "color": color.lerp(Color.WHITE, 0.35), "life": duration * 0.92, "max_life": duration * 0.92})

	# Floor illumination, molten cooling scorch trail & vapor wisps!
	spawn_glow(from_pos.lerp(to_pos, 0.5), color, 190.0, duration, 1.05)
	spawn_scorch_crater(from_pos.lerp(to_pos, 0.45), 52.0, color)


## 刀光网格按 (半径, 弧度, 挥砍方向) 精确缓存：几何与 UV 完全一致，只省重建。
func _slash_arc_mesh(radius_2d: float, arc_rad: float, swing_sign: float) -> Mesh:
	var key := Vector3(radius_2d, arc_rad, swing_sign)
	if _slash_mesh_cache.has(key):
		return _slash_mesh_cache[key] as Mesh
	var r_m: float = maxf(radius_2d * S, 0.42)
	var half_arc: float = arc_rad * 0.5
	var segs: int = 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer_pts: Array[Vector3] = []
	var inner_pts: Array[Vector3] = []
	var u_vals: Array[float] = []
	for i in range(segs + 1):
		var u: float = float(i) / float(segs)
		# Map U along sweep direction so leading razor edge is always sharp!
		var u_tex: float = u if swing_sign > 0.0 else (1.0 - u)
		var a: float = lerpf(-half_arc, half_arc, u)
		var taper: float = sin(u * PI)
		var thick: float = r_m * 0.52 * (0.25 + 0.75 * taper)
		var ca: float = cos(a)
		var sa: float = sin(a)
		outer_pts.append(Vector3(ca * (r_m + thick * 0.18), 0.0, sa * (r_m + thick * 0.18)))
		inner_pts.append(Vector3(ca * maxf(r_m - thick, 0.14), 0.0, sa * maxf(r_m - thick, 0.14)))
		u_vals.append(u_tex)
	for i in range(segs):
		st.set_uv(Vector2(u_vals[i], 0.0))
		st.add_vertex(outer_pts[i])
		st.set_uv(Vector2(u_vals[i + 1], 0.0))
		st.add_vertex(outer_pts[i + 1])
		st.set_uv(Vector2(u_vals[i], 1.0))
		st.add_vertex(inner_pts[i])
		st.set_uv(Vector2(u_vals[i + 1], 0.0))
		st.add_vertex(outer_pts[i + 1])
		st.set_uv(Vector2(u_vals[i + 1], 1.0))
		st.add_vertex(inner_pts[i + 1])
		st.set_uv(Vector2(u_vals[i], 1.0))
		st.add_vertex(inner_pts[i])
	var mesh := st.commit()
	if _slash_mesh_cache.size() >= 32:
		_slash_mesh_cache.clear()
	_slash_mesh_cache[key] = mesh
	return mesh


## Upgraded 3-Layer Hand-Drawn Brush 3D Katana Crescent Slash:
## - UV-mapped curved ribbon using hand-painted comic ink brush texture (white razor edge + cyan dry-brush + magenta trail)
## - 2-frame white-hot impact flash pop on swing release + high-velocity edge sparks!
func spawn_slash_arc(
	center: Vector2,
	angle: float,
	radius_2d: float,
	arc_rad: float,
	swing_sign: float,
	color: Color,
	accent: Color = Color(1.0, 0.18, 0.62, 1.0),
	duration: float = 0.24
) -> void:
	var mesh: Mesh = _slash_arc_mesh(radius_2d, arc_rad, swing_sign)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var slash_mat: ShaderMaterial = _slash_mat if _slash_mat != null else _tint_mat
	mi.material_override = slash_mat
	_set_tint(mi, color.lerp(Color.WHITE, 0.55) * 2.8)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Arena3DStage.to_world(center, 0.56)
	mi.rotation.y = -angle
	mi.rotation.z = 0.18 * swing_sign
	add_child(mi)

	# Secondary crisp inner accent crescent for layered anime depth!
	var inner_mi := MeshInstance3D.new()
	inner_mi.mesh = mesh
	inner_mi.material_override = slash_mat
	_set_tint(inner_mi, accent * 2.1)
	inner_mi.scale = Vector3(0.84, 1.0, 0.84)
	inner_mi.position = Vector3(0.0, -0.04, 0.0)
	inner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(inner_mi)

	_slashes.append({
		"node": mi,
		"inner": inner_mi,
		"color": color,
		"accent": accent,
		"life": duration,
		"max_life": maxf(duration, 0.05),
		"swing_sign": swing_sign,
		"base_y_rot": -angle,
	})
	spawn_glow(center + Vector2.from_angle(angle) * (radius_2d * 0.55), color, radius_2d * 1.55, duration, 1.05)


func spawn_arc_lightning(from_pos: Vector2, to_pos: Vector2, color: Color, segments: int = 7, jitter: float = 18.0, duration: float = 0.16) -> void:
	var pts: Array[Vector3] = []
	var diff := to_pos - from_pos
	var perp := Vector2(-diff.y, diff.x).normalized()
	pts.append(Arena3DStage.to_world(from_pos, 0.50))
	for i in range(1, segments):
		var u: float = float(i) / float(segments)
		var mid := from_pos.lerp(to_pos, u) + perp * randf_range(-jitter, jitter)
		pts.append(Arena3DStage.to_world(mid, randf_range(0.35, 0.75)))
	pts.append(Arena3DStage.to_world(to_pos, 0.50))
	_arcs.append({"pts": pts, "color": color, "life": duration, "max_life": maxf(duration, 0.05)})


func spawn_tentacle_whip(from_pos: Vector2, to_pos: Vector2, color: Color, duration: float = 0.28) -> void:
	var pts: Array[Vector3] = []
	var diff := to_pos - from_pos
	var perp := Vector2(-diff.y, diff.x).normalized()
	var sign_w: float = 1.0 if randf() > 0.5 else -1.0
	for i in range(10):
		var u: float = float(i) / 9.0
		var wave: float = sin(u * PI * 2.0) * 28.0 * sign_w * (1.0 - absf(u - 0.5))
		var p := from_pos.lerp(to_pos, u) + perp * wave
		pts.append(Arena3DStage.to_world(p, 0.32 + sin(u * PI) * 0.42))
	_whips.append({"pts": pts, "color": color, "life": duration, "max_life": maxf(duration, 0.05)})
	spawn_glow(to_pos, color, 95.0, duration, 0.55)


func spawn_afterimage(pos: Vector2, _angle: float, color: Color, tex: Texture2D = null, flip_h: bool = false, frame_idx: int = 0, hframes: int = 1, vframes: int = 1, pixel_sz: float = 0.0026, y_level: float = 0.55) -> void:
	if _afterimages.size() >= 18:
		var old: Dictionary = _afterimages.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()
	var sp := Sprite3D.new()
	if tex != null:
		sp.texture = tex
		sp.hframes = hframes
		sp.vframes = vframes
		sp.frame = frame_idx
		sp.flip_h = flip_h
		sp.pixel_size = pixel_sz
	else:
		sp.texture = _tex_smoke
		sp.pixel_size = 0.004
	sp.shaded = false
	sp.transparent = true
	sp.rotation_degrees.x = -34.0
	sp.position = Arena3DStage.to_world(pos, y_level)
	sp.modulate = Color(color.r * 1.4, color.g * 1.4, color.b * 1.4, 0.58)
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sp)
	_afterimages.append({"node": sp, "color": color, "life": 0.22, "max_life": 0.22})


func spawn_text(pos: Vector2, text: String, color: Color, is_crit: bool = false) -> void:
	if _texts.size() > 75:
		_texts.pop_front()
	var world: Vector3 = Arena3DStage.to_world(pos, 1.05)
	var nearby: int = 0
	for tx in _texts:
		if (tx["world_pos"] as Vector3).distance_squared_to(world) < 0.45:
			nearby += 1
	nearby = mini(nearby, 5)
	world.x += randf_range(-0.10, 0.10)
	world.y -= float(nearby) * 0.20 + randf_range(0.0, 0.04)
	_texts.append({
		"world_pos": world,
		"text": text,
		"color": color,
		"is_crit": is_crit,
		"life": 0.68 if is_crit else 0.52,
		"max_life": 0.68 if is_crit else 0.52,
	})


func step_vfx(delta: float, _cam_pos: Vector2 = Vector2.ZERO) -> void:
	# 1. Dynamic lights decay
	for i in range(_lights.size() - 1, -1, -1):
		var d: Dictionary = _lights[i]
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0 or not is_instance_valid(d["node"]):
			_release_light(d["node"])
			_lights.remove_at(i)
		else:
			var t: float = float(d["life"]) / float(d["max_life"])
			(d["node"] as OmniLight3D).light_energy = float(d["base_energy"]) * (t * t)

	# 1b. Web 贴地光晕精灵淡出
	for i in range(_glow_sprites.size() - 1, -1, -1):
		var gd: Dictionary = _glow_sprites[i]
		var node: Sprite3D = gd["node"]
		gd["life"] = float(gd["life"]) - delta
		if float(gd["life"]) <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_glow_sprites.remove_at(i)
			continue
		var gt: float = float(gd["life"]) / float(gd["max_life"])
		var c: Color = gd["color"]
		_set_tint(node, Color(c.r, c.g, c.b, float(gd["base_alpha"]) * gt * gt))

	# 2. Lit billowing smoke clouds
	for i in range(_smokes.size() - 1, -1, -1):
		var d: Dictionary = _smokes[i]
		d["life"] = float(d["life"]) - delta
		var sp: Sprite3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(sp):
			if is_instance_valid(sp):
				sp.queue_free()
			_smokes.remove_at(i)
		else:
			var frac: float = 1.0 - float(d["life"]) / float(d["max_life"])
			var vel: Vector3 = d["vel"]
			sp.position += vel * delta
			d["vel"] = vel * (1.0 - minf(delta * 2.2, 0.9))
			var sc: float = float(d["base_scale"]) * (0.75 + frac * 1.45)
			sp.scale = Vector3(sc, sc, sc)
			var alpha: float = sin(clampf(frac, 0.0, 1.0) * PI) * 0.85
			sp.modulate.a = alpha

	# 2b. Fiery explosion core flame tongues
	for i in range(_flames.size() - 1, -1, -1):
		var d: Dictionary = _flames[i]
		d["life"] = float(d["life"]) - delta
		var sp: Sprite3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(sp):
			if is_instance_valid(sp):
				sp.queue_free()
			_flames.remove_at(i)
		else:
			var frac: float = 1.0 - float(d["life"]) / float(d["max_life"])
			var vel: Vector3 = d["vel"]
			sp.position += vel * delta
			d["vel"] = vel * maxf(0.0, 1.0 - delta * 2.5)
			var sc: float = float(d["base_scale"]) * (1.0 + frac * 0.42) * (1.0 - frac * 0.52)
			sp.scale = Vector3(sc, sc * 1.15, sc)
			sp.modulate.a = clampf((1.0 - frac) * 1.45, 0.0, 1.0)

	# 3. Decals ember cooling & slow expiration
	for i in range(_decals.size() - 1, -1, -1):
		var d: Dictionary = _decals[i]
		var dec: Decal = d["node"]
		if not is_instance_valid(dec):
			_decals.remove_at(i)
			continue
		if bool(d.get("expiring", false)):
			var fade: float = maxf(0.0, float(d["fade"]) - delta)
			d["fade"] = fade
			dec.modulate.a = float(d.get("base_alpha", 1.0)) * (fade / DECAL_FADE_TIME)
			if fade <= 0.0:
				_release_decal(dec)
				_decals.remove_at(i)
			continue
		var age: float = float(d["age"]) + delta
		d["age"] = age
		var cool: float = float(d["ember_cool"])
		if cool > 0.0:
			var e_frac: float = clampf(1.0 - age / cool, 0.0, 1.0)
			dec.emission_energy = float(d["base_em"]) * (e_frac * e_frac)
		var max_age: float = float(d["max_age"])
		if age >= max_age:
			_release_decal(dec)
			_decals.remove_at(i)
		elif age > max_age - 3.0:
			dec.modulate.a = float(d.get("base_alpha", 1.0)) * clampf((max_age - age) / 3.0, 0.0, 1.0)

	# 4. Physical bouncing ink-outlined hand-drawn 2.5D debris settling flat on floor tiles!
	for i in range(_debris.size() - 1, -1, -1):
		var d: Dictionary = _debris[i]
		var holder: Node3D = d["node"]
		var sp: Sprite3D = d["sprite"]
		if not is_instance_valid(holder) or not is_instance_valid(sp):
			_debris.remove_at(i)
			continue
		if bool(d.get("expiring", false)):
			var fade: float = maxf(0.0, float(d["fade"]) - delta)
			d["fade"] = fade
			sp.modulate.a = fade / DEBRIS_FADE_TIME
			if fade <= 0.0:
				holder.queue_free()
				_debris.remove_at(i)
			continue
		d["age"] = float(d["age"]) + delta
		if not bool(d["settled"]):
			var vel: Vector3 = d["vel"]
			vel.y -= 15.8 * delta
			holder.position += vel * delta
			sp.rotation.z += float(d["spin"]) * delta
			var ry: float = float(d["rest_y"])
			if holder.position.y <= ry:
				holder.position.y = ry
				if absf(vel.y) > 0.85:
					vel.y = -vel.y * 0.36
					vel.x *= 0.62
					vel.z *= 0.62
					d["spin"] = float(d["spin"]) * 0.62
				else:
					d["settled"] = true
					vel = Vector3.ZERO
					sp.rotation = Vector3(deg_to_rad(-82.0), randf_range(0.0, TAU), 0.0)
			d["vel"] = vel
		else:
			d["settled_age"] = float(d.get("settled_age", 0.0)) + delta
			if float(d["settled_age"]) >= DEBRIS_LINGER:
				d["expiring"] = true
				d["fade"] = DEBRIS_FADE_TIME

	# 4b. Physical bouncing glowing shell casings
	for i in range(_shells.size() - 1, -1, -1):
		var d: Dictionary = _shells[i]
		var mi: MeshInstance3D = d["node"]
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0 or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			_shells.remove_at(i)
			continue
		var vel: Vector3 = d["vel"]
		vel.y -= 14.5 * delta
		mi.position += vel * delta
		mi.rotation += (d["rot_vel"] as Vector3) * delta
		if mi.position.y <= 0.03:
			mi.position.y = 0.03
			vel.y = -vel.y * 0.45
			vel.x *= 0.65
			vel.z *= 0.65
			d["rot_vel"] = (d["rot_vel"] as Vector3) * 0.6
		d["vel"] = vel

	# 5. Fast MultiMesh razor spark needles & glitch cubes
	var mm := _spark_mm.multimesh
	var vis: int = 0
	for i in range(_sparks.size() - 1, -1, -1):
		var spk: Dictionary = _sparks[i]
		spk["life"] = float(spk["life"]) - delta
		if float(spk["life"]) <= 0.0:
			_sparks.remove_at(i)
			continue
		var vel: Vector3 = spk["vel"]
		vel.y -= 9.5 * delta
		var p: Vector3 = (spk["pos"] as Vector3) + vel * delta
		if p.y < 0.04:
			p.y = 0.04
			vel.y = -vel.y * 0.4
		spk["pos"] = p
		spk["vel"] = vel
		var t: float = float(spk["life"]) / float(spk["max_life"])
		var sz: float = float(spk["size"]) * (0.45 + 0.65 * t)
		var b_xform := Basis.IDENTITY
		if bool(spk["cube"]):
			b_xform = Basis.from_euler(Vector3(t * 6.0, t * 9.0, t * 4.0)).scaled(Vector3(sz * 1.4, sz * 1.4, sz * 0.45))
		else:
			var spd_len: float = vel.length()
			if spd_len > 0.08:
				var stretch: float = clampf(spd_len * 0.55, 1.2, 3.6)
				b_xform = Basis.looking_at(vel.normalized(), Vector3.UP).scaled(Vector3(sz * 0.55, sz * 0.55, sz * stretch))
			else:
				b_xform = Basis.IDENTITY.scaled(Vector3(sz * 0.5, sz * 0.5, sz))
		mm.set_instance_transform(vis, Transform3D(b_xform, p))
		var c: Color = spk["color"]
		mm.set_instance_color(vis, Color(c.r * 2.7, c.g * 2.7, c.b * 2.7, t))
		vis += 1
	mm.visible_instance_count = vis

	# 6. Expanding ground shockwave rings
	for i in range(_rings.size() - 1, -1, -1):
		var d: Dictionary = _rings[i]
		d["life"] = float(d["life"]) - delta
		var mi: MeshInstance3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(mi):
			_release_ring_node(mi)
			_rings.remove_at(i)
		else:
			var frac: float = 1.0 - float(d["life"]) / float(d["max_life"])
			var rad: float = lerpf(float(d["r_start"]), float(d["r_end"]), 1.0 - pow(1.0 - frac, 2.2))
			mi.scale = Vector3(rad, 0.12, rad)
			var c: Color = d["color"]
			_set_tint(mi, Color(c.r * 2.2, c.g * 2.2, c.b * 2.2, (1.0 - frac) * 0.88))

	# 6b. Expanding vertical 3D Mach / air-compression shock rings
	for i in range(_vrings.size() - 1, -1, -1):
		var d: Dictionary = _vrings[i]
		d["life"] = float(d["life"]) - delta
		var mi: MeshInstance3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(mi):
			_release_ring_node(mi)
			_vrings.remove_at(i)
		else:
			var frac: float = 1.0 - float(d["life"]) / float(d["max_life"])
			var rad: float = lerpf(float(d["r_start"]), float(d["r_end"]), 1.0 - pow(1.0 - frac, 2.5))
			mi.scale = Vector3(rad, 0.22 * (1.0 - frac * 0.65), rad)
			var c: Color = d["color"]
			_set_tint(mi, Color(c.r * 2.5, c.g * 2.5, c.b * 2.5, (1.0 - frac) * 0.92))

	# 7. Dual-layer swelling impact Rail Cannon beams (1.8x 2-frame pop -> razor ionized filament!)
	for i in range(_beams.size() - 1, -1, -1):
		var d: Dictionary = _beams[i]
		d["life"] = float(d["life"]) - delta
		var root: Node3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(root):
			_release_beam_node(d)
			_beams.remove_at(i)
		else:
			var t: float = clampf(float(d["life"]) / float(d["max_life"]), 0.0, 1.0)
			var prog: float = 1.0 - t
			# First 22% of beam life = explosive 1.8x impact flare swell!
			var swell: float = lerpf(1.85, 1.0, prog / 0.22) if prog < 0.22 else pow(t / 0.78, 1.45)
			var core_sc: float = swell * (1.15 if prog < 0.20 else 0.72)
			var length_3d: float = float(d["length"])
			var outer_node: MeshInstance3D = d["outer"]
			var core_node: MeshInstance3D = d["core"]
			outer_node.scale = Vector3(length_3d, float(d["outer_y"]) * swell, float(d["outer_z"]) * swell)
			core_node.scale = Vector3(length_3d, float(d["core_y"]) * core_sc, float(d["core_z"]) * core_sc)
			var c: Color = d["color"]
			_set_tint(outer_node, Color(c.r * 2.6, c.g * 2.6, c.b * 2.6, t))
			_set_tint(core_node, Color(3.6, 3.6, 3.8, minf(t * 1.4, 1.0)))

	# 7b. Hand-drawn 3-layer 3D Cyber Katana Slash Crescent Arcs (2-frame white-hot impact flash!)
	for i in range(_slashes.size() - 1, -1, -1):
		var d: Dictionary = _slashes[i]
		d["life"] = float(d["life"]) - delta
		var mi: MeshInstance3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			_slashes.remove_at(i)
		else:
			var t: float = clampf(float(d["life"]) / float(d["max_life"]), 0.0, 1.0)
			var prog: float = 1.0 - t
			var sc: float = 0.88 + prog * 0.24
			mi.scale = Vector3(sc, 1.0, sc)
			mi.rotation.y = float(d["base_y_rot"]) + float(d["swing_sign"]) * prog * 0.34
			var c: Color = d["color"]
			var ac: Color = d["accent"]
			var impact_boost: float = 3.6 if prog < 0.26 else 2.2
			var col_mix: Color = c.lerp(Color.WHITE, 0.82 if prog < 0.26 else 0.35)
			_set_tint(mi, Color(col_mix.r * impact_boost, col_mix.g * impact_boost, col_mix.b * impact_boost, pow(t, 0.72)))
			_set_tint(d["inner"], Color(ac.r * 2.2, ac.g * 2.2, ac.b * 2.2, pow(t, 0.85) * 0.85))

	# 7c. Hand-drawn Comic Muzzle Flashes & 2-Frame Impact Starbursts
	for i in range(_fx_sprites.size() - 1, -1, -1):
		var d: Dictionary = _fx_sprites[i]
		d["life"] = float(d["life"]) - delta
		var pivot: Node3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(pivot):
			if is_instance_valid(pivot):
				pivot.queue_free()
			_fx_sprites.remove_at(i)
		else:
			var t: float = clampf(float(d["life"]) / float(d["max_life"]), 0.0, 1.0)
			var prog: float = 1.0 - t
			var pop: float = lerpf(float(d["peak_pop"]), 0.65, prog) if bool(d["is_star"]) else lerpf(0.85, float(d["peak_pop"]), minf(prog * 2.5, 1.0)) * (0.55 + 0.45 * t)
			pivot.scale = Vector3(pop, pop, pop)
			var sp: Sprite3D = d["sprite"]
			var c: Color = d["color"]
			sp.modulate = Color(c.r, c.g, c.b, minf(t * 1.6, 1.0))

	# 7d. Anime "One-Flash" Katana Cross-Cut Razor Lines
	for i in range(_cuts.size() - 1, -1, -1):
		var d: Dictionary = _cuts[i]
		d["life"] = float(d["life"]) - delta
		var mi: MeshInstance3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(mi):
			_release_cut_node(mi)
			_cuts.remove_at(i)
		else:
			var t: float = clampf(float(d["life"]) / float(d["max_life"]), 0.0, 1.0)
			var prog: float = 1.0 - t
			mi.scale = Vector3(float(d["base_len"]) * (1.0 + prog * 0.55), 0.032 * t * 1.2, 0.042 * t * 1.2)
			var c: Color = d["color"]
			_set_tint(mi, Color(c.r * 3.2, c.g * 3.2, c.b * 3.2, t))

	# 8. Dash afterimages
	for i in range(_afterimages.size() - 1, -1, -1):
		var d: Dictionary = _afterimages[i]
		d["life"] = float(d["life"]) - delta
		var sp: Sprite3D = d["node"]
		if float(d["life"]) <= 0.0 or not is_instance_valid(sp):
			if is_instance_valid(sp):
				sp.queue_free()
			_afterimages.remove_at(i)
		else:
			var t: float = float(d["life"]) / float(d["max_life"])
			sp.modulate.a = t * 0.55

	# 9. ImmediateMesh arcs, tentacle whips & ultra-fast bullet tracers
	_line_mesh.clear_surfaces()
	var has_lines: bool = false
	for arr in [_arcs, _whips, _tracers]:
		for i in range(arr.size() - 1, -1, -1):
			var d: Dictionary = arr[i]
			d["life"] = float(d["life"]) - delta
			if float(d["life"]) <= 0.0:
				arr.remove_at(i)
			else:
				has_lines = true
	if has_lines:
		_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for arr in [_arcs, _whips, _tracers]:
			for d in arr:
				var t: float = float(d["life"]) / float(d["max_life"])
				var c: Color = d["color"]
				var col := Color(c.r * 2.5, c.g * 2.5, c.b * 2.5, t)
				var pts: Array = d["pts"]
				for k in range(pts.size() - 1):
					_line_mesh.surface_set_color(col)
					_line_mesh.surface_add_vertex(pts[k])
					_line_mesh.surface_set_color(col)
					_line_mesh.surface_add_vertex(pts[k + 1])
		_line_mesh.surface_end()

	# 10. Floating damage texts
	for i in range(_texts.size() - 1, -1, -1):
		var tx: Dictionary = _texts[i]
		tx["life"] = float(tx["life"]) - delta
		if float(tx["life"]) <= 0.0:
			_texts.remove_at(i)
		else:
			tx["world_pos"] = (tx["world_pos"] as Vector3) + Vector3(0.0, 1.35 * delta, 0.0)
	if _text_canvas != null:
		_text_canvas.queue_redraw()


func _draw_text_overlay(canvas: Node2D) -> void:
	if _font == null or camera_ref == null:
		return
	for tx in _texts:
		var wp: Vector3 = tx["world_pos"]
		if camera_ref.is_position_behind(wp):
			continue
		var sp: Vector2 = camera_ref.unproject_position(wp)
		var t: float = float(tx["life"]) / float(tx["max_life"])
		var pop: float = 1.0 + (0.35 if bool(tx["is_crit"]) else 0.16) * maxf(0.0, (t - 0.72) / 0.28)
		var base_sz: int = 23 if bool(tx["is_crit"]) else 16
		var fsize: int = maxi(12, int(round(float(base_sz) * pop)))
		var c: Color = tx["color"]
		var s_txt: String = str(tx["text"])
		canvas.draw_string(_font, sp + Vector2(2, 2), s_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize, Color(0.0, 0.0, 0.0, t * 0.92))
		canvas.draw_string(_font, sp, s_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize, Color(c.r, c.g, c.b, t))


class _Vfx3DTextOverlay extends Node2D:
	var owner_vfx: Vfx3DLayer = null
	func _draw() -> void:
		if owner_vfx != null:
			owner_vfx._draw_text_overlay(self)
