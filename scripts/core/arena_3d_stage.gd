class_name Arena3DStage
extends Node3D

## 2.5D Dark Cyberpunk Diorama Boutique Arena Stage (Mode C+):
## - Pure-code single-map boutique arenas with signature 3D landmarks (Ward Bay / Flesh Core Tower / Helipad Spire)
## - Dynamic wave-escalation lighting atmosphere (Normal -> Alert -> Boss Overdrive)
## - Automatic WebGL2 (gl_compatibility) visual compensation so Web builds stay bright, wet-reflective & 60FPS!
## - Integrated GridNav for solid-wall cover pushout, bullet/laser raycasting & enemy flow-field steering

const WORLD_SCALE: float = 0.01 # 100 logical px = 1.0 meter

var camera: Camera3D = null
var current_half_size: Vector2 = GameData.ARENA_HALF_SIZE
var current_theme: Dictionary = {}
var current_stage_id: String = "stage_cyber_ward"
var obstacles: Array[Dictionary] = [] # Destructible props
var solid_walls: Array[Rect2] = []    # Indestructible tactical cover walls/pillars
var nav: GridNav = GridNav.new()

var is_web_compat: bool = false
var _force_web_preview: bool = false
var _stage_intensity: int = 0 # 0 = normal, 1 = high alert (Wave 4+), 2 = Boss overdrive

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _room_root: Node3D = null
var _props_root: Node3D = null
var _neon_lights: Array[OmniLight3D] = []
var _neon_base_colors: Array[Color] = []
var _landmark_spinners: Array[Node3D] = []
var _beacon_lights: Array[OmniLight3D] = []
var _rain_mesh: MultiMeshInstance3D = null
var _rain_drops: Array[Vector3] = []
var _time: float = 0.0

var _prop_scenes: Dictionary = {}

# Camera diorama rig parameters (narrow 31 deg lens + Tilt-Shift DOF)
var _cam_base_offset := Vector3(0.0, 12.2, 8.6)
var _cam_current_target := Vector3.ZERO


static func to_world(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x * WORLD_SCALE, y, p.y * WORLD_SCALE)


static func to_2d(v: Vector3) -> Vector2:
	return Vector2(v.x / WORLD_SCALE, v.z / WORLD_SCALE)


func _ready() -> void:
	is_web_compat = OS.has_feature("web") or (RenderingServer.get_current_rendering_method() == "gl_compatibility")
	_preload_prop_scenes()
	_setup_environment()
	_setup_lighting()
	_build_cyber_rain()
	_setup_camera()
	load_room(RoomLibrary.get_stage("stage_cyber_ward"))


func _use_compat_lighting() -> bool:
	return is_web_compat or _force_web_preview


func toggle_web_preview_mode() -> bool:
	_force_web_preview = not _force_web_preview
	_apply_theme_environment(current_theme)
	return _force_web_preview


func set_stage_intensity(level: int) -> void:
	_stage_intensity = clampi(level, 0, 2)


func _preload_prop_scenes() -> void:
	var paths: Dictionary = {
		"gurney": "res://assets/models/prop_gurney.glb",
		"terminal": "res://assets/models/prop_terminal.glb",
		"crate": "res://assets/models/prop_crate.glb",
	}
	for k in paths.keys():
		var p: String = str(paths[k])
		if ResourceLoader.exists(p):
			_prop_scenes[k] = load(p) as PackedScene


func load_room(room: RoomData) -> void:
	if room == null:
		return
	current_stage_id = room.id
	current_half_size = room.half_size
	current_theme = RoomLibrary.get_theme(room.theme_id)
	solid_walls = room.get_solid_wall_rects()
	obstacles.clear()
	_neon_lights.clear()
	_neon_base_colors.clear()
	_landmark_spinners.clear()
	_beacon_lights.clear()
	_stage_intensity = 0

	if _room_root != null and is_instance_valid(_room_root):
		_room_root.queue_free()
	_room_root = Node3D.new()
	_room_root.name = "ArenaGeometry_" + room.id
	add_child(_room_root)

	_apply_theme_environment(current_theme)
	_build_floor_and_decals(room, current_theme)
	_build_containment_walls(room, current_theme)
	_build_solid_walls(room, current_theme)
	_build_landmark(room, current_theme)
	_spawn_room_props(room)

	if _rain_mesh != null:
		_rain_mesh.visible = bool(current_theme.get("rain_enabled", true))

	nav.rebuild(current_half_size, solid_walls, 68.0)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.010, 0.016, 0.028, 1.0)

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.06, 0.12, 0.24, 1.0)
	sky_mat.sky_horizon_color = Color(0.18, 0.36, 0.54, 1.0)
	sky_mat.sky_curve = 0.22
	sky_mat.sky_energy_multiplier = 1.45
	sky_mat.ground_bottom_color = Color(0.04, 0.06, 0.12, 1.0)
	sky_mat.ground_horizon_color = Color(0.24, 0.14, 0.34, 1.0)
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.15, 0.22, 0.34, 1.0)
	env.ambient_light_energy = 0.56

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	env.tonemap_white = 5.4

	# Desktop Forward+ high-craft post-processing (auto-disabled on WebGL2 Compatibility)
	var compat: bool = _use_compat_lighting()
	env.ssao_enabled = not compat
	env.ssao_radius = 0.95
	env.ssao_intensity = 2.45
	env.ssao_power = 1.60

	env.ssil_enabled = not compat
	env.ssil_radius = 3.2
	env.ssil_intensity = 0.85

	env.ssr_enabled = not compat
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.08
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25

	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.54
	env.glow_strength = 0.96
	env.glow_bloom = 0.09
	env.glow_hdr_threshold = 1.10
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.volumetric_fog_enabled = not compat
	env.volumetric_fog_density = 0.0030
	env.volumetric_fog_albedo = Color(0.16, 0.26, 0.42, 1.0)
	env.volumetric_fog_emission = Color(0.003, 0.006, 0.012, 1.0)
	env.volumetric_fog_anisotropy = 0.52
	env.volumetric_fog_length = 26.0

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.12

	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)


func _apply_theme_environment(theme: Dictionary) -> void:
	var compat: bool = _use_compat_lighting()
	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		env.ssao_enabled = not compat
		env.ssil_enabled = not compat
		env.ssr_enabled = not compat
		env.volumetric_fog_enabled = not compat
		env.ambient_light_color = theme.get("ambient_color", Color(0.15, 0.22, 0.34, 1.0))
		# WebGL2 Compatibility compensation: lift ambient & exposure so loss of SSIL/SSR never looks dark!
		env.ambient_light_energy = float(theme.get("ambient_energy", 0.56)) * (1.42 if compat else 1.0)
		env.tonemap_exposure = 1.14 if compat else 1.04
		env.glow_intensity = 0.62 if compat else 0.54
		env.volumetric_fog_albedo = theme.get("fog_albedo", Color(0.16, 0.26, 0.42, 1.0))
	if _sun_light != null:
		_sun_light.light_color = theme.get("key_color", Color(0.68, 0.82, 1.0, 1.0))
		_sun_light.light_energy = float(theme.get("key_energy", 1.05)) * (1.22 if compat else 1.0)


func _setup_lighting() -> void:
	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "KeyOverheadLight"
	_sun_light.light_color = Color(0.68, 0.82, 1.0, 1.0)
	_sun_light.light_energy = 1.05
	_sun_light.shadow_enabled = true
	_sun_light.shadow_blur = 1.40
	_sun_light.shadow_bias = 0.025
	_sun_light.shadow_normal_bias = 0.65
	_sun_light.shadow_opacity = 0.86
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun_light.directional_shadow_max_distance = 38.0
	_sun_light.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	add_child(_sun_light)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.32, 0.22, 0.62, 1.0)
	rim.light_energy = 0.32 if _use_compat_lighting() else 0.28
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-34.0, -144.0, 0.0)
	add_child(rim)


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _make_pbr_mat(folder: String, uv_scale: Vector3, albedo_tint: Color, rough_val: float, normal_str: float, metal_val: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var base := _load_tex(folder + "/basecolor.png")
	var norm := _load_tex(folder + "/normal.png")
	var rough := _load_tex(folder + "/roughness.png")
	var metal := _load_tex(folder + "/metallic.png")
	if base != null:
		mat.albedo_texture = base
	mat.albedo_color = albedo_tint
	if norm != null:
		mat.normal_enabled = true
		mat.normal_texture = norm
		mat.normal_scale = normal_str
	if rough != null:
		mat.roughness_texture = rough
	mat.roughness = rough_val
	if metal != null and metal_val > 0.01:
		mat.metallic_texture = metal
	mat.metallic = metal_val
	mat.metallic_specular = 0.42
	mat.uv1_scale = uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _make_box(size: Vector3, pos: Vector3, mat: Material, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_room_root.add_child(mi)
	return mi


func _make_emissive_mat(col: Color, energy: float = 3.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	return m


func _add_neon_fixture(pos: Vector3, bar_size: Vector3, light_col: Color, light_energy: float, light_range: float, light_offset: Vector3) -> void:
	var bar_mat := _make_emissive_mat(light_col, 5.4)
	_make_box(bar_size, pos, bar_mat, false)

	var l := OmniLight3D.new()
	l.position = pos + light_offset
	l.light_color = light_col
	l.light_energy = light_energy * (1.28 if _use_compat_lighting() else 1.0)
	l.omni_range = light_range * (1.16 if _use_compat_lighting() else 1.0)
	l.omni_attenuation = 1.32
	l.light_volumetric_fog_energy = 1.4
	l.shadow_enabled = false
	_room_root.add_child(l)
	_neon_lights.append(l)
	_neon_base_colors.append(light_col)


func _build_floor_and_decals(room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = current_half_size * WORLD_SCALE
	var floor_w: float = half.x * 2.0 + 4.0
	var floor_d: float = half.y * 2.0 + 4.0
	var compat: bool = _use_compat_lighting()

	var floor_mat := _make_pbr_mat(
		"res://assets/textures/floor_pbr",
		Vector3(floor_w * 0.45, floor_d * 0.45, 1.0),
		theme.get("floor_tint", Color(0.46, 0.55, 0.66, 1.0)) * (1.12 if compat else 1.0),
		0.62 if compat else 0.76,
		0.34,
		0.28 if compat else 0.22
	)
	floor_mat.metallic_specular = 0.72 if compat else 0.60
	floor_mat.clearcoat_enabled = true
	floor_mat.clearcoat = 0.62
	floor_mat.clearcoat_roughness = 0.22

	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "ArenaFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(floor_w, floor_d)
	floor_mi.mesh = plane
	floor_mi.material_override = floor_mat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_room_root.add_child(floor_mi)

	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(0.010, 0.014, 0.025, 1.0)
	void_mat.roughness = 0.95
	var void_mi := MeshInstance3D.new()
	var vp := PlaneMesh.new()
	vp.size = Vector2(80.0, 70.0)
	void_mi.mesh = vp
	void_mi.position = Vector3(0.0, -0.08, 0.0)
	void_mi.material_override = void_mat
	_room_root.add_child(void_mi)

	# Decals only in Forward+ (WebGL2 Compatibility skips Decal nodes cleanly)
	if not compat:
		var puddle_tex := _load_tex("res://assets/textures/vfx/decal_puddle.png")
		if puddle_tex != null:
			var rng := RandomNumberGenerator.new()
			rng.seed = room.layout_seed
			for i in range(24):
				var dec := Decal.new()
				dec.texture_albedo = puddle_tex
				dec.size = Vector3(rng.randf_range(1.7, 3.8), 0.5, rng.randf_range(1.5, 3.4))
				dec.position = Vector3(rng.randf_range(-half.x + 1.2, half.x - 1.2), 0.0, rng.randf_range(-half.y + 1.2, half.y - 1.2))
				dec.rotation_degrees.y = rng.randf_range(0.0, 360.0)
				dec.modulate = Color(0.16, 0.26, 0.36, 0.54) if i % 2 == 0 else Color(0.24, 0.16, 0.36, 0.48)
				dec.albedo_mix = 0.76
				_room_root.add_child(dec)


func _build_containment_walls(room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = current_half_size * WORLD_SCALE
	var is_roof: bool = room.landmark_type == "helipad_spire"
	var wall_h: float = 1.35 if is_roof else 3.4
	var wall_t: float = 0.75

	var w_tint: Color = theme.get("wall_tint", Color(0.38, 0.46, 0.56, 1.0))
	var neon_a: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)
	var neon_b: Color = theme.get("neon_secondary", GameData.COLOR_CYBER_MAGENTA)
	var neon_c: Color = theme.get("neon_accent", GameData.COLOR_ABYSS_PURPLE)
	var border_c: Color = theme.get("border_color", Color(0.0, 0.85, 1.0, 1.0))

	var wall_mat_h := _make_pbr_mat("res://assets/textures/wall_pbr", Vector3(maxf(half.x * 0.55, 4.0), 1.0, 1.0), w_tint, 0.56, 0.55, 0.40)
	var wall_mat_v := _make_pbr_mat("res://assets/textures/wall_pbr", Vector3(maxf(half.y * 0.55, 3.5), 1.0, 1.0), w_tint * 0.96, 0.56, 0.55, 0.40)

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.10, 0.13, 0.18, 1.0)
	trim_mat.metallic = 0.65
	trim_mat.roughness = 0.42

	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.14, 0.17, 0.22, 1.0)
	door_mat.metallic = 0.72
	door_mat.roughness = 0.38

	var hazard_mat := StandardMaterial3D.new()
	hazard_mat.albedo_color = Color(0.86, 0.64, 0.14, 1.0)
	hazard_mat.roughness = 0.55

	# North wall (Open safety parapet for Orbital Roof; full blast-door bay for indoor facilities!)
	var north_z: float = -half.y - wall_t * 0.5
	if is_roof:
		_make_box(Vector3(half.x * 2.0 + wall_t * 2.0, wall_h, wall_t), Vector3(0.0, wall_h * 0.5, north_z), wall_mat_h)
		_make_box(Vector3(half.x * 2.0, 0.14, 0.22), Vector3(0.0, wall_h + 0.07, -half.y), hazard_mat, false)
	else:
		var door_gap: float = 3.2
		var side_len: float = maxf(half.x - door_gap * 0.5 + wall_t, 1.0)
		_make_box(Vector3(side_len, wall_h, wall_t), Vector3(-(door_gap * 0.5 + side_len * 0.5), wall_h * 0.5, north_z), wall_mat_h)
		_make_box(Vector3(side_len, wall_h, wall_t), Vector3(door_gap * 0.5 + side_len * 0.5, wall_h * 0.5, north_z), wall_mat_h)
		_make_box(Vector3(door_gap + 0.6, 1.15, wall_t + 0.12), Vector3(0.0, wall_h - 0.575, north_z), trim_mat)
		_make_box(Vector3(door_gap + 0.4, wall_h, 0.35), Vector3(0.0, wall_h * 0.5, north_z - 1.05), door_mat)
		_make_box(Vector3(0.10, wall_h - 1.1, 0.14), Vector3(0.0, (wall_h - 1.1) * 0.5, north_z - 0.84), trim_mat)
		_make_box(Vector3(0.28, wall_h, 1.15), Vector3(-door_gap * 0.5 - 0.14, wall_h * 0.5, north_z - 0.55), trim_mat)
		_make_box(Vector3(0.28, wall_h, 1.15), Vector3(door_gap * 0.5 + 0.14, wall_h * 0.5, north_z - 0.55), trim_mat)
		_make_box(Vector3(door_gap, 0.03, 0.36), Vector3(0.0, 0.015, -half.y - 0.25), hazard_mat, false)

	var col_step: float = maxf(half.x * 0.42, 3.0)
	for cx in [-half.x + 1.4, -col_step, -1.85, 1.85, col_step, half.x - 1.4]:
		if absf(cx) < half.x - 0.4:
			_make_box(Vector3(0.55, wall_h + 0.15, 0.42), Vector3(cx, wall_h * 0.5, -half.y + 0.10), trim_mat)

	_make_box(Vector3(half.x * 2.0 + 0.8, 0.22, 0.14), Vector3(0.0, 0.11, -half.y + 0.04), trim_mat, false)

	# West & East walls
	var ew_len: float = half.y * 2.0 + wall_t * 2.0
	_make_box(Vector3(wall_t, wall_h, ew_len), Vector3(-half.x - wall_t * 0.5, wall_h * 0.5, 0.0), wall_mat_v)
	_make_box(Vector3(wall_t, wall_h, ew_len), Vector3(half.x + wall_t * 0.5, wall_h * 0.5, 0.0), wall_mat_v)
	for cz in [-half.y * 0.55, 0.0, half.y * 0.55]:
		_make_box(Vector3(0.38, wall_h + 0.1, 0.52), Vector3(-half.x + 0.08, wall_h * 0.5, cz), trim_mat)
		_make_box(Vector3(0.38, wall_h + 0.1, 0.52), Vector3(half.x - 0.08, wall_h * 0.5, cz), trim_mat)

	# South low cutaway curb
	_make_box(Vector3(half.x * 2.0 + wall_t * 2.0, 0.52, wall_t), Vector3(0.0, 0.26, half.y + wall_t * 0.5), trim_mat)

	# Biome-tinted neon lighting fixtures
	var side_nx: float = half.x * 0.58
	var top_ny: float = 1.15 if is_roof else 2.48
	_add_neon_fixture(Vector3(0.0, top_ny, -half.y + 0.10), Vector3(2.8, 0.08, 0.08), neon_a, 2.4, 9.5, Vector3(0.0, -0.35, 1.1))
	_add_neon_fixture(Vector3(-side_nx, top_ny, -half.y + 0.10), Vector3(2.4, 0.07, 0.07), neon_b, 2.1, 8.8, Vector3(0.0, -0.5, 1.2))
	_add_neon_fixture(Vector3(side_nx, top_ny, -half.y + 0.10), Vector3(2.4, 0.07, 0.07), neon_a, 2.1, 8.8, Vector3(0.0, -0.5, 1.2))

	var side_ny: float = 0.85 if is_roof else 1.55
	var bar_h: float = 0.90 if is_roof else 1.85
	_add_neon_fixture(Vector3(-half.x + 0.14, side_ny, -half.y * 0.34), Vector3(0.07, bar_h, 0.07), neon_b, 1.9, 8.2, Vector3(1.1, 0.0, 0.0))
	_add_neon_fixture(Vector3(-half.x + 0.14, side_ny, half.y * 0.38), Vector3(0.07, bar_h, 0.07), neon_c, 1.8, 8.0, Vector3(1.1, 0.0, 0.0))
	_add_neon_fixture(Vector3(half.x - 0.14, side_ny, -half.y * 0.34), Vector3(0.07, bar_h, 0.07), neon_a, 1.9, 8.2, Vector3(-1.1, 0.0, 0.0))
	_add_neon_fixture(Vector3(half.x - 0.14, side_ny, half.y * 0.38), Vector3(0.07, bar_h, 0.07), neon_c, 1.5, 7.2, Vector3(-1.1, 0.0, 0.0))

	# Floor-level perimeter containment strip
	var border_mat := _make_emissive_mat(border_c, 1.85)
	_make_box(Vector3(half.x * 2.0, 0.025, 0.05), Vector3(0.0, 0.015, -half.y + 0.08), border_mat, false)
	_make_box(Vector3(half.x * 2.0, 0.025, 0.05), Vector3(0.0, 0.015, half.y - 0.08), border_mat, false)
	_make_box(Vector3(0.05, 0.025, half.y * 2.0), Vector3(-half.x + 0.08, 0.015, 0.0), border_mat, false)
	_make_box(Vector3(0.05, 0.025, half.y * 2.0), Vector3(half.x - 0.08, 0.015, 0.0), border_mat, false)


func _build_solid_walls(room: RoomData, theme: Dictionary) -> void:
	if room.solid_walls.is_empty():
		return
	var w_tint: Color = theme.get("wall_tint", Color(0.38, 0.46, 0.56, 1.0)) * 0.92
	var neon_a: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)
	var neon_b: Color = theme.get("neon_secondary", GameData.COLOR_CYBER_MAGENTA)

	var body_mat := _make_pbr_mat("res://assets/textures/wall_pbr", Vector3(1.6, 1.2, 1.0), w_tint, 0.52, 0.55, 0.45)
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.09, 0.12, 0.18, 1.0)
	cap_mat.metallic = 0.78
	cap_mat.roughness = 0.34

	for i in range(room.solid_walls.size()):
		var w: Dictionary = room.solid_walls[i]
		var c2d: Vector2 = w.get("pos", Vector2.ZERO)
		var sz2d: Vector2 = w.get("size", Vector2(120.0, 120.0))
		var h: float = float(w.get("height", 2.8))
		var kind: String = str(w.get("kind", "pillar"))

		var sx: float = sz2d.x * WORLD_SCALE
		var sz: float = sz2d.y * WORLD_SCALE
		var base_p: Vector3 = to_world(c2d, 0.0)

		_make_box(Vector3(sx, h, sz), base_p + Vector3(0.0, h * 0.5, 0.0), body_mat, true)
		_make_box(Vector3(sx + 0.12, 0.20, sz + 0.12), base_p + Vector3(0.0, 0.10, 0.0), cap_mat, true)
		_make_box(Vector3(sx + 0.14, 0.18, sz + 0.14), base_p + Vector3(0.0, h + 0.05, 0.0), cap_mat, true)

		var strip_col: Color = neon_b if (kind == "server_rack" or i % 2 == 1) else neon_a
		var strip_mat := _make_emissive_mat(strip_col, 3.2)
		_make_box(Vector3(sx + 0.04, 0.06, sz + 0.04), base_p + Vector3(0.0, h - 0.24, 0.0), strip_mat, false)
		if kind == "server_rack":
			_make_box(Vector3(sx + 0.05, 0.08, sz + 0.05), base_p + Vector3(0.0, h * 0.55, 0.0), strip_mat, false)
			_make_box(Vector3(sx + 0.05, 0.08, sz + 0.05), base_p + Vector3(0.0, h * 0.28, 0.0), strip_mat, false)


func _build_landmark(room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = current_half_size * WORLD_SCALE
	var neon_a: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)
	var neon_b: Color = theme.get("neon_secondary", GameData.COLOR_CYBER_MAGENTA)

	match room.landmark_type:
		"ward_bay":
			# Stage 01 Signature: Weathered bay floor insignia + flanking holo plaques + snaking power cables
			if not _use_compat_lighting():
				var mark_tex := _load_tex("res://assets/textures/vfx/decal_sector_mark.png")
				if mark_tex != null:
					var dec := Decal.new()
					dec.texture_albedo = mark_tex
					dec.size = Vector3(6.0, 0.5, 6.0)
					dec.position = Vector3(0.0, 0.0, 0.0)
					dec.modulate = Color(0.68, 0.78, 0.88, 0.36)
					dec.albedo_mix = 0.52
					_room_root.add_child(dec)
			else:
				# Compatibility-friendly subtle geometric floor crosshair
				var mark_mat := _make_emissive_mat(neon_a, 1.1)
				_make_box(Vector3(3.4, 0.015, 0.06), Vector3(0.0, 0.012, 0.0), mark_mat, false)
				_make_box(Vector3(0.06, 0.015, 3.4), Vector3(0.0, 0.012, 0.0), mark_mat, false)
			_make_box(Vector3(0.62, 0.36, 0.05), Vector3(-2.85, 1.72, -half.y + 0.08), _make_emissive_mat(neon_a, 2.4), false)
			_make_box(Vector3(0.62, 0.36, 0.05), Vector3(2.85, 1.72, -half.y + 0.08), _make_emissive_mat(neon_b, 2.4), false)

		"flesh_core_tower":
			# Stage 02 Signature: Levitating Crimson-Violet Holo Core Cube + Rotating Data Rings atop Central Server!
			var core_pos := to_world(Vector2(0.0, -40.0), 3.65)
			var core_cube := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.88, 0.88, 0.88)
			core_cube.mesh = bm
			core_cube.position = core_pos
			core_cube.material_override = _make_emissive_mat(neon_a, 3.6)
			core_cube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_room_root.add_child(core_cube)
			_landmark_spinners.append(core_cube)

			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 1.48
			tm.outer_radius = 1.62
			tm.rings = 36
			tm.ring_segments = 6
			ring.mesh = tm
			ring.position = core_pos + Vector3(0.0, -0.35, 0.0)
			ring.material_override = _make_emissive_mat(neon_b, 3.2)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_room_root.add_child(ring)
			_landmark_spinners.append(ring)

			var core_l := OmniLight3D.new()
			core_l.position = core_pos
			core_l.light_color = neon_a
			core_l.light_energy = 4.2
			core_l.omni_range = 12.0
			core_l.omni_attenuation = 1.35
			_room_root.add_child(core_l)
			_beacon_lights.append(core_l)

		"helipad_spire":
			# Stage 03 Signature: Giant Amber-Gold Helipad "H" & Ring + 4 Corner Aviation Red Strobe Beacons!
			var pad_mat := _make_emissive_mat(neon_a, 2.2)
			# Giant "H" on center floor
			_make_box(Vector3(0.24, 0.018, 2.80), Vector3(-0.95, 0.012, 0.0), pad_mat, false)
			_make_box(Vector3(0.24, 0.018, 2.80), Vector3(0.95, 0.012, 0.0), pad_mat, false)
			_make_box(Vector3(2.14, 0.018, 0.24), Vector3(0.0, 0.012, 0.0), pad_mat, false)

			var pad_ring := MeshInstance3D.new()
			var rmesh := TorusMesh.new()
			rmesh.inner_radius = 2.65
			rmesh.outer_radius = 2.82
			rmesh.rings = 48
			rmesh.ring_segments = 6
			pad_ring.mesh = rmesh
			pad_ring.scale = Vector3(1.0, 0.08, 1.0)
			pad_ring.position = Vector3(0.0, 0.016, 0.0)
			pad_ring.material_override = pad_mat
			pad_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_room_root.add_child(pad_ring)

			# 4 Corner Aviation Warning Towers with pulsing crimson beacons
			var pole_mat := StandardMaterial3D.new()
			pole_mat.albedo_color = Color(0.10, 0.13, 0.18, 1.0)
			pole_mat.metallic = 0.8
			pole_mat.roughness = 0.35
			var bulb_mat := _make_emissive_mat(Color(1.0, 0.14, 0.24, 1.0), 4.8)
			for corner in [
				Vector3(-half.x + 0.4, 0.0, -half.y + 0.4),
				Vector3(half.x - 0.4, 0.0, -half.y + 0.4),
				Vector3(-half.x + 0.4, 0.0, half.y - 0.4),
				Vector3(half.x - 0.4, 0.0, half.y - 0.4),
			]:
				_make_box(Vector3(0.18, 3.2, 0.18), corner + Vector3(0.0, 1.6, 0.0), pole_mat, true)
				_make_box(Vector3(0.28, 0.28, 0.28), corner + Vector3(0.0, 3.3, 0.0), bulb_mat, false)
				var bl := OmniLight3D.new()
				bl.position = corner + Vector3(0.0, 3.4, 0.0)
				bl.light_color = Color(1.0, 0.16, 0.26, 1.0)
				bl.light_energy = 2.8
				bl.omni_range = 8.5
				_room_root.add_child(bl)
				_beacon_lights.append(bl)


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


func _enable_prop_shadows(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in node.get_children():
		_enable_prop_shadows(c)


func _spawn_glb_prop(scene_res: PackedScene, pos_2d: Vector2, rot_deg: float, target_height: float, col_radius_2d: float, prop_hp: float = 85.0) -> void:
	if scene_res == null:
		return
	var parent_node: Node3D = _props_root if _props_root != null else _room_root
	var holder := Node3D.new()
	var base_p := to_world(pos_2d, 0.0)
	holder.position = base_p
	holder.rotation_degrees.y = rot_deg
	parent_node.add_child(holder)

	var inst := scene_res.instantiate() as Node3D
	if inst == null:
		return
	holder.add_child(inst)
	_enable_prop_shadows(inst)

	var aabb := _compute_hierarchy_aabb(inst)
	if aabb.size.y > 0.001:
		var s: float = target_height / aabb.size.y
		inst.scale = Vector3(s, s, s)
		var center_xz := Vector3((aabb.position.x + aabb.size.x * 0.5) * s, aabb.position.y * s, (aabb.position.z + aabb.size.z * 0.5) * s)
		inst.position = Vector3(-center_xz.x, -center_xz.y, -center_xz.z)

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
		var res: PackedScene = _prop_scenes.get(p_key, null)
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
	mm.instance_count = 64 if is_web_compat else 95
	var box := BoxMesh.new()
	box.size = Vector3(0.006, 0.85, 0.006)
	mm.mesh = box

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.55, 0.85, 1.0, 0.085)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false

	_rain_mesh = MultiMeshInstance3D.new()
	_rain_mesh.multimesh = mm
	_rain_mesh.material_override = mat
	_rain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_mesh)

	var rng := RandomNumberGenerator.new()
	rng.seed = 40477
	_rain_drops.clear()
	for i in range(mm.instance_count):
		_rain_drops.append(Vector3(rng.randf_range(-12.0, 12.0), rng.randf_range(0.5, 9.0), rng.randf_range(-9.0, 9.0)))


func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.name = "DioramaCamera3D"
	camera.fov = 31.0
	camera.near = 0.2
	camera.far = 90.0
	camera.position = _cam_base_offset
	add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)

	var attr := CameraAttributesPractical.new()
	var focus_d: float = _cam_base_offset.length()
	attr.dof_blur_far_enabled = not is_web_compat
	attr.dof_blur_far_distance = focus_d + 4.5
	attr.dof_blur_far_transition = 6.5
	attr.dof_blur_near_enabled = not is_web_compat
	attr.dof_blur_near_distance = maxf(focus_d - 4.2, 2.0)
	attr.dof_blur_near_transition = 4.2
	attr.dof_blur_amount = 0.052
	camera.attributes = attr
	camera.make_current()


func reset_camera(target_2d: Vector2) -> void:
	_cam_current_target = to_world(target_2d, 0.0)
	if camera != null:
		camera.position = _cam_current_target + _cam_base_offset
		camera.look_at(_cam_current_target, Vector3.UP)


func step_stage(delta: float, target_2d: Vector2, kick_2d: Vector2, shake_2d: Vector2, zoom_punch: float, madness: float) -> void:
	_time += delta
	var desired_target := to_world(target_2d + kick_2d, 0.0)
	_cam_current_target = _cam_current_target.lerp(desired_target, minf(delta * 9.5, 1.0))
	var shake_3d := Vector3(shake_2d.x * WORLD_SCALE * 1.1, 0.0, shake_2d.y * WORLD_SCALE * 1.1)
	var zoom_scale: float = 1.0 - clampf(zoom_punch, 0.0, 0.12) * 1.25

	if camera != null:
		camera.position = _cam_current_target + _cam_base_offset * zoom_scale + shake_3d
		camera.look_at(_cam_current_target + shake_3d * 0.45, Vector3.UP)

	for ob in obstacles:
		var sh: float = float(ob.get("shake", 0.0))
		if sh > 0.0:
			sh = maxf(0.0, sh - delta)
			ob["shake"] = sh
			var holder: Node3D = ob.get("node", null)
			if is_instance_valid(holder) and bool(ob.get("alive", true)):
				var bp: Vector3 = ob["base_pos"]
				holder.position = bp + Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08)) * (sh / 0.16)

	# Animate signature landmarks & aviation/core beacons
	for idx in range(_landmark_spinners.size()):
		var sp := _landmark_spinners[idx]
		if is_instance_valid(sp):
			var spd: float = 1.4 if _stage_intensity == 0 else (2.4 if _stage_intensity == 1 else 3.8)
			if idx == 0:
				sp.rotation = Vector3(_time * spd * 0.7, _time * spd, _time * spd * 0.4)
			else:
				sp.rotation.y = -_time * spd * 1.1

	for bi in range(_beacon_lights.size()):
		var bl := _beacon_lights[bi]
		if is_instance_valid(bl):
			var blink: float = 0.55 + 0.45 * sin(_time * (4.5 if _stage_intensity < 2 else 9.0) + float(bi) * 1.2)
			bl.light_energy = (2.6 + 2.2 * blink) * (1.2 if _use_compat_lighting() else 1.0)

	# Wave-escalation dynamic neon atmosphere (Normal -> High Alert -> Boss Crimson/Purple Overdrive)
	var compat_mult: float = 1.28 if _use_compat_lighting() else 1.0
	for i in range(_neon_lights.size()):
		var l := _neon_lights[i]
		if is_instance_valid(l) and i < _neon_base_colors.size():
			var base_c: Color = _neon_base_colors[i]
			var freq: float = (2.6 if _stage_intensity == 0 else (5.2 if _stage_intensity == 1 else 7.8)) + float(i) * 0.4
			var pulse: float = 1.0 + (0.10 if _stage_intensity == 0 else 0.24) * sin(_time * freq + float(i))
			if _stage_intensity == 2:
				l.light_color = base_c.lerp(GameData.COLOR_ABYSS_CRIMSON if i % 2 == 0 else GameData.COLOR_ABYSS_PURPLE, 0.72)
			elif _stage_intensity == 1:
				l.light_color = base_c.lerp(Color(1.0, 0.28, 0.32), 0.28 * (0.5 + 0.5 * sin(_time * 4.0)))
			else:
				l.light_color = base_c
			l.light_energy = (3.0 if i < 3 else 2.45) * pulse * compat_mult

	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		var base_amb: Color = current_theme.get("ambient_color", Color(0.15, 0.22, 0.34))
		var target_amb: Color = base_amb.lerp(Color(0.32, 0.12, 0.38), madness * 0.55)
		if _stage_intensity == 2:
			target_amb = target_amb.lerp(Color(0.28, 0.08, 0.26), 0.45)
		env.ambient_light_color = target_amb

	if _rain_mesh != null and _rain_mesh.visible:
		var mm := _rain_mesh.multimesh
		var slant_basis := Basis(Vector3(0, 0, 1), -0.14)
		for i in range(_rain_drops.size()):
			var d := _rain_drops[i]
			d += Vector3(-1.4, -14.5, 0.6) * delta
			if d.y < 0.0:
				d.y = randf_range(7.0, 10.5)
				d.x = _cam_current_target.x + randf_range(-10.5, 10.5)
				d.z = _cam_current_target.z + randf_range(-7.5, 7.5)
			_rain_drops[i] = d
			mm.set_instance_transform(i, Transform3D(slant_basis, d))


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
