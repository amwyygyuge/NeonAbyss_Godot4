class_name Ch2HasturMechanics
extends StageMechanics

## Chapter 2 (HASTUR) battlefield mechanics — package 05, part 1:
## 「黄印舞台聚光灯」one golden moving stage light from wave 1, a second from wave 4.
##
## Double-edged by design: enemies standing in the light get faster and attack
## faster, while the player's parries inside it break posture ×1.8 and score
## style ×2.0 — so the fight is meant to be taken into the light, not kited away.
## Kills inside the light also feed the overdrive gauge.

const SPOT_RADIUS: float = 105.0
const SPOT_TRAVEL_SPEED: float = 55.0
const SPOT_CURVE_AMPLITUDE: float = 620.0
const SPOT_COUNT_SINGLE: int = 1
const SPOT_COUNT_DOUBLE: int = 2
const SPOT_DOUBLE_FROM_WAVE: int = 4

const ENEMY_SPEED_ADD: float = 0.20
const ENEMY_ATTACK_ADD: float = 0.25
const PLAYER_PARRY_STAGGER_MULT: float = 1.8
const PLAYER_STYLE_MULT: float = 2.0
const KILL_OVERDRIVE_BONUS: float = 12.0

const COLOR_STAGE_GOLD := Color(1.0, 0.72, 0.02, 1.0)
const SPOT_BEAM_HEIGHT: float = 3.4
const SPOT_BEAM_TILT: float = -11.0
const SPOT_HUM_INTERVAL: float = 1.9

var _time: float = 0.0
var _spots: Array[Dictionary] = []
var _announced: bool = false
var _hum_timer: float = 0.0


func plugin_id() -> String:
	return "ch2_hastur"


func supported_stages() -> PackedStringArray:
	return PackedStringArray(["stage_ch2_hastur"])


func reset() -> void:
	_time = 0.0
	_announced = false
	for spot in _spots:
		if is_instance_valid(spot.get("node")):
			spot["node"].queue_free()
	_spots.clear()


func on_wave_start(wave_num: int, _arena: CombatArena) -> void:
	var wanted: int = SPOT_COUNT_DOUBLE if wave_num >= SPOT_DOUBLE_FROM_WAVE else SPOT_COUNT_SINGLE
	_ensure_spots(wanted)


func step(delta: float, arena: CombatArena) -> void:
	_time += delta
	if _spots.is_empty():
		return
	for i in range(_spots.size()):
		var pos: Vector2 = _spot_position(i)
		_spots[i]["pos"] = pos
		_sync_spot_visual(_spots[i], pos)
	_hum_timer -= delta
	if _hum_timer <= 0.0 and not _spots.is_empty():
		_hum_timer = SPOT_HUM_INTERVAL
		AudioSfx.play("spotlight_hum", 0.03, -16.0)
	if not _announced:
		_announced = true
		if arena.vfx != null:
			arena.vfx.spawn_text(Vector2(0.0, -80.0), "金色聚光灯已亮起 // 灯光内弹反失衡 ×1.8 · 风格 ×2.0", COLOR_STAGE_GOLD, true)
	_apply_enemy_light_buff(arena)


func player_parry_stagger_mult(p_pos: Vector2) -> float:
	return PLAYER_PARRY_STAGGER_MULT if is_in_spotlight(p_pos) else 1.0


func player_style_mult(p_pos: Vector2) -> float:
	return PLAYER_STYLE_MULT if is_in_spotlight(p_pos) else 1.0


func is_in_spotlight(p_pos: Vector2) -> bool:
	for spot in _spots:
		if p_pos.distance_to(spot["pos"]) <= SPOT_RADIUS:
			return true
	return false


func spot_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for spot in _spots:
		out.append(spot["pos"])
	return out


func on_enemy_killed(e: EnemyActor, arena: CombatArena) -> void:
	if not is_instance_valid(e) or not is_in_spotlight(e.pos2d):
		return
	arena.player.add_overdrive(KILL_OVERDRIVE_BONUS)
	if arena.vfx != null:
		arena.vfx.spawn_text(e.pos2d + Vector2(0, -46), "+%d%% 超载 · 舞台击杀" % int(KILL_OVERDRIVE_BONUS), COLOR_STAGE_GOLD, true)


## Representatives of the light's price: enemies inside it move and swing faster.
func _apply_enemy_light_buff(arena: CombatArena) -> void:
	for e in arena._enemies:
		if not is_instance_valid(e):
			continue
		var lit: bool = is_in_spotlight(e.pos2d)
		e.zone_speed_mult = 1.0 + (ENEMY_SPEED_ADD if lit else 0.0)
		e.zone_attack_mult = 1.0 + (ENEMY_ATTACK_ADD if lit else 0.0)
		e.set_spotlight_lit(lit)


func _ensure_spots(count: int) -> void:
	while _spots.size() < count:
		_spots.append(_build_spot(_spots.size()))
	while _spots.size() > count:
		var extra: Dictionary = _spots.pop_back()
		if is_instance_valid(extra.get("node")):
			extra["node"].queue_free()


## Figure-eight track: the light sweeps the stage instead of camping one corner.
func _spot_position(index: int) -> Vector2:
	var phase: float = float(index) * PI
	var t: float = _time * (SPOT_TRAVEL_SPEED / SPOT_CURVE_AMPLITUDE) + phase
	return Vector2(sin(t) * SPOT_CURVE_AMPLITUDE, sin(t * 2.0) * SPOT_CURVE_AMPLITUDE * 0.72)


func _build_spot(index: int) -> Dictionary:
	var root := Node3D.new()
	add_child(root)

	# 体积光锥：自定义 shader 做轴向衰减 + 侧缘体积感；无美术贴图依赖。
	var beam := MeshInstance3D.new()
	beam.name = "SpotlightCone"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = SPOT_RADIUS * Arena3DStage.WORLD_SCALE
	cyl.height = SPOT_BEAM_HEIGHT
	cyl.radial_segments = 30
	cyl.cap_top = false
	cyl.cap_bottom = false
	beam.mesh = cyl
	beam.position = Vector3(0.0, SPOT_BEAM_HEIGHT * 0.5, 0.0)
	beam.rotation_degrees = Vector3(SPOT_BEAM_TILT, 0.0, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = load("res://shaders/spotlight_cone.gdshader") as Shader
	beam_mat.set_shader_parameter("cone_color", COLOR_STAGE_GOLD)
	beam.material_override = beam_mat
	root.add_child(beam)

	# 地面黄印：程序化圆环 + 旋转符纹，替代原来的实心环。
	var sigil := MeshInstance3D.new()
	sigil.name = "SpotlightSigil"
	var plane := PlaneMesh.new()
	plane.size = Vector2(SPOT_RADIUS * Arena3DStage.WORLD_SCALE * 2.4, SPOT_RADIUS * Arena3DStage.WORLD_SCALE * 2.4)
	sigil.mesh = plane
	sigil.position = Vector3(0.0, 0.03, 0.0)
	sigil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sigil_mat := ShaderMaterial.new()
	sigil_mat.shader = load("res://shaders/spotlight_ground.gdshader") as Shader
	sigil_mat.set_shader_parameter("ring_color", COLOR_STAGE_GOLD)
	sigil.material_override = sigil_mat
	root.add_child(sigil)
	return {"node": root, "pos": Vector2.ZERO, "index": index, "cone_mat": beam_mat, "sigil_mat": sigil_mat}


func _sync_spot_visual(spot: Dictionary, pos: Vector2) -> void:
	var root: Node3D = spot.get("node")
	if not is_instance_valid(root):
		return
	root.position = Arena3DStage.to_world(pos, 0.0)
	var cone_mat: ShaderMaterial = spot.get("cone_mat")
	if cone_mat != null:
		cone_mat.set_shader_parameter("time_sec", _time)
	var sigil_mat: ShaderMaterial = spot.get("sigil_mat")
	if sigil_mat != null:
		sigil_mat.set_shader_parameter("time_sec", _time)
