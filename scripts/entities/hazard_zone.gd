class_name HazardZone
extends Node3D

## Telegraphed 3D Cyber-Eldritch Ground Hazard Zone (shader-driven tactical reticle + charge wave).

signal detonated(zone: HazardZone)

const S: float = Arena3DStage.WORLD_SCALE

var pos2d: Vector2 = Vector2.ZERO
var radius: float = 70.0
var damage: float = 18.0
var delay: float = 1.05
var elapsed: float = 0.0
var color: Color = GameData.COLOR_ABYSS_CRIMSON
var accent: Color = GameData.COLOR_ABYSS_GREEN
var unblockable: bool = true
var hurts_enemies: bool = false
var _triggered: bool = false
var _fade_after: float = 0.25

var _zone_mesh: MeshInstance3D = null
var _zone_mat: ShaderMaterial = null

static var _shared_shader: Shader = null
static var _shared_quad: QuadMesh = null


func _ensure_shared() -> void:
	if _shared_shader == null and ResourceLoader.exists("res://shaders/hazard_zone_3d.gdshader"):
		_shared_shader = load("res://shaders/hazard_zone_3d.gdshader") as Shader
	if _shared_quad == null:
		_shared_quad = QuadMesh.new()
		_shared_quad.size = Vector2(1.0, 1.0)


func setup(pos: Vector2, p_radius: float, p_damage: float, p_delay: float, p_color: Color = GameData.COLOR_ABYSS_CRIMSON) -> void:
	_ensure_shared()
	pos2d = pos
	radius = p_radius
	damage = p_damage
	delay = maxf(p_delay, 0.2)
	elapsed = 0.0
	color = p_color
	_triggered = false
	position = Arena3DStage.to_world(pos2d, 0.032)

	var d3: float = radius * S * 2.08
	_zone_mesh = MeshInstance3D.new()
	_zone_mesh.mesh = _shared_quad
	_zone_mesh.rotation_degrees.x = -90.0
	_zone_mesh.scale = Vector3(d3, d3, 1.0)
	_zone_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if _shared_shader != null:
		_zone_mat = ShaderMaterial.new()
		_zone_mat.shader = _shared_shader
		_zone_mat.set_shader_parameter("zone_color", color)
		var acc_c: Color = Color(1.0, 0.22, 0.42, 1.0) if color == GameData.COLOR_ABYSS_PURPLE else Color(1.0, 0.84, 0.24, 1.0)
		_zone_mat.set_shader_parameter("accent_color", acc_c)
		_zone_mat.set_shader_parameter("progress", 0.0)
		_zone_mat.set_shader_parameter("fade_out", 0.0)
		_zone_mat.set_shader_parameter("time_sec", 0.0)
		_zone_mesh.material_override = _zone_mat
	add_child(_zone_mesh)


func detonate() -> void:
	if _triggered:
		return
	_triggered = true
	detonated.emit(self)


func step_zone(delta: float) -> bool:
	elapsed += delta
	if not _triggered and elapsed >= delay:
		detonate()
	if _triggered and elapsed >= delay + _fade_after:
		return false

	if _zone_mat != null:
		_zone_mat.set_shader_parameter("time_sec", elapsed)
		if not _triggered:
			var p: float = clampf(elapsed / delay, 0.0, 1.0)
			_zone_mat.set_shader_parameter("progress", p)
			_zone_mat.set_shader_parameter("fade_out", 0.0)
		else:
			var t: float = clampf((elapsed - delay) / _fade_after, 0.0, 1.0)
			_zone_mat.set_shader_parameter("progress", 1.0)
			_zone_mat.set_shader_parameter("fade_out", t)
			var expand: float = radius * S * 2.08 * (1.0 + t * 0.22)
			_zone_mesh.scale = Vector3(expand, expand, 1.0)
	return true


func is_about_to_detonate() -> bool:
	return not _triggered and (delay - elapsed) <= 0.24
