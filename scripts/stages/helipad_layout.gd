class_name HelipadLayout
extends StageLayout

## 第 1 章：雨夜高空停机坪 + 中央深渊收容井（SECTOR-09）。
## 独立承载停机坪专属的三层几何搭建：
##   1) 底层：中空深渊井壁 + 自转漩涡 + 镂空六边形全息力场封盖 + 停机坪底部钢桁架
##   2) 中层：多材质 SAN 地板 + 无影外沿护栏 + 遮挡可淡出能源锚桩 + 四角自发光航标灯塔与探照灯
##   3) 远景：MultiMesh 合批赛博摩天楼群与霓虹窗带 + 带钢支架全息霓虹大牌

const PIT_SEAL_SHADER_PATH: String = "res://shaders/pit_containment_seal.gdshader"


func build(stage: Arena3DStage, room: RoomData, theme: Dictionary) -> void:
	_build_helipad_floor_and_pit(stage, room, theme)
	_build_modular_rooftop_parapet(stage, room, theme)
	_build_3d_anchor_pillars(stage, room, theme)
	_build_corner_beacon_towers_and_searchlights(stage, room, theme)
	_build_rainy_cyberpunk_skyline_and_billboards(stage, room, theme)
	_build_ambient_living_atmosphere(stage, theme)


# =============================================================================
# LAYER 1 & 2A: MULTI-MATERIAL HELIPAD FLOOR + HOLLOWED ABYSSAL PIT + UNDER-TRUSS
# =============================================================================
func _build_helipad_floor_and_pit(stage: Arena3DStage, room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var floor_w: float = half.x * 2.0 + 1.8
	var floor_d: float = half.y * 2.0 + 1.8

	# 1. Custom Multi-Material SAN-Reactive Floor Shader
	var floor_shader := load("res://shaders/arena_floor_abyss.gdshader") as Shader
	var floor_mat: Material = null
	if floor_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = floor_shader
		var base_t := stage.pbr_tex(room.theme_id, "basecolor.png")
		var norm_t := stage.pbr_tex(room.theme_id, "normal.png")
		var smooth_t := stage.pbr_tex(room.theme_id, "smoothness.png")
		var metal_t := stage.pbr_tex(room.theme_id, "metallic.png")
		if base_t != null:
			sm.set_shader_parameter("albedo_tex", base_t)
		if norm_t != null:
			sm.set_shader_parameter("normal_tex", norm_t)
		if smooth_t != null:
			sm.set_shader_parameter("smoothness_tex", smooth_t)
		if metal_t != null:
			sm.set_shader_parameter("metallic_tex", metal_t)
		var flesh_t := stage.load_tex("res://assets/textures/helipad/abyss_flesh_albedo.png")
		if flesh_t != null:
			sm.set_shader_parameter("abyss_flesh_albedo", flesh_t)
			sm.set_shader_parameter("has_abyss_flesh_tex", true)
		sm.set_shader_parameter("deck_tint", theme.get("floor_tint", Color(0.56, 0.66, 0.78, 1.0)))
		sm.set_shader_parameter("arena_half_world", half)
		sm.set_shader_parameter("pit_radius", Arena3DStage.PIT_RADIUS_WORLD)
		sm.set_shader_parameter("compat_boost", 1.0 if stage.use_compat_lighting() else 0.0)
		sm.set_shader_parameter("fake_reflection_strength", stage.compute_floor_fake_reflection())
		stage.set_floor_shader_mat(sm)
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
	stage.room_root.add_child(floor_mi)

	# Heavy steel platform underside slab + perimeter structural support struts (gives authentic high-altitude overhang)
	var under_mat := StandardMaterial3D.new()
	under_mat.albedo_color = Color(0.055, 0.075, 0.115, 1.0)
	under_mat.metallic = 0.68
	under_mat.roughness = 0.52
	stage.make_box(Vector3(floor_w + 0.5, 1.5, 0.50), Vector3(0.0, -0.78, half.y + 0.9), under_mat, false)
	stage.make_box(Vector3(floor_w + 0.5, 1.5, 0.50), Vector3(0.0, -0.78, -half.y - 0.9), under_mat, false)
	stage.make_box(Vector3(0.50, 1.5, floor_d + 0.5), Vector3(-half.x - 0.9, -0.78, 0.0), under_mat, false)
	stage.make_box(Vector3(0.50, 1.5, floor_d + 0.5), Vector3(half.x + 0.9, -0.78, 0.0), under_mat, false)
	_build_underdeck_trusses(stage, half, under_mat, theme)

	# 2. Sub-Deck Central Abyssal Containment Pit (Y = -2.0m .. 0.0m)
	var pit_root := Node3D.new()
	pit_root.name = "AbyssalContainmentPit"
	stage.room_root.add_child(pit_root)

	# Deep dark cylindrical shaft wall lining the pit interior
	var shaft_mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = Arena3DStage.PIT_RADIUS_WORLD + 0.05
	cyl.bottom_radius = Arena3DStage.PIT_RADIUS_WORLD + 0.05
	cyl.height = 2.4
	cyl.radial_segments = 24
	cyl.cap_top = false
	cyl.cap_bottom = false
	shaft_mi.mesh = cyl
	shaft_mi.position = Vector3(0.0, -1.22, 0.0)
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.albedo_color = Color(0.04, 0.03, 0.08, 1.0)
	shaft_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	shaft_mat.metallic = 0.7
	shaft_mat.roughness = 0.45
	shaft_mi.material_override = shaft_mat
	shaft_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit_root.add_child(shaft_mi)

	# Glowing Abyssal Vortex disc deep inside the pit (3D parallax as camera moves)
	var vortex_tex := stage.load_tex("res://assets/textures/helipad/abyss_pit_vortex.png")
	var vortex_mesh := MeshInstance3D.new()
	var vp := PlaneMesh.new()
	vp.size = Vector2(Arena3DStage.PIT_RADIUS_WORLD * 2.15, Arena3DStage.PIT_RADIUS_WORLD * 2.15)
	vortex_mesh.mesh = vp
	vortex_mesh.position = Vector3(0.0, -1.45, 0.0)
	var v_mat := StandardMaterial3D.new()
	v_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	v_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	if vortex_tex != null:
		v_mat.albedo_texture = vortex_tex
	else:
		v_mat.albedo_color = Color(0.60, 0.14, 0.96, 1.0)
	vortex_mesh.material_override = v_mat
	vortex_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit_root.add_child(vortex_mesh)

	# Holographic Hex-Grid Containment Seal at Y = -0.02m (crystal clear interior, shatters cleanly on Boss Wave!)
	var grate_mesh := MeshInstance3D.new()
	var gp := PlaneMesh.new()
	gp.size = Vector2(Arena3DStage.PIT_RADIUS_WORLD * 2.0, Arena3DStage.PIT_RADIUS_WORLD * 2.0)
	grate_mesh.mesh = gp
	grate_mesh.position = Vector3(0.0, -0.02, 0.0)
	grate_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var seal_shader := load(PIT_SEAL_SHADER_PATH) as Shader
	var grate_shader_mat: ShaderMaterial = null
	if seal_shader != null:
		grate_shader_mat = ShaderMaterial.new()
		grate_shader_mat.shader = seal_shader
		grate_shader_mat.set_shader_parameter("pit_radius", Arena3DStage.PIT_RADIUS_WORLD - 0.04)
		grate_shader_mat.set_shader_parameter("seal_color_safe", theme.get("neon_primary", GameData.COLOR_CYBER_CYAN))
		grate_shader_mat.set_shader_parameter("seal_color_danger", GameData.COLOR_ABYSS_CRIMSON)
		grate_mesh.material_override = grate_shader_mat
	else:
		var fb_seal := StandardMaterial3D.new()
		fb_seal.albedo_color = Color(0.0, 0.88, 1.0, 0.10)
		fb_seal.emission_enabled = true
		fb_seal.emission = Color(0.0, 0.92, 1.0, 1.0)
		fb_seal.emission_energy_multiplier = 0.85
		fb_seal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		grate_mesh.material_override = fb_seal
	pit_root.add_child(grate_mesh)

	# 3D Hero Octagonal Containment Collar Ring framing the central pit
	var pit_ring_scene: PackedScene = stage.get_arch_scene("pit_ring")
	if pit_ring_scene != null:
		stage.place_glb_normalized(
			pit_ring_scene,
			pit_root,
			Vector3(0.0, -0.05, 0.0),
			22.5,
			Vector3(Arena3DStage.PIT_RADIUS_WORLD * 2.52, 0.52, Arena3DStage.PIT_RADIUS_WORLD * 2.52),
			false,
			true
		)

	# Upward Abyssal Pit Light illuminating nearby combat & characters from beneath
	var pit_light := OmniLight3D.new()
	pit_light.position = Vector3(0.0, -0.45, 0.0)
	pit_light.light_color = Color(0.62, 0.16, 0.98, 1.0)
	pit_light.light_energy = 4.2 * (1.45 if stage.use_compat_lighting() else 1.0)
	pit_light.omni_range = 10.5
	pit_light.omni_attenuation = 1.25
	pit_light.light_volumetric_fog_energy = 2.0
	pit_root.add_child(pit_light)

	stage.register_pit_elements(vortex_mesh, grate_mesh, grate_shader_mat, pit_light)


func _build_underdeck_trusses(stage: Arena3DStage, half: Vector2, steel_mat: Material, theme: Dictionary) -> void:
	# Massive vertical support pylons descending into the city abyss beneath the helipad rim
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	mm.mesh = box

	var transforms: Array[Transform3D] = []
	# North & Side massive girder columns plunging into the misty abyss
	for ix in range(-3, 4):
		var px: float = float(ix) * (half.x * 0.30)
		transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.75, 13.0, 0.75)), Vector3(px, -7.8, -half.y - 1.1)))
	for iz in range(-2, 3):
		var pz: float = float(iz) * (half.y * 0.44)
		transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.75, 13.0, 0.75)), Vector3(-half.x - 1.1, -7.8, pz)))
		transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.75, 13.0, 0.75)), Vector3(half.x + 1.1, -7.8, pz)))
	# Horizontal tie-beams bracing the deck apron
	transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(half.x * 2.15, 0.42, 0.48)), Vector3(0.0, -3.4, -half.y - 1.1)))
	transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.48, 0.42, half.y * 2.15)), Vector3(-half.x - 1.1, -3.4, 0.0)))
	transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.48, 0.42, half.y * 2.15)), Vector3(half.x + 1.1, -3.4, 0.0)))

	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "UnderdeckTrussMultiMesh"
	mmi.multimesh = mm
	mmi.material_override = steel_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.room_root.add_child(mmi)

	# Subtle underside industrial amber/cyan aviation apron strip along North drop-off
	var under_strip_mat := stage.make_emissive_mat(theme.get("border_color", Color(1.0, 0.74, 0.18, 1.0)), 1.65)
	stage.make_box(Vector3(half.x * 1.95, 0.09, 0.09), Vector3(0.0, -1.48, -half.y - 1.18), under_strip_mat, false)


# =============================================================================
# LAYER 2B: 3D MODULAR INDUSTRIAL SAFETY PARAPETS (SHADOW-FREE FOR PERF!)
# =============================================================================
func _build_modular_rooftop_parapet(stage: Arena3DStage, _room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var barrier_scene: PackedScene = stage.get_arch_scene("barrier")
	var parapet_root := Node3D.new()
	parapet_root.name = "ModularParapet3D"
	stage.room_root.add_child(parapet_root)

	var seg_h: float = 1.08
	var seg_t: float = 0.58

	if barrier_scene != null:
		# Outer parapet segments sit outside playfield: disable shadow casting to save 4-split shadow map cost!
		var count_x: int = maxi(int(round(half.x * 2.0 / 3.9)), 6)
		var span_x: float = half.x * 2.0
		var step_x: float = span_x / float(count_x)
		for i in range(count_x):
			var cx: float = -half.x + step_x * (float(i) + 0.5)
			stage.place_glb_normalized(barrier_scene, parapet_root, Vector3(cx, 0.0, -half.y - 0.18), 0.0, Vector3(step_x - 0.08, seg_h, seg_t), false, false)

		var count_z: int = maxi(int(round(half.y * 2.0 / 3.7)), 4)
		var span_z: float = half.y * 2.0
		var step_z: float = span_z / float(count_z)
		for i in range(count_z):
			var cz: float = -half.y + step_z * (float(i) + 0.5)
			stage.place_glb_normalized(barrier_scene, parapet_root, Vector3(-half.x - 0.18, 0.0, cz), 90.0, Vector3(step_z - 0.08, seg_h, seg_t), false, false)
			stage.place_glb_normalized(barrier_scene, parapet_root, Vector3(half.x + 0.18, 0.0, cz), -90.0, Vector3(step_z - 0.08, seg_h, seg_t), false, false)
	else:
		var curb_mat := StandardMaterial3D.new()
		curb_mat.albedo_color = Color(0.14, 0.18, 0.24, 1.0)
		curb_mat.metallic = 0.72
		curb_mat.roughness = 0.42
		stage.make_box(Vector3(half.x * 2.0 + 0.8, 0.95, 0.48), Vector3(0.0, 0.475, -half.y - 0.24), curb_mat, false, parapet_root)
		stage.make_box(Vector3(0.48, 0.95, half.y * 2.0 + 0.8), Vector3(-half.x - 0.24, 0.475, 0.0), curb_mat, false, parapet_root)
		stage.make_box(Vector3(0.48, 0.95, half.y * 2.0 + 0.8), Vector3(half.x + 0.24, 0.475, 0.0), curb_mat, false, parapet_root)

	# South camera-side low cutaway safety lip so foreground view stays unobstructed
	var south_mat := StandardMaterial3D.new()
	south_mat.albedo_color = Color(0.09, 0.12, 0.17, 1.0)
	south_mat.metallic = 0.76
	south_mat.roughness = 0.36
	stage.make_box(Vector3(half.x * 2.0 + 0.6, 0.26, 0.38), Vector3(0.0, 0.13, half.y + 0.19), south_mat, false, parapet_root)

	# Glowing perimeter floor neon accent strips
	var neon_a: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)
	var neon_b: Color = theme.get("neon_secondary", GameData.COLOR_CYBER_MAGENTA)
	var border_mat := stage.make_emissive_mat(neon_a, 2.2)
	stage.make_box(Vector3(half.x * 2.0, 0.025, 0.055), Vector3(0.0, 0.016, -half.y + 0.05), border_mat, false, parapet_root)
	stage.make_box(Vector3(half.x * 2.0, 0.025, 0.055), Vector3(0.0, 0.016, half.y - 0.05), border_mat, false, parapet_root)
	stage.make_box(Vector3(0.055, 0.025, half.y * 2.0), Vector3(-half.x + 0.05, 0.016, 0.0), border_mat, false, parapet_root)
	stage.make_box(Vector3(0.055, 0.025, half.y * 2.0), Vector3(half.x - 0.05, 0.016, 0.0), border_mat, false, parapet_root)

	# Soft deck wash OmniLights along north & sides for wet neon reflection pools
	var wash_specs: Array = [
		[Vector3(-half.x * 0.55, 1.6, -half.y + 0.8), neon_a, 2.35, 10.5],
		[Vector3(half.x * 0.55, 1.6, -half.y + 0.8), neon_b, 2.35, 10.5],
		[Vector3(-half.x + 0.9, 1.4, 0.0), neon_b, 2.10, 9.5],
		[Vector3(half.x - 0.9, 1.4, 0.0), neon_a, 2.10, 9.5],
	]
	var wash_step: int = 2 if stage.use_compat_lighting() else 1
	for wi in range(0, wash_specs.size(), wash_step):
		var ws: Array = wash_specs[wi]
		var l := OmniLight3D.new()
		l.position = ws[0]
		l.light_color = ws[1]
		var base_e: float = float(ws[2])
		l.light_energy = base_e * (1.42 if stage.use_compat_lighting() else 1.0)
		l.omni_range = float(ws[3]) * (1.15 if stage.use_compat_lighting() else 1.0)
		l.omni_attenuation = 1.32
		l.light_volumetric_fog_energy = 1.4
		stage.room_root.add_child(l)
		stage.register_neon_light(l, ws[1], base_e)


# =============================================================================
# LAYER 2C: 3D HEAVY CYBER ENERGY ANCHOR PILLARS (WITH CAMERA OCCLUSION FADE!)
# =============================================================================
func _build_3d_anchor_pillars(stage: Arena3DStage, room: RoomData, theme: Dictionary) -> void:
	if room.solid_walls.is_empty():
		return
	var pillar_scene: PackedScene = stage.get_arch_scene("pillar")
	var neon_a: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN)

	for i in range(room.solid_walls.size()):
		var w: Dictionary = room.solid_walls[i]
		var c2d: Vector2 = w.get("pos", Vector2.ZERO)
		var sz2d: Vector2 = w.get("size", Vector2(142.0, 142.0))
		var h: float = float(w.get("height", 3.25))
		var base_p: Vector3 = Arena3DStage.to_world(c2d, 0.0)
		var sx: float = sz2d.x * Arena3DStage.WORLD_SCALE
		var sz: float = sz2d.y * Arena3DStage.WORLD_SCALE

		var p_node: Node3D = null
		if pillar_scene != null:
			var rot_y: float = 45.0 + float(i) * 90.0
			p_node = stage.place_glb_normalized(pillar_scene, stage.room_root, base_p, rot_y, Vector3(sx * 1.08, h, sz * 1.08), false, true)
		else:
			var fb_mat := StandardMaterial3D.new()
			fb_mat.albedo_color = Color(0.16, 0.20, 0.28, 1.0)
			fb_mat.metallic = 0.7
			p_node = stage.make_box(Vector3(sx, h, sz), base_p + Vector3(0.0, h * 0.5, 0.0), fb_mat, true)

		if p_node != null:
			stage.register_occluder_pillar(p_node, base_p, maxf(sx, sz) * 0.65)

		# Subtle cyan anchor collar light around each energy pillar base
		var pl := OmniLight3D.new()
		pl.position = base_p + Vector3(0.0, 1.25, 0.0)
		pl.light_color = neon_a
		var base_e: float = 1.45
		pl.light_energy = base_e * (1.22 if stage.use_compat_lighting() else 1.0)
		pl.omni_range = 5.4
		pl.omni_attenuation = 1.4
		stage.room_root.add_child(pl)
		stage.register_neon_light(pl, neon_a, base_e)


# =============================================================================
# LAYER 2D: 4 CORNER BEACON TOWERS (EMISSIVE HALO, ZERO OMNILIGHT OVERHEAD!) + SEARCHLIGHTS
# =============================================================================
func _build_corner_beacon_towers_and_searchlights(stage: Arena3DStage, _room: RoomData, _theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var beacon_scene: PackedScene = stage.get_arch_scene("beacon")
	var corners: Array = [
		[Vector3(-half.x - 0.55, 0.0, -half.y - 0.55), -45.0],
		[Vector3(half.x + 0.55, 0.0, -half.y - 0.55),  -135.0],
		[Vector3(-half.x - 0.55, 0.0, half.y + 0.35),   45.0],
		[Vector3(half.x + 0.55, 0.0, half.y + 0.35),    135.0],
	]

	var halo_tex := AssetLibrary.texture_or_null("res://assets/textures/vfx/ground_glow.png")
	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.14
	bulb_mesh.height = 0.28
	bulb_mesh.radial_segments = 10
	bulb_mesh.rings = 6

	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(1.55, 1.55)

	for idx in range(corners.size()):
		var cpos: Vector3 = corners[idx][0]
		var crot: float = float(corners[idx][1])
		if beacon_scene != null:
			stage.place_glb_normalized(beacon_scene, stage.room_root, cpos, crot, Vector3(1.85, 4.35, 1.85), true, false)

		# Replace distant OmniLight3D with HDR emissive aviation bulb + additive radial halo billboard
		# (saves 4 full per-pixel OmniLights while reading sharper against the dark rainy skyline!)
		var bulb_mat := StandardMaterial3D.new()
		bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bulb_mat.albedo_color = Color(2.6, 0.38, 0.48, 1.0)
		var bulb := MeshInstance3D.new()
		bulb.mesh = bulb_mesh
		bulb.position = cpos + Vector3(0.0, 4.32, 0.0)
		bulb.material_override = bulb_mat
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.room_root.add_child(bulb)

		var halo_mat := StandardMaterial3D.new()
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		halo_mat.albedo_color = Color(1.0, 0.18, 0.26, 0.62)
		if halo_tex != null:
			halo_mat.albedo_texture = halo_tex
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var halo := MeshInstance3D.new()
		halo.mesh = halo_quad
		halo.position = cpos + Vector3(0.0, 4.32, 0.0)
		halo.material_override = halo_mat
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.room_root.add_child(halo)

		stage.register_beacon_visual(bulb_mat, halo_mat)

	# 2 Sweeping Volumetric-Feel Searchlight Beams from North-West & North-East Towers
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(0.45, 0.85, 1.0, 0.072)
	var cone_tex := AssetLibrary.texture_or_null(Arena3DStage.SEARCHLIGHT_CONE_TEX)
	if cone_tex != null:
		beam_mat.albedo_texture = cone_tex
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	for bi in range(2):
		var pivot := Node3D.new()
		pivot.position = Vector3((-half.x - 0.55) if bi == 0 else (half.x + 0.55), 3.65, -half.y - 0.55)
		stage.room_root.add_child(pivot)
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
		stage.register_searchlight(pivot)


# =============================================================================
# LAYER 3: BATCHED MULTIMESH CYBERPUNK SKYLINE + SUPPORTED HOLOGRAPHIC BILLBOARDS
# =============================================================================
func _build_rainy_cyberpunk_skyline_and_billboards(stage: Arena3DStage, _room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var skyline := Node3D.new()
	skyline.name = "CyberpunkSkylineBackdrop"
	stage.room_root.add_child(skyline)

	# Deep misty city void plane far below the rooftop (Y = -14m)
	var void_mat := StandardMaterial3D.new()
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	void_mat.albedo_color = Color(0.012, 0.020, 0.042, 1.0)
	var void_mi := MeshInstance3D.new()
	var vp := PlaneMesh.new()
	vp.size = Vector2(130.0, 110.0)
	void_mi.mesh = vp
	void_mi.position = Vector3(0.0, -14.0, -6.0)
	void_mi.material_override = void_mat
	void_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skyline.add_child(void_mi)

	var bx: float = half.x + 6.4
	var bz_n: float = -half.y - 6.8
	# 14 layered dark cyberpunk mega-towers (foreground + distant secondary skyline silhouette)
	var towers: Array = [
		[Vector3(-half.x * 1.12, -5.5, bz_n + 0.6),     Vector3(5.6, 18.5, 5.4)],
		[Vector3(-half.x * 0.56, -5.8, bz_n - 1.2),     Vector3(6.2, 20.5, 5.6)],
		[Vector3(0.2,            -4.6, bz_n - 2.2),     Vector3(8.2, 23.2, 5.8)],
		[Vector3(half.x * 0.56,  -5.6, bz_n - 0.8),     Vector3(6.0, 19.6, 5.4)],
		[Vector3(half.x * 1.14,  -6.0, bz_n + 0.8),     Vector3(5.8, 18.2, 5.6)],
		# Distant second-row spires for extra depth parallax
		[Vector3(-half.x * 0.86, -4.0, bz_n - 8.2),     Vector3(7.4, 26.0, 6.4)],
		[Vector3(-half.x * 0.22, -3.5, bz_n - 10.0),    Vector3(6.8, 28.5, 6.2)],
		[Vector3(half.x * 0.34,  -3.8, bz_n - 9.4),     Vector3(7.2, 27.0, 6.4)],
		[Vector3(half.x * 0.92,  -4.4, bz_n - 8.0),     Vector3(6.8, 24.8, 6.2)],
		# West & East flanking skyscrapers
		[Vector3(-bx,            -7.0, -half.y * 0.45), Vector3(5.2, 16.5, 6.8)],
		[Vector3(-bx - 0.6,      -7.8,  half.y * 0.35), Vector3(5.6, 15.0, 6.2)],
		[Vector3(bx,             -7.0, -half.y * 0.42), Vector3(5.2, 16.8, 6.8)],
		[Vector3(bx + 0.6,       -7.8,  half.y * 0.38), Vector3(5.6, 14.8, 6.2)],
		[Vector3(0.0,            -9.5,  bz_n - 15.0),   Vector3(24.0, 22.0, 6.0)],
	]

	# Batch all skyscrapers into a single MultiMeshInstance3D (1 Draw Call!)
	var bldg_mm := MultiMesh.new()
	bldg_mm.transform_format = MultiMesh.TRANSFORM_3D
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	bldg_mm.mesh = unit_box
	bldg_mm.instance_count = towers.size()
	for t_idx in range(towers.size()):
		var tpos: Vector3 = towers[t_idx][0]
		var tsz: Vector3 = towers[t_idx][1]
		bldg_mm.set_instance_transform(t_idx, Transform3D(Basis.IDENTITY.scaled(tsz), tpos))

	var bldg_mat := StandardMaterial3D.new()
	bldg_mat.albedo_color = Color(0.024, 0.036, 0.064, 1.0)
	bldg_mat.roughness = 0.80
	bldg_mat.metallic = 0.38
	var bldg_mmi := MultiMeshInstance3D.new()
	bldg_mmi.name = "SkylineTowersMultiMesh"
	bldg_mmi.multimesh = bldg_mm
	bldg_mmi.material_override = bldg_mat
	bldg_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skyline.add_child(bldg_mmi)

	# Batch all architectural glowing light bands & window strips into 1 colored MultiMeshInstance3D!
	var col_cyan: Color = theme.get("neon_primary", GameData.COLOR_CYBER_CYAN) * 1.9
	var col_mag: Color = theme.get("neon_secondary", GameData.COLOR_CYBER_MAGENTA) * 1.75
	var col_amb: Color = Color(1.0, 0.72, 0.22, 1.0) * 1.55
	var palette: Array[Color] = [col_cyan, col_mag, col_amb]

	var strip_xforms: Array[Transform3D] = []
	var strip_cols: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 9092077
	for t_idx in range(towers.size()):
		var tpos: Vector3 = towers[t_idx][0]
		var tsz: Vector3 = towers[t_idx][1]
		var wcol: Color = palette[t_idx % palette.size()]
		var top_y: float = tpos.y + tsz.y * 0.5
		var face_z: float = tpos.z + tsz.z * 0.5 + 0.06
		# Crown neon trim
		strip_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(tsz.x * 0.84, 0.16, 0.12)), Vector3(tpos.x, top_y - 0.55, face_z)))
		strip_cols.append(wcol)
		# Architectural window rows
		for row in range(5):
			if rng.randf() < 0.74:
				var wy: float = top_y - 1.75 - float(row) * 1.40
				var ww: float = tsz.x * rng.randf_range(0.32, 0.74)
				var wx: float = tpos.x + rng.randf_range(-0.65, 0.65)
				strip_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(ww, 0.16, 0.08)), Vector3(wx, wy, face_z)))
				strip_cols.append(wcol * rng.randf_range(0.75, 1.05))
		# Vertical spire accent on taller background buildings
		if t_idx >= 5 and t_idx <= 8:
			strip_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.14, tsz.y * 0.42, 0.10)), Vector3(tpos.x, top_y - tsz.y * 0.24, face_z + 0.02)))
			strip_cols.append(palette[(t_idx + 1) % palette.size()])

	var win_mm := MultiMesh.new()
	win_mm.transform_format = MultiMesh.TRANSFORM_3D
	win_mm.use_colors = true
	win_mm.mesh = unit_box
	win_mm.instance_count = strip_xforms.size()
	for i in range(strip_xforms.size()):
		win_mm.set_instance_transform(i, strip_xforms[i])
		win_mm.set_instance_color(i, strip_cols[i])

	var win_mat := StandardMaterial3D.new()
	win_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win_mat.vertex_color_use_as_albedo = true
	var win_mmi := MultiMeshInstance3D.new()
	win_mmi.name = "SkylineWindowsMultiMesh"
	win_mmi.multimesh = win_mm
	win_mmi.material_override = win_mat
	win_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skyline.add_child(win_mmi)

	# Structural gantry frame + dark opaque steel backing plate grounding the main SECTOR-09 North billboard
	# (Backing plate stops background skyscraper window strips from bleeding through additive text!)
	var gantry_mat := StandardMaterial3D.new()
	gantry_mat.albedo_color = Color(0.045, 0.062, 0.098, 1.0)
	gantry_mat.metallic = 0.78
	gantry_mat.roughness = 0.42
	var back_mat := StandardMaterial3D.new()
	back_mat.albedo_color = Color(0.012, 0.016, 0.028, 1.0)
	back_mat.metallic = 0.55
	back_mat.roughness = 0.65
	var sign_z: float = -half.y - 4.2
	var sign_y: float = 3.25
	stage.make_box(Vector3(0.32, 10.6, 0.32), Vector3(-4.25, 0.4, sign_z - 0.22), gantry_mat, false, skyline)
	stage.make_box(Vector3(0.32, 10.6, 0.32), Vector3(4.25, 0.4, sign_z - 0.22), gantry_mat, false, skyline)
	stage.make_box(Vector3(9.4, 0.26, 0.28), Vector3(0.0, sign_y + 2.45, sign_z - 0.22), gantry_mat, false, skyline)
	stage.make_box(Vector3(9.4, 0.26, 0.28), Vector3(0.0, sign_y - 2.45, sign_z - 0.22), gantry_mat, false, skyline)
	var back_panel := stage.make_box(Vector3(8.5, 4.6, 0.12), Vector3(0.0, sign_y, sign_z - 0.14), back_mat, false, skyline)
	back_panel.rotation_degrees = Vector3(-10.0, 0.0, 0.0)

	# Giant Additive-Blended Holographic Neon Billboards overlooking the North Horizon
	stage.spawn_neon_billboard(
		skyline,
		"res://assets/textures/helipad/sign_sector09.png",
		Vector3(0.0, sign_y, sign_z),
		Vector2(8.8, 4.9),
		Vector3(-10.0, 0.0, 0.0)
	)
	# West billboard: aligns naturally with sign_cybermed.png's baked leftward perspective!
	var west_sign_pos := Vector3(-half.x - 3.6, 3.6, -half.y - 2.6)
	stage.make_box(Vector3(0.24, 9.5, 0.24), west_sign_pos + Vector3(0.0, -2.5, -0.35), gantry_mat, false, skyline)
	stage.spawn_neon_billboard(
		skyline,
		"res://assets/textures/helipad/sign_cybermed.png",
		west_sign_pos,
		Vector2(3.9, 5.2),
		Vector3(-8.0, 22.0, 0.0)
	)

	# East side: industrial vertical neon beacon mast (avoids awkward reverse-perspective reuse of sign_cybermed!)
	var east_mast_pos := Vector3(half.x + 3.4, 3.2, -half.y - 2.6)
	stage.make_box(Vector3(0.34, 11.5, 0.34), east_mast_pos + Vector3(0.0, -1.8, 0.0), gantry_mat, false, skyline)
	stage.make_box(Vector3(2.8, 0.22, 0.22), east_mast_pos + Vector3(-1.1, 2.6, 0.0), gantry_mat, false, skyline)
	stage.make_box(Vector3(2.4, 0.18, 0.18), east_mast_pos + Vector3(-0.9, -0.4, 0.0), gantry_mat, false, skyline)
	var mast_cyan := stage.make_emissive_mat(theme.get("neon_primary", GameData.COLOR_CYBER_CYAN), 2.5)
	var mast_mag := stage.make_emissive_mat(theme.get("neon_secondary", GameData.COLOR_CYBER_MAGENTA), 2.4)
	stage.make_box(Vector3(0.14, 4.6, 0.14), east_mast_pos + Vector3(-1.95, 1.1, 0.08), mast_mag, false, skyline)
	stage.make_box(Vector3(0.10, 3.8, 0.10), east_mast_pos + Vector3(-1.55, 1.1, 0.08), mast_cyan, false, skyline)
	stage.make_box(Vector3(0.10, 2.8, 0.10), east_mast_pos + Vector3(-1.15, 1.1, 0.08), mast_cyan, false, skyline)


# =============================================================================
# LAYER 4: LIVING HIGH-ALTITUDE CYBERPUNK ATMOSPHERE
#   1) Dual drifting sub-deck cloud/mist layers (softens city drop-off + lightning glow)
#   2) High-altitude flying spinner traffic light trails (1 MultiMeshInstance3D)
#   3) Rooftop perimeter steam vents (1 MultiMeshInstance3D)
# =============================================================================
func _build_ambient_living_atmosphere(stage: Arena3DStage, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var atmo_root := Node3D.new()
	atmo_root.name = "LivingAtmosphereLayer"
	stage.room_root.add_child(atmo_root)

	# 1. Dual drifting low cloud & neon mist layers beneath the helipad
	var cloud_sh := load("res://shaders/skyline_cloud_layer.gdshader") as Shader
	if cloud_sh != null:
		var layer_specs: Array = [
			[-5.4, 96.0, 76.0, 0.015, 0.28, Color(0.05, 0.14, 0.28, 1.0), Color(0.24, 0.07, 0.30, 1.0)],
			[-9.6, 118.0, 92.0, -0.009, 0.42, Color(0.03, 0.09, 0.20, 1.0), Color(0.16, 0.05, 0.26, 1.0)],
		]
		for spec in layer_specs:
			var c_mi := MeshInstance3D.new()
			var cp := PlaneMesh.new()
			cp.size = Vector2(float(spec[1]), float(spec[2]))
			c_mi.mesh = cp
			c_mi.position = Vector3(0.0, float(spec[0]), -5.0)
			c_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var c_mat := ShaderMaterial.new()
			c_mat.shader = cloud_sh
			c_mat.set_shader_parameter("drift_speed", float(spec[3]))
			c_mat.set_shader_parameter("cloud_opacity", float(spec[4]))
			c_mat.set_shader_parameter("tint_a", spec[5])
			c_mat.set_shader_parameter("tint_b", spec[6])
			c_mi.material_override = c_mat
			atmo_root.add_child(c_mi)
			stage.register_cloud_material(c_mat)

	# 2. High-altitude flying cyberpunk traffic trails weaving past the skyline towers
	var car_count: int = 16 if stage.use_compat_lighting() else 28
	var car_mm := MultiMesh.new()
	car_mm.transform_format = MultiMesh.TRANSFORM_3D
	car_mm.use_colors = true
	var car_box := BoxMesh.new()
	car_box.size = Vector3(1.0, 0.08, 0.10)
	car_mm.mesh = car_box
	car_mm.instance_count = car_count

	var car_mat := StandardMaterial3D.new()
	car_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	car_mat.vertex_color_use_as_albedo = true
	car_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	car_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	car_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var car_mmi := MultiMeshInstance3D.new()
	car_mmi.name = "FlyingTrafficTrails"
	car_mmi.multimesh = car_mm
	car_mmi.material_override = car_mat
	car_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	atmo_root.add_child(car_mmi)

	var rng := RandomNumberGenerator.new()
	rng.seed = 207788
	var car_lanes: Array[Dictionary] = []
	var col_red := Color(1.0, 0.16, 0.24, 0.92) * 2.4
	var col_cyan := (theme.get("neon_primary", GameData.COLOR_CYBER_CYAN) as Color) * 2.2
	var col_amber := Color(1.0, 0.72, 0.22, 0.90) * 2.1
	for ci in range(car_count):
		var along_x: bool = (ci < int(car_count * 0.65))
		var dir_sign: float = 1.0 if (ci % 2 == 0) else -1.0
		var speed: float = rng.randf_range(5.5, 11.5) * dir_sign
		var trail_len: float = rng.randf_range(1.4, 3.2)
		var pos := Vector3.ZERO
		var span: float = 34.0
		if along_x:
			var z_lane: float = -half.y - rng.randf_range(3.2, 14.5)
			var y_lane: float = rng.randf_range(-5.8, 2.2)
			pos = Vector3(rng.randf_range(-span, span), y_lane, z_lane)
		else:
			var side_sign: float = -1.0 if (ci % 4 < 2) else 1.0
			var x_lane: float = side_sign * (half.x + rng.randf_range(3.2, 9.5))
			var y_lane: float = rng.randf_range(-6.2, 0.8)
			span = 22.0
			pos = Vector3(x_lane, y_lane, rng.randf_range(-span, span))
		var car_col: Color = col_red if dir_sign < 0.0 else (col_cyan if (ci % 3 != 0) else col_amber)
		car_mm.set_instance_color(ci, car_col)
		car_lanes.append({
			"pos": pos,
			"along_x": along_x,
			"speed": speed,
			"span": span,
			"len": trail_len,
		})
	stage.register_skyline_traffic(car_mmi, car_lanes)

	# 3. 4 Perimeter industrial pressure-relief steam vents along the wet deck apron
	var steam_tex := AssetLibrary.texture_or_null("res://assets/textures/vfx/smoke_puff.png")
	if steam_tex == null:
		steam_tex = AssetLibrary.texture_or_null("res://assets/textures/vfx/ground_glow.png")
	var vent_origins: Array[Vector3] = [
		Vector3(-half.x + 1.1, 0.10, -half.y + 1.1),
		Vector3(half.x - 1.1, 0.10, -half.y + 1.1),
		Vector3(-half.x + 1.1, 0.10, half.y * 0.42),
		Vector3(half.x - 1.1, 0.10, half.y * 0.42),
	]
	var puffs_per_vent: int = 4 if stage.use_compat_lighting() else 6
	var total_puffs: int = vent_origins.size() * puffs_per_vent
	var steam_mm := MultiMesh.new()
	steam_mm.transform_format = MultiMesh.TRANSFORM_3D
	steam_mm.use_colors = true
	var sq := QuadMesh.new()
	sq.size = Vector2(1.0, 1.0)
	steam_mm.mesh = sq
	steam_mm.instance_count = total_puffs

	var steam_mat := StandardMaterial3D.new()
	steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steam_mat.vertex_color_use_as_albedo = true
	steam_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	steam_mat.billboard_keep_scale = true
	if steam_tex != null:
		steam_mat.albedo_texture = steam_tex
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var steam_mmi := MultiMeshInstance3D.new()
	steam_mmi.name = "DeckSteamVents"
	steam_mmi.multimesh = steam_mm
	steam_mmi.material_override = steam_mat
	steam_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	atmo_root.add_child(steam_mmi)

	var puffs: Array[Dictionary] = []
	for vi in range(vent_origins.size()):
		for pi in range(puffs_per_vent):
			puffs.append({
				"origin": vent_origins[vi],
				"phase": float(pi) / float(puffs_per_vent) + float(vi) * 0.23,
				"drift_x": rng.randf_range(-0.32, 0.32),
				"drift_z": rng.randf_range(-0.22, 0.28),
				"speed": rng.randf_range(0.24, 0.34),
			})
	stage.register_steam_vents(steam_mmi, puffs)
