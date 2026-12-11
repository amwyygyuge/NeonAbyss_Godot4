class_name Arena3DStage
extends Node3D

## 2.5D Dark Cyberpunk Diorama Arena Stage Controller
## Orchestrates environment, lighting, diorama camera rig, SAN-reactive floor uniforms,
## pillar camera-occlusion dithering, destructible 3D prop debris, rain/embers & GridNav.
## Stage-specific geometry is delegated to `StageLayout` subclasses (e.g. `HelipadLayout`).

const WORLD_SCALE: float = 0.01 # 100 logical px = 1.0 meter
const PIT_RADIUS_WORLD: float = 2.45
const SEARCHLIGHT_CONE_TEX: String = "res://assets/textures/helipad/searchlight_cone.png"
const PILLAR_DITHER_SHADER_PATH: String = "res://shaders/pillar_dither_fade.gdshader"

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
var _pit_shatter_smooth: float = 0.0         # 0..1 (Boss wave holographic seal shatter dissolution)

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var room_root: Node3D = null
var _props_root: Node3D = null
var _debris_root: Node3D = null
var _floor_shader_mat: ShaderMaterial = null

var _pit_vortex_mesh: MeshInstance3D = null
var _pit_grate_mesh: MeshInstance3D = null
var _pit_grate_shader_mat: ShaderMaterial = null
var _pit_light: OmniLight3D = null
var _searchlights: Array[Node3D] = []
var _billboard_mats: Array[StandardMaterial3D] = []
var _neon_lights: Array[OmniLight3D] = []
var _neon_base_colors: Array[Color] = []
var _neon_base_energies: Array[float] = []
var _beacon_visuals: Array[Dictionary] = []
var _occluder_pillars: Array[Dictionary] = []
var _prop_debris: Array[Dictionary] = []
var _debris_mesh: BoxMesh = null
var _debris_mat: StandardMaterial3D = null
var _cloud_mats: Array[ShaderMaterial] = []
var _traffic_mesh: MultiMeshInstance3D = null
var _traffic_lanes: Array[Dictionary] = []
var _steam_mesh: MultiMeshInstance3D = null
var _steam_puffs: Array[Dictionary] = []
var _lightning_cooldown: float = 14.0
var _lightning_timer: float = 0.0
var _lightning_flash: float = 0.0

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
var _pillar_dither_shader: Shader = null

# Camera diorama rig parameters (narrow 31 deg lens + Tilt-Shift DOF)
var _cam_base_offset := Vector3(0.0, 13.8, 9.8)
var _cam_vista_offset := Vector3(0.0, 14.8, 19.2)
var _cam_vista_look_offset := Vector3(0.0, 0.8, -3.2)
var _cam_current_target := Vector3.ZERO
var _vista_mode: bool = false
var _vista_blend: float = 0.0


static func to_world(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x * WORLD_SCALE, y, p.y * WORLD_SCALE)


static func to_2d(v: Vector3) -> Vector2:
	return Vector2(v.x / WORLD_SCALE, v.z / WORLD_SCALE)


func _ready() -> void:
	is_web_compat = OS.has_feature("web") or (RenderingServer.get_current_rendering_method() == "gl_compatibility")
	_pillar_dither_shader = load(PILLAR_DITHER_SHADER_PATH) as Shader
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


func use_compat_lighting() -> bool:
	return is_web_compat or _force_web_preview


func _use_compat_lighting() -> bool:
	return use_compat_lighting()


func compute_floor_fake_reflection() -> float:
	var ssr_on: bool = false
	if _world_env != null and _world_env.environment != null:
		ssr_on = _world_env.environment.ssr_enabled
	if use_compat_lighting():
		return 0.24
	return 0.08 if ssr_on else 0.17


## 画质档位：桌面应用 MSAA / 3D 渲染缩放 / 后处理 / DOF 开关；Web 兼容渲染保留既有调校。
func apply_graphics_quality(level: int) -> void:
	graphics_quality = GraphicsQuality.clamp_level(level)
	_apply_viewport_quality()
	_apply_theme_environment(current_theme)
	_apply_camera_quality()
	_sync_floor_quality_uniforms()


func _apply_viewport_quality() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if use_compat_lighting():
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


func _apply_camera_quality() -> void:
	if camera == null or not (camera.attributes is CameraAttributesPractical):
		return
	var attr := camera.attributes as CameraAttributesPractical
	var enable_dof: bool = (not use_compat_lighting()) and (graphics_quality != GraphicsQuality.Level.LOW)
	attr.dof_blur_far_enabled = enable_dof
	attr.dof_blur_near_enabled = enable_dof


func _sync_floor_quality_uniforms() -> void:
	if _floor_shader_mat == null:
		return
	_floor_shader_mat.set_shader_parameter("compat_boost", 1.0 if use_compat_lighting() else 0.0)
	_floor_shader_mat.set_shader_parameter("fake_reflection_strength", compute_floor_fake_reflection())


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
	_apply_camera_quality()
	_sync_floor_quality_uniforms()
	return _force_web_preview


func toggle_floor_san_morph() -> bool:
	enable_floor_san_morph = not enable_floor_san_morph
	return enable_floor_san_morph


func set_stage_intensity(level: int) -> void:
	_stage_intensity = clampi(level, 0, 2)
	if _stage_intensity < 2:
		_pit_shatter_smooth = 0.0
	if _pit_grate_mesh != null and is_instance_valid(_pit_grate_mesh):
		# Keep the holographic seal mesh active so shader renders its smooth shatter & broken rim!
		_pit_grate_mesh.visible = (_pit_grate_shader_mat != null) or (_stage_intensity < 2)


func set_san_visual_state(madness_ratio: float, hyperclock_ratio: float) -> void:
	if not enable_floor_san_morph:
		_san_madness_smooth = lerpf(_san_madness_smooth, 0.0, 0.12)
		_san_hyperclock_smooth = lerpf(_san_hyperclock_smooth, 0.0, 0.12)
		return
	_san_madness_smooth = lerpf(_san_madness_smooth, clampf(madness_ratio, 0.0, 1.0), 0.10)
	_san_hyperclock_smooth = lerpf(_san_hyperclock_smooth, clampf(hyperclock_ratio, 0.0, 1.0), 0.10)


## 标题页高空巡航景别（展示天际线、全息招牌与停机坪全貌）；关闭后平滑推进到战斗机位。
func set_vista_mode(enabled: bool, snap: bool = false) -> void:
	_vista_mode = enabled
	if snap:
		_vista_blend = 1.0 if enabled else 0.0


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


func get_arch_scene(key: String) -> PackedScene:
	return _arch_scenes.get(key, null) as PackedScene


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
	_neon_base_energies.clear()
	_beacon_visuals.clear()
	_searchlights.clear()
	_billboard_mats.clear()
	_occluder_pillars.clear()
	_prop_debris.clear()
	_cloud_mats.clear()
	_traffic_mesh = null
	_traffic_lanes.clear()
	_steam_mesh = null
	_steam_puffs.clear()
	_lightning_cooldown = randf_range(12.0, 22.0)
	_lightning_timer = 0.0
	_lightning_flash = 0.0
	_floor_shader_mat = null
	_pit_vortex_mesh = null
	_pit_grate_mesh = null
	_pit_grate_shader_mat = null
	_pit_light = null
	_stage_intensity = 0
	_abyss_breach_smooth = 0.0
	_pit_shatter_smooth = 0.0

	if room_root != null and is_instance_valid(room_root):
		room_root.queue_free()
	room_root = Node3D.new()
	room_root.name = "Sector09HelipadRoot"
	add_child(room_root)

	_debris_root = Node3D.new()
	_debris_root.name = "PropDebrisRoot"
	room_root.add_child(_debris_root)

	_apply_theme_environment(current_theme)
	StageLayout.for_landmark(room.landmark_type).build(self, room, current_theme)
	_spawn_room_props(room)
	_sync_floor_quality_uniforms()

	if _rain_mesh != null:
		_rain_mesh.visible = bool(current_theme.get("rain_enabled", true))

	nav.rebuild(current_half_size, solid_walls, 68.0)


# =============================================================================
# LAYOUT BUILDER HOOKS (USED BY StageLayout SUBCLASSES)
# =============================================================================
func set_floor_shader_mat(mat: ShaderMaterial) -> void:
	_floor_shader_mat = mat


func register_pit_elements(vortex: MeshInstance3D, grate: MeshInstance3D, grate_shader: ShaderMaterial, light: OmniLight3D) -> void:
	_pit_vortex_mesh = vortex
	_pit_grate_mesh = grate
	_pit_grate_shader_mat = grate_shader
	_pit_light = light


func register_neon_light(light: OmniLight3D, base_color: Color, base_energy: float) -> void:
	_neon_lights.append(light)
	_neon_base_colors.append(base_color)
	_neon_base_energies.append(base_energy)


func register_beacon_visual(bulb_mat: StandardMaterial3D, halo_mat: StandardMaterial3D) -> void:
	_beacon_visuals.append({"bulb": bulb_mat, "halo": halo_mat})


func register_searchlight(pivot: Node3D) -> void:
	_searchlights.append(pivot)


func register_cloud_material(mat: ShaderMaterial) -> void:
	_cloud_mats.append(mat)


func register_skyline_traffic(mmi: MultiMeshInstance3D, lanes: Array[Dictionary]) -> void:
	_traffic_mesh = mmi
	_traffic_lanes = lanes


func register_steam_vents(mmi: MultiMeshInstance3D, puffs: Array[Dictionary]) -> void:
	_steam_mesh = mmi
	_steam_puffs = puffs


func register_occluder_pillar(root: Node3D, world_pos: Vector3, half_span: float) -> void:
	var mats: Array[ShaderMaterial] = []
	if _pillar_dither_shader != null:
		_apply_pillar_dither_recursive(root, mats)
	if not mats.is_empty():
		_occluder_pillars.append({
			"pos": world_pos,
			"half_span": half_span,
			"mats": mats,
			"fade": 0.0,
		})


func _apply_pillar_dither_recursive(node: Node, out_mats: Array[ShaderMaterial]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var surf_count: int = mi.mesh.get_surface_count()
			for si in range(surf_count):
				var src_mat: Material = mi.get_active_material(si)
				var sm := _convert_material_to_dither(src_mat)
				if sm != null:
					mi.set_surface_override_material(si, sm)
					out_mats.append(sm)
	for child in node.get_children():
		_apply_pillar_dither_recursive(child, out_mats)


func _convert_material_to_dither(src: Material) -> ShaderMaterial:
	if _pillar_dither_shader == null:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = _pillar_dither_shader
	if src is StandardMaterial3D:
		var std := src as StandardMaterial3D
		sm.set_shader_parameter("albedo_color", std.albedo_color)
		sm.set_shader_parameter("roughness_val", std.roughness)
		sm.set_shader_parameter("metallic_val", std.metallic)
		sm.set_shader_parameter("normal_scale", std.normal_scale)
		if std.albedo_texture != null:
			sm.set_shader_parameter("albedo_tex", std.albedo_texture)
			sm.set_shader_parameter("has_albedo_tex", true)
		if std.normal_enabled and std.normal_texture != null:
			sm.set_shader_parameter("normal_tex", std.normal_texture)
			sm.set_shader_parameter("has_normal_tex", true)
		var orm_t: Texture2D = std.roughness_texture if std.roughness_texture != null else (std.metallic_texture if std.metallic_texture != null else std.ao_texture)
		if orm_t != null:
			sm.set_shader_parameter("orm_tex", orm_t)
			sm.set_shader_parameter("has_orm_tex", true)
		if std.emission_enabled:
			sm.set_shader_parameter("emission_color", std.emission)
			sm.set_shader_parameter("emission_energy", std.emission_energy_multiplier)
			if std.emission_texture != null:
				sm.set_shader_parameter("emission_tex", std.emission_texture)
				sm.set_shader_parameter("has_emission_tex", true)
	elif src is ORMMaterial3D:
		var orm_m := src as ORMMaterial3D
		sm.set_shader_parameter("albedo_color", orm_m.albedo_color)
		if orm_m.albedo_texture != null:
			sm.set_shader_parameter("albedo_tex", orm_m.albedo_texture)
			sm.set_shader_parameter("has_albedo_tex", true)
		if orm_m.normal_enabled and orm_m.normal_texture != null:
			sm.set_shader_parameter("normal_tex", orm_m.normal_texture)
			sm.set_shader_parameter("has_normal_tex", true)
		if orm_m.orm_texture != null:
			sm.set_shader_parameter("orm_tex", orm_m.orm_texture)
			sm.set_shader_parameter("has_orm_tex", true)
		if orm_m.emission_enabled:
			sm.set_shader_parameter("emission_color", orm_m.emission)
			sm.set_shader_parameter("emission_energy", orm_m.emission_energy_multiplier)
			if orm_m.emission_texture != null:
				sm.set_shader_parameter("emission_tex", orm_m.emission_texture)
				sm.set_shader_parameter("has_emission_tex", true)
	return sm


func load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func pbr_tex(_theme_id: String, file: String) -> Texture2D:
	var helipad: Texture2D = load_tex("res://assets/textures/helipad/deck_pbr/" + file)
	return helipad if helipad != null else load_tex("res://assets/textures/floor_pbr/" + file)


func make_box(size: Vector3, pos: Vector3, mat: Material, cast_shadow: bool = true, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else room_root).add_child(mi)
	return mi


func make_emissive_mat(col: Color, energy: float = 3.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.22
	return m


func place_glb_normalized(
	scene_res: PackedScene,
	parent: Node3D,
	world_pos: Vector3,
	rot_y_deg: float,
	target_size: Vector3,
	keep_uniform_y: bool = true,
	cast_shadows: bool = true
) -> Node3D:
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
	if cast_shadows:
		AssetLibrary.enable_mesh_shadows(inst)
	else:
		_disable_mesh_shadows(inst)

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


func _disable_mesh_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_mesh_shadows(child)


func spawn_neon_billboard(parent: Node3D, tex_path: String, pos: Vector3, size_2d: Vector2, rot_deg: Vector3) -> void:
	var tex := load_tex(tex_path)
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
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	parent.add_child(mi)
	_billboard_mats.append(mat)


# =============================================================================
# ENVIRONMENT & LIGHTING
# =============================================================================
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

	var compat: bool = use_compat_lighting()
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
	var compat: bool = use_compat_lighting()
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
	_sun_light.directional_shadow_max_distance = 30.0 if use_compat_lighting() else 42.0
	_sun_light.rotation_degrees = Vector3(-50.0, 26.0, 0.0)
	add_child(_sun_light)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.36, 0.20, 0.66, 1.0)
	rim.light_energy = 0.52 if use_compat_lighting() else 0.30
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-32.0, -148.0, 0.0)
	add_child(rim)


# =============================================================================
# DESTRUCTIBLE 3D PROPS + SHATTER DEBRIS + RAIN + EMBERS + CAMERA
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
	var parent_node: Node3D = _props_root if _props_root != null else room_root
	var base_p := to_world(pos_2d, 0.0)
	var holder := place_glb_normalized(scene_res, parent_node, base_p, rot_deg, Vector3(target_height, target_height, target_height), true, true)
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
	room_root.add_child(_props_root)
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


func _ensure_debris_resources() -> void:
	if _debris_mesh == null:
		_debris_mesh = BoxMesh.new()
		_debris_mesh.size = Vector3(1.0, 1.0, 1.0)
	if _debris_mat == null:
		_debris_mat = StandardMaterial3D.new()
		_debris_mat.albedo_color = Color(0.11, 0.13, 0.17, 1.0)
		_debris_mat.metallic = 0.72
		_debris_mat.roughness = 0.48


func _shatter_prop(ob: Dictionary, vfx: Node) -> void:
	ob["alive"] = false
	var holder: Node3D = ob.get("node", null)
	var c: Vector2 = ob["pos"]
	var base_p: Vector3 = ob.get("base_pos", to_world(c, 0.0))
	if is_instance_valid(holder):
		# Hide intact prop cleanly instead of squashing it flat like rubber!
		holder.visible = false
	_spawn_prop_debris(base_p)
	if vfx != null:
		vfx.spawn_explosion(c, 74.0, Color(1.0, 0.50, 0.12), true, 12)
	AudioSfx.play("explosion", 0.12, -2.5)


func _spawn_prop_debris(origin: Vector3) -> void:
	if _debris_root == null or not is_instance_valid(_debris_root):
		return
	_ensure_debris_resources()
	var piece_count: int = 4 if use_compat_lighting() else 6
	for _i in range(piece_count):
		var mi := MeshInstance3D.new()
		mi.mesh = _debris_mesh
		mi.material_override = _debris_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sx: float = randf_range(0.14, 0.34)
		var sy: float = randf_range(0.06, 0.16)
		var sz: float = randf_range(0.14, 0.32)
		mi.scale = Vector3(sx, sy, sz)
		mi.position = origin + Vector3(randf_range(-0.28, 0.28), randf_range(0.22, 0.65), randf_range(-0.28, 0.28))
		mi.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU))
		_debris_root.add_child(mi)
		var ang: float = randf_range(0.0, TAU)
		var spd: float = randf_range(1.6, 3.9)
		_prop_debris.append({
			"node": mi,
			"vel": Vector3(cos(ang) * spd, randf_range(2.6, 4.8), sin(ang) * spd),
			"rot_vel": Vector3(randf_range(-7.5, 7.5), randf_range(-7.5, 7.5), randf_range(-7.5, 7.5)),
			"half_h": sy * 0.5,
			"life": 6.5,
			"max_life": 6.5,
		})


func _step_prop_debris(delta: float) -> void:
	if _prop_debris.is_empty():
		return
	var idx: int = _prop_debris.size() - 1
	while idx >= 0:
		var d: Dictionary = _prop_debris[idx]
		var mi: MeshInstance3D = d["node"]
		if not is_instance_valid(mi):
			_prop_debris.remove_at(idx)
			idx -= 1
			continue
		var life: float = float(d["life"]) - delta
		d["life"] = life
		if life <= 0.0:
			mi.queue_free()
			_prop_debris.remove_at(idx)
			idx -= 1
			continue
		var vel: Vector3 = d["vel"]
		var rot_v: Vector3 = d["rot_vel"]
		var floor_y: float = float(d["half_h"])
		if mi.position.y > floor_y or vel.y > 0.0:
			vel.y -= 13.5 * delta
			mi.position += vel * delta
			mi.rotation += rot_v * delta
			if mi.position.y <= floor_y:
				mi.position.y = floor_y
				vel.y = -vel.y * 0.28 if absf(vel.y) > 0.9 else 0.0
				vel.x *= 0.48
				vel.z *= 0.48
				rot_v *= 0.35
		else:
			vel.x *= maxf(0.0, 1.0 - 6.0 * delta)
			vel.z *= maxf(0.0, 1.0 - 6.0 * delta)
			mi.position.x += vel.x * delta
			mi.position.z += vel.z * delta
		d["vel"] = vel
		d["rot_vel"] = rot_v
		# Sink cleanly into the deck in the final 1.2s before freeing
		if life < 1.2:
			mi.position.y = lerpf(-0.18, floor_y, life / 1.2)
		idx -= 1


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
	for _i in range(mm.instance_count):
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
	for _i in range(mm.instance_count):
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
	attr.dof_blur_far_distance = focus_d + 5.8
	attr.dof_blur_far_transition = 8.5
	attr.dof_blur_near_distance = maxf(focus_d - 4.4, 2.0)
	attr.dof_blur_near_transition = 4.2
	attr.dof_blur_amount = 0.046
	camera.attributes = attr
	_apply_camera_quality()
	camera.make_current()


func is_raining() -> bool:
	return _rain_mesh != null and _rain_mesh.visible


func reset_camera(target_2d: Vector2) -> void:
	_vista_mode = false
	_vista_blend = 0.0
	_cam_current_target = to_world(target_2d, 0.0)
	if camera != null:
		camera.position = _cam_current_target + _cam_base_offset
		camera.look_at(_cam_current_target, Vector3.UP)


func restore_all_props() -> void:
	for ob in obstacles:
		ob["alive"] = true
		ob["hp"] = float(ob.get("max_hp", 85.0))
		ob["shake"] = 0.0
		var holder: Node3D = ob.get("node", null)
		if is_instance_valid(holder):
			holder.visible = true
			holder.position = ob.get("base_pos", holder.position)
	for d in _prop_debris:
		var mi: MeshInstance3D = d.get("node", null)
		if is_instance_valid(mi):
			mi.queue_free()
	_prop_debris.clear()


func _step_pillar_occlusion(delta: float, target_world: Vector3) -> void:
	if _occluder_pillars.is_empty():
		return
	for entry in _occluder_pillars:
		var ppos: Vector3 = entry["pos"]
		var half_span: float = float(entry["half_span"])
		# Camera looks from +Z toward -Z at ~54 deg pitch:
		# A pillar occludes the player when the player stands just North of it (target.z < ppos.z)
		# within the pillar's projected screen corridor.
		var dz: float = ppos.z - target_world.z
		var dx: float = absf(target_world.x - ppos.x)
		var should_fade: bool = (not _vista_mode) and (dz > -0.15 and dz < 3.4) and (dx < half_span + 0.95)
		var target_fade: float = 1.0 if should_fade else 0.0
		var cur_fade: float = lerpf(float(entry["fade"]), target_fade, minf(delta * 10.0, 1.0))
		if absf(cur_fade - float(entry["fade"])) > 0.001:
			entry["fade"] = cur_fade
			var mats: Array = entry["mats"]
			for sm in mats:
				if sm is ShaderMaterial:
					(sm as ShaderMaterial).set_shader_parameter("occlude_fade", cur_fade)


func step_stage(delta: float, target_2d: Vector2, kick_2d: Vector2, shake_2d: Vector2, zoom_punch: float, madness: float, hyperclock: float = 0.0, shake_roll: float = 0.0) -> void:
	_time += delta
	_deco_accum += delta
	var deco_due: bool = _deco_accum >= DECO_TICK
	if deco_due:
		_deco_accum = 0.0
	set_san_visual_state(madness, hyperclock)
	var target_breach: float = 0.0 if _stage_intensity == 0 else (0.52 if _stage_intensity == 1 else 1.0)
	_abyss_breach_smooth = lerpf(_abyss_breach_smooth, target_breach, minf(delta * 2.4, 1.0))

	var target_shatter: float = 1.0 if _stage_intensity >= 2 else 0.0
	if target_shatter > _pit_shatter_smooth:
		_pit_shatter_smooth = minf(1.0, _pit_shatter_smooth + delta * 0.95)
	else:
		_pit_shatter_smooth = lerpf(_pit_shatter_smooth, target_shatter, minf(delta * 4.0, 1.0))

	# Drive Custom Multi-Material SAN-Reactive Floor Shader uniforms
	if _floor_shader_mat != null:
		_floor_shader_mat.set_shader_parameter("time_sec", _time)
		_floor_shader_mat.set_shader_parameter("san_madness", _san_madness_smooth)
		_floor_shader_mat.set_shader_parameter("san_cyber_overclock", _san_hyperclock_smooth)
		_floor_shader_mat.set_shader_parameter("abyss_breach", _abyss_breach_smooth)

	# Smooth camera rig (supports seamless Title Vista -> Combat Dive transition!)
	var target_vista: float = 1.0 if _vista_mode else 0.0
	_vista_blend = lerpf(_vista_blend, target_vista, minf(delta * (2.6 if _vista_mode else 4.2), 1.0))
	var desired_target := to_world(target_2d + kick_2d, 0.0)
	_cam_current_target = _cam_current_target.lerp(desired_target, minf(delta * 9.5, 1.0))
	var shake_3d := Vector3(shake_2d.x * WORLD_SCALE * 1.1, 0.0, shake_2d.y * WORLD_SCALE * 1.1)
	var zoom_scale: float = 1.0 - clampf(zoom_punch, 0.0, 0.12) * 1.25
	if camera != null:
		var combat_offset: Vector3 = _cam_base_offset * zoom_scale
		var vista_sway := Vector3(sin(_time * 0.24) * 1.35, cos(_time * 0.18) * 0.35, 0.0)
		var final_offset: Vector3 = combat_offset.lerp(_cam_vista_offset + vista_sway, _vista_blend)
		var look_at_pt: Vector3 = (_cam_current_target + shake_3d * 0.45).lerp(_cam_vista_look_offset, _vista_blend)
		camera.position = _cam_current_target + final_offset + shake_3d * (1.0 - _vista_blend)
		camera.look_at(look_at_pt, Vector3.UP)
		if absf(shake_roll) > 0.0001:
			camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), shake_roll * (1.0 - _vista_blend))

	# Smoothly dither-fade any anchor pillar standing between the camera and player
	_step_pillar_occlusion(delta, to_world(target_2d, 0.0))

	# Animate Central Abyssal Pit Vortex & Holographic Hex-Grid Seal
	if _pit_vortex_mesh != null and is_instance_valid(_pit_vortex_mesh):
		_pit_vortex_mesh.rotation.y += delta * (0.42 + _abyss_breach_smooth * 1.15 + _san_madness_smooth * 0.65)
	if _pit_grate_shader_mat != null:
		_pit_grate_shader_mat.set_shader_parameter("time_sec", _time)
		_pit_grate_shader_mat.set_shader_parameter("abyss_breach", _abyss_breach_smooth)
		_pit_grate_shader_mat.set_shader_parameter("shatter_progress", _pit_shatter_smooth)
	if _pit_light != null and is_instance_valid(_pit_light):
		var pit_c: Color = Color(0.58, 0.18, 0.98).lerp(GameData.COLOR_ABYSS_CRIMSON, _abyss_breach_smooth * 0.72)
		_pit_light.light_color = pit_c
		var p_pulse: float = 0.85 + 0.25 * sin(_time * (3.2 + _abyss_breach_smooth * 5.0))
		_pit_light.light_energy = (4.2 + _abyss_breach_smooth * 2.8) * p_pulse * (1.22 if use_compat_lighting() else 1.0)

	# Animate sweeping rooftop searchlight beams EVERY frame (fixes 15Hz stutter!)
	for si in range(_searchlights.size()):
		var sl := _searchlights[si]
		if is_instance_valid(sl):
			var sweep_y: float = sin(_time * 0.55 + float(si) * 2.2) * 34.0
			var tilt_z: float = -34.0 if si == 0 else 34.0
			sl.rotation_degrees = Vector3(26.0 + cos(_time * 0.38 + float(si)) * 8.0, sweep_y, tilt_z)

	# Billboard electrical flicker: SAN 越低闪烁越凶，颜色保持原色
	for bm_i in range(_billboard_mats.size() if deco_due else 0):
		var bm := _billboard_mats[bm_i]
		var flicker_hz: float = lerpf(SAN_FLICKER_BASE_HZ, SAN_FLICKER_ABYSS_HZ, _san_madness_smooth)
		var flk: float = 1.32 + 0.10 * sin(_time * flicker_hz + float(bm_i) * 1.9)
		var dropout_cycle: float = fmod(_time * (7.3 + _san_madness_smooth * 6.0) + float(bm_i) * 3.1, 11.0)
		if dropout_cycle > 11.0 - lerpf(0.25, 2.2, _san_madness_smooth):
			flk *= 0.35
		bm.albedo_color = Color(flk, flk, flk, 0.96)

	# Corner aviation warning beacons (HDR bulb + additive halo, zero OmniLight cost!)
	for bi in range(_beacon_visuals.size() if deco_due else 0):
		var bv: Dictionary = _beacon_visuals[bi]
		var blink_hz: float = lerpf(4.2 if _stage_intensity < 2 else 8.8, 12.5, _san_madness_smooth)
		var blink: float = 0.35 + 0.65 * (0.5 + 0.5 * sin(_time * blink_hz + float(bi) * 1.57))
		var bulb_m: StandardMaterial3D = bv.get("bulb", null)
		var halo_m: StandardMaterial3D = bv.get("halo", null)
		if bulb_m != null:
			var b_e: float = 1.1 + 2.2 * blink
			bulb_m.albedo_color = Color(1.0 * b_e, 0.18 * b_e, 0.24 * b_e, 1.0)
		if halo_m != null:
			halo_m.albedo_color = Color(1.0, 0.18, 0.26, 0.18 + 0.56 * blink)

	# Prop hit shakes & shattered metal debris physics
	for ob in obstacles:
		var sh: float = float(ob.get("shake", 0.0))
		if sh > 0.0:
			sh = maxf(0.0, sh - delta)
			ob["shake"] = sh
			var holder: Node3D = ob.get("node", null)
			if is_instance_valid(holder) and bool(ob.get("alive", true)):
				var bp: Vector3 = ob["base_pos"]
				holder.position = bp + Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08)) * (sh / 0.16)
	_step_prop_debris(delta)

	# Dynamic neon wash & pillar lights reacting to Wave Intensity (per-light base energy fixes Web asymmetry!)
	var compat_mult: float = 1.42 if use_compat_lighting() else 1.0
	for i in range(_neon_lights.size() if deco_due else 0):
		var l := _neon_lights[i]
		if is_instance_valid(l) and i < _neon_base_colors.size():
			var base_c: Color = _neon_base_colors[i]
			var base_e: float = _neon_base_energies[i] if i < _neon_base_energies.size() else 1.45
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
			l.light_energy = base_e * pulse * compat_mult

	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		var base_amb: Color = current_theme.get("ambient_color", Color(0.14, 0.21, 0.34))
		var target_amb: Color = base_amb.lerp(SAN_AMBIENT_ABYSS, _san_madness_smooth * 0.50)
		if _san_hyperclock_smooth > 0.001:
			target_amb = target_amb.lerp(GameData.COLOR_CYBER_CYAN, _san_hyperclock_smooth * 0.10)
		if _stage_intensity == 2:
			target_amb = target_amb.lerp(Color(0.24, 0.08, 0.22), 0.32)
		env.ambient_light_color = target_amb
	# Controlled distant rooftop storm lightning (respects SaveManager.reduce_flash)
	_step_distant_lightning(delta)

	if _sun_light != null:
		var base_sun_col: Color = current_theme.get("key_color", Color(0.72, 0.85, 1.0, 1.0)).lerp(SAN_KEY_ABYSS, _san_madness_smooth * 0.35)
		_sun_light.light_color = base_sun_col.lerp(Color(0.76, 0.90, 1.0, 1.0), _lightning_flash * 0.55)
		var base_sun_e: float = float(current_theme.get("key_energy", 1.12)) * (COMPAT_KEY_MULT if use_compat_lighting() else 1.0) * lerpf(1.0, 0.86, _san_madness_smooth)
		_sun_light.light_energy = base_sun_e + _lightning_flash * 0.85

	_step_living_atmosphere(delta)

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


func _step_distant_lightning(delta: float) -> void:
	if SaveManager != null and SaveManager.reduce_flash:
		_lightning_flash = 0.0
		return
	if _lightning_timer > 0.0:
		_lightning_timer = maxf(0.0, _lightning_timer - delta)
		# Crisp restrained double-peak storm flash over 0.28s
		var u: float = 1.0 - (_lightning_timer / 0.28)
		var peak1: float = exp(-pow((u - 0.16) / 0.09, 2.0)) * 0.95
		var peak2: float = exp(-pow((u - 0.56) / 0.14, 2.0)) * 0.58
		_lightning_flash = clampf(peak1 + peak2, 0.0, 1.0)
	else:
		_lightning_flash = 0.0
		_lightning_cooldown -= delta
		if _lightning_cooldown <= 0.0:
			_lightning_timer = 0.28
			_lightning_cooldown = randf_range(16.0, 26.0)


func _step_living_atmosphere(delta: float) -> void:
	for cm in _cloud_mats:
		if is_instance_valid(cm):
			cm.set_shader_parameter("time_sec", _time)
			cm.set_shader_parameter("lightning_flash", _lightning_flash)

	if _traffic_mesh != null and is_instance_valid(_traffic_mesh) and not _traffic_lanes.is_empty():
		var mm := _traffic_mesh.multimesh
		for i in range(_traffic_lanes.size()):
			var lane: Dictionary = _traffic_lanes[i]
			var p: Vector3 = lane["pos"]
			var spd: float = float(lane["speed"])
			var span: float = float(lane["span"])
			var t_len: float = float(lane["len"])
			if bool(lane["along_x"]):
				p.x += spd * delta
				if p.x > span:
					p.x = -span
				elif p.x < -span:
					p.x = span
				lane["pos"] = p
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(t_len, 1.0, 1.0)), p))
			else:
				p.z += spd * delta
				if p.z > span:
					p.z = -span
				elif p.z < -span:
					p.z = span
				lane["pos"] = p
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.10, 1.0, t_len)), p))

	if _steam_mesh != null and is_instance_valid(_steam_mesh) and not _steam_puffs.is_empty():
		var smm := _steam_mesh.multimesh
		var base_steam := Color(0.58, 0.78, 0.92, 1.0).lerp(Color(0.68, 0.36, 0.88, 1.0), _san_madness_smooth * 0.65)
		for i in range(_steam_puffs.size()):
			var pf: Dictionary = _steam_puffs[i]
			var ph: float = fmod(float(pf["phase"]) + _time * float(pf["speed"]), 1.0)
			var orig: Vector3 = pf["origin"]
			var pos := Vector3(
				orig.x + float(pf["drift_x"]) * ph * 1.4,
				orig.y + ph * 1.85,
				orig.z + float(pf["drift_z"]) * ph * 1.4
			)
			var sz: float = lerpf(0.32, 1.38, ph)
			var alpha: float = sin(ph * PI) * lerpf(0.16, 0.08, ph)
			smm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sz, sz, sz)), pos))
			smm.set_instance_color(i, Color(base_steam.r, base_steam.g, base_steam.b, alpha))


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
