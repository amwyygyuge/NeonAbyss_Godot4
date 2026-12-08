class_name PlaceholderRig
extends Node3D

## 缺美术资产时的可读剪影。
##
## 目的不是“好看”，而是让没有精灵表的敌人也能被读懂：
## 形体区分（人形 / 飞行 / 壮硕）、受击与失衡、以及最关键的
## 金色可弹反 / 猩红不可格挡预警。美术 agent 把 `sheet_path` 落盘后，
## `EnemyActor` 走贴图分支，本节点不再创建。

const ARCH_HUMANOID := "humanoid"
const ARCH_FLYER := "flyer"
const ARCH_BRUTE := "brute"
const TELEGRAPH_GOLD := Color(1.0, 0.82, 0.24, 1.0)
const TELEGRAPH_CRIMSON := Color(1.0, 0.12, 0.26, 1.0)

var height_m: float = 1.5
var body_color: Color = Color(0.8, 0.8, 0.8, 1.0)
var accent_color: Color = Color(1.0, 0.6, 0.2, 1.0)
var archetype: String = ARCH_BRUTE

var _body_mat: StandardMaterial3D = null
var _trim_mats: Array[StandardMaterial3D] = []
var _wings: Array[Node3D] = []
var _telegraph_color: Color = TELEGRAPH_GOLD
var _telegraph_amount: float = 0.0


static func create(arch: String, p_height: float, p_radius: float, base: Color, accent: Color, is_boss: bool) -> PlaceholderRig:
	var rig := PlaceholderRig.new()
	rig.archetype = arch if arch != "" else ARCH_BRUTE
	rig.height_m = maxf(p_height, 0.6)
	rig.body_color = base
	rig.accent_color = accent
	rig._build(p_radius, is_boss)
	return rig


func telegraph_color() -> Color:
	return _telegraph_color


func telegraph_amount() -> float:
	return _telegraph_amount


func _build(p_radius: float, is_boss: bool) -> void:
	name = "PlaceholderRig"
	_body_mat = _make_mat(body_color, 0.85, 0.0)
	match archetype:
		ARCH_HUMANOID:
			_build_humanoid(is_boss)
		ARCH_FLYER:
			_build_flyer(p_radius)
		_:
			_build_brute(p_radius, is_boss)


func _build_humanoid(is_boss: bool) -> void:
	var scale_mult: float = 1.0 if not is_boss else 1.55
	var torso_h: float = height_m * 0.42
	_add_box(Vector3(0.46 * scale_mult, torso_h, 0.30 * scale_mult), Vector3(0.0, height_m * 0.46, 0.0), _body_mat)
	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.15 * scale_mult
	hs.height = 0.26 * scale_mult
	head.mesh = hs
	head.position = Vector3(0.0, height_m * 0.78, 0.0)
	head.material_override = _body_mat
	add_child(head)
	# 斗篷：锥体，二阶段时由 trim 材质染成黄印裂纹色
	var cloak := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.16 * scale_mult
	cone.bottom_radius = 0.42 * scale_mult
	cone.height = height_m * 0.62
	cone.radial_segments = 10
	cloak.mesh = cone
	cloak.position = Vector3(0.0, height_m * 0.34, -0.10 * scale_mult)
	cloak.material_override = _trim_mat(accent_color, 0.9)
	add_child(cloak)
	# 刀：细长薄板，给“人形剑圣”的轮廓
	var blade := _add_box(Vector3(0.05, height_m * 0.86, 0.03), Vector3(0.30 * scale_mult, height_m * 0.48, 0.06), _trim_mat(accent_color, 1.6))
	blade.rotation_degrees = Vector3(0.0, 0.0, -14.0)
	# 肩线与腰带：让轮廓在远景下也有识别度
	_add_box(Vector3(0.56 * scale_mult, 0.06, 0.34 * scale_mult), Vector3(0.0, height_m * 0.66, 0.0), _trim_mat(accent_color, 0.6))
	_add_box(Vector3(0.40 * scale_mult, 0.05, 0.26 * scale_mult), Vector3(0.0, height_m * 0.30, 0.02), _trim_mat(accent_color, 0.4))


func _build_flyer(p_radius: float) -> void:
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = maxf(p_radius * 0.006, 0.16)
	capsule.height = height_m * 0.55
	body.mesh = capsule
	body.position = Vector3(0.0, height_m * 0.5, 0.0)
	body.material_override = _body_mat
	add_child(body)
	var wing_mat := _trim_mat(accent_color, 1.1)
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 0.10, height_m * 0.58, 0.0)
		add_child(pivot)
		var wing := _add_box(Vector3(0.62, 0.03, 0.34), Vector3(side * 0.32, 0.0, 0.0), wing_mat, pivot)
		wing.rotation_degrees = Vector3(0.0, 0.0, side * 12.0)
		_wings.append(pivot)


func _build_brute(p_radius: float, is_boss: bool) -> void:
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = maxf(p_radius * 0.008, 0.2)
	capsule.height = height_m
	capsule.radial_segments = 14
	body.mesh = capsule
	body.position = Vector3(0.0, height_m * 0.5, 0.0)
	body.material_override = _body_mat
	add_child(body)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(p_radius * 0.006, 0.18)
	torus.outer_radius = torus.inner_radius + 0.06
	ring.mesh = torus
	ring.position = Vector3(0.0, height_m * 0.72, 0.0)
	ring.scale = Vector3(1.0, 0.3, 1.0)
	ring.material_override = _trim_mat(accent_color, 1.0 if is_boss else 0.7)
	add_child(ring)


func update_visuals(
	delta: float,
	time: float,
	hit_flash: float,
	hit_flash_max: float,
	is_staggered: bool,
	is_telegraphing: bool,
	telegraph_kind: String,
	telegraph_timer: float,
	telegraph_duration: float,
	is_lit: bool,
	is_phase_two: bool
) -> void:
	if is_telegraphing:
		_telegraph_color = TELEGRAPH_CRIMSON if telegraph_kind == "unblockable" else TELEGRAPH_GOLD
		var progress: float = 1.0 - clampf(telegraph_timer / maxf(telegraph_duration, 0.05), 0.0, 1.0)
		_telegraph_amount = clampf(0.35 + progress * 0.65 + 0.12 * sin(time * 26.0), 0.0, 1.0)
	else:
		_telegraph_amount = 0.0

	var tint := body_color
	if hit_flash > 0.0:
		var flash_ratio: float = hit_flash / maxf(hit_flash_max, 0.01)
		tint = Color(3.6, 3.6, 3.6, 1.0) if flash_ratio > 0.48 else Color(2.6, 0.4, 0.9, 1.0)
	elif is_staggered:
		var blink: float = 1.35 + 0.35 * sin(time * 18.0)
		tint = Color(blink * 1.15, blink * 0.85, blink * 0.35, 1.0)
	elif is_phase_two:
		tint = body_color.lerp(Color(0.85, 0.16, 0.48, 1.0), 0.55)
	elif is_lit:
		tint = body_color.lerp(Color(1.0, 0.86, 0.42, 1.0), 0.45)
	_body_mat.albedo_color = tint

	if _telegraph_amount > 0.0:
		_body_mat.emission_enabled = true
		_body_mat.emission = _telegraph_color
		_body_mat.emission_energy_multiplier = 1.1 + _telegraph_amount * 3.4
	else:
		_body_mat.emission_enabled = true
		_body_mat.emission = accent_color
		_body_mat.emission_energy_multiplier = 0.28 if not is_phase_two else 0.75

	for pivot in _wings:
		if is_instance_valid(pivot):
			pivot.rotation_degrees.z = sin(time * 9.5) * 22.0


func _add_box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.material_override = mat
	var host: Node3D = parent if parent != null else self
	host.add_child(mi)
	return mi


func _make_mat(col: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.25
	return m


func _trim_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.42
	m.metallic = 0.55
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	_trim_mats.append(m)
	return m
