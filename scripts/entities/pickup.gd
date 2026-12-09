class_name PickupItem
extends Node3D

## 3D Glowing Floating Pickups (XP data crystals, nano-medkits, SAN stabilizers) with ground shadow.

const S: float = Arena3DStage.WORLD_SCALE

var pos2d: Vector2 = Vector2.ZERO
var kind: String = "xp" # "xp", "hp", "san"
var value: float = 15.0
var magnetized: bool = false
var _time: float = 0.0
var _speed: float = 260.0
var _visual: MeshInstance3D = null


func setup(pos: Vector2, p_kind: String, p_value: float) -> void:
	pos2d = pos
	kind = p_kind
	value = p_value
	magnetized = false
	_time = randf() * TAU
	position = Arena3DStage.to_world(pos2d, 0.0)

	_visual = MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 0.2
	mat.metallic = 0.4
	mat.emission_enabled = true

	match kind:
		"xp":
			var c: Color = GameData.COLOR_CYBER_CYAN if value < 40.0 else GameData.COLOR_GOLD
			var pm := PrismMesh.new()
			var sz: float = 0.14 if value < 40.0 else 0.21
			pm.size = Vector3(sz, sz * 1.45, sz)
			_visual.mesh = pm
			mat.albedo_color = c
			mat.emission = c
			mat.emission_energy_multiplier = 2.6
		"hp":
			var bm := BoxMesh.new()
			bm.size = Vector3(0.24, 0.18, 0.24)
			_visual.mesh = bm
			var hc := Color(0.20, 1.0, 0.52)
			mat.albedo_color = hc
			mat.emission = hc
			mat.emission_energy_multiplier = 2.4
		"san":
			var sm := SphereMesh.new()
			sm.radius = 0.13
			sm.height = 0.26
			_visual.mesh = sm
			mat.albedo_color = GameData.COLOR_ABYSS_PURPLE
			mat.emission = GameData.COLOR_ABYSS_PURPLE
			mat.emission_energy_multiplier = 2.6

	_visual.material_override = mat
	_visual.position = Vector3(0.0, 0.26, 0.0)
	_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_visual)


func step(delta: float, player_pos: Vector2, magnet_radius: float) -> bool:
	_time += delta
	var to_player: Vector2 = player_pos - pos2d
	var dist: float = to_player.length()
	if dist <= magnet_radius:
		magnetized = true
	if magnetized and dist > 0.001:
		_speed = minf(_speed + 980.0 * delta, 840.0)
		pos2d += (to_player / dist) * _speed * delta

	position = Arena3DStage.to_world(pos2d, 0.0)
	if _visual != null:
		_visual.position.y = 0.26 + sin(_time * 5.2) * 0.08
		_visual.rotation.y = _time * 3.0
	return dist <= 26.0
