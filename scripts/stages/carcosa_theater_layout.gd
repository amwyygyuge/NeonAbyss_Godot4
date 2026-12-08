class_name CarcosaTheaterLayout
extends StageLayout

## 第 2 章：卡尔克萨黄衣剧场。
##
## 与第 1 章刻意相反：没有中央收容井、没有漩涡、没有雨夜天际线，
## 而是一个抬起的矩形舞台 —— 台口前沿、三面围合的后台墙、两侧破损幕布、
## 顶部聚光灯桁架、脚灯排，以及台口外侧的观众席剪影。
## 这里的体块全部按主题色程序化生成，不依赖任何美术资产；
## `theater_dressing.glb` 落盘后由 `_build_backdrop()` 接管远景。

const WALL_HEIGHT: float = 4.6
const WALL_THICKNESS: float = 0.45
const CURTAIN_HEIGHT: float = 5.6
const TRUSS_HEIGHT: float = 6.4
const TRUSS_THICKNESS: float = 0.22
const APRON_DEPTH: float = 0.9
const FOOTLIGHT_COUNT: int = 9
const SEAT_ROWS: int = 4
const SEAT_SPACING: float = 0.62


func build(stage: Arena3DStage, room: RoomData, theme: Dictionary) -> void:
	_build_floor(stage, room, theme)
	_build_walls(stage, theme)
	_build_stage_apron(stage, theme)
	_build_curtains(stage, theme)
	_build_truss(stage, theme)
	_build_footlights(stage, theme)
	_build_seat_rows(stage, theme)
	_build_backdrop(stage, theme)
	# 实体墙沿用舞台模块（柱体几何 + 主题灯光），碰撞与渲染同一位置。
	stage._build_3d_anchor_pillars(room, theme)


func _build_floor(stage: Arena3DStage, room: RoomData, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var floor_shader := load("res://shaders/arena_floor_abyss.gdshader") as Shader
	var floor_mat: Material = null
	if floor_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = floor_shader
		var base_t := stage._pbr_tex(room.theme_id, "basecolor.png")
		var norm_t := stage._pbr_tex(room.theme_id, "normal.png")
		var smooth_t := stage._pbr_tex(room.theme_id, "smoothness.png")
		var metal_t := stage._pbr_tex(room.theme_id, "metallic.png")
		if base_t != null:
			sm.set_shader_parameter("albedo_tex", base_t)
		if norm_t != null:
			sm.set_shader_parameter("normal_tex", norm_t)
		if smooth_t != null:
			sm.set_shader_parameter("smoothness_tex", smooth_t)
		if metal_t != null:
			sm.set_shader_parameter("metallic_tex", metal_t)
		sm.set_shader_parameter("deck_tint", theme.get("floor_tint", Color(0.72, 0.62, 0.42, 1.0)))
		sm.set_shader_parameter("arena_half_world", half)
		# 剧场是干燥的抛光台面：没有深渊井、没有雨夜水洼。
		sm.set_shader_parameter("pit_radius", 0.0)
		sm.set_shader_parameter("wetness", 0.16)
		sm.set_shader_parameter("edge_hazard", 0.0)
		sm.set_shader_parameter("compat_boost", 1.0 if stage._use_compat_lighting() else 0.0)
		stage._floor_shader_mat = sm
		floor_mat = sm
	else:
		var fb := StandardMaterial3D.new()
		fb.albedo_color = theme.get("floor_tint", Color(0.72, 0.62, 0.42, 1.0))
		fb.roughness = 0.34
		fb.metallic = 0.28
		floor_mat = fb

	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "TheaterStageFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(half.x * 2.0 + 1.8, half.y * 2.0 + 1.8)
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	floor_mi.mesh = plane
	floor_mi.material_override = floor_mat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage._room_root.add_child(floor_mi)

	# 台板厚度，让舞台从侧面看得出是一块抬起的平台
	var slab_mat := _mat(Color(0.10, 0.07, 0.06, 1.0), 0.62, 0.18)
	stage._make_box(Vector3(half.x * 2.0 + 1.0, 0.9, half.y * 2.0 + 1.0), Vector3(0.0, -0.46, 0.0), slab_mat, false)


func _build_walls(stage: Arena3DStage, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var wall_mat := _mat(theme.get("wall_tint", Color(0.34, 0.24, 0.22, 1.0)), 0.72, 0.16)
	var gold := _emissive(theme.get("neon_primary", Color(1.0, 0.72, 0.02, 1.0)), 2.1)
	var crimson := _emissive(theme.get("neon_accent", Color(0.61, 0.11, 0.35, 1.0)), 1.7)
	var root := Node3D.new()
	root.name = "TheaterBackWalls"
	stage._room_root.add_child(root)

	# 后台后墙 + 两侧翼墙（围合感来自体块而不是天际线）
	stage._make_box(Vector3(half.x * 2.0 + 1.2, WALL_HEIGHT, WALL_THICKNESS), Vector3(0.0, WALL_HEIGHT * 0.5, -half.y - WALL_THICKNESS * 0.5), wall_mat, true, root)
	for side in [-1.0, 1.0]:
		var sx: float = side * (half.x + WALL_THICKNESS * 0.5)
		stage._make_box(Vector3(WALL_THICKNESS, WALL_HEIGHT, half.y * 2.0), Vector3(sx, WALL_HEIGHT * 0.5, 0.0), wall_mat, true, root)
		# 侧墙腰线：暗红绒布压条，给围合面一点舞台气
		stage._make_box(Vector3(WALL_THICKNESS * 0.6, 0.16, half.y * 2.0), Vector3(sx, WALL_HEIGHT * 0.62, 0.0), crimson, false, root)

	# 后墙上的三道拱形壁龛（黄印剧场的招牌视觉）
	for i in range(3):
		var nx: float = (float(i) - 1.0) * half.x * 0.52
		stage._make_box(Vector3(half.x * 0.30, 0.24, 0.06), Vector3(nx, WALL_HEIGHT * 0.78, -half.y + 0.02), gold, false, root)
		stage._make_box(Vector3(0.18, WALL_HEIGHT * 0.46, 0.06), Vector3(nx - half.x * 0.15, WALL_HEIGHT * 0.52, -half.y + 0.02), gold, false, root)
		stage._make_box(Vector3(0.18, WALL_HEIGHT * 0.46, 0.06), Vector3(nx + half.x * 0.15, WALL_HEIGHT * 0.52, -half.y + 0.02), gold, false, root)


func _build_stage_apron(stage: Arena3DStage, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var lip_mat := _mat(Color(0.14, 0.10, 0.08, 1.0), 0.55, 0.30)
	var gold := _emissive(theme.get("neon_primary", Color(1.0, 0.72, 0.02, 1.0)), 1.9)
	stage._make_box(Vector3(half.x * 2.0, 0.34, APRON_DEPTH), Vector3(0.0, -0.17, half.y + APRON_DEPTH * 0.5), lip_mat, true)
	stage._make_box(Vector3(half.x * 2.0, 0.05, 0.10), Vector3(0.0, 0.02, half.y + 0.04), gold, false)


func _build_curtains(stage: Arena3DStage, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var curtain_mat := _mat(Color(0.32, 0.05, 0.14, 1.0), 0.88, 0.06)
	var trim := _emissive(theme.get("neon_primary", Color(1.0, 0.72, 0.02, 1.0)), 1.4)
	for side in [-1.0, 1.0]:
		var cx: float = side * half.x * 0.62
		stage._make_box(Vector3(half.x * 0.22, CURTAIN_HEIGHT, 0.20), Vector3(cx, CURTAIN_HEIGHT * 0.5, -half.y + 0.34), curtain_mat, true)
		# 破损下摆：两段错开的小体块，读起来像被撕开的幕布
		for i in range(2):
			var seg_y: float = CURTAIN_HEIGHT * (0.10 + 0.12 * float(i))
			stage._make_box(Vector3(half.x * 0.10, CURTAIN_HEIGHT * 0.22, 0.16), Vector3(cx + side * half.x * 0.05, seg_y, -half.y + 0.36), curtain_mat, true)
		stage._make_box(Vector3(half.x * 0.22, 0.08, 0.22), Vector3(cx, CURTAIN_HEIGHT - 0.06, -half.y + 0.34), trim, false)


func _build_truss(stage: Arena3DStage, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var truss_mat := _mat(Color(0.16, 0.14, 0.13, 1.0), 0.46, 0.55)
	for i in range(3):
		var tz: float = -half.y * 0.55 + float(i) * half.y * 0.55
		stage._make_box(Vector3(half.x * 2.0, TRUSS_THICKNESS, TRUSS_THICKNESS), Vector3(0.0, TRUSS_HEIGHT, tz), truss_mat, false)
	# 两盏悬挂灯具（聚光灯机关本体仍是程序化光锥，这里只给桁架一点实体依托）
	for side in [-1.0, 1.0]:
		stage._make_box(Vector3(0.34, 0.42, 0.34), Vector3(side * half.x * 0.45, TRUSS_HEIGHT - 0.32, -half.y * 0.30), truss_mat, false)


func _build_footlights(stage: Arena3DStage, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var bulb := _emissive(Color(1.0, 0.80, 0.36, 1.0), 3.4)
	var strip: float = half.x * 1.82
	for i in range(FOOTLIGHT_COUNT):
		var t: float = (float(i) + 0.5) / float(FOOTLIGHT_COUNT)
		var fx: float = -strip * 0.5 + strip * t
		stage._make_box(Vector3(0.16, 0.10, 0.16), Vector3(fx, 0.06, half.y - 0.10), bulb, false)


func _build_seat_rows(stage: Arena3DStage, theme: Dictionary) -> void:
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var seat_mat := _mat(Color(0.07, 0.05, 0.06, 1.0), 0.72, 0.08)
	var root := Node3D.new()
	root.name = "TheaterSeatRows"
	stage._room_root.add_child(root)
	var per_row: int = maxi(int(half.x / 0.5), 8)
	for row in range(SEAT_ROWS):
		var rz: float = half.y + 1.6 + float(row) * SEAT_SPACING
		var ry: float = -0.35 - float(row) * 0.18
		for i in range(per_row):
			var sx: float = -half.x + (float(i) + 0.5) * (half.x * 2.0 / float(per_row))
			stage._make_box(Vector3(0.34, 0.36, 0.30), Vector3(sx, ry, rz), seat_mat, false, root)


func _build_backdrop(stage: Arena3DStage, theme: Dictionary) -> void:
	# 专属布景模型优先（ART-CH2-007）；未落盘时给一块暗场背幕，而不是第 1 章的城市天际线。
	if stage._build_theater_dressing("carcosa_theater"):
		return
	var half: Vector2 = stage.current_half_size * Arena3DStage.WORLD_SCALE
	var void_mat := StandardMaterial3D.new()
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	void_mat.albedo_color = theme.get("ambient_color", Color(0.20, 0.14, 0.10, 1.0))
	var backdrop := MeshInstance3D.new()
	backdrop.name = "TheaterDarkBackdrop"
	var plane := PlaneMesh.new()
	plane.size = Vector2(half.x * 6.0, half.y * 4.0)
	backdrop.mesh = plane
	backdrop.position = Vector3(0.0, 0.0, -half.y * 2.2)
	backdrop.rotation_degrees.x = -90.0
	backdrop.material_override = void_mat
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage._room_root.add_child(backdrop)


func _mat(col: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	return m


func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m
