class_name CthulhuBoss
extends EnemyActor

## Chapter-one boss extension. Base spirals/fans/pools stay untouched; this subclass owns the two
## melee-interaction beats that give the fight its 读招 cadence:
##   - Gold tentacle sweep (parryable, close range) -> [L] parry for a huge posture break
##   - Phase-2 crimson core laser (unblockable, arena-wide) -> [K] dash through it or hide behind
##     one of the four anchor pillars; walls cut the beam's real reach.

enum LaserState { IDLE, CHARGING, SWEEPING }

const TENTACLE_RANGE := 260.0
const TENTACLE_TELEGRAPH := 0.55
const TENTACLE_COOLDOWN_INITIAL := 5.5

const LASER_PHASE2_DELAY := 3.0
const LASER_TELEGRAPH := 0.9
const LASER_SWEEP_TIME := 2.6
const LASER_SWEEP_ARC := 120.0 * PI / 180.0
const LASER_RANGE := 1500.0
const LASER_HALF_WIDTH := 23.0
const LASER_DAMAGE := 22.0
const LASER_BEAM_WIDTH := 24.0
const LASER_BEAM_REFRESH := 0.05
const LASER_OCCLUSION_MARGIN := 12.0

var tentacle_cooldown: float = TENTACLE_COOLDOWN_INITIAL
var _laser_state: int = LaserState.IDLE
var _laser_cd: float = 0.0
var _laser_timer: float = 0.0
var _laser_angle: float = 0.0
var _laser_center_angle: float = 0.0
var _laser_sweep_sign: float = 1.0
var _laser_reach: float = LASER_RANGE
var _laser_beam_timer: float = 0.0
var _laser_armed: bool = false

## 三幕剧本：能力开关与节奏参数全部来自 `Ch1BossActs`，本类只做查询。
var acts: BossActMachine = BossActMachine.new()


func is_laser_active() -> bool:
	return _laser_state != LaserState.IDLE


func is_laser_charging() -> bool:
	return _laser_state == LaserState.CHARGING


func is_laser_lethal() -> bool:
	return _laser_state == LaserState.SWEEPING


func laser_angle() -> float:
	return _laser_angle


func laser_cooldown() -> float:
	return _laser_cd


func reset_laser_state() -> void:
	_laser_state = LaserState.IDLE
	_laser_cd = float(_act_def("laser_cd"))
	_laser_timer = 0.0
	_laser_beam_timer = 0.0
	_laser_armed = false


func is_lethal_beam_threat(p_pos: Vector2) -> bool:
	return is_laser_lethal() and _is_inside_beam(p_pos, _laser_reach)


## Perfect parry never kills, but it must visibly disrupt the pattern it interrupted.
func on_player_parried() -> void:
	super.on_player_parried()
	tentacle_cooldown = _tentacle_cd()
	_shoot_timer = maxf(_shoot_timer, boss_pattern_cooldown())


## Posture break cancels the committed laser instead of letting it resume after the stun.
func force_stagger(duration: float = 3.5) -> void:
	super.force_stagger(duration)
	if is_laser_active():
		_end_laser()


## 首领出生：二阶段阈值与幕表对齐，避免视觉切相和招式解锁各用一套血量。
func setup(id: String, spawn_pos: Vector2, difficulty_scale: float = 1.0) -> void:
	super.setup(id, spawn_pos, difficulty_scale)
	boss_phase_two_ratio = Ch1BossActs.PHASE_TWO_RATIO
	acts.reset()
	tentacle_cooldown = TENTACLE_COOLDOWN_INITIAL
	reset_laser_state()


func _step_boss(delta: float, player_pos: Vector2, dir: Vector2, dist: float, arena: Node) -> void:
	_step_act(arena)
	if _laser_state == LaserState.CHARGING:
		_step_laser_charge(delta, arena)
		return
	if _laser_state == LaserState.SWEEPING:
		_step_laser_sweep(delta, player_pos, arena)
		return

	_arm_laser()
	_laser_cd = maxf(0.0, _laser_cd - cadence_delta(delta))
	tentacle_cooldown -= cadence_delta(delta)
	if _try_begin_laser(player_pos, arena):
		return
	if _try_begin_tentacle(dist, dir, arena):
		return
	super._step_boss(delta, player_pos, dir, dist, arena)


## 幕推进：血量跨过剧本阈值时解锁能力并广播一次，演出由 `CombatArena` 负责。
func _step_act(arena: Node) -> void:
	var ratio: float = hp / maxf(max_hp, 1.0)
	if not acts.step(ratio):
		return
	if acts.act_number() >= 2:
		force_boss_phase_two()
	if acts.is_enabled("laser_enabled"):
		_arm_laser()
	boss_act_changed.emit(acts.act_number(), acts.def())


func _act_def(key: String) -> Variant:
	return acts.def().get(key, 0.0)


func _tentacle_cd() -> float:
	return float(_act_def("tentacle_cd")) / _frenzy_bonus()


## 协议「狂怒」让首领出生即二阶段：只收紧第一幕节奏，激光仍由幕开关决定。
func _frenzy_bonus() -> float:
	return Ch1BossActs.FRENZY_RATE_BONUS if (_boss_phase == 2 and acts.index() == 0) else 1.0


func boss_move_mult() -> float:
	return float(_act_def("move_mult")) * _frenzy_bonus()


func boss_spiral_speed() -> float:
	return float(_act_def("spiral_speed")) * _frenzy_bonus()


func boss_pattern_cooldown() -> float:
	return float(_act_def("pattern_cooldown")) / _frenzy_bonus()


func _arm_laser() -> void:
	if _laser_armed or not acts.is_enabled("laser_enabled"):
		return
	_laser_armed = true
	_laser_cd = LASER_PHASE2_DELAY


func _try_begin_laser(player_pos: Vector2, arena: Node) -> bool:
	if not _laser_armed or not acts.is_enabled("laser_enabled") or _laser_cd > 0.0:
		return false
	var to_player: Vector2 = player_pos - pos2d
	if to_player.length_squared() <= 1.0:
		return false
	_laser_state = LaserState.CHARGING
	_laser_timer = LASER_TELEGRAPH
	_laser_center_angle = to_player.angle()
	_laser_angle = _laser_center_angle
	_laser_sweep_sign = 1.0 if (_attack_cycle % 2) == 0 else -1.0
	_laser_reach = _beam_reach(Vector2.from_angle(_laser_angle), arena)
	AudioSfx.play("warn_unblock", 0.04, 0.0)
	AudioSfx.play("boss_alarm", 0.06, -3.0)
	if arena.get("vfx") == null:
		return true
	var aim_end: Vector2 = pos2d + Vector2.from_angle(_laser_angle) * _laser_reach
	arena.get("vfx").spawn_beam(pos2d, aim_end, GameData.COLOR_ABYSS_CRIMSON, 9.0, LASER_TELEGRAPH)
	arena.get("vfx").spawn_glow(pos2d, GameData.COLOR_ABYSS_CRIMSON, 190.0, LASER_TELEGRAPH, 0.9)
	arena.get("vfx").spawn_text(pos2d + Vector2(0, -96), "深渊核心激光 // 红光不可格挡 · [K]穿光 / 躲柱后", GameData.COLOR_ABYSS_CRIMSON, true)
	return true


func _try_begin_tentacle(dist: float, dir: Vector2, arena: Node) -> bool:
	if tentacle_cooldown > 0.0 or dist > TENTACLE_RANGE:
		return false
	tentacle_cooldown = _tentacle_cd()
	_attack_cycle += 1
	_begin_telegraph(TENTACLE_TELEGRAPH, "boss_tentacle_sweep", dir, arena)
	AudioSfx.play("warn_parry", 0.05, 0.0)
	if arena.get("vfx") != null:
		arena.get("vfx").spawn_text(pos2d + Vector2(0, -68), "重触手横扫! [L]弹反", GameData.COLOR_GOLD, true)
	return true


func _step_laser_charge(delta: float, arena: Node) -> void:
	_laser_timer -= delta
	if _laser_timer > 0.0:
		return
	_laser_state = LaserState.SWEEPING
	_laser_timer = LASER_SWEEP_TIME
	_laser_beam_timer = 0.0
	_laser_angle = _laser_center_angle - _laser_sweep_sign * LASER_SWEEP_ARC * 0.5
	AudioSfx.play("laser", 0.05, -1.0)
	if arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(pos2d, 12.0, 210.0, GameData.COLOR_ABYSS_CRIMSON, 0.34, 4.5)


func _step_laser_sweep(delta: float, player_pos: Vector2, arena: Node) -> void:
	_laser_timer -= delta
	_laser_angle += LASER_SWEEP_ARC / LASER_SWEEP_TIME * _laser_sweep_sign * delta
	var beam_dir: Vector2 = Vector2.from_angle(_laser_angle)
	_laser_reach = _beam_reach(beam_dir, arena)
	_laser_beam_timer -= delta
	if _laser_beam_timer <= 0.0 and arena.get("vfx") != null:
		_laser_beam_timer = LASER_BEAM_REFRESH
		var beam_end: Vector2 = pos2d + beam_dir * _laser_reach
		arena.get("vfx").spawn_beam(pos2d, beam_end, GameData.COLOR_ABYSS_CRIMSON, LASER_BEAM_WIDTH, 0.12)
		arena.get("vfx").spawn_glow(beam_end, GameData.COLOR_ABYSS_CRIMSON, 90.0, 0.12, 0.9)
	_apply_laser_damage(player_pos, beam_dir, arena)
	if _laser_timer <= 0.0:
		_end_laser()


func _apply_laser_damage(player_pos: Vector2, beam_dir: Vector2, arena: Node) -> void:
	if not _is_inside_beam(player_pos, _laser_reach):
		return
	# Unblockable: no parry window, no guard arc. Only dash i-frames or cover save you.
	arena.call("resolve_enemy_melee_attack", self, LASER_DAMAGE, beam_dir, false)


func _is_inside_beam(point: Vector2, reach: float) -> bool:
	var to_point: Vector2 = point - pos2d
	var dist: float = to_point.length()
	if dist <= 1.0 or dist > reach - LASER_OCCLUSION_MARGIN:
		return false
	var beam_dir: Vector2 = Vector2.from_angle(_laser_angle)
	if to_point.dot(beam_dir) <= 0.0:
		return false
	var perp: float = absf(to_point.x * beam_dir.y - to_point.y * beam_dir.x)
	return perp <= LASER_HALF_WIDTH


func _beam_reach(beam_dir: Vector2, arena: Node) -> float:
	var stage_node = arena.get("stage")
	if stage_node == null:
		return LASER_RANGE
	var far_pt: Vector2 = pos2d + beam_dir * LASER_RANGE
	var ray: Dictionary = stage_node.raycast_walls(pos2d, far_pt, 4.0)
	if not bool(ray["hit"]):
		return LASER_RANGE
	return pos2d.distance_to(ray["point"] as Vector2)


func _end_laser() -> void:
	_laser_state = LaserState.IDLE
	_laser_timer = 0.0
	_laser_beam_timer = 0.0
	_laser_cd = float(_act_def("laser_cd"))
