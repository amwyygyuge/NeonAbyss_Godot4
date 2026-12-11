class_name RoomInteractable
extends Node3D

## Unified 3D Holographic Interactable Base for Pure-Code Rooms:
## Supports:
## - "reward_terminal": Post-combat Cyber Chip / Eldritch Pact / Elite Vault / Supply Cache
## - "black_market_shop": Dedicated Black Market Cyberware Vendor Kiosk (prop_black_market.glb)
## - "exit_door": Activated North-Wall Room Exit Portal with reward hologram
## - "rest_medbay" / "rest_altar": Sanctuary interactables

const S: float = Arena3DStage.WORLD_SCALE

const GATE_MODEL_PATH: String = "res://assets/models/prop_exit_gate.glb"
const PEDESTAL_MODEL_PATH: String = "res://assets/models/prop_reward_pedestal.glb"
const BLACK_MARKET_MODEL_PATH: String = "res://assets/models/prop_black_market.glb"
const HOLO_SHADER_PATH: String = "res://shaders/holo_beacon_3d.gdshader"

const GATE_MODEL_Z: float = -0.35
const BEACON_Y_DOOR: float = 1.55
const BEACON_Y_PEDESTAL: float = 1.05
const BEACON_Y_SHOP: float = 1.66
const BEACON_BOB: float = 0.11
const BEACON_BOB_HZ: float = 3.4
const BEACON_SPIN_MOVING: float = 3.8
const BEACON_SPIN_IDLE: float = 1.6
const BEACON_HIGHLIGHT_SCALE: float = 1.18
const RING_SPIN_MOVING: float = 2.0
const RING_SPIN_IDLE: float = 0.75
const LIGHT_IDLE_ENERGY: float = 2.2
const LIGHT_NEAR_ENERGY: float = 3.8
const LIGHT_CONSUMED_ENERGY: float = 0.25

var kind: String = "reward_terminal"
var pos2d: Vector2 = Vector2.ZERO
var interact_radius: float = 95.0
var accent_color: Color = GameData.COLOR_CYBER_CYAN
var title: String = ""
var subtitle: String = ""
var payload: Dictionary = {}
var consumed: bool = false
var highlighted: bool = false

var _time: float = 0.0
var _beacon: MeshInstance3D = null
var _beacon_mat: Material = null
var _ring: MeshInstance3D = null
var _ring_mat: Material = null
var _portal_sheet: MeshInstance3D = null
var _portal_mat: Material = null
var _light: OmniLight3D = null


func setup(
	p_kind: String,
	p_pos2d: Vector2,
	p_color: Color,
	p_title: String,
	p_subtitle: String,
	p_payload: Dictionary = {},
	p_radius: float = 98.0
) -> void:
	kind = p_kind
	pos2d = p_pos2d
	accent_color = p_color
	title = p_title
	subtitle = p_subtitle
	payload = p_payload.duplicate(true)
	interact_radius = p_radius
	consumed = false
	highlighted = false
	_time = randf() * TAU

	position = Arena3DStage.to_world(pos2d, 0.0)
	_build_visual()


func _make_holo_mat(mode: int) -> Material:
	var sh := load(HOLO_SHADER_PATH) as Shader
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("mode", mode)
		sm.set_shader_parameter("accent_color", accent_color)
		sm.set_shader_parameter("highlight", 0.0)
		sm.set_shader_parameter("time_sec", _time)
		return sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(accent_color.r * 2.4, accent_color.g * 2.4, accent_color.b * 2.4, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_visual() -> void:
	_add_activation_ring()
	if kind == "exit_door":
		_build_exit_door()
	elif kind == "black_market_shop":
		_build_black_market_kiosk()
	else:
		_build_pedestal_terminal()
	_add_light()


func _add_activation_ring() -> void:
	var r3: float = maxf(interact_radius * S * 0.78, 0.56)
	_ring = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(r3 * 2.0, r3 * 2.0)
	_ring.mesh = pm
	_ring.position = Vector3(0.0, 0.04, 0.0)
	_ring_mat = _make_holo_mat(0)
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _build_black_market_kiosk() -> void:
	# Dedicated 3D cyberware black-market vendor kiosk (orig center Y = -0.872 -> lift by 0.68 at scale 0.78)
	var inst: Node3D = AssetLibrary.add_model(self, BLACK_MARKET_MODEL_PATH, Vector3(0.0, 0.68, 0.0), 0.78)
	if inst != null:
		inst.rotation_degrees.y = -24.0
		AssetLibrary.enable_mesh_shadows(inst)
	else:
		if AssetLibrary.add_model(self, PEDESTAL_MODEL_PATH, Vector3.ZERO) == null:
			_add_pedestal_fallback()
	_add_beacon(Vector3(0.0, BEACON_Y_SHOP, 0.0), 0.24)


func _build_exit_door() -> void:
	if AssetLibrary.add_model(self, GATE_MODEL_PATH, Vector3(0.0, 0.0, GATE_MODEL_Z)) != null:
		_add_beacon(Vector3(0.0, BEACON_Y_DOOR, 0.12), 0.28)
		return
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.08, 0.11, 0.16, 1.0)
	frame_mat.metallic = 0.75
	frame_mat.roughness = 0.35

	var jamb := MeshInstance3D.new()
	var jm := BoxMesh.new()
	jm.size = Vector3(0.18, 2.35, 0.24)
	jamb.mesh = jm
	jamb.position = Vector3(-1.05, 1.175, GATE_MODEL_Z)
	jamb.material_override = frame_mat
	add_child(jamb)

	var jamb_r := MeshInstance3D.new()
	jamb_r.mesh = jm
	jamb_r.position = Vector3(1.05, 1.175, GATE_MODEL_Z)
	jamb_r.material_override = frame_mat
	add_child(jamb_r)

	var header := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(2.36, 0.20, 0.28)
	header.mesh = hm
	header.position = Vector3(0.0, 2.36, GATE_MODEL_Z)
	header.material_override = _make_holo_mat(2)
	add_child(header)

	_portal_sheet = MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(1.92, 2.20, 0.06)
	_portal_sheet.mesh = pm
	_portal_sheet.position = Vector3(0.0, 1.10, GATE_MODEL_Z - 0.01)
	_portal_mat = _make_holo_mat(1)
	_portal_sheet.material_override = _portal_mat
	_portal_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_portal_sheet)
	_add_beacon(Vector3(0.0, BEACON_Y_DOOR, 0.12), 0.28)


func _build_pedestal_terminal() -> void:
	if AssetLibrary.add_model(self, PEDESTAL_MODEL_PATH, Vector3.ZERO) == null:
		_add_pedestal_fallback()
	_add_energy_beam()
	_add_beacon(Vector3(0.0, BEACON_Y_PEDESTAL, 0.0), 0.25 if kind == "reward_terminal" else 0.30)


func _add_pedestal_fallback() -> void:
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.36
	cyl.bottom_radius = 0.46
	cyl.height = 0.24
	cyl.radial_segments = 8
	base.mesh = cyl
	base.position = Vector3(0.0, 0.12, 0.0)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.10, 0.14, 0.20, 1.0)
	base_mat.metallic = 0.72
	base_mat.roughness = 0.36
	base.material_override = base_mat
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(base)


func _add_energy_beam() -> void:
	_portal_sheet = MeshInstance3D.new()
	var beam := CylinderMesh.new()
	beam.top_radius = 0.28
	beam.bottom_radius = 0.36
	beam.height = 2.35
	beam.radial_segments = 16
	beam.cap_top = false
	beam.cap_bottom = false
	_portal_sheet.mesh = beam
	_portal_sheet.position = Vector3(0.0, 1.28, 0.0)
	_portal_mat = _make_holo_mat(1)
	_portal_sheet.material_override = _portal_mat
	_portal_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_portal_sheet)


func _add_beacon(pos: Vector3, radius: float) -> void:
	# Faceted holographic octahedron crystal instead of a plain cube!
	_beacon = MeshInstance3D.new()
	var crystal := SphereMesh.new()
	crystal.radius = radius
	crystal.height = radius * 2.5
	crystal.radial_segments = 4
	crystal.rings = 1
	_beacon.mesh = crystal
	_beacon.position = pos
	_beacon_mat = _make_holo_mat(2)
	_beacon.material_override = _beacon_mat
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacon)


func _add_light() -> void:
	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 1.25, 0.2)
	_light.light_color = accent_color
	_light.light_energy = 2.4
	_light.omni_range = 6.2
	_light.omni_attenuation = 1.5
	_light.shadow_enabled = false
	add_child(_light)


func mark_consumed() -> void:
	consumed = true
	highlighted = false
	if _beacon != null:
		_beacon.visible = false
	if _portal_sheet != null:
		_portal_sheet.visible = false
	if _ring != null:
		_ring.visible = false
	if _light != null:
		_light.light_energy = LIGHT_CONSUMED_ENERGY


func step_visual(delta: float, is_near: bool) -> void:
	if consumed:
		return
	highlighted = is_near
	_time += delta
	var hl: float = 1.0 if is_near else 0.0
	var spin_spd: float = BEACON_SPIN_MOVING if is_near else BEACON_SPIN_IDLE
	var base_y: float = BEACON_Y_DOOR if kind == "exit_door" else (BEACON_Y_SHOP if kind == "black_market_shop" else BEACON_Y_PEDESTAL)
	if _beacon != null:
		_beacon.position.y = base_y + sin(_time * BEACON_BOB_HZ) * BEACON_BOB
		_beacon.rotation = Vector3(sin(_time * 1.4) * 0.14, _time * spin_spd, cos(_time * 1.1) * 0.12)
		var sc: float = BEACON_HIGHLIGHT_SCALE if is_near else 1.0
		_beacon.scale = Vector3(sc, sc, sc)
	if _ring != null:
		_ring.rotation.y = -_time * (RING_SPIN_MOVING if is_near else RING_SPIN_IDLE)
		var r_sc: float = (1.08 + 0.05 * sin(_time * 8.0)) if is_near else (1.0 + 0.025 * sin(_time * 3.0))
		_ring.scale = Vector3(r_sc, 1.0, r_sc)
	for m in [_ring_mat, _portal_mat, _beacon_mat]:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("time_sec", _time)
			(m as ShaderMaterial).set_shader_parameter("highlight", hl)
	if _light != null:
		_light.light_energy = (LIGHT_NEAR_ENERGY if is_near else LIGHT_IDLE_ENERGY) + 0.35 * sin(_time * 5.0)
