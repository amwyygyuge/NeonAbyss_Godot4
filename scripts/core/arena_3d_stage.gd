class_name Arena3DStage
extends Node3D

## 2.5D Dark Cyberpunk Diorama 3D Stage:
## - PBR wet industrial research facility tiled floor + puddles/grime Decals
## - Thick 3D concrete/brushed-steel containment walls, recessed north blast door, pillars & neon tubes
## - Grounded low-poly PBR 3D props (gurney, cyber terminal, supply crate) casting real soft shadows
## - Forward+ WorldEnvironment (ACES, SSAO, SSIL, SSR, crisp Glow, subtle rain mist)
## - Tilted ~54 deg isometric diorama Camera3D with smooth follow, recoil kick, zoom punch & raycast mouse aim

const WORLD_SCALE: float = 0.01 # 100 logical px = 1.0 meter

var camera: Camera3D = null
var obstacles: Array[Dictionary] = [] # [{"pos": Vector2, "radius": float}]

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _neon_lights: Array[OmniLight3D] = []
var _rain_mesh: MultiMeshInstance3D = null
var _rain_drops: Array[Vector3] = []
var _props_root: Node3D = null
var _sigil_outer: MeshInstance3D = null
var _sigil_inner: MeshInstance3D = null
var _time: float = 0.0

# Camera diorama rig parameters (narrow 31 deg lens + Tilt-Shift DOF -> unified miniature perspective!)
var _cam_base_offset := Vector3(0.0, 12.2, 8.6)
var _cam_current_target := Vector3.ZERO
var _cam_zoom_offset: float = 0.0


static func to_world(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x * WORLD_SCALE, y, p.y * WORLD_SCALE)


static func to_2d(v: Vector3) -> Vector2:
	return Vector2(v.x / WORLD_SCALE, v.z / WORLD_SCALE)


func _ready() -> void:
	_setup_environment()
	_setup_lighting()
	_build_floor_and_decals()
	_build_containment_walls()
	_build_center_sigil()
	_spawn_3d_props()
	_build_cyber_rain()
	_setup_camera()


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.010, 0.016, 0.028, 1.0)

	# Cyber rain-night reflection sky (used for glossy wet puddle & Clearcoat metallic reflections!)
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

	# Sweet-spot dark cyber-night ambient (legible tiles & cast shadows, never bleached or pitch-black!)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.15, 0.22, 0.34, 1.0)
	env.ambient_light_energy = 0.56

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	env.tonemap_white = 5.4

	# Deep crevice physical grounding under walls, 3D props and floor seams
	env.ssao_enabled = true
	env.ssao_radius = 0.95
	env.ssao_intensity = 2.45
	env.ssao_power = 1.60

	env.ssil_enabled = true
	env.ssil_radius = 3.2
	env.ssil_intensity = 0.85

	# High-precision SSR wet mirror reflections of neon tubes, weapons & explosions!
	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.08
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25

	# Rich selective cyber neon bloom on hot strips, blades & fiery explosions
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.54
	env.glow_strength = 0.96
	env.glow_bloom = 0.09
	env.glow_hdr_threshold = 1.10
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Subtle dark rain-night mist catching neon pools without washing out the floor
	env.volumetric_fog_enabled = true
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


func _setup_lighting() -> void:
	# Sweet-spot cool-night overhead key light -> dramatic mood + crystal-clear shadows & glossy wet sheen!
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

	# Cool violet-blue night rim fill (no shadow) revealing wet metallic bevels on 3D furniture & walls
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.32, 0.22, 0.62, 1.0)
	rim.light_energy = 0.28
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-34.0, -144.0, 0.0)
	add_child(rim)

	# Broad area-light neon bounce strips casting natural elongated rain-wet cyan & magenta reflections across puddles!
	var wet_cyan := OmniLight3D.new()
	wet_cyan.position = Vector3(4.5, 4.8, -5.2)
	wet_cyan.light_color = Color(0.08, 0.90, 1.0, 1.0)
	wet_cyan.light_energy = 2.6
	wet_cyan.light_size = 2.4
	wet_cyan.omni_range = 17.0
	wet_cyan.omni_attenuation = 1.15
	wet_cyan.light_volumetric_fog_energy = 0.35
	wet_cyan.shadow_enabled = false
	add_child(wet_cyan)

	var wet_mag := OmniLight3D.new()
	wet_mag.position = Vector3(-5.2, 4.6, -4.6)
	wet_mag.light_color = Color(1.0, 0.18, 0.62, 1.0)
	wet_mag.light_energy = 2.4
	wet_mag.light_size = 2.4
	wet_mag.omni_range = 17.0
	wet_mag.omni_attenuation = 1.15
	wet_mag.light_volumetric_fog_energy = 0.35
	wet_mag.shadow_enabled = false
	add_child(wet_mag)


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


func _build_floor_and_decals() -> void:
	var half := GameData.ARENA_HALF_SIZE * WORLD_SCALE # (11.5, 8.2)
	var floor_w: float = half.x * 2.0 + 4.0
	var floor_d: float = half.y * 2.0 + 4.0

	# Rain-drenched midnight wet tiles: seamless wrap + low puddle roughness + Clearcoat rain film!
	var floor_mat := _make_pbr_mat(
		"res://assets/textures/floor_pbr",
		Vector3(floor_w * 0.45, floor_d * 0.45, 1.0),
		Color(0.46, 0.55, 0.66, 1.0),
		0.78,
		0.34,
		0.28
	)
	floor_mat.metallic_specular = 0.85
	floor_mat.clearcoat_enabled = true
	floor_mat.clearcoat = 0.88
	floor_mat.clearcoat_roughness = 0.10

	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "ArenaFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(floor_w, floor_d)
	floor_mi.mesh = plane
	floor_mi.material_override = floor_mat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)

	# Outer dark abyss apron outside walls
	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(0.010, 0.014, 0.025, 1.0)
	void_mat.roughness = 0.95
	var void_mi := MeshInstance3D.new()
	var vp := PlaneMesh.new()
	vp.size = Vector2(80.0, 70.0)
	void_mi.mesh = vp
	void_mi.position = Vector3(0.0, -0.08, 0.0)
	void_mi.material_override = void_mat
	add_child(void_mi)

	# Deep rain-soaked standing water puddles darkening patches & enriching wet floor variation
	var puddle_tex := _load_tex("res://assets/textures/vfx/decal_puddle.png")
	if puddle_tex != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 207709
		for i in range(26):
			var dec := Decal.new()
			dec.texture_albedo = puddle_tex
			var sx: float = rng.randf_range(1.8, 4.2)
			var sz: float = rng.randf_range(1.6, 3.6)
			dec.size = Vector3(sx, 0.5, sz)
			var px: float = rng.randf_range(-half.x + 1.2, half.x - 1.2)
			var pz: float = rng.randf_range(-half.y + 1.2, half.y - 1.2)
			dec.position = Vector3(px, 0.0, pz)
			dec.rotation_degrees.y = rng.randf_range(0.0, 360.0)
			var tint_pick: int = i % 3
			if tint_pick == 0:
				dec.modulate = Color(0.16, 0.28, 0.36, 0.56)
			elif tint_pick == 1:
				dec.modulate = Color(0.14, 0.20, 0.28, 0.62)
			else:
				dec.modulate = Color(0.26, 0.16, 0.38, 0.48)
			dec.albedo_mix = 0.78
			add_child(dec)


func _make_box(size: Vector3, pos: Vector3, mat: Material, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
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
	l.light_energy = light_energy
	l.omni_range = light_range
	l.omni_attenuation = 1.32
	l.light_volumetric_fog_energy = 1.4
	l.shadow_enabled = false
	add_child(l)
	_neon_lights.append(l)


func _build_containment_walls() -> void:
	var half := GameData.ARENA_HALF_SIZE * WORLD_SCALE
	var wall_h: float = 3.4
	var wall_t: float = 0.75

	var wall_mat_h := _make_pbr_mat(
		"res://assets/textures/wall_pbr",
		Vector3(6.0, 1.0, 1.0),
		Color(0.38, 0.46, 0.56, 1.0),
		0.56,
		0.55,
		0.40
	)
	var wall_mat_v := _make_pbr_mat(
		"res://assets/textures/wall_pbr",
		Vector3(4.5, 1.0, 1.0),
		Color(0.36, 0.44, 0.54, 1.0),
		0.56,
		0.55,
		0.40
	)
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

	# --- NORTH WALL (iconic top backdrop with recessed elevator/blast-door alcove like reference!) ---
	var door_gap: float = 3.2
	var side_len: float = half.x - door_gap * 0.5 + wall_t
	var north_z: float = -half.y - wall_t * 0.5
	# Left & right north wall wings
	_make_box(Vector3(side_len, wall_h, wall_t), Vector3(-(door_gap * 0.5 + side_len * 0.5), wall_h * 0.5, north_z), wall_mat_h)
	_make_box(Vector3(side_len, wall_h, wall_t), Vector3(door_gap * 0.5 + side_len * 0.5, wall_h * 0.5, north_z), wall_mat_h)
	# Lintel beam over blast door
	_make_box(Vector3(door_gap + 0.6, 1.15, wall_t + 0.12), Vector3(0.0, wall_h - 0.575, north_z), trim_mat)
	# Recessed blast-door alcove walls & armored double doors
	_make_box(Vector3(door_gap + 0.4, wall_h, 0.35), Vector3(0.0, wall_h * 0.5, north_z - 1.05), door_mat)
	_make_box(Vector3(0.10, wall_h - 1.1, 0.14), Vector3(0.0, (wall_h - 1.1) * 0.5, north_z - 0.84), trim_mat)
	# Side jambs inside alcove
	_make_box(Vector3(0.28, wall_h, 1.15), Vector3(-door_gap * 0.5 - 0.14, wall_h * 0.5, north_z - 0.55), trim_mat)
	_make_box(Vector3(0.28, wall_h, 1.15), Vector3(door_gap * 0.5 + 0.14, wall_h * 0.5, north_z - 0.55), trim_mat)
	# Hazard threshold strip at north door entrance
	_make_box(Vector3(door_gap, 0.03, 0.36), Vector3(0.0, 0.015, -half.y - 0.25), hazard_mat, false)

	# Structural concrete/steel buttress columns along north wall
	for cx in [-9.2, -5.2, -1.85, 1.85, 5.2, 9.2]:
		_make_box(Vector3(0.55, wall_h + 0.15, 0.42), Vector3(cx, wall_h * 0.5, -half.y + 0.10), trim_mat)

	# Wall baseboard dark metal strip (grounds wall-to-floor seam cleanly)
	_make_box(Vector3(half.x * 2.0 + 0.8, 0.22, 0.14), Vector3(0.0, 0.11, -half.y + 0.04), trim_mat, false)

	# --- WEST & EAST WALLS ---
	var ew_len: float = half.y * 2.0 + wall_t * 2.0
	_make_box(Vector3(wall_t, wall_h, ew_len), Vector3(-half.x - wall_t * 0.5, wall_h * 0.5, 0.0), wall_mat_v)
	_make_box(Vector3(wall_t, wall_h, ew_len), Vector3(half.x + wall_t * 0.5, wall_h * 0.5, 0.0), wall_mat_v)
	for cz in [-5.0, 0.0, 5.0]:
		_make_box(Vector3(0.38, wall_h + 0.1, 0.52), Vector3(-half.x + 0.08, wall_h * 0.5, cz), trim_mat)
		_make_box(Vector3(0.38, wall_h + 0.1, 0.52), Vector3(half.x - 0.08, wall_h * 0.5, cz), trim_mat)

	# --- SOUTH WALL (low cutaway curb so tilted camera never clips or obscures action) ---
	_make_box(Vector3(half.x * 2.0 + wall_t * 2.0, 0.52, wall_t), Vector3(0.0, 0.26, half.y + wall_t * 0.5), trim_mat)

	# --- CYBERPUNK NEON LIGHTING FIXTURES (dark cyber night soul reflected in wet floor!) ---
	# North blast door overhead cyan strip + warm amber warning strip
	_add_neon_fixture(Vector3(0.0, 2.38, -half.y + 0.10), Vector3(2.8, 0.08, 0.08), Color(0.0, 0.94, 1.0), 2.4, 9.5, Vector3(0.0, -0.35, 1.1))
	_add_neon_fixture(Vector3(-6.8, 2.65, -half.y + 0.10), Vector3(2.4, 0.07, 0.07), Color(1.0, 0.16, 0.52), 2.1, 8.8, Vector3(0.0, -0.5, 1.2))
	_add_neon_fixture(Vector3(6.8, 2.65, -half.y + 0.10), Vector3(2.4, 0.07, 0.07), Color(0.0, 0.92, 1.0), 2.1, 8.8, Vector3(0.0, -0.5, 1.2))
	# Side wall vertical cyber neon tubes (magenta left / cyan right / eldritch purple corners)
	_add_neon_fixture(Vector3(-half.x + 0.14, 1.55, -2.5), Vector3(0.07, 1.85, 0.07), Color(1.0, 0.14, 0.56), 1.9, 8.2, Vector3(1.1, 0.0, 0.0))
	_add_neon_fixture(Vector3(-half.x + 0.14, 1.55, 3.2), Vector3(0.07, 1.85, 0.07), Color(0.58, 0.22, 0.96), 1.8, 8.0, Vector3(1.1, 0.0, 0.0))
	_add_neon_fixture(Vector3(half.x - 0.14, 1.55, -2.5), Vector3(0.07, 1.85, 0.07), Color(0.0, 0.92, 1.0), 1.9, 8.2, Vector3(-1.1, 0.0, 0.0))
	_add_neon_fixture(Vector3(half.x - 0.14, 1.55, 3.2), Vector3(0.07, 1.85, 0.07), Color(0.49, 1.0, 0.0), 1.4, 7.2, Vector3(-1.1, 0.0, 0.0))

	# Subtle floor-level containment laser strip around arena perimeter
	var border_mat := _make_emissive_mat(Color(0.0, 0.85, 1.0, 1.0), 1.65)
	_make_box(Vector3(half.x * 2.0, 0.025, 0.05), Vector3(0.0, 0.015, -half.y + 0.08), border_mat, false)
	_make_box(Vector3(half.x * 2.0, 0.025, 0.05), Vector3(0.0, 0.015, half.y - 0.08), border_mat, false)
	_make_box(Vector3(0.05, 0.025, half.y * 2.0), Vector3(-half.x + 0.08, 0.015, 0.0), border_mat, false)
	_make_box(Vector3(0.05, 0.025, half.y * 2.0), Vector3(half.x - 0.08, 0.015, 0.0), border_mat, false)


func _build_center_sigil() -> void:
	# 1. Subtle weathered industrial bay floor marking Decal soaked into dark wet floor
	var mark_tex := _load_tex("res://assets/textures/vfx/decal_sector_mark.png")
	if mark_tex != null:
		var dec := Decal.new()
		dec.texture_albedo = mark_tex
		dec.size = Vector3(5.8, 0.5, 5.8)
		dec.position = Vector3(0.0, 0.0, 0.0)
		dec.modulate = Color(0.68, 0.78, 0.88, 0.34)
		dec.albedo_mix = 0.52
		add_child(dec)

	# 2. Snaking floor power cables & north wall holographic hazard plaques (narrative diorama dressing!)
	var cable_mat := StandardMaterial3D.new()
	cable_mat.albedo_color = Color(0.055, 0.070, 0.092, 1.0)
	cable_mat.roughness = 0.44
	cable_mat.metallic = 0.25

	var half := GameData.ARENA_HALF_SIZE * WORLD_SCALE
	var cable_runs: Array[Array] = [
		[Vector3(-8.8, 0.03, -6.2), Vector3(-2.6, 0.03, -7.6)],
		[Vector3(-8.5, 0.03, -5.8), Vector3(-2.9, 0.03, -7.3)],
		[Vector3(2.8, 0.03, -7.5), Vector3(8.6, 0.03, -5.6)],
		[Vector3(-9.6, 0.03, 1.4), Vector3(-6.2, 0.03, 5.8)],
		[Vector3(9.4, 0.03, -1.2), Vector3(6.2, 0.03, 5.4)],
	]
	for seg in cable_runs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var diff: Vector3 = b - a
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.038
		cyl.bottom_radius = 0.038
		cyl.height = diff.length()
		cyl.radial_segments = 8
		mi.mesh = cyl
		mi.material_override = cable_mat
		mi.position = (a + b) * 0.5
		mi.rotation.z = PI * 0.5
		mi.rotation.y = -atan2(diff.z, diff.x)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)

	# Wall-mounted holographic sector plaques flanking the north blast door
	_make_box(Vector3(0.62, 0.36, 0.05), Vector3(-2.85, 1.72, -half.y + 0.08), _make_emissive_mat(Color(0.0, 0.90, 1.0), 2.2), false)
	_make_box(Vector3(0.62, 0.36, 0.05), Vector3(2.85, 1.72, -half.y + 0.08), _make_emissive_mat(Color(1.0, 0.16, 0.56), 2.2), false)


func _compute_hierarchy_aabb(node: Node3D, parent_xform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var result := AABB()
	var has_any: bool = false
	var cur_xform: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var local_aabb: AABB = mi.mesh.get_aabb()
			var transformed := cur_xform * local_aabb
			result = transformed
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
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in node.get_children():
		_enable_prop_shadows(c)


func _spawn_glb_prop(scene_res: PackedScene, pos_2d: Vector2, rot_deg: float, target_height: float, col_radius_2d: float, prop_hp: float = 85.0) -> void:
	if scene_res == null:
		return
	var parent_node: Node3D = _props_root if _props_root != null else self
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
		# Re-center XZ and seat bottom flush on Y = 0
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


func _spawn_3d_props() -> void:
	_props_root = Node3D.new()
	_props_root.name = "DestructibleProps3D"
	add_child(_props_root)
	reset_props()

	# Add subtle scattered cables & canisters on floor (pure visual detail, no collision)
	var cable_mat := StandardMaterial3D.new()
	cable_mat.albedo_color = Color(0.08, 0.14, 0.22, 1.0)
	cable_mat.roughness = 0.45
	var canister_mat := StandardMaterial3D.new()
	canister_mat.albedo_color = Color(0.18, 0.56, 0.64, 1.0)
	canister_mat.metallic = 0.55
	canister_mat.roughness = 0.35

	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for i in range(14):
		var pos2d := Vector2(rng.randf_range(-980.0, 980.0), rng.randf_range(-680.0, 680.0))
		if pos2d.length() < 260.0:
			continue
		var cyl := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.08
		cm.bottom_radius = 0.08
		cm.height = 0.28
		cyl.mesh = cm
		cyl.material_override = canister_mat if i % 2 == 0 else cable_mat
		cyl.position = to_world(pos2d, 0.14 if i % 3 == 0 else 0.08)
		if i % 3 != 0:
			cyl.rotation_degrees = Vector3(90.0, rng.randf_range(0.0, 360.0), 0.0)
		cyl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(cyl)


func reset_props() -> void:
	obstacles.clear()
	if _props_root != null:
		for c in _props_root.get_children():
			c.queue_free()
	var gurney_res: PackedScene = load("res://assets/models/prop_gurney.glb") as PackedScene if ResourceLoader.exists("res://assets/models/prop_gurney.glb") else null
	var term_res: PackedScene = load("res://assets/models/prop_terminal.glb") as PackedScene if ResourceLoader.exists("res://assets/models/prop_terminal.glb") else null
	var crate_res: PackedScene = load("res://assets/models/prop_crate.glb") as PackedScene if ResourceLoader.exists("res://assets/models/prop_crate.glb") else null

	# Tactical destructible diorama layout (outer perimeter & flanking cover — shatters into inked debris!)
	var placements: Array[Dictionary] = [
		{"res": gurney_res, "pos": Vector2(-560.0, -560.0), "rot": 14.0,  "h": 1.15, "r": 58.0, "hp": 72.0},
		{"res": term_res,   "pos": Vector2(-330.0, -685.0), "rot": 6.0,   "h": 1.72, "r": 46.0, "hp": 115.0},
		{"res": term_res,   "pos": Vector2(360.0,  -685.0), "rot": -10.0, "h": 1.72, "r": 46.0, "hp": 115.0},
		{"res": gurney_res, "pos": Vector2(680.0,  -520.0), "rot": -22.0, "h": 1.15, "r": 58.0, "hp": 72.0},
		{"res": crate_res,  "pos": Vector2(-780.0, -140.0), "rot": 28.0,  "h": 0.92, "r": 48.0, "hp": 92.0},
		{"res": crate_res,  "pos": Vector2(790.0,  110.0),  "rot": -34.0, "h": 0.92, "r": 48.0, "hp": 92.0},
		{"res": gurney_res, "pos": Vector2(-840.0, 460.0),  "rot": 78.0,  "h": 1.15, "r": 56.0, "hp": 72.0},
		{"res": term_res,   "pos": Vector2(840.0,  -280.0), "rot": -82.0, "h": 1.65, "r": 46.0, "hp": 115.0},
		{"res": crate_res,  "pos": Vector2(-420.0, 620.0),  "rot": 12.0,  "h": 0.95, "r": 48.0, "hp": 92.0},
		{"res": crate_res,  "pos": Vector2(540.0,  590.0),  "rot": -18.0, "h": 0.95, "r": 48.0, "hp": 92.0},
	]
	for p in placements:
		_spawn_glb_prop(p["res"], p["pos"], float(p["rot"]), float(p["h"]), float(p["r"]), float(p["hp"]))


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
		# Collapse prop into low tilted wreckage lying on floor (no longer blocks movement!)
		holder.scale = Vector3(1.0, 0.24, 1.0)
		holder.rotation_degrees.z = randf_range(28.0, 52.0) * (1.0 if randf() > 0.5 else -1.0)
		holder.position.y = -0.02
	if vfx != null:
		vfx.spawn_explosion(c, 74.0, Color(1.0, 0.50, 0.12), true, 12)
	AudioSfx.play("explosion", 0.12, -2.5)


func _build_cyber_rain() -> void:
	# Ultra-fine translucent atmospheric rain streaks in 3D volume around camera
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 95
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

	# Restrained Miniature Tilt-Shift Depth of Field (razor sharp battle plane, silky soft edges!)
	var attr := CameraAttributesPractical.new()
	var focus_d: float = _cam_base_offset.length()
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_distance = focus_d + 4.5
	attr.dof_blur_far_transition = 6.5
	attr.dof_blur_near_enabled = true
	attr.dof_blur_near_distance = maxf(focus_d - 4.2, 2.0)
	attr.dof_blur_near_transition = 4.2
	attr.dof_blur_amount = 0.052
	camera.attributes = attr
	camera.make_current()


func reset_camera(target_2d: Vector2) -> void:
	_cam_current_target = to_world(target_2d, 0.0)
	_cam_zoom_offset = 0.0
	if camera != null:
		camera.position = _cam_current_target + _cam_base_offset
		camera.look_at(_cam_current_target, Vector3.UP)


func step_stage(delta: float, target_2d: Vector2, kick_2d: Vector2, shake_2d: Vector2, zoom_punch: float, madness: float) -> void:
	_time += delta
	# Smooth diorama camera follow with recoil kick, screen shake & zoom punch
	var desired_target := to_world(target_2d + kick_2d, 0.0)
	_cam_current_target = _cam_current_target.lerp(desired_target, minf(delta * 9.5, 1.0))
	var shake_3d := Vector3(shake_2d.x * WORLD_SCALE * 1.1, 0.0, shake_2d.y * WORLD_SCALE * 1.1)
	var zoom_scale: float = 1.0 - clampf(zoom_punch, 0.0, 0.12) * 1.25

	if camera != null:
		camera.position = _cam_current_target + _cam_base_offset * zoom_scale + shake_3d
		camera.look_at(_cam_current_target + shake_3d * 0.45, Vector3.UP)

	# Destructible 3D prop hit-shake decay
	for ob in obstacles:
		var sh: float = float(ob.get("shake", 0.0))
		if sh > 0.0:
			sh = maxf(0.0, sh - delta)
			ob["shake"] = sh
			var holder: Node3D = ob.get("node", null)
			if is_instance_valid(holder) and bool(ob.get("alive", true)):
				var bp: Vector3 = ob["base_pos"]
				holder.position = bp + Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08)) * (sh / 0.16)

	# Subtle neon flicker & SAN madness atmospheric tint
	for i in range(_neon_lights.size()):
		var l := _neon_lights[i]
		if is_instance_valid(l):
			var pulse: float = 1.0 + 0.10 * sin(_time * (2.6 + float(i) * 0.5) + float(i))
			l.light_energy = (3.1 if i < 3 else 2.55) * pulse

	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		var base_amb := Color(0.15, 0.22, 0.34)
		var mad_amb := Color(0.32, 0.12, 0.38)
		env.ambient_light_color = base_amb.lerp(mad_amb, madness * 0.65)

	# Animate rain drops falling around camera focus
	if _rain_mesh != null:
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
	var p := pos_2d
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
	return p
