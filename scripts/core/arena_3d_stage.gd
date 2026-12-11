class_name Arena3DStage
extends Node3D

## 2.5D Dark Cyberpunk Diorama Signature Single Arena (Plan A: SECTOR-09 Abyssal Containment Helipad)
## Three-Layer Spatial Depth:
##   1) Sub-Deck Layer (Y = -2.2..0): Hollowed Central Abyssal Containment Pit + Rotating Eldritch Vortex + 3D Octagonal Lock Ring
##   2) Playfield Layer (Y = 0): Custom Multi-Material SAN-Reactive Floor Shader + 3D Energy Anchor Pillars + 3D Modular Safety Barriers + 4 Corner Beacon Floodlight Towers + Destructible 3D Props
##   3) Backdrop Layer (Outside Parapet): Rainy Cyberpunk Skyscraper Skyline + Additive Glowing Holographic Neon Billboards + Sweeping Searchlight Beams
## WebGL2 (gl_compatibility) automatic visual compensation + Reserved SAN-Reactive Component Hooks!

const WORLD_SCALE: float = 0.01 # 100 logical px = 1.0 meter
const PIT_RADIUS_WORLD: float = 2.45
const SEARCHLIGHT_CONE_TEX: String = "res://assets/textures/helipad/searchlight_cone.png"

## Compatibility(Web) 与 Forward+ 的亮度对齐系数：同机位同 SAN 截图实测，
## Compatibility 无 SSAO/SSIL/体积雾，直接套桌面参数会偏亮，所以主光与环境光要压低。
const COMPAT_KEY_MULT: float = 0.6
const COMPAT_AMBIENT_MULT: float = 0.30
const COMPAT_EXPOSURE: float = 0.88
const COMPAT_GLOW_INTENSITY: float = 0.70
const COMPAT_GLOW_BLOOM: float = 0.10
## 地板/氛围可以随 SAN 变化；建筑、道具、灯光、广告牌的颜色永远保持关卡原色。
const SAN_AMBIENT_ABYSS: Color = Color(0.34, 0.07, 0.26, 1.0)
const SAN_KEY_ABYSS: Color = Color(1.0, 0.42, 0.62, 1.0)
const SAN_RAIN_ABYSS: Color = Color(0.95, 0.22, 0.34, 1.0)

const SAN_FLICKER_BASE_HZ: float = 3.4
const SAN_FLICKER_ABYSS_HZ: float = 9.0
const DESKTOP_EXPOSURE: float = 1.06
const DESKTOP_GLOW_INTENSITY: float = 0.56
const DESKTOP_GLOW_BLOOM: float = 0.10

var camera: Camera3D = null
var current_half_size: Vector2 = Vector2(1160.0, 820.0)
var current_theme: Dictionary = {}
var current_stage_id: String = RoomLibrary.DEFAULT_STAGE_ID
var obstacles: Array[Dictionary] = [] # Destructible props
var solid_walls: Array[Rect2] = []    # Indestructible tactical cover walls/pillars
var nav: GridNav = GridNav.new()

var is_web_compat: bool = false
var _force_web_preview: bool = false
var graphics_quality: int = GraphicsQuality.DEFAULT_LEVEL
var _stage_intensity: int = 0 # 0 = Wave 1..3 Sealed, 1 = Wave 4..6 Leaking, 2 = Wave 7 Boss Breach!

# --- SAN Reactive Hooks（仅地板与节奏；装饰物不参与配色） ---
var enable_floor_san_morph: bool = true      # Live: drives arena_floor_abyss.gdshader SAN uniforms
var _san_madness_smooth: float = 0.0         # 0..1 (low SAN corruption)
var _san_hyperclock_smooth: float = 0.0      # 0..1 (high SAN cyber grid)
var _abyss_breach_smooth: float = 0.0        # 0..1 (wave escalation / pit breach)

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _room_root: Node3D = null
var _props_root: Node3D = null
var _floor_shader_mat: ShaderMaterial = null

var _pit_vortex_mesh: MeshInstance3D = null
var _pit_grate_mesh: MeshInstance3D = null
var _pit_grate_mat: StandardMaterial3D = null
var _pit_light: OmniLight3D = null
var _searchlights: Array[Node3D] = []
var _billboard_mats: Array[StandardMaterial3D] = []
var _neon_lights: Array[OmniLight3D] = []
var _neon_base_colors: Array[Color] = []
var _beacon_lights: Array[OmniLight3D] = []
var _rain_mesh: MultiMeshInstance3D = null
var _rain_drops: Array[Vector3] = []
var _ember_mesh: MultiMeshInstance3D = null
var _ember_pos: Array[Vector3] = []
var _ember_speed: Array[float] = []
var _ember_phase: Array[float] = []
var _time: float = 0.0
var _scenes_ready: bool = false
## 灯光/广告牌这类装饰动画按 15Hz 更新：省下每帧的灯光与材质重传（WebGL2 上开销明显）。
var _deco_accum: float = 0.0
const DECO_TICK: float = 0.066

var _prop_scenes: Dictionary = {}
var _arch_scenes: Dictionary = {}

# Camera diorama rig parameters (narrow 31 deg lens + Tilt-Shift DOF)
var _cam_base_offset := Vector3(0.0, 13.8, 9.8)
var _cam_current_target := Vector3.ZERO


static func to_world(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x * WORLD_SCALE, y, p.y * WORLD_SCALE)


static func to_2d(v: Vector3) -> Vector2:
	return Vector2(v.x / WORLD_SCALE, v.z / WORLD_SCALE)


func _ready() -> void:
	is_web_compat = OS.has_feature("web") or (RenderingServer.get_current_rendering_method() == "gl_compatibility")
	_setup_environment()
	_setup_lighting()
	_build_cyber_rain()
	_build_abyss_embers()
	_setup_camera()
	# Web 舞台由 main 的启动序列调用 `prepare_room_async()` 逐帧装配；
	# 桌面（含 GL 兼容预览/无头测试）同步装配，测试依赖 arena 建好即可用。
	if OS.has_feature("web"):
		return
	_preload_3d_scenes()
	_scenes_ready = true
	load_room(RoomLibrary.get_stage())


func _use_compat_lighting() -> bool:
	return is_web_compat or _force_web_preview


## 画质档位：桌面应用 MSAA / 3D 渲染缩放 / 后处理开关；Web 兼容渲染保留既有调校。
func apply_graphics_quality(level: int) -> void:
	graphics_quality = GraphicsQuality.clamp_level(level)
	_apply_viewport_quality()
	_apply_theme_environment(current_theme)


func _apply_viewport_quality() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if _use_compat_lighting():
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.scaling_3d_scale = 1.0
		return
	match graphics_quality:
		GraphicsQuality.Level.LOW:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_scale = GraphicsQuality.LOW_RENDER_SCALE
		GraphicsQuality.Level.MEDIUM:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.scaling_3d_scale = GraphicsQuality.MEDIUM_RENDER_SCALE
		_:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.scaling_3d_scale = GraphicsQuality.HIGH_RENDER_SCALE


func _apply_quality_environment(env: Environment, compat: bool) -> void:
	if compat:
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
		return
	match graphics_quality:
		GraphicsQuality.Level.LOW:
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.ssr_enabled = false
			env.volumetric_fog_enabled = false
		GraphicsQuality.Level.MEDIUM:
			env.ssao_enabled = true
			env.ssil_enabled = false
			env.ssr_enabled = false
			env.volumetric_fog_enabled = false
		_:
			env.ssao_enabled = true
			env.ssil_enabled = true
			env.ssr_enabled = true
			env.volumetric_fog_enabled = true


func toggle_web_preview_mode() -> bool:
	_force_web_preview = not _force_web_preview
	_apply_theme_environment(current_theme)
	_apply_viewport_quality()
	if _floor_shader_mat != null:
		_floor_shader_mat.set_shader_parameter("compat_boost", 1.0 if _use_compat_lighting() else 0.0)
	return _force_web_preview


func toggle_floor_san_morph() -> bool:
	enable_floor_san_morph = not enable_floor_san_morph
	return enable_floor_san_morph


func set_stage_intensity(level: int) -> void:
	_stage_intensity = clampi(level, 0, 2)
	if _pit_grate_mesh != null and is_instance_valid(_pit_grate_mesh):
		# Boss Wave (Lv.2): Containment grating shatters open revealing the full Abyssal Pit!
		_pit_grate_mesh.visible = (_stage_intensity < 2)


func set_san_visual_state(madness_ratio: float, hyperclock_ratio: float) -> void:
	# Smooth visual hook called every frame from CombatArena / Main
	if not enable_floor_san_morph:
		_san_madness_smooth = lerpf(_san_madness_smooth, 0.0, 0.12)
		_san_hyperclock_smooth = lerpf(_san_hyperclock_smooth, 0.0, 0.12)
		return
	_san_madness_smooth = lerpf(_san_madness_smooth, clampf(madness_ratio, 0.0, 1.0), 0.10)
	_san_hyperclock_smooth = lerpf(_san_hyperclock_smooth, clampf(hyperclock_ratio, 0.0, 1.0), 0.10)


const PROP_SCENE_PATHS: Dictionary = {
	"gurney": "res://assets/models/prop_gurney.glb",
	"terminal": "res://assets/models/prop_terminal.glb",
	"crate": "res://assets/models/prop_crate.glb",
}
const ARCH_SCENE_PATHS: Dictionary = {
	"pillar": "res://assets/models/arch_pillar.glb",
	"barrier": "res://assets/models/arch_barrier.glb",
	"beacon": "res://assets/models/arch_beacon_tower.glb",
	"pit_ring": "res://assets/models/arch_pit_ring.glb",
}


func _preload_3d_scenes() -> void:
	for k in PROP_SCENE_PATHS:
		_load_scene_into(_prop_scenes, k, str(PROP_SCENE_PATHS[k]))
	for k in ARCH_SCENE_PATHS:
		_load_scene_into(_arch_scenes, k, str(ARCH_SCENE_PATHS[k]))


func _load_scene_into(into: Dictionary, key: String, path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var scene := load(path) as PackedScene
	if scene != null:
		into[key] = scene


## Web 启动序列：GLB 逐个跨帧加载（单个 180-280ms，不拆会触发 Chrome「页面无响应」），
## 全部就绪后再一次性装配房间。`on_progress(done, total)` 驱动加载条。
func prepare_room_async(room: RoomData, on_progress: Callable = Callable()) -> void:
	if room == null:
		return
	var total: int = PROP_SCENE_PATHS.size() + ARCH_SCENE_PATHS.size()
	var done: int = 0
	for k in PROP_SCENE_PATHS:
		await get_tree().process_frame
		_load_scene_into(_prop_scenes, k, str(PROP_SCENE_PATHS[k]))
		done += 1
		if on_progress.is_valid():
			on_progress.call(done, total)
	for k in ARCH_SCENE_PATHS:
		await get_tree().process_frame
		_load_scene_into(_arch_scenes, k, str(ARCH_SCENE_PATHS[k]))
		done += 1
		if on_progress.is_valid():
			on_progress.call(done, total)
	_scenes_ready = true
	load_room(room)
	if on_progress.is_valid():
		on_progress.call(total, total)


func load_room(room: RoomData) -> void:
	if room == null:
		return
	if not _scenes_ready:
		return
	current_stage_id = room.id
	current_half_size = room.half_size
	current_theme = RoomLibrary.get_theme(room.theme_id)
	solid_walls = room.get_solid_wall_rects()
	obstacles.clear()
	_neon_lights.clear()
	_neon_base_colors.clear()
	_beacon_lights.clear()
	_searchlights.clear()
	_billboard_mats.clear()
	_floor_shader_mat = null
	_pit_vortex_mesh = null
	_pit_grate_mesh = null
	_pit_grate_mat = null
	_pit_light = null
	_stage_intensity = 0
	_abyss_breach_smooth = 0.0

	if _room_root != null and is_instance_valid(_room_root):
		_room_root.queue_free()
	_room_root = Node3D.new()
	_room_root.name = "Sector09HelipadRoot"
	add_child(_room_root)

	_apply_theme_environment(current_theme)
	StageLayout.for_landmark(room.landmark_type).build(self, room, current_theme)
	_spawn_room_props(room)

	if _rain_mesh != null:
		_rain_mesh.visible = bool(current_theme.get("rain_enabled", true))

	nav.rebuild(current_half_size, solid_walls, 68.0)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.018, 0.036, 1.0)

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.05, 0.10, 0.22, 1.0)
	sky_mat.sky_horizon_color = Color(0.18, 0.34, 0.56, 1.0)
	sky_mat.sky_curve = 0.24
	sky_mat.sky_energy_multiplier = 1.55
	sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.10, 1.0)
	sky_mat.ground_horizon_color = Color(0.24, 0.12, 0.36, 1.0)
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.21, 0.34, 1.0)
	env.ambient_light_energy = 0.58

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06
	env.tonemap_white = 5.4

	var compat: bool = _use_compat_lighting()
	_apply_quality_environment(env, compat)
	env.ssao_radius = 0.95
	env.ssao_intensity = 2.35
	env.ssao_power = 1.55

	env.ssil_radius = 3.2
	env.ssil_intensity = 0.85

	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.08
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25

	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.56
	env.glow_strength = 0.98
	env.glow_bloom = 0.10
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.volumetric_fog_density = 0.0028
	env.volumetric_fog_albedo = Color(0.15, 0.23, 0.40, 1.0)
	env.volumetric_fog_emission = Color(0.003, 0.005, 0.012, 1.0)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 32.0

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.14

	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)
	_apply_viewport_quality()


func _apply_theme_environment(theme: Dictionary) -> void:
	var compat: bool = _use_compat_lighting()
	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		_apply_quality_environment(env, compat)
		env.ambient_light_color = theme.get("ambient_color", Color(0.14, 0.21, 0.34, 1.0))
		env.ambient_light_energy = float(theme.get("ambient_energy", 0.58)) * (COMPAT_AMBIENT_MULT if compat else 1.0)
		env.tonemap_exposure = COMPAT_EXPOSURE if compat else DESKTOP_EXPOSURE
		env.glow_intensity = COMPAT_GLOW_INTENSITY if compat else DESKTOP_GLOW_INTENSITY
		env.glow_bloom = COMPAT_GLOW_BLOOM if compat else DESKTOP_GLOW_BLOOM
		if compat:
			# 最宽的两级辉光模糊占大头调，Web 上关掉对观感影响很小。
			env.set_glow_level(5, 0.0)
			env.set_glow_level(6, 0.0)
		env.volumetric_fog_albedo = theme.get("fog_albedo", Color(0.15, 0.23, 0.40, 1.0))
	if _sun_light != null:
		_sun_light.light_color = theme.get("key_color", Color(0.72, 0.85, 1.0, 1.0))
		_sun_light.light_energy = float(theme.get("key_energy", 1.12)) * (COMPAT_KEY_MULT if compat else 1.0)


func _setup_lighting() -> void:
	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "KeyMoonlight"
	_sun_light.light_color = Color(0.72, 0.85, 1.0, 1.0)
	_sun_light.light_energy = 1.12
	_sun_light.shadow_enabled = true
	_sun_light.shadow_blur = 1.40
	_sun_light.shadow_bias = 0.025
	_sun_light.shadow_normal_bias = 0.65
	_sun_light.shadow_opacity = 0.84
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	# WebGL2 阴影贴图分辨率吃紧：拉近取景距离能少渲一大片场景外投影体。
	_sun_light.directional_shadow_max_distance = 30.0 if _use_compat_lighting() else 42.0
	_sun_light.rotation_degrees = Vector3(-50.0, 26.0, 0.0)
	add_child(_sun_light)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.36, 0.20, 0.66, 1.0)
	rim.light_energy = 0.52 if _use_compat_lighting() else 0.30
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-32.0, -148.0, 0.0)
	add_child(rim)


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _pbr_tex(_theme_id: String, file: String) -> Texture2D:
	var helipad: Texture2D = _load_tex("res://assets/textures/helipad/deck_pbr/" + file)
	return helipad if helipad != null else _load_tex("res://assets/textures/floor_pbr/" + file)


func _make_box(size: Vector3, pos: Vector3, mat: Material, cast_shadow: bool = true, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else _room_root).add_child(mi)
	return mi


func _make_emissive_mat(col: Color, energy: float = 3.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.22
	return m


func _place_glb_normalized(scene_res: PackedScene, parent: Node3D, world_pos: Vector3, rot_y_deg: float, target_size: Vector3, keep_uniform_y: bool = true) -> Node3D:
	if scene_res == null:
		return null
	var holder := Node3D.new()
	holder.position = world_pos
	holder.rotation_degrees.y = rot_y_deg
	parent.add_child(holder)

	var inst := scene_res.instantiate() as Node3D
	if inst == null:
		return holder
	holder.add_child(inst)
	AssetLibrary.enable_mesh_shadows(inst)

	var aabb := _compute_hierarchy_aabb(inst)
	if aabb.size.y > 0.001 and aabb.size.x > 0.001 and aabb.size.z > 0.001:
		var sx: float = target_size.x / aabb.size.x
		var sy: float = target_size.y / aabb.size.y
		var sz: float = target_size.z / aabb.size.z
		var sc: Vector3 = Vector3(sy, sy, sy) if keep_uniform_y else Vector3(sx, sy, sz)
		inst.scale = sc
		var center_xz := Vector3(
			(aabb.position.x + aabb.size.x * 0.5) * sc.x,
			aabb.position.y * sc.y,
			(aabb.position.z + aabb.size.z * 0.5) * sc.z
		)
		inst.position = Vector3(-center_xz.x, -center_xz.y, -center_xz.z)
	return holder


# =============================================================================
# LAYER 1 & 2A: MULTI-MATERIAL HELIPAD FLOOR SHADER + SUNKEN ABYSSAL PIT
# =============================================================================
func _build_helipad_floor_and_pit(_room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = current_half_size * WORLD_SCALE
	var floor_w: float = half.x * 2.0 + 1.8
	var floor_d: float = half.y * 2.0 + 1.8

	# 1. Custom Multi-Material SAN-Reactive Floor Shader (Hollowed Center Pit + Puddles + Steel Grates + Helipad Ring)
	var floor_shader := load("res://shaders/arena_floor_abyss.gdshader") as Shader
	var floor_mat: Material = null
	if floor_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = floor_shader
		var base_t := _pbr_tex(_room.theme_id, "basecolor.png")
		var norm_t := _pbr_tex(_room.theme_id, "normal.png")
		var smooth_t := _pbr_tex(_room.theme_id, "smoothness.png")
		var metal_t := _pbr_tex(_room.theme_id, "metallic.png")
		if base_t != null:
			sm.set_shader_parameter("albedo_tex", base_t)
		if norm_t != null:
			sm.set_shader_parameter("normal_tex", norm_t)
		if smooth_t != null:
			sm.set_shader_parameter("smoothness_tex", smooth_t)
		if metal_t != null:
			sm.set_shader_parameter("metallic_tex", metal_t)
		sm.set_shader_parameter("deck_tint", theme.get("floor_tint", Color(0.56, 0.66, 0.78, 1.0)))
		sm.set_shader_parameter("arena_half_world", half)
		sm.set_shader_parameter("pit_radius", PIT_RADIUS_WORLD)
		sm.set_shader_parameter("compat_boost", 1.0 if _use_compat_lighting() else 0.0)
		_floor_shader_mat = sm
		floor_mat = sm
	else:
		var fb := StandardMaterial3D.new()
		fb.albedo_color = Color(0.20, 0.26, 0.34, 1.0)
		floor_mat = fb

	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "HelipadDeckFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(floor_w, floor_d)
	plane.subdivide_width = 12
	plane.subdivide_depth = 12
	floor_mi.mesh = plane
	floor_mi.material_override = floor_mat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_room_root.add_child(floor_mi)

	# Heavy steel platform underside slab (gives real rooftop overhang thickness!)
	var under_mat := StandardMaterial3D.new()
	under_mat.albedo_color = Color(0.06, 0.08, 0.12, 1.0)
	under_mat.metallic = 0.65
	under_mat.roughness = 0.55
	_make_box(Vector3(floor_w + 0.5, 1.4, 0.45), Vector3(0.0, -0.72, half.y + 0.9), under_mat, false)
	_make_box(Vector3(floor_w + 0.5, 1.4, 0.45), Vector3(0.0, -0.72, -half.y - 0.9), under_mat, false)
	_make_box(Vector3(0.45, 1.4, floor_d + 0.5), Vector3(-half.x - 0.9, -0.72, 0.0), under_mat, false)
	_make_box(Vector3(0.45, 1.4, floor_d + 0.5), Vector3(half.x + 0.9, -0.72, 0.0), under_mat, false)

	# 2. Sub-Deck Central Abyssal Containment Pit (Y = -2.0m .. 0.0m)
	var pit_root := Node3D.new()
	pit_root.name = "AbyssalContainmentPit"
	_room_root.add_child(pit_root)

	# Deep dark cylindrical shaft wall lining the pit interior
	var shaft_mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = PIT_RADIUS_WORLD + 0.05
	cyl.bottom_radius = PIT_RADIUS_WORLD + 0.05
	cyl.height = 2.4
	cyl.radial_segments = 24
	cyl.cap_top = false
	cyl.cap_bottom = false
	shaft_mi.mesh = cyl
	shaft_mi.position = Vector3(0.0, -1.22, 0.0)
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.albedo_color = Color(0.04, 0.03, 0.08, 1.0)
	shaft_mat.cull_mode = BaseMaterial3D.CULL_FRONT # Inside-facing shaft wall
	shaft_mat.metallic = 0.7
	shaft_mat.roughness = 0.45
	shaft_mi.material_override = shaft_mat
	shaft_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit_root.add_child(shaft_mi)

	# Glowing Abyssal Vortex disc deep inside the pit (3D parallax as camera moves!)
	var vortex_tex := _load_tex("res://assets/textures/helipad/abyss_pit_vortex.png")
	_pit_vortex_mesh = MeshInstance3D.new()
	var vp := PlaneMesh.new()
	vp.size = Vector2(PIT_RADIUS_WORLD * 2.15, PIT_RADIUS_WORLD * 2.15)
	_pit_vortex_mesh.mesh = vp
	_pit_vortex_mesh.position = Vector3(0.0, -1.45, 0.0)
	var v_mat := StandardMaterial3D.new()
	v_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	v_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	if vortex_tex != null:
		v_mat.albedo_texture = vortex_tex
	else:
		v_mat.albedo_color = Color(0.60, 0.14, 0.96, 1.0)
	_pit_vortex_mesh.material_override = v_mat
	_pit_vortex_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit_root.add_child(_pit_vortex_mesh)

	# Translucent Holographic Containment Grating Seal at Y = -0.02m (walkable, shatters on Boss Wave!)
	_pit_grate_mesh = MeshInstance3D.new()
	var gp := CylinderMesh.new()
	gp.top_radius = PIT_RADIUS_WORLD - 0.06
	gp.bottom_radius = PIT_RADIUS_WORLD - 0.06
	gp.height = 0.03
	gp.radial_segments = 24
	_pit_grate_mesh.mesh = gp
	_pit_grate_mesh.position = Vector3(0.0, -0.03, 0.0)
	_pit_grate_mat = StandardMaterial3D.new()
	_pit_grate_mat.albedo_color = Color(0.0, 0.88, 1.0, 0.16)
	_pit_grate_mat.emission_enabled = true
	_pit_grate_mat.emission = Color(0.0, 0.92, 1.0, 1.0)
	_pit_grate_mat.emission_energy_multiplier = 1.65
	_pit_grate_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pit_grate_mat.roughness = 0.15
	_pit_grate_mesh.material_override = _pit_grate_mat
	_pit_grate_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit_root.add_child(_pit_grate_mesh)

	# 3D Hero Octagonal Containment Collar Ring framing the central pit!
	var pit_ring_scene: PackedScene = _arch_scenes.get("pit_ring", null)
	if pit_ring_scene != null:
		var ring_node := _place_glb_normalized(pit_ring_scene, pit_root, Vector3(0.0, -0.05, 0.0), 22.5, Vector3(PIT_RADIUS_WORLD * 2.52, 0.52, PIT_RADIUS_WORLD * 2.52), false)

	# Upward Abyssal Pit Light illuminating nearby combat & characters from beneath!
	_pit_light = OmniLight3D.new()
	_pit_light.position = Vector3(0.0, -0.45, 0.0)
	_pit_light.light_color = Color(0.62, 0.16, 0.98, 1.0)
	_pit_light.light_energy = 4.6 * (1.45 if _use_compat_lighting() else 1.0)
	_pit_light.omni_range = 10.5
	_pit_light.omni_attenuation = 1.25
	_pit_light.light_volumetric_fog_energy = 2.2
	pit_root.add_child(_pit_light)


# =============================================================================
# LAYER 2B: 3D MODULAR INDUSTRIAL SAFETY PARAPETS (OPEN SKYLINE VIEW!)
# =============================================================================
func _build_modular_rooftop_parapet(_room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = current_half_size * WORLD_SCALE
	var barrier_scene: PackedScene = _arch_scenes.get("barrier", null)
	var parapet_root := Node3D.new()
	parapet_root.name = "ModularParapet3D"
	_room_root.add_child(parapet_root)

	var seg_len: float = 3.75
	var seg_h: float = 1.08
	var seg_t: float = 0.58

	if barrier_scene != null:
		# North Edge (8 modular segments spanning wide helipad X cleanly without stretching!)
		var count_x: int = maxi(int(round(half.x * 2.0 / 3.9)), 6)
		var span_x: float = half.x * 2.0
		var step_x: float = span_x / float(count_x)
		for i in range(count_x):
			var cx: float = -half.x + step_x * (float(i) + 0.5)
			var seg := _place_glb_normalized(barrier_scene, parapet_root, Vector3(cx, 0.0, -half.y - 0.18), 0.0, Vector3(step_x - 0.08, seg_h, seg_t), false)

		# West & East Edges (6 modular segments each)
		var count_z: int = maxi(int(round(half.y * 2.0 / 3.7)), 4)
		var span_z: float = half.y * 2.0
		var step_z: float = span_z / float(count_z)
		for i in range(count_z):
			var cz: float = -half.y + step_z * (float(i) + 0.5)
			var seg_w := _place_glb_normalized(barrier_scene, parapet_root, Vector3(-half.x - 0.18, 0.0, cz), 90.0, Vector3(step_z - 0.08, seg_h, seg_t), false)
			var seg_e := _place_glb_normalized(barrier_scene, parapet_root, Vector3(half.x + 0.18, 0.0, cz), -90.0, Vector3(step_z - 0.08, seg_h, seg_t), false)
	else:
		# Fallback clean low metal curb if GLB missing
		var curb_mat := StandardMaterial3D.new()
		curb_mat.albedo_color = Color(0.14, 0.18, 0.24, 1.0)
		curb_mat.metallic = 0.72
		curb_mat.roughness = 0.42
		_make_box(Vector3(half.x * 2.0 + 0.8, 0.95, 0.48), Vector3(0.0, 0.475, -half.y - 0.24), curb_mat, true, parapet_root)
		_make_box(Vector3(0.48, 0.95, half.y * 2.0 + 0.8), Vector3(-half.x - 0.24, 0.475, 0.0), curb_mat, true, parapet_root)
		_make_box(Vector3(0.48, 0.95, half.y * 2.0 + 0.8), Vector3(half.x + 0.24, 0.475, 0.0), curb_mat, true, parapet_root)

	# South camera-side low cutaway safety lip so foreground view stays unobstructed
	var south_mat := StandardMaterial3D.new()
	south_mat.albedo_color = Color(0.09, 0.12, 0.17, 1.0)
	south_mat.metallic = 0.76
	south_mat.roughness = 0.36
	_make_box(Vector3(half.x * 2.0 + 0.6, 0.26, 0.38), Vector3(0.0, 0.13, half.y + 0.19), south_mat, false, parapet_root)

	# Glowing perimeter floor neon accent strips & rim OmniLights
	var neon_a: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)
	var neon_b: Color = theme.get("neon_secondary", GameData.COLOR_CYBER_MAGENTA)
	var border_mat := _make_emissive_mat(neon_a, 2.2)
	_make_box(Vector3(half.x * 2.0, 0.025, 0.055), Vector3(0.0, 0.016, -half.y + 0.05), border_mat, false, parapet_root)
	_make_box(Vector3(half.x * 2.0, 0.025, 0.055), Vector3(0.0, 0.016, half.y - 0.05), border_mat, false, parapet_root)
	_make_box(Vector3(0.055, 0.025, half.y * 2.0), Vector3(-half.x + 0.05, 0.016, 0.0), border_mat, false, parapet_root)
	_make_box(Vector3(0.055, 0.025, half.y * 2.0), Vector3(half.x - 0.05, 0.016, 0.0), border_mat, false, parapet_root)

	# Soft deck wash OmniLights along north & sides for wet neon reflection pools
	var wash_specs: Array = [
		[Vector3(-half.x * 0.55, 1.6, -half.y + 0.8), neon_a, 2.5, 10.5],
		[Vector3(half.x * 0.55, 1.6, -half.y + 0.8), neon_b, 2.5, 10.5],
		[Vector3(-half.x + 0.9, 1.4, 0.0), neon_b, 2.1, 9.5],
		[Vector3(half.x - 0.9, 1.4, 0.0), neon_a, 2.1, 9.5],
	]
	var wash_step: int = 2 if _use_compat_lighting() else 1 # WebGL2 每像素光照更贵：隔一盏取对角线
	for wi in range(0, wash_specs.size(), wash_step):
		var ws: Array = wash_specs[wi]
		var l := OmniLight3D.new()
		l.position = ws[0]
		l.light_color = ws[1]
		l.light_energy = float(ws[2]) * (1.45 if _use_compat_lighting() else 1.0)
		l.omni_range = float(ws[3]) * (1.15 if _use_compat_lighting() else 1.0)
		l.omni_attenuation = 1.32
		l.light_volumetric_fog_energy = 1.4
		_room_root.add_child(l)
		_neon_lights.append(l)
		_neon_base_colors.append(ws[1])


# =============================================================================
# LAYER 2C: 3D HEAVY CYBER ENERGY ANCHOR PILLARS (REPLACES BOXMESH!)
# =============================================================================
func _build_3d_anchor_pillars(room: RoomData, theme: Dictionary) -> void:
	if room.solid_walls.is_empty():
		return
	var pillar_scene: PackedScene = _arch_scenes.get("pillar", null)
	var neon_a: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)

	for i in range(room.solid_walls.size()):
		var w: Dictionary = room.solid_walls[i]
		var c2d: Vector2 = w.get("pos", Vector2.ZERO)
		var sz2d: Vector2 = w.get("size", Vector2(142.0, 142.0))
		var h: float = float(w.get("height", 3.25))
		var base_p: Vector3 = to_world(c2d, 0.0)
		var sx: float = sz2d.x * WORLD_SCALE
		var sz: float = sz2d.y * WORLD_SCALE

		if pillar_scene != null:
			var rot_y: float = 45.0 + float(i) * 90.0
			var p_node := _place_glb_normalized(pillar_scene, _room_root, base_p, rot_y, Vector3(sx * 1.08, h, sz * 1.08), false)
		else:
			var fb_mat := StandardMaterial3D.new()
			fb_mat.albedo_color = Color(0.16, 0.20, 0.28, 1.0)
			fb_mat.metallic = 0.7
			_make_box(Vector3(sx, h, sz), base_p + Vector3(0.0, h * 0.5, 0.0), fb_mat, true)

		# Subtle cyan anchor collar light around each energy pillar base
		var pl := OmniLight3D.new()
		pl.position = base_p + Vector3(0.0, 1.25, 0.0)
		pl.light_color = neon_a
		pl.light_energy = 1.45 * (1.22 if _use_compat_lighting() else 1.0)
		pl.omni_range = 5.4
		pl.omni_attenuation = 1.4
		_room_root.add_child(pl)
		_neon_lights.append(pl)
		_neon_base_colors.append(neon_a)


# =============================================================================
# LAYER 2D: 4 CORNER 3D AVIATION BEACON & FLOODLIGHT TOWERS + SWEEPING BEAMS
# =============================================================================
func _build_corner_beacon_towers_and_searchlights(_room: RoomData, _theme: Dictionary) -> void:
	var half: Vector2 = current_half_size * WORLD_SCALE
	var beacon_scene: PackedScene = _arch_scenes.get("beacon", null)
	var corners: Array = [
		[Vector3(-half.x - 0.55, 0.0, -half.y - 0.55), -45.0],
		[Vector3(half.x + 0.55, 0.0, -half.y - 0.55),  -135.0],
		[Vector3(-half.x - 0.55, 0.0, half.y + 0.35),   45.0],
		[Vector3(half.x + 0.55, 0.0, half.y + 0.35),    135.0],
	]

	for idx in range(corners.size()):
		var cpos: Vector3 = corners[idx][0]
		var crot: float = float(corners[idx][1])
		if beacon_scene != null:
			var b_node := _place_glb_normalized(beacon_scene, _room_root, cpos, crot, Vector3(1.85, 4.35, 1.85), true)
		if _use_compat_lighting() and idx % 2 == 1:
			continue # 对角只留两盏；塔体与警示色仍靠自发光网格

		var bl := OmniLight3D.new()
		bl.position = cpos + Vector3(0.0, 4.25, 0.0)
		bl.light_color = Color(1.0, 0.18, 0.24, 1.0)
		bl.light_energy = 3.0 * (1.2 if _use_compat_lighting() else 1.0)
		bl.omni_range = 9.5
		_room_root.add_child(bl)
		_beacon_lights.append(bl)

	# 2 Sweeping Volumetric-Feel Searchlight Beams from North-West & North-East Towers
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(0.45, 0.85, 1.0, 0.065)
	var cone_tex := AssetLibrary.texture_or_null(SEARCHLIGHT_CONE_TEX)
	if cone_tex != null:
		beam_mat.albedo_texture = cone_tex
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	for bi in range(2):
		var pivot := Node3D.new()
		pivot.position = Vector3((-half.x - 0.55) if bi == 0 else (half.x + 0.55), 3.65, -half.y - 0.55)
		_room_root.add_child(pivot)
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.14
		cm.bottom_radius = 2.65
		cm.height = 17.5
		cm.radial_segments = 16
		cm.cap_top = false
		cm.cap_bottom = false
		cone.mesh = cm
		cone.position = Vector3(0.0, -7.8, 0.0)
		cone.material_override = beam_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(cone)
		_searchlights.append(pivot)


# =============================================================================
# LAYER 3: RAINY CYBERPUNK SKYSCRAPER SKYLINE + GLOWING HOLOGRAPHIC BILLBOARDS!
# =============================================================================
func _build_rainy_cyberpunk_skyline_and_billboards(_room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = current_half_size * WORLD_SCALE
	var skyline := Node3D.new()
	skyline.name = "CyberpunkSkylineBackdrop"
	_room_root.add_child(skyline)
	# Deep misty city void plane far below the rooftop (Y = -14m)
	var void_mat := StandardMaterial3D.new()
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	void_mat.albedo_color = Color(0.012, 0.020, 0.042, 1.0)
	var void_mi := MeshInstance3D.new()
	var vp := PlaneMesh.new()
	vp.size = Vector2(120.0, 100.0)
	void_mi.mesh = vp
	void_mi.position = Vector3(0.0, -14.0, -6.0)
	void_mi.material_override = void_mat
	skyline.add_child(void_mi)

	# Low-poly dark skyscraper silhouettes encircling North, West & East beyond the helipad
	var bldg_mat := StandardMaterial3D.new()
	bldg_mat.albedo_color = Color(0.025, 0.036, 0.062, 1.0)
	bldg_mat.roughness = 0.82
	bldg_mat.metallic = 0.35

	var win_cyan := _make_emissive_mat(theme.get("neon_primary", GameData.COLOR_CYBER_CYAN), 2.4)
	var win_mag := _make_emissive_mat(theme.get("neon_secondary", GameData.COLOR_CYBER_MAGENTA), 2.2)
	var win_amb := _make_emissive_mat(Color(1.0, 0.72, 0.22, 1.0), 1.9)
	var win_mats: Array = [win_cyan, win_mag, win_amb]

	var bx: float = half.x + 6.4
	var bz_n: float = -half.y - 6.8
	var towers: Array = [
		# [pos, size] — Dynamically placed outside the expanded rooftop parapet!
		[Vector3(-half.x * 1.05, -5.5, bz_n + 0.6),  Vector3(5.6, 18.5, 5.4)],
		[Vector3(-half.x * 0.52, -6.0, bz_n - 1.2),  Vector3(6.2, 20.0, 5.6)],
		[Vector3(0.2,            -5.0, bz_n - 2.0),  Vector3(8.0, 22.0, 5.8)],
		[Vector3(half.x * 0.54,  -5.8, bz_n - 0.8),  Vector3(6.0, 19.2, 5.4)],
		[Vector3(half.x * 1.08,  -6.2, bz_n + 0.8),  Vector3(5.8, 18.0, 5.6)],
		[Vector3(-bx,            -7.0, -half.y * 0.45), Vector3(5.2, 16.5, 6.8)],
		[Vector3(-bx - 0.6,      -7.8,  half.y * 0.35), Vector3(5.6, 15.0, 6.2)],
		[Vector3(bx,             -7.0, -half.y * 0.42), Vector3(5.2, 16.8, 6.8)],
		[Vector3(bx + 0.6,       -7.8,  half.y * 0.38), Vector3(5.6, 14.8, 6.2)],
	]

	var rng := RandomNumberGenerator.new()
	rng.seed = 9092077
	for t_idx in range(towers.size()):
		var tpos: Vector3 = towers[t_idx][0]
		var tsz: Vector3 = towers[t_idx][1]
		var bldg := _make_box(tsz, tpos, bldg_mat, false, skyline)
		# Crisp glowing vertical & horizontal architectural light bands facing the helipad
		var wmat: Material = win_mats[t_idx % win_mats.size()]
		var top_y: float = tpos.y + tsz.y * 0.5
		_make_box(Vector3(tsz.x * 0.82, 0.14, 0.12), Vector3(tpos.x, top_y - 0.55, tpos.z + tsz.z * 0.5 + 0.05), wmat, false, skyline)
		for row in range(4):
			if rng.randf() < 0.72:
				var wy: float = top_y - 1.8 - float(row) * 1.45
				_make_box(Vector3(tsz.x * rng.randf_range(0.35, 0.72), 0.18, 0.08), Vector3(tpos.x + rng.randf_range(-0.6, 0.6), wy, tpos.z + tsz.z * 0.5 + 0.06), wmat, false, skyline)

	# Giant Additive-Blended Holographic Neon Billboards overlooking the North Horizon!
	_spawn_neon_billboard(
		skyline,
		"res://assets/textures/helipad/sign_sector09.png",
		Vector3(0.0, 3.85, -half.y - 4.2),
		Vector2(9.2, 5.1),
		Vector3(-10.0, 0.0, 0.0)
	)
	_spawn_neon_billboard(
		skyline,
		"res://assets/textures/helipad/sign_cybermed.png",
		Vector3(-half.x - 3.6, 3.6, -half.y - 2.6),
		Vector2(3.9, 5.2),
		Vector3(-8.0, 26.0, 0.0)
	)
	_spawn_neon_billboard(
		skyline,
		"res://assets/textures/helipad/sign_cybermed.png",
		Vector3(half.x + 3.6, 3.4, -half.y - 2.8),
		Vector2(3.7, 4.9),
		Vector3(-8.0, -26.0, 0.0)
	)


func _spawn_neon_billboard(parent: Node3D, tex_path: String, pos: Vector3, size_2d: Vector2, rot_deg: Vector3) -> void:
	var tex := _load_tex(tex_path)
	if tex == null:
		return
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size_2d
	mi.mesh = qm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	mat.albedo_color = Color(1.35, 1.35, 1.35, 0.96)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD # Pure black background becomes 100% invisible glowing hologram!
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	parent.add_child(mi)
	_billboard_mats.append(mat)


# =============================================================================
# DESTRUCTIBLE 3D PROPS + RAIN + CAMERA
# =============================================================================
func _compute_hierarchy_aabb(node: Node3D, parent_xform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var result := AABB()
	var has_any: bool = false
	var cur_xform: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			result = cur_xform * mi.mesh.get_aabb()
			has_any = true
	for child in node.get_children():
		if child is Node3D:
			var sub := _compute_hierarchy_aabb(child as Node3D, cur_xform)
			if sub.size.length_squared() > 0.00001:
				if not has_any:
					result = sub
					has_any = true
				else:
					result = result.merge(sub)
	return result


func _spawn_glb_prop(scene_res: PackedScene, pos_2d: Vector2, rot_deg: float, target_height: float, col_radius_2d: float, prop_hp: float = 85.0) -> void:
	if scene_res == null:
		return
	var parent_node: Node3D = _props_root if _props_root != null else _room_root
	var base_p := to_world(pos_2d, 0.0)
	var holder := _place_glb_normalized(scene_res, parent_node, base_p, rot_deg, Vector3(target_height, target_height, target_height), true)
	if holder == null:
		return
	if col_radius_2d > 1.0:
		obstacles.append({
			"pos": pos_2d,
			"radius": col_radius_2d,
			"hp": prop_hp,
			"max_hp": prop_hp,
			"alive": true,
			"node": holder,
			"base_pos": base_p,
			"shake": 0.0,
		})


func _spawn_room_props(room: RoomData) -> void:
	_props_root = Node3D.new()
	_props_root.name = "DestructibleProps3D"
	_room_root.add_child(_props_root)
	for p in room.props:
		var p_key: String = str(p.get("prop", "crate"))
		var res: PackedScene = _prop_scenes.get("%s:%s" % [room.theme_id, p_key], null)
		if res == null:
			res = _prop_scenes.get(p_key, null)
		_spawn_glb_prop(
			res,
			p.get("pos", Vector2.ZERO),
			float(p.get("rot", 0.0)),
			float(p.get("h", 1.0)),
			float(p.get("r", 46.0)),
			float(p.get("hp", 85.0))
		)


func damage_prop_at(pos_2d: Vector2, hit_r: float, dmg: float, vfx: Node) -> bool:
	for ob in obstacles:
		if not bool(ob.get("alive", true)):
			continue
		var c: Vector2 = ob["pos"]
		var r: float = float(ob["radius"])
		if pos_2d.distance_to(c) <= r + hit_r:
			ob["hp"] = float(ob["hp"]) - dmg
			ob["shake"] = 0.16
			if vfx != null:
				vfx.spawn_burst(pos_2d, Color(1.0, 0.78, 0.32), 6, 80.0, 220.0, 3.0)
			if float(ob["hp"]) <= 0.0:
				_shatter_prop(ob, vfx)
			return true
	return false


func shatter_props_in_radius(center_2d: Vector2, radius_2d: float, dmg: float, vfx: Node) -> void:
	for ob in obstacles:
		if not bool(ob.get("alive", true)):
			continue
		var c: Vector2 = ob["pos"]
		if center_2d.distance_to(c) <= radius_2d + float(ob["radius"]):
			ob["hp"] = float(ob["hp"]) - dmg
			ob["shake"] = 0.20
			if float(ob["hp"]) <= 0.0:
				_shatter_prop(ob, vfx)


func _shatter_prop(ob: Dictionary, vfx: Node) -> void:
	ob["alive"] = false
	var holder: Node3D = ob.get("node", null)
	var c: Vector2 = ob["pos"]
	if is_instance_valid(holder):
		holder.scale = Vector3(1.0, 0.24, 1.0)
		holder.rotation_degrees.z = randf_range(28.0, 52.0) * (1.0 if randf() > 0.5 else -1.0)
		holder.position.y = -0.02
	if vfx != null:
		vfx.spawn_explosion(c, 74.0, Color(1.0, 0.50, 0.12), true, 12)
	AudioSfx.play("explosion", 0.12, -2.5)


func _build_cyber_rain() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 64 if is_web_compat else 96
	var box := BoxMesh.new()
	box.size = Vector3(0.006, 0.88, 0.006)
	mm.mesh = box

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.55, 0.86, 1.0, 0.095)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_rain_mesh = MultiMeshInstance3D.new()
	_rain_mesh.multimesh = mm
	_rain_mesh.material_override = mat
	_rain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_mesh)

	var rng := RandomNumberGenerator.new()
	rng.seed = 40477
	_rain_drops.clear()
	for i in range(mm.instance_count):
		_rain_drops.append(Vector3(rng.randf_range(-13.0, 13.0), rng.randf_range(0.5, 9.5), rng.randf_range(-10.0, 10.0)))


func _build_abyss_embers() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = 24 if is_web_compat else 48
	var box := BoxMesh.new()
	box.size = Vector3(0.025, 0.025, 0.025)
	mm.mesh = box

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_ember_mesh = MultiMeshInstance3D.new()
	_ember_mesh.multimesh = mm
	_ember_mesh.material_override = mat
	_ember_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ember_mesh)

	var rng := RandomNumberGenerator.new()
	rng.seed = 9917
	var half: Vector2 = current_half_size * WORLD_SCALE * 0.95
	_ember_pos.clear()
	_ember_speed.clear()
	_ember_phase.clear()
	for i in range(mm.instance_count):
		_ember_pos.append(Vector3(rng.randf_range(-half.x, half.x), rng.randf_range(0.05, 3.2), rng.randf_range(-half.y, half.y)))
		_ember_speed.append(rng.randf_range(0.10, 0.42))
		_ember_phase.append(rng.randf_range(0.0, TAU))


func _step_embers(delta: float, madness: float, breach: float) -> void:
	if _ember_mesh == null:
		return
	var mm := _ember_mesh.multimesh
	var half: Vector2 = current_half_size * WORLD_SCALE * 0.95
	var base: Color = Color(0.35, 0.86, 1.0).lerp(Color(0.95, 0.22, 0.35), breach)
	base = base.lerp(Color(0.68, 0.22, 0.98), madness * 0.7)
	for i in range(_ember_pos.size()):
		var p: Vector3 = _ember_pos[i]
		p.y += _ember_speed[i] * delta
		p.x += sin(_time * 0.7 + _ember_phase[i]) * 0.05 * delta
		p.z += cos(_time * 0.55 + _ember_phase[i] * 1.3) * 0.05 * delta
		if p.y > 3.4:
			p.y = 0.04
			p.x = randf_range(-half.x, half.x)
			p.z = randf_range(-half.y, half.y)
		_ember_pos[i] = p
		var pulse: float = 0.55 + 0.45 * sin(_time * 2.4 + _ember_phase[i])
		var scale: float = 0.5 + pulse * 0.6
		var c: Color = base * (0.45 + pulse * 0.55)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale), p))
		mm.set_instance_color(i, Color(c.r, c.g, c.b, 0.10 + pulse * 0.16))


func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.name = "DioramaCamera3D"
	camera.fov = 31.0
	camera.near = 0.2
	camera.far = 110.0
	camera.position = _cam_base_offset
	add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)

	var attr := CameraAttributesPractical.new()
	var focus_d: float = _cam_base_offset.length()
	attr.dof_blur_far_enabled = not is_web_compat
	attr.dof_blur_far_distance = focus_d + 5.8
	attr.dof_blur_far_transition = 8.5
	attr.dof_blur_near_enabled = not is_web_compat
	attr.dof_blur_near_distance = maxf(focus_d - 4.4, 2.0)
	attr.dof_blur_near_transition = 4.2
	attr.dof_blur_amount = 0.046
	camera.attributes = attr
	camera.make_current()


func is_raining() -> bool:
	return _rain_mesh != null and _rain_mesh.visible


func reset_camera(target_2d: Vector2) -> void:
	_cam_current_target = to_world(target_2d, 0.0)
	if camera != null:
		camera.position = _cam_current_target + _cam_base_offset
		camera.look_at(_cam_current_target, Vector3.UP)


func step_stage(delta: float, target_2d: Vector2, kick_2d: Vector2, shake_2d: Vector2, zoom_punch: float, madness: float, hyperclock: float = 0.0, shake_roll: float = 0.0) -> void:
	_time += delta
	_deco_accum += delta
	var deco_due: bool = _deco_accum >= DECO_TICK
	if deco_due:
		_deco_accum = 0.0
	set_san_visual_state(madness, hyperclock)
	var target_breach: float = 0.0 if _stage_intensity == 0 else (0.52 if _stage_intensity == 1 else 1.0)
	_abyss_breach_smooth = lerpf(_abyss_breach_smooth, target_breach, minf(delta * 2.4, 1.0))

	# Drive Custom Multi-Material SAN-Reactive Floor Shader uniforms
	if _floor_shader_mat != null:
		_floor_shader_mat.set_shader_parameter("time_sec", _time)
		_floor_shader_mat.set_shader_parameter("san_madness", _san_madness_smooth)
		_floor_shader_mat.set_shader_parameter("san_cyber_overclock", _san_hyperclock_smooth)
		_floor_shader_mat.set_shader_parameter("abyss_breach", _abyss_breach_smooth)

	# Smooth camera rig
	var desired_target := to_world(target_2d + kick_2d, 0.0)
	_cam_current_target = _cam_current_target.lerp(desired_target, minf(delta * 9.5, 1.0))
	var shake_3d := Vector3(shake_2d.x * WORLD_SCALE * 1.1, 0.0, shake_2d.y * WORLD_SCALE * 1.1)
	var zoom_scale: float = 1.0 - clampf(zoom_punch, 0.0, 0.12) * 1.25
	if camera != null:
		camera.position = _cam_current_target + _cam_base_offset * zoom_scale + shake_3d
		camera.look_at(_cam_current_target + shake_3d * 0.45, Vector3.UP)
		if absf(shake_roll) > 0.0001:
			camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), shake_roll)

	# Animate Central Abyssal Pit Vortex & Containment Seal Grating
	if _pit_vortex_mesh != null and is_instance_valid(_pit_vortex_mesh):
		_pit_vortex_mesh.rotation.y += delta * (0.42 + _abyss_breach_smooth * 1.15 + _san_madness_smooth * 0.65)
	if _pit_grate_mat != null:
		var seal_col: Color = GameData.COLOR_CYBER_CYAN.lerp(GameData.COLOR_ABYSS_CRIMSON, clampf(_abyss_breach_smooth * 1.4, 0.0, 1.0))
		_pit_grate_mat.emission = seal_col
		_pit_grate_mat.albedo_color = Color(seal_col.r, seal_col.g, seal_col.b, 0.15 + 0.07 * sin(_time * 4.0))
	if _pit_light != null and is_instance_valid(_pit_light):
		var pit_c: Color = Color(0.58, 0.18, 0.98).lerp(GameData.COLOR_ABYSS_CRIMSON, _abyss_breach_smooth * 0.72)
		_pit_light.light_color = pit_c
		var p_pulse: float = 0.85 + 0.25 * sin(_time * (3.2 + _abyss_breach_smooth * 5.0))
		_pit_light.light_energy = (4.4 + _abyss_breach_smooth * 2.8) * p_pulse * (1.22 if _use_compat_lighting() else 1.0)

	# Animate sweeping rooftop searchlight beams
	for si in range(_searchlights.size() if deco_due else 0):
		var sl := _searchlights[si]
		if is_instance_valid(sl):
			var sweep_y: float = sin(_time * 0.55 + float(si) * 2.2) * 34.0
			var tilt_z: float = -34.0 if si == 0 else 34.0
			sl.rotation_degrees = Vector3(26.0 + cos(_time * 0.38 + float(si)) * 8.0, sweep_y, tilt_z)

	# Billboard electrical flicker: SAN 越低闪烁越凶，并逐渐被深渊色污染
	for bm_i in range(_billboard_mats.size() if deco_due else 0):
		var bm := _billboard_mats[bm_i]
		var flicker_hz: float = lerpf(SAN_FLICKER_BASE_HZ, SAN_FLICKER_ABYSS_HZ, _san_madness_smooth)
		var flk: float = 1.32 + 0.10 * sin(_time * flicker_hz + float(bm_i) * 1.9)
		var dropout_cycle: float = fmod(_time * (7.3 + _san_madness_smooth * 6.0) + float(bm_i) * 3.1, 11.0)
		if dropout_cycle > 11.0 - lerpf(0.25, 2.2, _san_madness_smooth):
			flk *= 0.35
		var billboard_tint: Color = Color(flk, flk, flk)
		bm.albedo_color = Color(billboard_tint.r, billboard_tint.g, billboard_tint.b, 0.96)

	# Corner aviation warning beacons
	for bi in range(_beacon_lights.size() if deco_due else 0):
		var bl := _beacon_lights[bi]
		if is_instance_valid(bl):
			var blink_hz: float = lerpf(4.2 if _stage_intensity < 2 else 8.8, 12.5, _san_madness_smooth)
			var blink: float = 0.45 + 0.55 * sin(_time * blink_hz + float(bi) * 1.57)
			bl.light_energy = (2.2 + 2.4 * blink) * (1.2 if _use_compat_lighting() else 1.0)
			bl.light_color = Color(1.0, 0.18, 0.24, 1.0)

	# Prop hit shakes
	for ob in obstacles:
		var sh: float = float(ob.get("shake", 0.0))
		if sh > 0.0:
			sh = maxf(0.0, sh - delta)
			ob["shake"] = sh
			var holder: Node3D = ob.get("node", null)
			if is_instance_valid(holder) and bool(ob.get("alive", true)):
				var bp: Vector3 = ob["base_pos"]
				holder.position = bp + Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08)) * (sh / 0.16)

	# Dynamic neon wash lights reacting to Wave Intensity
	var compat_mult: float = 1.42 if _use_compat_lighting() else 1.0
	for i in range(_neon_lights.size() if deco_due else 0):
		var l := _neon_lights[i]
		if is_instance_valid(l) and i < _neon_base_colors.size():
			var base_c: Color = _neon_base_colors[i]
			var base_hz: float = (2.4 if _stage_intensity == 0 else (5.0 if _stage_intensity == 1 else 7.6)) + float(i) * 0.35
			var freq: float = base_hz + _san_madness_smooth * 3.5
			var pulse: float = 1.0 + (0.09 if _stage_intensity == 0 else 0.22) * sin(_time * freq + float(i))
			pulse += 0.18 * _san_madness_smooth * sin(_time * freq * 2.3 + float(i) * 1.7)
			if _stage_intensity == 2:
				l.light_color = base_c.lerp(GameData.COLOR_ABYSS_CRIMSON if i % 2 == 0 else GameData.COLOR_ABYSS_PURPLE, 0.68)
			elif _stage_intensity == 1:
				l.light_color = base_c.lerp(Color(1.0, 0.26, 0.36), 0.25 * (0.5 + 0.5 * sin(_time * 4.2)))
			else:
				l.light_color = base_c
			l.light_energy = (2.35 if i < 4 else 1.45) * pulse * compat_mult

	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		var base_amb: Color = current_theme.get("ambient_color", Color(0.14, 0.21, 0.34))
		var target_amb: Color = base_amb.lerp(SAN_AMBIENT_ABYSS, _san_madness_smooth * 0.50)
		if _san_hyperclock_smooth > 0.001:
			target_amb = target_amb.lerp(GameData.COLOR_CYBER_CYAN, _san_hyperclock_smooth * 0.10)
		if _stage_intensity == 2:
			target_amb = target_amb.lerp(Color(0.24, 0.08, 0.22), 0.32)
		env.ambient_light_color = target_amb
	if _sun_light != null:
		_sun_light.light_color = current_theme.get("key_color", Color(0.72, 0.85, 1.0, 1.0)).lerp(SAN_KEY_ABYSS, _san_madness_smooth * 0.35)
		_sun_light.light_energy = float(current_theme.get("key_energy", 1.12)) * (COMPAT_KEY_MULT if _use_compat_lighting() else 1.0) * lerpf(1.0, 0.86, _san_madness_smooth)

	if _rain_mesh != null and _rain_mesh.visible:
		var rain_mat := _rain_mesh.material_override as StandardMaterial3D
		if rain_mat != null:
			var dry_col := Color(0.55, 0.86, 1.0, 0.095)
			var wet_col := Color(SAN_RAIN_ABYSS.r, SAN_RAIN_ABYSS.g, SAN_RAIN_ABYSS.b, 0.16)
			rain_mat.albedo_color = dry_col.lerp(wet_col, _san_madness_smooth)
		var mm := _rain_mesh.multimesh
		var slant_basis := Basis(Vector3(0, 0, 1), -0.14)
		var fall_speed: float = lerpf(14.8, 22.0, _san_madness_smooth)
		for i in range(_rain_drops.size()):
			var d := _rain_drops[i]
			d += Vector3(-1.4, -fall_speed, 0.6) * delta
			if d.y < 0.0:
				d.y = randf_range(7.0, 11.0)
				d.x = _cam_current_target.x + randf_range(-11.5, 11.5)
				d.z = _cam_current_target.z + randf_range(-8.5, 8.5)
			_rain_drops[i] = d
			mm.set_instance_transform(i, Transform3D(slant_basis, d))

	_step_embers(delta, _san_madness_smooth, _abyss_breach_smooth)


func screen_to_arena_2d(screen_pos: Vector2) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	var ray_orig := camera.project_ray_origin(screen_pos)
	var ray_dir := camera.project_ray_normal(screen_pos)
	var play_plane := Plane(Vector3.UP, 0.45)
	var hit = play_plane.intersects_ray(ray_orig, ray_dir)
	if hit != null:
		return to_2d(hit as Vector3)
	return to_2d(_cam_current_target)


func resolve_obstacle_push(pos_2d: Vector2, entity_radius: float) -> Vector2:
	var p: Vector2 = nav.resolve_wall_push(pos_2d, entity_radius)
	for ob in obstacles:
		if not bool(ob.get("alive", true)):
			continue
		var c: Vector2 = ob["pos"]
		var min_d: float = float(ob["radius"]) + entity_radius
		var diff := p - c
		var d_sq := diff.length_squared()
		if d_sq < min_d * min_d:
			var d := sqrt(maxf(d_sq, 0.001))
			p = c + (diff / d) * min_d
	return nav.resolve_wall_push(p, entity_radius)


func point_in_wall(pos_2d: Vector2, pad: float = 0.0) -> bool:
	return nav.point_in_wall(pos_2d, pad)


func raycast_walls(a: Vector2, b: Vector2, pad: float = 0.0) -> Dictionary:
	return nav.raycast_walls(a, b, pad)


func get_safe_landing_pos(from_pos: Vector2, desired_pos: Vector2, entity_radius: float) -> Vector2:
	var ray: Dictionary = nav.raycast_walls(from_pos, desired_pos, entity_radius + 4.0)
	var candidate: Vector2 = desired_pos
	if bool(ray["hit"]):
		var hit_pt: Vector2 = ray["point"]
		var back_dir: Vector2 = (from_pos - hit_pt).normalized()
		candidate = hit_pt + back_dir * (entity_radius + 8.0)
	return resolve_obstacle_push(candidate, entity_radius)
