class_name Projectile
extends Node3D

## Next-gen 2.5D Volumetric Cross-Plane Energy Projectile & Crescent Wave:
## - True ground-parallel orientation (-90 deg X) + orthogonal vertical cross-plane -> zero flat-card flipping at any 360 deg angle!
## - Archetype-specific enemy projectiles:
##     * "eyeball_bolt"    : sharp plasma spearhead + undulating energy wake
##     * "reaper_crescent" : sweeping curved crimson scythe slash wave
##     * "eldritch_orb"    : swirling Lovecraftian vortex orb + comet tail
##     * "reflected_dart"  : blazing golden parry counter lance
## - Additive wet-floor neon glow reflection underneath every projectile (replaces dark shadow!)

const S: float = Arena3DStage.WORLD_SCALE

var pos2d: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var damage: float = 15.0
var stagger_damage: float = 10.0
var radius: float = 6.0
var color: Color = GameData.COLOR_CYBER_CYAN
var is_player: bool = true
var pierce_left: int = 0
var lifetime: float = 2.4
var is_crit: bool = false
var homing_strength: float = 0.0
var parryable: bool = true
var is_reflected: bool = false
var launches_bomber: bool = false
var explosion_radius: float = 0.0
var arc_bounce: int = 0
var ignores_armor: bool = false
var speed_scale: float = 1.0
var hit_ids: Dictionary = {}
var style: String = "pulse"
## 伤害来源标签：由发射方传入，结算账本按它归因；旧调用为空时按 style 回退。
var damage_source: String = ""
## 发射时预扣的弹药份额；命中无敌目标（如 Boss 转幕）时返还，避免资源被吞。
var ammo_refund: float = 0.0

var _time: float = 0.0
var _mesh_inst: MeshInstance3D = null
var _cross_mesh: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _floor_glow: Sprite3D = null
var _floor_glow_mat: StandardMaterial3D = null

static var _shared_shader: Shader = null
static var _shared_quad: QuadMesh = null
static var _shared_glow_tex: Texture2D = null


func _ensure_shared() -> void:
	if _shared_shader == null and ResourceLoader.exists("res://shaders/ink_bullet.gdshader"):
		_shared_shader = load("res://shaders/ink_bullet.gdshader") as Shader
	if _shared_quad == null:
		_shared_quad = QuadMesh.new()
		_shared_quad.size = Vector2(1.0, 1.0)
	if _shared_glow_tex == null:
		if ResourceLoader.exists("res://assets/textures/vfx/ground_glow.png"):
			_shared_glow_tex = load("res://assets/textures/vfx/ground_glow.png") as Texture2D
		elif ResourceLoader.exists("res://assets/textures/vfx/contact_shadow.png"):
			_shared_glow_tex = load("res://assets/textures/vfx/contact_shadow.png") as Texture2D


func setup(
	start_pos: Vector2,
	dir: Vector2,
	speed: float,
	dmg: float,
	p_color: Color,
	p_is_player: bool,
	p_radius: float = 6.0,
	p_pierce: int = 0,
	p_lifetime: float = 2.4,
	p_crit: bool = false,
	p_homing: float = 0.0,
	p_stagger: float = 12.0,
	p_launches_bomber: bool = false,
	p_style: String = "",
	p_ammo_refund: float = 0.0,
	p_damage_source: String = ""
) -> void:
	_ensure_shared()
	pos2d = start_pos
	velocity = dir.normalized() * speed
	damage = dmg
	stagger_damage = p_stagger
	launches_bomber = p_launches_bomber
	color = p_color
	is_player = p_is_player
	radius = p_radius
	pierce_left = p_pierce
	lifetime = p_lifetime
	is_crit = p_crit
	homing_strength = p_homing
	parryable = not p_is_player
	ammo_refund = p_ammo_refund
	damage_source = p_damage_source
	is_reflected = false
	explosion_radius = 0.0
	arc_bounce = 0
	ignores_armor = false
	speed_scale = 1.0
	hit_ids.clear()
	_time = randf() * TAU

	if p_style != "":
		style = p_style
	elif not is_player:
		style = "eyeball_bolt"
	elif p_homing > 0.0 and p_color == GameData.COLOR_CYBER_MAGENTA:
		style = "drone"
	elif p_color == GameData.COLOR_ABYSS_PURPLE or p_color == GameData.COLOR_ABYSS_GREEN:
		style = "void"
	else:
		style = "pulse"

	_build_visual()
	_sync_transform()


func reflect_by_parry(new_dir: Vector2, new_dmg: float) -> void:
	is_player = true
	is_reflected = true
	parryable = false
	is_crit = false
	launches_bomber = false
	style = "reflected_dart"
	damage_source = CombatLedger.SOURCE_PARRY_REFLECT
	hit_ids.clear()
	var spd: float = maxf(velocity.length() * 2.15, 720.0)
	velocity = new_dir.normalized() * spd
	damage = new_dmg
	stagger_damage = 42.0
	pierce_left = 1
	homing_strength = 2.5
	lifetime = minf(maxf(lifetime, 1.5), 2.0)
	color = GameData.COLOR_GOLD

	var w_scale: float = radius * S * 12.5
	var h_scale: float = radius * S * 3.4
	if _mat != null:
		_mat.set_shader_parameter("glow_color", GameData.COLOR_GOLD)
		_mat.set_shader_parameter("core_color", Color(1.0, 1.0, 0.96, 1.0))
		_mat.set_shader_parameter("accent_color", Color(1.0, 0.45, 0.08, 1.0))
		_mat.set_shader_parameter("emission_strength", 3.4)
		_mat.set_shader_parameter("shape_mode", 1.0)
		_mat.set_shader_parameter("quad_aspect", w_scale / maxf(h_scale, 0.01))
	if _mesh_inst != null:
		_mesh_inst.scale = Vector3(w_scale, h_scale, 1.0)
		_mesh_inst.position = Vector3(-w_scale * 0.24, 0.50, 0.0)
	if _cross_mesh != null:
		_cross_mesh.visible = true
		_cross_mesh.scale = Vector3(w_scale, h_scale * 0.72, 1.0)
		_cross_mesh.position = Vector3(-w_scale * 0.24, 0.50, 0.0)
	if _floor_glow_mat != null:
		_floor_glow_mat.albedo_color = Color(GameData.COLOR_GOLD.r, GameData.COLOR_GOLD.g, GameData.COLOR_GOLD.b, 0.34)
	_sync_transform()


func _build_visual() -> void:
	var shape_mode: float = 0.0
	var em_str: float = 2.3
	var glow_col: Color = color
	var core_col: Color = Color(1.0, 0.98, 0.94, 1.0)
	var acc_col: Color = Color(0.85, 0.16, 0.95, 1.0)
	var w_scale: float = radius * S * 9.5
	var h_scale: float = radius * S * 3.4
	var x_offset: float = -w_scale * 0.22
	var use_cross: bool = true
	var glow_alpha: float = 0.26
	var glow_rad_mult: float = 5.4

	match style:
		"eyeball_bolt":
			shape_mode = 0.0
			em_str = 1.75
			glow_col = color
			core_col = Color(1.0, 0.99, 0.90, 1.0)
			acc_col = Color(0.14, 0.90, 0.48, 1.0) if color.g > 0.7 else Color(1.0, 0.14, 0.48, 1.0)
			w_scale = radius * S * 10.6
			h_scale = radius * S * 3.4
			x_offset = -w_scale * 0.24
			use_cross = true
			glow_alpha = 0.22
			glow_rad_mult = 5.2
		"crescent":
			shape_mode = 3.0
			em_str = 2.5
			glow_col = GameData.COLOR_GOLD
			core_col = Color(1.0, 0.99, 0.85)
			acc_col = GameData.COLOR_GOLD
			w_scale = radius * S * 6.4
			h_scale = radius * S * 8.4
			use_cross = false
			glow_rad_mult = 6.2
		"reaper_crescent":
			shape_mode = 3.0
			em_str = 1.78
			glow_col = Color(1.0, 0.14, 0.34, 1.0)
			core_col = Color(1.0, 0.90, 0.94, 1.0)
			acc_col = Color(0.62, 0.12, 0.96, 1.0)
			w_scale = radius * S * 6.4
			h_scale = radius * S * 8.4
			x_offset = -w_scale * 0.10
			use_cross = false
			glow_alpha = 0.22
			glow_rad_mult = 6.2
		"eldritch_orb":
			shape_mode = 2.0
			em_str = 1.72
			glow_col = color
			core_col = Color(1.0, 0.98, 0.94, 1.0)
			acc_col = GameData.COLOR_ABYSS_PURPLE if color != GameData.COLOR_ABYSS_PURPLE else GameData.COLOR_ABYSS_CRIMSON
			w_scale = radius * S * 8.6
			h_scale = radius * S * 4.4
			x_offset = -w_scale * 0.16
			use_cross = true
			glow_alpha = 0.24
			glow_rad_mult = 5.4
		"pulse", "reflected_dart":
			shape_mode = 1.0
			em_str = 2.25 if is_crit else 1.85
			glow_col = color
			core_col = Color(0.96, 1.0, 1.0, 1.0)
			acc_col = GameData.COLOR_CYBER_MAGENTA if color == GameData.COLOR_CYBER_CYAN else color.lerp(Color.WHITE, 0.3)
			w_scale = radius * S * (10.8 if is_crit else 9.0)
			h_scale = radius * S * 2.4
			x_offset = -w_scale * 0.25
			use_cross = true
			glow_alpha = 0.18
			glow_rad_mult = 4.4
		_:
			shape_mode = 2.0
			em_str = 1.85
			glow_col = color
			core_col = Color(1.0, 0.98, 1.0, 1.0)
			acc_col = GameData.COLOR_CYBER_CYAN
			w_scale = radius * S * 7.8
			h_scale = radius * S * 4.0
			x_offset = -w_scale * 0.14
			use_cross = true
			glow_alpha = 0.20
			glow_rad_mult = 4.6

	if _shared_shader != null:
		_mat = ShaderMaterial.new()
		_mat.shader = _shared_shader
		_mat.set_shader_parameter("glow_color", glow_col)
		_mat.set_shader_parameter("core_color", core_col)
		_mat.set_shader_parameter("accent_color", acc_col)
		_mat.set_shader_parameter("emission_strength", em_str)
		_mat.set_shader_parameter("shape_mode", shape_mode)
		_mat.set_shader_parameter("quad_aspect", w_scale / maxf(h_scale, 0.01))
		_mat.set_shader_parameter("phase_offset", _time)

	# 1. Primary ground-parallel flight plane (always reads cleanly at every 360 deg flight angle!)
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = _shared_quad
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mat != null:
		_mesh_inst.material_override = _mat
	_mesh_inst.scale = Vector3(w_scale, h_scale, 1.0)
	_mesh_inst.position = Vector3(x_offset, 0.48, 0.0)
	_mesh_inst.rotation_degrees.x = -90.0
	add_child(_mesh_inst)

	# 2. Orthogonal vertical volumetric cross-plane (adds genuine 3D thickness from angled diorama camera)
	_cross_mesh = MeshInstance3D.new()
	_cross_mesh.mesh = _shared_quad
	_cross_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mat != null:
		_cross_mesh.material_override = _mat
	_cross_mesh.scale = Vector3(w_scale, h_scale * 0.68, 1.0)
	_cross_mesh.position = Vector3(x_offset, 0.48, 0.0)
	_cross_mesh.visible = use_cross
	add_child(_cross_mesh)

	# 3. Additive wet-floor neon glow pool directly underneath flying projectile
	if _shared_glow_tex != null:
		_floor_glow = Sprite3D.new()
		_floor_glow.texture = _shared_glow_tex
		_floor_glow.rotation_degrees.x = -90.0
		_floor_glow.position = Vector3(0.0, 0.026, 0.0)
		_floor_glow.pixel_size = (radius * S * glow_rad_mult) / 256.0
		_floor_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_floor_glow_mat = StandardMaterial3D.new()
		_floor_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_floor_glow_mat.albedo_texture = _shared_glow_tex
		_floor_glow_mat.albedo_color = Color(glow_col.r, glow_col.g, glow_col.b, glow_alpha)
		_floor_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_floor_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_floor_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_floor_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_floor_glow.material_override = _floor_glow_mat
		add_child(_floor_glow)


func _sync_transform() -> void:
	position = Arena3DStage.to_world(pos2d, 0.0)
	if velocity.length_squared() > 0.01:
		var ang: float = velocity.angle()
		rotation.y = -ang


func step(delta: float, homing_target: Node3D = null, room_half_size: Vector2 = GameData.ARENA_HALF_SIZE) -> bool:
	_time += delta
	if homing_strength > 0.0 and homing_target != null and is_instance_valid(homing_target):
		var t_pos: Vector2 = homing_target.get("pos2d")
		var desired: Vector2 = (t_pos - pos2d).normalized()
		var speed: float = velocity.length()
		var new_dir: Vector2 = velocity.normalized().lerp(desired, clampf(homing_strength * delta, 0.0, 1.0)).normalized()
		velocity = new_dir * speed

	pos2d += velocity * speed_scale * delta
	lifetime -= delta
	_sync_transform()

	var limit: Vector2 = room_half_size + Vector2(90.0, 90.0)
	if lifetime <= 0.0 or absf(pos2d.x) > limit.x or absf(pos2d.y) > limit.y:
		return false
	return true
