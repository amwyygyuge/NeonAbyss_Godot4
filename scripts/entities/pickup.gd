class_name PickupItem
extends Node3D

## 3D Glowing Floating Pickups (XP data crystals, nano-medkits, SAN stabilizers).
##
## 视觉按「资产优先」分层：`assets/models/pickup_<kind>.glb` → `assets/sprites/pickup_<kind>.png`
## → 程序化几何回退。美术落盘后无需改代码即可替换，见 `docs/ART_ASSET_REQUESTS.md` ART-PROP-002。

const S: float = Arena3DStage.WORLD_SCALE

const MODEL_DIR: String = "res://assets/models/"
const SPRITE_DIR: String = "res://assets/sprites/"
const KIND_XP: String = "xp"
const KIND_HP: String = "hp"
const KIND_SAN: String = "san"
const HOVER_Y: float = 0.36
const HOVER_AMPLITUDE: float = 0.075
const HOVER_HZ: float = 5.2
const SPIN_SPEED: float = 3.0
const COLLECT_DIST: float = 26.0
const XP_SIZE_SMALL: float = 0.26
const XP_SIZE_LARGE: float = 0.38
const XP_LARGE_THRESHOLD: float = 40.0
const MEDKIT_SIZE: float = 0.38
const AMPOULE_SIZE: float = 0.38
const CROSS_THICKNESS: float = 0.03
const CROSS_DEPTH: float = 0.008
const CROSS_LENGTH_RATIO: float = 0.62
const CROSS_FACE_OFFSET_RATIO: float = 0.5
const CROSS_CENTER_Y_RATIO: float = 0.06
const CROSS_TOP_Y_RATIO: float = 0.36
const SOUL_CORE_RADIUS: float = 0.055
const COLOR_HP: Color = Color(0.20, 1.0, 0.52, 1.0)
const COLOR_CROSS: Color = Color(0.92, 1.0, 0.96, 1.0)
const COLOR_SOUL_CORE: Color = Color(0.86, 0.92, 1.0, 1.0)
const GROUND_GLOW_TEX: String = "res://assets/textures/vfx/ground_glow.png"
const GLOW_DIAMETER: float = 1.05
const SPAWN_POP_TIME: float = 0.16
const SPAWN_POP_START: float = 0.45

var pos2d: Vector2 = Vector2.ZERO
var kind: String = KIND_XP
var value: float = 15.0
var magnetized: bool = false
var _time: float = 0.0
var _speed: float = 260.0
var _visual: Node3D = null
var _is_sprite: bool = false
var _spawn_t: float = 0.0
var _glow: Sprite3D = null


func setup(pos: Vector2, p_kind: String, p_value: float) -> void:
	pos2d = pos
	kind = p_kind
	value = p_value
	magnetized = false
	_time = randf() * TAU
	_spawn_t = 0.0
	position = Arena3DStage.to_world(pos2d, 0.0)
	_build_visual()
	_add_ground_glow()


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.position = Vector3(0.0, HOVER_Y, 0.0)
	add_child(_visual)

	var model := AssetLibrary.model_or_null(MODEL_DIR + "pickup_" + kind + ".glb", 1.0)
	if model != null:
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_visual.add_child(model)
		return

	var tex := AssetLibrary.texture_or_null(SPRITE_DIR + "pickup_" + kind + ".png")
	if tex != null:
		_build_sprite(tex)
		return

	_build_fallback_mesh()


func _build_sprite(tex: Texture2D) -> void:
	var sprite := Sprite3D.new()
	sprite.texture = tex
	sprite.shaded = false
	sprite.transparent = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.alpha_scissor_threshold = 0.35
	sprite.double_sided = true
	sprite.rotation_degrees.x = -32.0
	sprite.pixel_size = _target_height() / maxf(float(tex.get_height()), 1.0)
	_visual.add_child(sprite)
	_is_sprite = true


func _build_fallback_mesh() -> void:
	match kind:
		KIND_HP:
			_build_medkit()
		KIND_SAN:
			_build_ampoule()
		_:
			_build_crystal()


## 经验晶体：切面八面体，大掉落换成金色并放大。
func _build_crystal() -> void:
	var is_large: bool = value >= XP_LARGE_THRESHOLD
	var color: Color = GameData.COLOR_GOLD if is_large else GameData.COLOR_CYBER_CYAN
	var size: float = XP_SIZE_LARGE if is_large else XP_SIZE_SMALL
	var mi := MeshInstance3D.new()
	mi.mesh = _build_octahedron(size)
	mi.material_override = AssetLibrary.emissive_material(color, 2.8)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_visual.add_child(mi)


## 医疗箱：暗色箱体 + 发光十字，十字用两块薄板交叉，正面可读。
func _build_medkit() -> void:
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(MEDKIT_SIZE, MEDKIT_SIZE * 0.72, MEDKIT_SIZE)
	body.mesh = bm
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.06, 0.14, 0.10, 1.0)
	body_mat.metallic = 0.55
	body_mat.roughness = 0.35
	body.material_override = body_mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_visual.add_child(body)

	var cross_mat := AssetLibrary.emissive_material(COLOR_CROSS, 2.4)
	cross_mat.emission = COLOR_HP
	var long_side: float = MEDKIT_SIZE * CROSS_LENGTH_RATIO
	# 正面 + 顶面各一个十字：俯视机位下顶面才是一直可见的那一面。
	_add_cross(cross_mat, Vector3(0.0, MEDKIT_SIZE * CROSS_CENTER_Y_RATIO, MEDKIT_SIZE * CROSS_FACE_OFFSET_RATIO + CROSS_DEPTH), long_side, true)
	_add_cross(cross_mat, Vector3(0.0, MEDKIT_SIZE * CROSS_TOP_Y_RATIO + CROSS_DEPTH, 0.0), long_side, false)


func _add_cross(mat: StandardMaterial3D, center: Vector3, long_side: float, facing_z: bool) -> void:
	for is_vertical in [true, false]:
		var bar := MeshInstance3D.new()
		var bar_mesh := BoxMesh.new()
		var long_dim: float = long_side
		var short_dim: float = CROSS_THICKNESS
		if facing_z:
			bar_mesh.size = Vector3(short_dim if is_vertical else long_dim, long_dim if is_vertical else short_dim, CROSS_DEPTH)
		else:
			bar_mesh.size = Vector3(short_dim if is_vertical else long_dim, CROSS_DEPTH, long_dim if is_vertical else short_dim)
		bar.mesh = bar_mesh
		bar.position = center
		bar.material_override = mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.add_child(bar)


## 理智安瓿：紫色胶囊外壳 + 内部白色灵髓核心。
func _build_ampoule() -> void:
	var shell := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = AMPOULE_SIZE * 0.34
	capsule.height = AMPOULE_SIZE * 1.5
	capsule.radial_segments = 14
	shell.mesh = capsule
	var shell_mat := AssetLibrary.emissive_material(GameData.COLOR_ABYSS_PURPLE, 2.6)
	shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell_mat.albedo_color = Color(GameData.COLOR_ABYSS_PURPLE.r, GameData.COLOR_ABYSS_PURPLE.g, GameData.COLOR_ABYSS_PURPLE.b, 0.55)
	shell.material_override = shell_mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_visual.add_child(shell)

	var core := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = SOUL_CORE_RADIUS
	core_mesh.height = SOUL_CORE_RADIUS * 2.0
	core.mesh = core_mesh
	core.material_override = AssetLibrary.emissive_material(COLOR_SOUL_CORE, 3.4)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(core)


## 血量/理智是稀有掉落：加一层地面光晕让它们在混战中一眼可见（经验晶体数量多，不加）。
func _add_ground_glow() -> void:
	if kind == KIND_XP:
		return
	var tex := AssetLibrary.texture_or_null(GROUND_GLOW_TEX)
	if tex == null:
		return
	var tint: Color = COLOR_HP if kind == KIND_HP else GameData.COLOR_ABYSS_PURPLE
	_glow = Sprite3D.new()
	_glow.texture = tex
	_glow.shaded = false
	_glow.transparent = true
	_glow.rotation_degrees.x = -90.0
	_glow.position = Vector3(0.0, 0.02, 0.0)
	_glow.pixel_size = GLOW_DIAMETER / maxf(float(tex.get_width()), 1.0)
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_glow.material_override = mat
	add_child(_glow)


func _target_height() -> float:
	match kind:
		KIND_HP:
			return MEDKIT_SIZE
		KIND_SAN:
			return AMPOULE_SIZE
		_:
			return XP_SIZE_LARGE if value >= XP_LARGE_THRESHOLD else XP_SIZE_SMALL


## 单次构建的六顶点八面体（比 PrismMesh 更像数据晶体，且面数极低）。
func _build_octahedron(size: float) -> ArrayMesh:
	var half: float = size * 0.5
	var top := Vector3(0.0, half * 1.35, 0.0)
	var bottom := Vector3(0.0, -half * 1.35, 0.0)
	var sides := [Vector3(half, 0.0, 0.0), Vector3(0.0, 0.0, half), Vector3(-half, 0.0, 0.0), Vector3(0.0, 0.0, -half)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(sides.size()):
		var a: Vector3 = sides[i]
		var b: Vector3 = sides[(i + 1) % sides.size()]
		st.set_normal((a + b + top).normalized())
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(top)
		st.set_normal((b + a + bottom).normalized())
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(bottom)
	return st.commit()


func step(delta: float, player_pos: Vector2, magnet_radius: float) -> bool:
	_time += delta
	_spawn_t = minf(_spawn_t + delta, SPAWN_POP_TIME)
	var to_player: Vector2 = player_pos - pos2d
	var dist: float = to_player.length()
	if dist <= magnet_radius:
		magnetized = true
	if magnetized and dist > 0.001:
		_speed = minf(_speed + 980.0 * delta, 840.0)
		pos2d += (to_player / dist) * _speed * delta

	position = Arena3DStage.to_world(pos2d, 0.0)
	if _visual != null:
		_visual.position.y = HOVER_Y + sin(_time * HOVER_HZ) * HOVER_AMPLITUDE
		var pop: float = lerpf(SPAWN_POP_START, 1.0, _spawn_t / SPAWN_POP_TIME)
		_visual.scale = Vector3.ONE * pop
		if not _is_sprite:
			_visual.rotation.y = _time * SPIN_SPEED
	if _glow != null:
		_glow.scale = Vector3.ONE * (0.85 + 0.15 * sin(_time * 4.0))
	return dist <= COLLECT_DIST
