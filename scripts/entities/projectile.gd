class_name Projectile
extends Node3D

## High-readability 2.5D Ink-Outlined Glowing Capsule / Cyber Dart Projectile.
## Matches reference diorama style: crisp white core + vivid neon/orange glow + thick dark ink rim.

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
var grazed: bool = false
var parryable: bool = true
var is_reflected: bool = false
var launches_bomber: bool = false
var hit_ids: Dictionary = {}
var style: String = "pulse"

var _time: float = 0.0
var _mesh_inst: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _shadow_sp: Sprite3D = null

static var _shared_shader: Shader = null
static var _shared_quad: QuadMesh = null
static var _shared_shadow_tex: Texture2D = null


func _ensure_shared() -> void:
	if _shared_shader == null and ResourceLoader.exists("res://shaders/ink_bullet.gdshader"):
		_shared_shader = load("res://shaders/ink_bullet.gdshader") as Shader
	if _shared_quad == null:
		_shared_quad = QuadMesh.new()
		_shared_quad.size = Vector2(1.0, 1.0)
	if _shared_shadow_tex == null and ResourceLoader.exists("res://assets/textures/vfx/contact_shadow.png"):
		_shared_shadow_tex = load("res://assets/textures/vfx/contact_shadow.png") as Texture2D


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
	p_launches_bomber: bool = false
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
	grazed = false
	parryable = not p_is_player
	is_reflected = false
	hit_ids.clear()
	_time = randf() * TAU

	if not is_player:
		style = "enemy_capsule"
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
	grazed = true
	launches_bomber = false
	hit_ids.clear()
	var spd: float = maxf(velocity.length() * 2.1, 700.0)
	velocity = new_dir.normalized() * spd
	damage = new_dmg
	stagger_damage = 42.0
	pierce_left = 1
	homing_strength = 2.5
	lifetime = minf(maxf(lifetime, 1.5), 2.0)
	color = GameData.COLOR_GOLD
	if _mat != null:
		_mat.set_shader_parameter("glow_color", GameData.COLOR_GOLD)
		_mat.set_shader_parameter("core_color", Color(1.0, 1.0, 0.96, 1.0))
		_mat.set_shader_parameter("emission_strength", 4.0)
		_mat.set_shader_parameter("shape_mode", 1.0)
	if _mesh_inst != null:
		var w_scale: float = radius * S * 9.2
		var h_scale: float = radius * S * 3.0
		_mesh_inst.scale = Vector3(w_scale, h_scale, 1.0)
	_sync_transform()


func _build_visual() -> void:
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = _shared_quad
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if _shared_shader != null:
		_mat = ShaderMaterial.new()
		_mat.shader = _shared_shader
		var glow_col: Color = color
		var core_col: Color = Color(1.0, 0.98, 0.94, 1.0)
		var shape_mode: float = 0.0
		var aspect: float = 0.44
		var em_str: float = 2.5

		if not is_player:
			# Warm orange-red / neon crimson-green high-contrast outlined capsule (reference bullet clarity!)
			shape_mode = 0.0
			aspect = 0.46
			em_str = 2.35
			if color == GameData.COLOR_ABYSS_CRIMSON:
				glow_col = Color(1.0, 0.34, 0.12, 1.0)
			elif color == GameData.COLOR_ABYSS_GREEN:
				glow_col = Color(0.56, 1.0, 0.14, 1.0)
			else:
				glow_col = color
		elif style == "pulse":
			shape_mode = 1.0
			em_str = 3.1 if is_crit else 2.6
		else:
			shape_mode = 2.0
			em_str = 2.7

		_mat.set_shader_parameter("glow_color", glow_col)
		_mat.set_shader_parameter("core_color", core_col)
		_mat.set_shader_parameter("outline_color", Color(0.03, 0.025, 0.05, 1.0))
		_mat.set_shader_parameter("emission_strength", em_str)
		_mat.set_shader_parameter("capsule_aspect", aspect)
		_mat.set_shader_parameter("shape_mode", shape_mode)
		_mesh_inst.material_override = _mat

	# Slight tilt toward diorama camera + crisp silhouette sizing
	var w_scale: float = radius * S * (6.2 if not is_player else (7.6 if is_crit else 6.6))
	var h_scale: float = radius * S * (3.4 if not is_player else 2.2)
	_mesh_inst.scale = Vector3(w_scale, h_scale, 1.0)
	_mesh_inst.position = Vector3(0.0, 0.52, 0.0)
	_mesh_inst.rotation_degrees.x = -56.0
	add_child(_mesh_inst)

	# Subtle ground shadow directly underneath bullet for instant spatial height reading
	if _shared_shadow_tex != null:
		_shadow_sp = Sprite3D.new()
		_shadow_sp.texture = _shared_shadow_tex
		_shadow_sp.rotation_degrees.x = -90.0
		_shadow_sp.position = Vector3(0.0, 0.02, 0.0)
		_shadow_sp.pixel_size = radius * S * 0.042
		_shadow_sp.shaded = false
		_shadow_sp.transparent = true
		_shadow_sp.modulate = Color(1.0, 1.0, 1.0, 0.42)
		add_child(_shadow_sp)


func _sync_transform() -> void:
	position = Arena3DStage.to_world(pos2d, 0.0)
	if _mesh_inst != null and velocity.length_squared() > 0.01:
		var ang: float = velocity.angle()
		# Align capsule/dart long axis along velocity so curved barrages fan out cleanly like reference!
		rotation.y = -ang


func step(delta: float, homing_target: Node3D = null, room_half_size: Vector2 = GameData.ARENA_HALF_SIZE) -> bool:
	_time += delta
	if homing_strength > 0.0 and homing_target != null and is_instance_valid(homing_target):
		var t_pos: Vector2 = homing_target.get("pos2d")
		var desired: Vector2 = (t_pos - pos2d).normalized()
		var speed: float = velocity.length()
		var new_dir: Vector2 = velocity.normalized().lerp(desired, clampf(homing_strength * delta, 0.0, 1.0)).normalized()
		velocity = new_dir * speed

	pos2d += velocity * delta
	lifetime -= delta
	_sync_transform()

	var limit: Vector2 = room_half_size + Vector2(90.0, 90.0)
	if lifetime <= 0.0 or absf(pos2d.x) > limit.x or absf(pos2d.y) > limit.y:
		return false
	return true
