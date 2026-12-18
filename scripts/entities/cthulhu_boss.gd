class_name CthulhuBoss
extends EnemyActor

## 第一章首领重做（动作博弈型 · 零 360° 贴脸圆形弹幕）：
## - 1. 深渊重触手连斩（金招，近身 <=270px）：地面 130° 金色扇形充能 + 末 0.14s 白闪拍点；
##      一幕单扫 / 二幕二连扫 / 三幕 金->金->红重砸三连；[L] 弹反打断连段并叠高额失衡。
## - 2. 虚空重砸（红招，近身 <=255px）：地面 110° 猩红扇形，背后 250° 完全安全；
##      [K] 穿身绕背即可趁 0.95s 硬直收招空档疯狂输出。
## - 3. 定向裂隙走廊（红招，全距离）：沿玩家朝向铺设 3~4 格直线深渊地火，横向一步即避。
## - 4. 虚空回响弹（金招，仅中远距离 >260px）：取代旧 360° 圆形弹幕！按节拍连射 3~4 发定向金球，
##      贴身近战绝不触发，远距离可走位或 [L] 连续打网球弹回 Boss 脸上削韧。
## - 5. 核心扫射激光（红招，二/三幕大招）：120° 猩红扫射，柱子可遮挡，[K] 可无敌帧穿光。

signal core_exposed()

const FINISH_HP_RATIO := 0.05
const FINISH_WINDOW := 2.5
const CORE_SEALED := -1.0
var _core_closes_at := CORE_SEALED

enum LaserState { IDLE, CHARGING, SWEEPING }

const MELEE_ENGAGE_RANGE := 260.0
## 走位：中远距离弧形逼近，近身保持 112~150px 绕圈压迫并定期换向。
const APPROACH_DIST := 235.0
const KEEP_MAX_DIST := 150.0
const KEEP_MIN_DIST := 112.0
const APPROACH_ORBIT_WEIGHT := 0.40
const STRAFE_FLIP_MIN := 1.5
const STRAFE_FLIP_MAX := 2.7
const BOUNDARY_STEER_MARGIN := 170.0
const PHASE_SHIFT_MOVE_MULT := 0.65
const IMMUNE_FX_INTERVAL := 0.22
const IMMUNE_TEXT_INTERVAL := 0.9
## 攻击驱动的位移：前摇缓步追踪 + 挥招瞬间垫步/跃砸/横滑/射击后撤。
const TELEGRAPH_TRACK_SPEED_MULT := 0.28
const SLAM_TELEGRAPH_TRACK_MULT := 0.22
const TENTACLE_STEP_DIST := 46.0
const SLAM_LEAP_MAX := 140.0
const SLAM_LEAP_KEEP_DIST := 90.0
const SLAM_LEAP_MIN := 40.0
const CORRIDOR_SLIDE_DIST := 74.0
const ECHO_KITE_SPEED_MULT := 0.75
const ECHO_KITE_STRAFE_WEIGHT := 0.55
## 第二幕专属「相位折跃」：闪现到玩家侧翼并立刻接短前摇横扫。
const BLINK_TELEGRAPH := 0.36
const BLINK_FLANK_DIST := 165.0
const BLINK_BEHIND_OFFSET := 24.0
const BLINK_FOLLOWUP_TELEGRAPH := 0.42
## 瞬移/跃砸/垫步残影：按路径长度补 4~8 段，让单帧重定位读起来像主角冲刺而不是凭空消失。
const AFTERIMAGE_SPACING := 30.0
const AFTERIMAGE_MIN := 4
const AFTERIMAGE_MAX := 8
## 第三幕专属「深渊冲锋」与交叉裂隙。
const CHARGE_TELEGRAPH := 0.46
const CHARGE_LUNGE_TIME := 0.30
const CHARGE_RECOVERY := 0.55
const ACT3_RIFT_FAN_ANGLE := 0.52
const ACT3_RIFT_CELLS := 3
const TENTACLE_RANGE := 225.0
const TENTACLE_ARC_RAD := 130.0 * PI / 180.0
const TENTACLE_TELEGRAPH := 0.62
const TENTACLE_CHAIN_TELEGRAPH := 0.48
const TENTACLE_COOLDOWN_INITIAL := 3.2

const SLAM_RANGE := 215.0
const SLAM_ARC_RAD := 110.0 * PI / 180.0
const SLAM_TELEGRAPH := 0.78
const SLAM_RECOVERY_DUR := 0.95
const SLAM_DAMAGE_MULT := 1.25

const CORRIDOR_TELEGRAPH := 0.48
const CORRIDOR_SLIDE_SPEED := CORRIDOR_SLIDE_DIST / CORRIDOR_TELEGRAPH
const CORRIDOR_STEP_DIST := 105.0
const CORRIDOR_ZONE_RADIUS := 74.0

const ECHO_SHOT_INTERVAL := 0.26
const ECHO_SHOT_SPEED := 340.0
const ECHO_SHOT_DAMAGE := 16.0

const LASER_PHASE2_DELAY := 3.0
const LASER_TELEGRAPH := 0.90
const LASER_SWEEP_TIME := 2.60
const LASER_SWEEP_ARC := 120.0 * PI / 180.0
const LASER_RANGE := 1500.0
const LASER_HALF_WIDTH := 23.0
const LASER_DAMAGE := 22.0
const LASER_BEAM_WIDTH := 24.0
const LASER_BEAM_REFRESH := 0.05
const LASER_OCCLUSION_MARGIN := 12.0
## 第三幕「失控」的常驻表现：核心外泄的火花与最后阶段的过载提示（只改表现，不改节奏/伤害）。
const ACT3_LEAK_INTERVAL := 0.85
const CRITICAL_HP_RATIO := 0.15
const ACT_LIGHT_ENERGY: Array[float] = [3.2, 4.8, 6.4]
const ACT_RING_URGENCY: Array[float] = [0.35, 0.70, 1.0]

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
var _act3_leak_timer: float = ACT3_LEAK_INTERVAL
var _critical_cued: bool = false
var _laser_hint_shown: bool = false

# 动作博弈状态机（单一招式循环：起手 -> 执行 -> 收招喘息）
var _action_cd: float = 1.2
var _blink_cd: float = 0.0
var phase_invuln_timer: float = 0.0
var _immune_fx_cd: float = 0.0
var _immune_text_cd: float = 0.0
var _strafe_timer: float = STRAFE_FLIP_MIN
var _recovery_timer: float = 0.0
var _last_move_id: String = ""
var _combo_queue: Array[String] = []
var _combo_swing_sign: float = 1.0
var _echo_shots_left: int = 0
var _echo_shot_timer: float = 0.0

# 专属地面扇形/楔形预警（清晰标示金招横扫 vs 红招重砸范围与填充进度）
var _cone_root: Node3D = null
var _cone_bg: MeshInstance3D = null
var _cone_bg_mat: StandardMaterial3D = null
var _cone_fill: MeshInstance3D = null
var _cone_fill_mat: StandardMaterial3D = null
var _cone_last_arc: float = -1.0
var _cone_last_radius: float = -1.0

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


## 转阶段演出期间：不吃伤害、不叠失衡、不可处决、不消耗玩家资源。
func is_damage_immune() -> bool:
	return phase_invuln_timer > 0.0


func can_lethal_execute() -> bool:
	return _time < _core_closes_at and hp > 0.0 and not is_damage_immune()


func _lose_hp(amount: float) -> void:
	var should_expose := _core_closes_at == CORE_SEALED and acts.act_number() == Ch1BossActs.ACT_COUNT and hp - amount <= max_hp * FINISH_HP_RATIO
	# 眩晕与失衡只对存活目标生效，溢出伤害必须在停招前截断。
	var is_protected := should_expose or _time < _core_closes_at
	super._lose_hp(minf(amount, hp - 1.0) if is_protected else amount)
	if should_expose:
		_expose_core()


func _expose_core() -> void:
	_core_closes_at = _time + FINISH_WINDOW
	_critical_cued = true
	execution_lock_timer = 0.0
	force_stagger(FINISH_WINDOW)
	apply_stun(FINISH_WINDOW)
	core_exposed.emit()


func on_immune_hit(arena: Node) -> void:
	if _immune_fx_cd > 0.0:
		return
	_immune_fx_cd = IMMUNE_FX_INTERVAL
	if arena == null or arena.get("vfx") == null:
		return
	arena.get("vfx").spawn_ring(pos2d, 4.0, radius * 2.4, GameData.COLOR_CYBER_CYAN, 0.16, 2.6)
	# 「无敌」字样每 0.9s 才冒一次：连点连发时只有护罩环在响应，不把字叠成一摞。
	if _immune_text_cd <= 0.0:
		_immune_text_cd = IMMUNE_TEXT_INTERVAL
		arena.get("vfx").spawn_text(pos2d + Vector2(0.0, -54.0), "无敌", GameData.COLOR_CYBER_CYAN, false)


## 完美弹反直接打断后续连斩并给玩家清晰喘息反击窗。
func on_player_parried() -> void:
	super.on_player_parried()
	_combo_queue.clear()
	_echo_shots_left = 0
	tentacle_cooldown = _tentacle_cd()
	_shoot_timer = maxf(_shoot_timer, maxf(2.0, boss_pattern_cooldown()))
	_recovery_timer = maxf(_recovery_timer, 1.05)
	_action_cd = maxf(_action_cd, 1.15)


## 失衡破防取消正在蓄力/扫射的激光与连斩队列。
func force_stagger(duration: float = 3.5) -> void:
	super.force_stagger(duration)
	_combo_queue.clear()
	_echo_shots_left = 0
	_recovery_timer = 0.0
	if is_laser_active():
		_end_laser()
	_hide_cone_telegraph()


## 首领出生：二阶段阈值与幕表对齐，避免视觉切相和招式解锁各用一套血量。
func setup(id: String, spawn_pos: Vector2, difficulty_scale: float = 1.0) -> void:
	super.setup(id, spawn_pos, difficulty_scale)
	boss_phase_two_ratio = Ch1BossActs.PHASE_TWO_RATIO
	acts.reset()
	tentacle_cooldown = TENTACLE_COOLDOWN_INITIAL
	_action_cd = 1.15
	_recovery_timer = 0.0
	_last_move_id = ""
	_blink_cd = 0.0
	_combo_queue.clear()
	_echo_shots_left = 0
	_echo_shot_timer = 0.0
	phase_invuln_timer = 0.0
	_immune_fx_cd = 0.0
	_strafe_timer = STRAFE_FLIP_MIN
	_immune_text_cd = 0.0
	_act3_leak_timer = ACT3_LEAK_INTERVAL
	_critical_cued = false
	_core_closes_at = CORE_SEALED
	_laser_hint_shown = false
	reset_laser_state()
	_build_cone_telegraph()
	_apply_act_aura()


func _build_cone_telegraph() -> void:
	if _cone_root != null and is_instance_valid(_cone_root):
		return
	_cone_root = Node3D.new()
	_cone_root.position = Vector3(0.0, 0.05, 0.0)
	_cone_root.visible = false
	add_child(_cone_root)

	_cone_bg_mat = StandardMaterial3D.new()
	_cone_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cone_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cone_bg_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_cone_bg_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_cone_bg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_cone_bg = MeshInstance3D.new()
	_cone_bg.material_override = _cone_bg_mat
	_cone_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone_root.add_child(_cone_bg)

	_cone_fill_mat = StandardMaterial3D.new()
	_cone_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cone_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cone_fill_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_cone_fill_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_cone_fill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_cone_fill = MeshInstance3D.new()
	_cone_fill.position = Vector3(0.0, 0.008, 0.0)
	_cone_fill.material_override = _cone_fill_mat
	_cone_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone_root.add_child(_cone_fill)

	_ensure_cone_mesh(TENTACLE_RANGE * S, TENTACLE_ARC_RAD)


func _ensure_cone_mesh(radius_m: float, arc_rad: float) -> void:
	if is_equal_approx(radius_m, _cone_last_radius) and is_equal_approx(arc_rad, _cone_last_arc):
		return
	_cone_last_radius = radius_m
	_cone_last_arc = arc_rad
	var mesh := _create_sector_mesh(radius_m, arc_rad)
	if _cone_bg != null:
		_cone_bg.mesh = mesh
	if _cone_fill != null:
		_cone_fill.mesh = mesh


func _hide_cone_telegraph() -> void:
	if _cone_root != null:
		_cone_root.visible = false


func _step_boss(delta: float, player_pos: Vector2, dir: Vector2, dist: float, arena: Node) -> void:
	if _immune_fx_cd > 0.0:
		_immune_fx_cd = maxf(0.0, _immune_fx_cd - delta)
	if _immune_text_cd > 0.0:
		_immune_text_cd = maxf(0.0, _immune_text_cd - delta)
	_step_act(arena)
	_cue_critical(arena)
	if phase_invuln_timer > 0.0:
		phase_invuln_timer = maxf(0.0, phase_invuln_timer - delta)
		if is_laser_active():
			_end_laser()
		_step_boss_movement(dir, dist, delta, arena, PHASE_SHIFT_MOVE_MULT)
		return
	_step_act3_leak(delta, arena)
	if _laser_state == LaserState.CHARGING:
		_step_laser_charge(delta, arena)
		return
	if _laser_state == LaserState.SWEEPING:
		_step_laser_sweep(delta, player_pos, arena)
		return

	_arm_laser()
	_laser_cd = maxf(0.0, _laser_cd - cadence_delta(delta))
	tentacle_cooldown = maxf(0.0, tentacle_cooldown - cadence_delta(delta))
	_blink_cd = maxf(0.0, _blink_cd - cadence_delta(delta))
	_action_cd = maxf(0.0, _action_cd - cadence_delta(delta))

	# 收招硬直窗（如虚空重砸后 / 被弹反后）：原地喘息，给近战清晰的输出窗口
	if _recovery_timer > 0.0:
		_recovery_timer = maxf(0.0, _recovery_timer - delta)
		return

	# 中远距离定向回响弹连射状态（逐发点射，不发射 360° 圆形弹幕）：边退边射
	if _echo_shots_left > 0:
		_step_boss_kite(dir, delta, arena, ECHO_KITE_SPEED_MULT)
		_echo_shot_timer -= delta
		if _echo_shot_timer <= 0.0:
			_fire_single_echo_orb(dir, arena)
			_echo_shots_left -= 1
			if _echo_shots_left > 0:
				_echo_shot_timer = ECHO_SHOT_INTERVAL
			else:
				_action_cd = _act_recovery_cd()
		return

	# 连段队列：二幕二连横扫 / 三幕金->金->红重砸
	if not _combo_queue.is_empty():
		var next_step: String = _combo_queue.pop_front()
		_start_combo_step(next_step, dir, arena)
		return

	_step_boss_movement(dir, dist, delta, arena, 1.0)

	if _try_begin_laser(player_pos, arena):
		return
	if _action_cd > 0.0:
		return

	_choose_next_move(dist, dir, arena)


## 首领主动走位：远距离带弧度逼近，近身保持环伺并定期换向，靠墙时向场内绕回。
func _step_boss_movement(dir: Vector2, dist: float, delta: float, arena: Node, speed_mult: float) -> void:
	var speed: float = get_move_speed() * boss_move_mult() * speed_mult
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(STRAFE_FLIP_MIN, STRAFE_FLIP_MAX)
		_orbit_sign = -_orbit_sign
	var tangent: Vector2 = Vector2(-dir.y, dir.x) * _orbit_sign
	var move_dir: Vector2
	if dist > APPROACH_DIST:
		move_dir = (dir + tangent * APPROACH_ORBIT_WEIGHT).normalized()
	elif dist > KEEP_MAX_DIST:
		move_dir = (dir * 0.35 + tangent).normalized()
	elif dist < KEEP_MIN_DIST:
		move_dir = (tangent - dir * 0.55).normalized()
	else:
		move_dir = tangent
	pos2d += _steer_boss_inside_arena(move_dir, arena) * speed * delta


## 回响弹连射期间的后撤横移（边跑边打，避免站桩对射）。
func _step_boss_kite(dir: Vector2, delta: float, arena: Node, speed_mult: float) -> void:
	var tangent: Vector2 = Vector2(-dir.y, dir.x) * _orbit_sign
	var move_dir: Vector2 = (-dir + tangent * ECHO_KITE_STRAFE_WEIGHT).normalized()
	var speed: float = get_move_speed() * boss_move_mult() * speed_mult
	pos2d += _steer_boss_inside_arena(move_dir, arena) * speed * delta


## 前摇追踪：触手/重砸蓄力时缓慢压低身位逼近；裂隙的 74px 侧滑摊进前摇里连续完成。
func _step_telegraph_movement(delta: float, _player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	match telegraph_kind:
		"boss_tentacle_sweep":
			_track_telegraph_toward(dir, delta, arena, TELEGRAPH_TRACK_SPEED_MULT)
		"boss_void_slam":
			_track_telegraph_toward(dir, delta, arena, SLAM_TELEGRAPH_TRACK_MULT)
		"boss_corridor_rift":
			var lateral: Vector2 = lunge_dir.orthogonal() * _orbit_sign
			pos2d = _clamp_inside_arena(pos2d + lateral * CORRIDOR_SLIDE_SPEED * delta, arena)


func _track_telegraph_toward(dir: Vector2, delta: float, arena: Node, mult: float) -> void:
	var speed: float = get_move_speed() * boss_move_mult() * mult
	pos2d += _steer_boss_inside_arena(dir, arena) * speed * delta


## 招式执行瞬间的位移（垫步/跃砸/横滑），受场地边界与地形避让约束。
func _boss_step_forward(step_dir: Vector2, distance: float, arena: Node, tint: Color) -> void:
	if step_dir.length_squared() < 0.001 or distance <= 0.0:
		return
	var from_pos: Vector2 = pos2d
	pos2d = _clamp_inside_arena(pos2d + step_dir.normalized() * distance, arena)
	position = Arena3DStage.to_world(pos2d, 0.0)
	_spawn_afterimage_trail(from_pos, pos2d, arena, tint)


func _clamp_inside_arena(pt: Vector2, arena: Node) -> Vector2:
	var half: Vector2 = arena.get("stage").current_half_size if arena != null and arena.get("stage") != null else GameData.ARENA_HALF_SIZE
	var bound: Vector2 = half - Vector2(radius + 16.0, radius + 16.0)
	var out: Vector2 = Vector2(clampf(pt.x, -bound.x, bound.x), clampf(pt.y, -bound.y, bound.y))
	if arena != null and arena.get("stage") != null:
		out = arena.get("stage").resolve_obstacle_push(out, radius)
	return out


func _steer_boss_inside_arena(move_dir: Vector2, arena: Node) -> Vector2:
	var half: Vector2 = arena.get("stage").current_half_size if arena != null and arena.get("stage") != null else GameData.ARENA_HALF_SIZE
	var limit: Vector2 = half - Vector2(BOUNDARY_STEER_MARGIN, BOUNDARY_STEER_MARGIN)
	var x: float = move_dir.x
	var y: float = move_dir.y
	if absf(pos2d.x) > limit.x:
		x -= signf(pos2d.x)
	if absf(pos2d.y) > limit.y:
		y -= signf(pos2d.y)
	var out: Vector2 = Vector2(x, y)
	return out.normalized() if out.length_squared() > 0.01 else move_dir


func _choose_next_move(dist: float, dir: Vector2, arena: Node) -> void:
	_attack_cycle += 1
	match acts.act_number():
		2:
			_choose_act2_move(dist, dir, arena)
		3:
			_choose_act3_move(dist, dir, arena)
		_:
			_choose_act1_move(dist, dir, arena)


## 第一幕·破封：基础四招（推进横扫 / 跃砸 / 滑步裂隙 / 后撤回响弹），无激光与折跃。
func _choose_act1_move(dist: float, dir: Vector2, arena: Node) -> void:
	if dist <= MELEE_ENGAGE_RANGE:
		if tentacle_cooldown <= 0.0 and _last_move_id != "tentacle":
			_begin_tentacle_combo(dir, arena)
		elif _last_move_id != "slam":
			_begin_void_slam(dir, arena)
		elif tentacle_cooldown <= 0.0:
			_begin_tentacle_combo(dir, arena)
		else:
			_begin_corridor_rift(dir, arena)
	else:
		if _last_move_id != "echo_volleys":
			_begin_echo_volleys(dir, arena)
		else:
			_begin_corridor_rift(dir, arena)


## 第二幕·凝视：二连金扫 / 跃砸 / 侧翼折跃突袭 / 回响弹 + 激光；不再铺设直线裂隙。
func _choose_act2_move(dist: float, dir: Vector2, arena: Node) -> void:
	var can_blink: bool = _blink_cd <= 0.0 and _last_move_id != "phase_blink"
	if dist <= MELEE_ENGAGE_RANGE:
		if can_blink:
			_begin_phase_blink(dir, arena)
		elif tentacle_cooldown <= 0.0 and _last_move_id != "tentacle":
			_begin_tentacle_combo(dir, arena)
		else:
			_begin_void_slam(dir, arena)
	else:
		if _last_move_id != "echo_volleys":
			_begin_echo_volleys(dir, arena)
		elif can_blink:
			_begin_phase_blink(dir, arena)
		else:
			_begin_void_slam(dir, arena)


## 第三幕·失控：全进攻贴身库（金金红三连 / 跃砸 / 深渊冲锋 / 交叉裂隙），放弃远程回响弹。
func _choose_act3_move(dist: float, dir: Vector2, arena: Node) -> void:
	var far: bool = dist > MELEE_ENGAGE_RANGE
	if not far and _last_move_id != "tentacle" and tentacle_cooldown <= 0.0:
		_begin_tentacle_combo(dir, arena)
	elif _last_move_id != "abyss_charge":
		_begin_abyss_charge(dir, arena)
	elif not far and _last_move_id != "slam":
		_begin_void_slam(dir, arena)
	elif _last_move_id != "corridor":
		_begin_corridor_rift(dir, arena)
	else:
		_begin_tentacle_combo(dir, arena)


func _begin_tentacle_combo(dir: Vector2, arena: Node) -> void:
	_last_move_id = "tentacle"
	tentacle_cooldown = _tentacle_cd()
	_combo_swing_sign = 1.0 if (_attack_cycle % 2 == 0) else -1.0
	_combo_queue.clear()
	var act_num: int = acts.act_number()
	if act_num >= 3:
		_combo_queue.append("tentacle_backhand")
		_combo_queue.append("void_slam")
	elif act_num >= 2:
		_combo_queue.append("tentacle_backhand")
	_begin_telegraph(TENTACLE_TELEGRAPH, "boss_tentacle_sweep", dir, arena)


func _start_combo_step(step_id: String, dir: Vector2, arena: Node) -> void:
	if step_id == "tentacle_backhand":
		_combo_swing_sign = -_combo_swing_sign
		_begin_telegraph(TENTACLE_CHAIN_TELEGRAPH, "boss_tentacle_sweep", dir, arena)
	elif step_id == "blink_sweep":
		_begin_telegraph(BLINK_FOLLOWUP_TELEGRAPH, "boss_tentacle_sweep", dir, arena)
	elif step_id == "void_slam":
		_begin_void_slam(dir, arena)


func _begin_void_slam(dir: Vector2, arena: Node) -> void:
	_last_move_id = "slam"
	_begin_telegraph(SLAM_TELEGRAPH, "boss_void_slam", dir, arena)


func _begin_corridor_rift(dir: Vector2, arena: Node) -> void:
	_last_move_id = "corridor"
	_begin_telegraph(CORRIDOR_TELEGRAPH, "boss_corridor_rift", dir, arena)


func _begin_echo_volleys(dir: Vector2, arena: Node) -> void:
	_last_move_id = "echo_volleys"
	_begin_telegraph(0.46, "boss_echo_volleys", dir, arena)


func _begin_phase_blink(dir: Vector2, arena: Node) -> void:
	_last_move_id = "phase_blink"
	_begin_telegraph(BLINK_TELEGRAPH, "boss_phase_blink", dir, arena)


func _begin_abyss_charge(dir: Vector2, arena: Node) -> void:
	_last_move_id = "abyss_charge"
	_begin_telegraph(CHARGE_TELEGRAPH, "boss_abyss_charge", dir, arena)
	if arena != null and arena.get("vfx") != null:
		arena.get("vfx").spawn_beam(pos2d, pos2d + dir.normalized() * 260.0, GameData.COLOR_ABYSS_CRIMSON, 6.0, CHARGE_TELEGRAPH)


func _execute_telegraphed_attack(player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	var kind: String = telegraph_kind
	var atk_dir: Vector2 = lunge_dir if lunge_dir.length_squared() > 0.001 else dir
	_hide_cone_telegraph()
	match kind:
		"boss_tentacle_sweep":
			_boss_step_forward(atk_dir, TENTACLE_STEP_DIST, arena, GameData.COLOR_GOLD)
			AudioSfx.play("katana_slash", 0.04, 1.5)
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_slash_arc(pos2d, atk_dir.angle(), TENTACLE_RANGE, TENTACLE_ARC_RAD, _combo_swing_sign, GameData.COLOR_GOLD, GameData.COLOR_ABYSS_GREEN, 0.26)
			if _is_point_in_sector(player_pos, atk_dir, TENTACLE_RANGE, TENTACLE_ARC_RAD):
				arena.call("resolve_enemy_melee_attack", self, attack_damage, atk_dir, true)
			if _combo_queue.is_empty():
				_action_cd = _act_recovery_cd()
		"boss_void_slam":
			var leap: float = clampf(pos2d.distance_to(player_pos) - SLAM_LEAP_KEEP_DIST, SLAM_LEAP_MIN, SLAM_LEAP_MAX)
			_boss_step_forward(atk_dir, leap, arena, GameData.COLOR_ABYSS_CRIMSON)
			AudioSfx.play("heavy_kill", 0.05, 1.0)
			if arena.has_method("add_shake"):
				arena.call("add_shake", 11.0)
			if arena.get("vfx") != null:
				var slam_center: Vector2 = pos2d + atk_dir * (SLAM_RANGE * 0.55)
				arena.get("vfx").spawn_slash_arc(pos2d, atk_dir.angle(), SLAM_RANGE, SLAM_ARC_RAD, 1.0, GameData.COLOR_ABYSS_CRIMSON, GameData.COLOR_ABYSS_PURPLE, 0.30)
				arena.get("vfx").spawn_explosion(slam_center, 96.0, GameData.COLOR_ABYSS_CRIMSON, false, 8)
				arena.get("vfx").spawn_ring(slam_center, 14.0, 125.0, GameData.COLOR_ABYSS_CRIMSON, 0.28, 4.2)
			if _is_point_in_sector(player_pos, atk_dir, SLAM_RANGE, SLAM_ARC_RAD):
				arena.call("resolve_enemy_melee_attack", self, attack_damage * SLAM_DAMAGE_MULT, atk_dir, false)
			# 红重砸后留出明确 0.95s 硬直输出窗，奖励玩家 [K] 穿身绕背反打
			_recovery_timer = SLAM_RECOVERY_DUR
			_action_cd = _act_recovery_cd()
		"boss_corridor_rift":
			_spawn_corridor_hazards(atk_dir, arena)
			_action_cd = _act_recovery_cd()
		"boss_echo_volleys":
			_echo_shots_left = 4 if acts.act_number() >= 2 else 3
			_echo_shot_timer = 0.0
		"boss_phase_blink":
			_execute_phase_blink(player_pos, arena)
		"boss_abyss_charge":
			_execute_abyss_charge(atk_dir, arena)
		_:
			super._execute_telegraphed_attack(player_pos, dir, arena)


func _spawn_corridor_hazards(atk_dir: Vector2, arena: Node) -> void:
	if acts.act_number() >= 3:
		for arm in [-1.0, 1.0]:
			var arm_dir: Vector2 = atk_dir.rotated(arm * ACT3_RIFT_FAN_ANGLE)
			for i in range(ACT3_RIFT_CELLS):
				_spawn_corridor_zone(arm_dir, 95.0 + float(i) * CORRIDOR_STEP_DIST, 0.68 + float(i) * 0.24, GameData.COLOR_ABYSS_CRIMSON, arena)
		return
	for i in range(3):
		_spawn_corridor_zone(atk_dir, 95.0 + float(i) * CORRIDOR_STEP_DIST, 0.68 + float(i) * 0.24, GameData.COLOR_ABYSS_PURPLE, arena)


func _spawn_corridor_zone(cast_dir: Vector2, dist_along: float, delay: float, col: Color, arena: Node) -> void:
	var pt: Vector2 = pos2d + cast_dir * dist_along
	if arena != null and arena.get("stage") != null:
		pt = arena.get("stage").resolve_obstacle_push(pt, 32.0)
	if arena != null:
		arena.call("spawn_hazard_zone", pt, CORRIDOR_ZONE_RADIUS, attack_damage * 0.92, delay, col)


## 第二幕「相位折跃」：闪现到玩家侧翼，落地立刻接一记短前摇横扫。
func _execute_phase_blink(player_pos: Vector2, arena: Node) -> void:
	_hide_cone_telegraph()
	var to_p: Vector2 = player_pos - pos2d
	var fwd: Vector2 = to_p.normalized() if to_p.length_squared() > 0.01 else Vector2.RIGHT
	var side: Vector2 = fwd.orthogonal() * _orbit_sign
	var dest: Vector2 = player_pos + side * BLINK_FLANK_DIST + fwd * BLINK_BEHIND_OFFSET
	var old_pos: Vector2 = pos2d
	pos2d = _clamp_inside_arena(dest, arena)
	position = Arena3DStage.to_world(pos2d, 0.0)
	_spawn_afterimage_trail(old_pos, pos2d, arena, GameData.COLOR_ABYSS_PURPLE)
	AudioSfx.play("dash", 0.05, 0.8)
	if arena != null and arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(old_pos, 10.0, 90.0, GameData.COLOR_ABYSS_PURPLE, 0.22, 3.5)
		arena.get("vfx").spawn_glitch_cubes(old_pos, GameData.COLOR_ABYSS_PURPLE, 8)
		arena.get("vfx").spawn_ring(pos2d, 8.0, 115.0, GameData.COLOR_CYBER_MAGENTA, 0.24, 4.0)
	_blink_cd = float(_act_def("blink_cd"))
	_combo_queue.clear()
	_combo_queue.append("blink_sweep")


## 沿旧位置→落点铺一条渐隐残影带，沿用主角闪避的 afterimage 表现。
func _spawn_afterimage_trail(from_pos: Vector2, to_pos: Vector2, arena: Node, tint: Color) -> void:
	if arena == null or _sprite == null or _sprite.texture == null:
		return
	var vfx: Node = arena.get("vfx")
	if vfx == null:
		return
	var dist: float = from_pos.distance_to(to_pos)
	var count: int = clampi(int(dist / AFTERIMAGE_SPACING), AFTERIMAGE_MIN, AFTERIMAGE_MAX)
	for i in range(1, count + 1):
		var t: float = float(i) / float(count + 1)
		vfx.call(
			"spawn_afterimage",
			from_pos.lerp(to_pos, t),
			0.0,
			tint,
			_sprite.texture,
			_sprite.flip_h,
			_sprite.frame,
			_sprite.hframes,
			_sprite.vframes,
			_sprite.pixel_size,
			_sprite_base_y
		)


## 第三幕「深渊冲锋」：沿锁定方向高速突进，撞到即红招伤害，撞完留短暂收招窗。
func _execute_abyss_charge(atk_dir: Vector2, arena: Node) -> void:
	_hide_cone_telegraph()
	lunge_timer = CHARGE_LUNGE_TIME
	lunge_hit_done = false
	lunge_parryable = false
	lunge_dir = atk_dir.normalized()
	_recovery_timer = CHARGE_RECOVERY
	_action_cd = maxf(_action_cd, _act_recovery_cd())
	AudioSfx.play("heavy_kill", 0.05, 0.4)
	if arena != null and arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(pos2d, 12.0, 120.0, GameData.COLOR_ABYSS_CRIMSON, 0.22, 4.2)
		arena.get("vfx").spawn_directional_sparks(pos2d - atk_dir * 20.0, atk_dir, GameData.COLOR_ABYSS_CRIMSON, 10, 0.35, 160.0, 380.0)


func _fire_single_echo_orb(dir: Vector2, arena: Node) -> void:
	AudioSfx.play("enemy_shoot", 0.06, 1.0)
	var muzzle: Vector2 = pos2d + dir * (radius + 14.0)
	if arena.get("vfx") != null:
		arena.get("vfx").spawn_muzzle_flash(muzzle, dir, GameData.COLOR_GOLD, 1.25)
		arena.get("vfx").spawn_ring(muzzle, 6.0, 34.0, GameData.COLOR_GOLD, 0.16, 2.5)
	arena.call("spawn_projectile", muzzle, dir, ECHO_SHOT_SPEED, ECHO_SHOT_DAMAGE, GameData.COLOR_GOLD, false, 9.2, 0, 4.5, false, 0.0, 16.0, false, "eldritch_orb")


func _is_point_in_sector(point: Vector2, fwd: Vector2, max_range: float, arc_rad: float) -> bool:
	var rel: Vector2 = point - pos2d
	var dist: float = rel.length()
	if dist > max_range + 18.0:
		return false
	if dist <= 1.0:
		return true
	var ang_diff: float = absf(wrapf(rel.angle() - fwd.angle(), -PI, PI))
	return ang_diff <= arc_rad * 0.5


func _clamp_and_sync_visuals(delta: float, dir: Vector2, arena: Node) -> void:
	super._clamp_and_sync_visuals(delta, dir, arena)
	_sync_cone_telegraph(dir)
	_sync_act_identity()
	if _sprite != null and phase_invuln_timer > 0.0:
		var pulse: float = 0.82 + 0.18 * sin(_time * 18.0)
		_sprite.modulate = Color(0.60 + 0.40 * pulse, 0.90 * pulse + 0.10, 1.35 * pulse, 1.0)
		return
	if _sprite != null and telegraph_kind == "boss_phase_blink":
		var bp: float = 0.70 + 0.30 * sin(_time * 24.0)
		_sprite.modulate = Color(0.45 * bp, 0.35 * bp, 1.55 * bp + 0.2, 1.0)
		if _sprite_mat != null:
			_sprite_mat.set_shader_parameter("telegraph_amount", 0.0)
		return
	# 收招硬直期微微低伏并偏暗，给出清晰“现在可以上去猛砍”的视觉信号
	if _sprite != null and _recovery_timer > 0.0 and telegraph_timer <= 0.0 and staggered_timer <= 0.0:
		_sprite.position.y -= 0.12
		_sprite.scale = Vector3(1.06, 0.92, 1.0)
	var idle_visual: bool = phase_invuln_timer <= 0.0 and telegraph_timer <= 0.0 and staggered_timer <= 0.0 and stun_timer <= 0.0 and _recovery_timer <= 0.0 and _hit_flash <= 0.0
	if _sprite != null and idle_visual and acts.act_number() >= Ch1BossActs.ACT_COUNT:
		var heat: float = 0.5 + 0.5 * sin(_time * 7.0)
		_sprite.modulate = Color(1.34 + 0.12 * heat, 0.70, 1.04 - 0.08 * heat, 1.0)


## 每幕的地环配色与紧迫度：紫 → 绿 → 猩红，最后一幕环最急，读作「失控」。
func _sync_act_identity() -> void:
	if _boss_ring_mat is ShaderMaterial:
		var bsm := _boss_ring_mat as ShaderMaterial
		bsm.set_shader_parameter("ring_color", Ch1BossActs.accent_for(acts.index()))
		bsm.set_shader_parameter("urgency", _act_ring_urgency())


func _sync_cone_telegraph(dir: Vector2) -> void:
	if _cone_root == null:
		return
	var show_cone: bool = telegraph_timer > 0.0 and (telegraph_kind == "boss_tentacle_sweep" or telegraph_kind == "boss_void_slam")
	_cone_root.visible = show_cone
	if not show_cone:
		return
	var is_gold: bool = (telegraph_kind == "boss_tentacle_sweep")
	var rad_px: float = TENTACLE_RANGE if is_gold else SLAM_RANGE
	var arc_r: float = TENTACLE_ARC_RAD if is_gold else SLAM_ARC_RAD
	_ensure_cone_mesh(rad_px * S, arc_r)
	var atk_dir: Vector2 = lunge_dir if lunge_dir.length_squared() > 0.001 else dir
	_cone_root.rotation.y = -atk_dir.angle()
	var prog: float = 1.0 - clampf(telegraph_timer / maxf(telegraph_duration, 0.05), 0.0, 1.0)
	var base_c: Color = GameData.COLOR_GOLD if is_gold else GameData.COLOR_ABYSS_CRIMSON
	var in_beat: bool = is_gold and telegraph_timer <= PARRY_FLASH_LEAD
	_cone_bg_mat.albedo_color = Color(base_c.r, base_c.g, base_c.b, 0.24 if is_gold else 0.30)
	var fill_c: Color = Color(1.0, 0.99, 0.90, 0.85) if in_beat else Color(base_c.r * 1.35, base_c.g * 1.35, base_c.b * 1.35, 0.55 + prog * 0.28)
	_cone_fill_mat.albedo_color = fill_c
	var fill_sc: float = maxf(0.08, prog)
	_cone_fill.scale = Vector3(fill_sc, 1.0, fill_sc)


## 受伤瞬间跨过血线时立刻切幕并开无敌，防止同帧爆发把下一幕/眼睛整个跳过。
func on_damage_applied(arena: Node) -> void:
	if hp <= 0.0:
		return
	_advance_act_if_needed(arena)


## 幕推进：血量跨过剧本阈值时解锁能力并广播一次，演出由 `CombatArena` 负责。
func _step_act(arena: Node) -> void:
	_advance_act_if_needed(arena)


## 第三幕的常驻「漏能」表现：核心不断往外渗出猩红火花，让最后一幕即使站着不动也在发烫。
func _step_act3_leak(delta: float, arena: Node) -> void:
	if acts.act_number() < Ch1BossActs.ACT_COUNT:
		return
	_act3_leak_timer -= delta
	if _act3_leak_timer > 0.0:
		return
	_act3_leak_timer = ACT3_LEAK_INTERVAL
	if arena == null or arena.get("vfx") == null:
		return
	arena.get("vfx").spawn_directional_sparks(pos2d, Vector2.UP, GameData.COLOR_ABYSS_CRIMSON, 4, 0.85, 40.0, 120.0)
	arena.get("vfx").spawn_ring(pos2d, 18.0, 62.0, GameData.COLOR_ABYSS_CRIMSON, 0.30, 2.4)


## 最后一成血的过载提示：只播一次，宣告「最终幕」进入收尾，不重复刷屏。
func _cue_critical(arena: Node) -> void:
	if _critical_cued or hp <= 0.0 or hp > max_hp * CRITICAL_HP_RATIO:
		return
	_critical_cued = true
	AudioSfx.play("boss_alarm", 0.03, 2.5)
	if arena == null:
		return
	if arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(pos2d, 24.0, 260.0, GameData.COLOR_ABYSS_CRIMSON, 0.42, 4.0)
	arena.emit_signal("banner_requested", "核心过载 · 剩余 5% 生命时可瞬闪终结", GameData.COLOR_ABYSS_CRIMSON)


func _advance_act_if_needed(arena: Node) -> void:
	var ratio: float = hp / maxf(max_hp, 1.0)
	if not acts.step(ratio):
		return
	_begin_phase_shift(arena)
	if acts.act_number() >= 2:
		force_boss_phase_two()
	if acts.is_enabled("laser_enabled"):
		_arm_laser()
	_apply_act_aura()
	boss_act_changed.emit(acts.act_number(), acts.def())


## 每幕的核心光/地环读感：紫（破封）→ 绿（凝视）→ 猩红（失控），最后一幕最亮最急。
func _apply_act_aura() -> void:
	var act_index: int = clampi(acts.index(), 0, ACT_LIGHT_ENERGY.size() - 1)
	if _boss_light != null:
		_boss_light.light_color = Ch1BossActs.accent_for(act_index)
		_boss_light.light_energy = ACT_LIGHT_ENERGY[act_index]
		_boss_light.omni_range = 5.8 if act_index < 2 else 7.2


func _act_ring_urgency() -> float:
	return ACT_RING_URGENCY[clampi(acts.index(), 0, ACT_RING_URGENCY.size() - 1)]


## 转阶段演出：打断当前招式/激光/连段，清空失衡与可处决状态并进入无敌窗口。
func _begin_phase_shift(arena: Node) -> void:
	phase_invuln_timer = Ch1BossActs.PHASE_SHIFT_INVULN_SEC
	_immune_fx_cd = 0.0
	telegraph_timer = 0.0
	telegraph_kind = ""
	lunge_timer = 0.0
	lunge_hit_done = true
	_combo_queue.clear()
	_echo_shots_left = 0
	_recovery_timer = 0.0
	_last_move_id = ""
	_blink_cd = 0.0
	if is_laser_active():
		_end_laser()
	_hide_cone_telegraph()
	reset_stagger()
	stun_timer = 0.0
	execution_lock_timer = maxf(execution_lock_timer, phase_invuln_timer)
	_action_cd = maxf(_action_cd, phase_invuln_timer + Ch1BossActs.PHASE_SHIFT_RECOVER_SEC)
	tentacle_cooldown = maxf(tentacle_cooldown, _tentacle_cd())
	if arena == null:
		return
	if arena.has_method("release_attack_token"):
		arena.call("release_attack_token", self)
	if arena.get("vfx") != null:
		# 紧收的青色护罩脉冲读作「封住身体」，把大范围的一幕强调环留给 arena 的转幕演出。
		arena.get("vfx").spawn_ring(pos2d, 16.0, 196.0, GameData.COLOR_CYBER_CYAN, 0.28, 4.2)
		arena.get("vfx").spawn_text(pos2d + Vector2(0.0, -62.0), "阶段转换 · 无敌", GameData.COLOR_CYBER_CYAN, true)


func _act_def(key: String) -> Variant:
	return acts.def().get(key, 0.0)


func _tentacle_cd() -> float:
	return float(_act_def("tentacle_cd")) / _frenzy_bonus()


func _act_recovery_cd() -> float:
	return float(_act_def("recovery_cd")) / _frenzy_bonus()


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
	_laser_cd = float(acts.def().get("laser_initial_delay", LASER_PHASE2_DELAY))


func _try_begin_laser(player_pos: Vector2, arena: Node) -> bool:
	# 激光不能插在招式收招/硬直窗口中：先让上一招完整收尾，避免第二幕连续压迫。
	if _action_cd > 0.0:
		return false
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
	AudioSfx.play("boss_alarm", 0.06, -3.0)
	if arena.get("vfx") == null:
		return true
	var aim_end: Vector2 = pos2d + Vector2.from_angle(_laser_angle) * _laser_reach
	arena.get("vfx").spawn_beam(pos2d, aim_end, GameData.COLOR_ABYSS_CRIMSON, 9.0, LASER_TELEGRAPH)
	arena.get("vfx").spawn_glow(pos2d, GameData.COLOR_ABYSS_CRIMSON, 170.0, LASER_TELEGRAPH, 0.85)
	# 完整教学句只在首次激光说一遍，之后只留短标签，避免每 8~10 秒刷同一段长字。
	var laser_text: String = "核心激光 · 红光不可格挡"
	if not _laser_hint_shown:
		_laser_hint_shown = true
		laser_text = "核心激光 // 红光不可格挡 · [K]穿光 / 躲柱后"
	arena.get("vfx").spawn_text(pos2d + Vector2(0, -80), laser_text, GameData.COLOR_ABYSS_CRIMSON, true)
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
		arena.get("vfx").spawn_ring(pos2d, 12.0, 190.0, GameData.COLOR_ABYSS_CRIMSON, 0.34, 4.5)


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
	_action_cd = maxf(_action_cd, _act_recovery_cd())
