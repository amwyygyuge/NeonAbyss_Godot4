class_name HazardZone
extends Node3D

## Telegraphed 3D ground attack zone (bomber blast / eldritch eruption / boss barrage warning).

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

var _outer_ring: MeshInstance3D = null
var _fill_disc: MeshInstance3D = null
var _fill_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null


func setup(pos: Vector2, p_radius: float, p_damage: float, p_delay: float, p_color: Color = GameData.COLOR_ABYSS_CRIMSON) -> void:
	pos2d = pos
	radius = p_radius
	damage = p_damage
	delay = maxf(p_delay, 0.2)
	elapsed = 0.0
	color = p_color
	_triggered = false
	position = Arena3DStage.to_world(pos2d, 0.03)

	var r3: float = radius * S
	var t_mesh := TorusMesh.new()
	t_mesh.inner_radius = maxf(r3 - 0.06, 0.05)
	t_mesh.outer_radius = r3
	t_mesh.rings = 36
	t_mesh.ring_segments = 6
	_outer_ring = MeshInstance3D.new()
	_outer_ring.mesh = t_mesh
	_outer_ring.scale = Vector3(1.0, 0.12, 1.0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = color * 2.2
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_outer_ring.material_override = _ring_mat
	_outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_outer_ring)

	var c_mesh := CylinderMesh.new()
	c_mesh.top_radius = r3
	c_mesh.bottom_radius = r3
	c_mesh.height = 0.02
	c_mesh.radial_segments = 32
	_fill_disc = MeshInstance3D.new()
	_fill_disc.mesh = c_mesh
	_fill_disc.scale = Vector3(0.05, 1.0, 0.05)
	_fill_mat = StandardMaterial3D.new()
	_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fill_mat.albedo_color = Color(color.r, color.g, color.b, 0.28)
	_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fill_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_fill_disc.material_override = _fill_mat
	_fill_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fill_disc)


func step_zone(delta: float) -> bool:
	elapsed += delta
	if not _triggered and elapsed >= delay:
		_triggered = true
		detonated.emit(self)
	if _triggered and elapsed >= delay + _fade_after:
		return false

	if not _triggered:
		var p: float = clampf(elapsed / delay, 0.0, 1.0)
		_fill_disc.scale = Vector3(maxf(0.05, p), 1.0, maxf(0.05, p))
		_fill_mat.albedo_color = Color(color.r * 1.4, color.g * 1.4, color.b * 1.4, 0.14 + p * 0.34)
		var pulse: float = 1.0 + 0.06 * sin(elapsed * 24.0)
		_outer_ring.scale = Vector3(pulse, 0.12, pulse)
	else:
		var t: float = clampf((elapsed - delay) / _fade_after, 0.0, 1.0)
		var alpha: float = 1.0 - t
		_fill_disc.scale = Vector3(1.0 + t * 0.18, 1.0, 1.0 + t * 0.18)
		_fill_mat.albedo_color = Color(color.r * 2.5, color.g * 2.5, color.b * 2.5, 0.55 * alpha)
		_ring_mat.albedo_color = Color(accent.r * 2.5, accent.g * 2.5, accent.b * 2.5, alpha)
	return true


func is_about_to_detonate() -> bool:
	return not _triggered and (delay - elapsed) <= 0.24
