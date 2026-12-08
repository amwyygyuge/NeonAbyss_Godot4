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

var _time: float = 0.0
var _spots: Array[Dictionary] = []
var _announced: bool = false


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

	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = SPOT_RADIUS * Arena3DStage.WORLD_SCALE
	cyl.height = 3.0
	cyl.radial_segments = 28
	cyl.cap_top = false
	cyl.cap_bottom = false
	beam.mesh = cyl
	beam.position = Vector3(0.0, 1.5, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(COLOR_STAGE_GOLD.r, COLOR_STAGE_GOLD.g, COLOR_STAGE_GOLD.b, 0.10)
	beam.material_override = beam_mat
	root.add_child(beam)

	var disc := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = SPOT_RADIUS * Arena3DStage.WORLD_SCALE * 0.96
	torus.outer_radius = SPOT_RADIUS * Arena3DStage.WORLD_SCALE
	disc.mesh = torus
	disc.scale = Vector3(1.0, 0.02, 1.0)
	disc.position = Vector3(0.0, 0.02, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.albedo_color = Color(1.0, 0.80, 0.24, 0.85)
	disc.material_override = ring_mat
	root.add_child(disc)
	return {"node": root, "pos": Vector2.ZERO, "index": index}


func _sync_spot_visual(spot: Dictionary, pos: Vector2) -> void:
	var root: Node3D = spot.get("node")
	if not is_instance_valid(root):
		return
	root.position = Arena3DStage.to_world(pos, 0.0)
