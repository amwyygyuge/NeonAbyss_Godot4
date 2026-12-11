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

enum LaserState { IDLE, CHARGING, SWEEPING }

const MELEE_ENGAGE_RANGE := 260.0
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

# 动作博弈状态机（单一招式循环：起手 -> 执行 -> 收招喘息）
var _action_cd: float = 1.2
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
	_combo_queue.clear()
	_echo_shots_left = 0
	_echo_shot_timer = 0.0
	reset_laser_state()
	_build_cone_telegraph()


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
	var mesh := _create_sector_mesh(radius_m, arc_rad, 18)
	if _cone_bg != null:
		_cone_bg.mesh = mesh
	if _cone_fill != null:
		_cone_fill.mesh = mesh


func _create_sector_mesh(radius_m: float, arc_rad: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = arc_rad * 0.5
	var center := Vector3.ZERO
	for i in range(segments):
		var a0: float = lerpf(-half, half, float(i) / float(segments))
		var a1: float = lerpf(-half, half, float(i + 1) / float(segments))
		var p0 := Vector3(cos(a0) * radius_m, 0.0, sin(a0) * radius_m)
		var p1 := Vector3(cos(a1) * radius_m, 0.0, sin(a1) * radius_m)
		st.set_normal(Vector3.UP)
		st.add_vertex(center)
		st.add_vertex(p0)
		st.add_vertex(p1)
	return st.commit()


func _hide_cone_telegraph() -> void:
	if _cone_root != null:
		_cone_root.visible = false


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
	tentacle_cooldown = maxf(0.0, tentacle_cooldown - cadence_delta(delta))
	_action_cd = maxf(0.0, _action_cd - cadence_delta(delta))

	# 收招硬直窗（如虚空重砸后 / 被弹反后）：原地喘息，给近战清晰的输出窗口
	if _recovery_timer > 0.0:
		_recovery_timer = maxf(0.0, _recovery_timer - delta)
		return

	# 中远距离定向回响弹连射状态（逐发点射，不发射 360° 圆形弹幕）
	if _echo_shots_left > 0:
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

	# 走位：贴身保持缠斗压迫，中远距离积极逼近
	if dist > 185.0:
		pos2d += dir * get_move_speed() * boss_move_mult() * delta
	else:
		var orbit := Vector2(-dir.y, dir.x) * _orbit_sign
		pos2d += orbit * get_move_speed() * 0.55 * delta

	if _try_begin_laser(player_pos, arena):
		return
	if _action_cd > 0.0:
		return

	_choose_next_move(dist, dir, arena)


func _choose_next_move(dist: float, dir: Vector2, arena: Node) -> void:
	_attack_cycle += 1
	if dist <= MELEE_ENGAGE_RANGE:
		# 近身博弈：绝不放弹幕！在「金触手连斩」「红虚空重砸」「红裂隙走廊」间交替
		if tentacle_cooldown <= 0.0 and _last_move_id != "tentacle":
			_begin_tentacle_combo(dir, arena)
		elif _last_move_id != "slam":
			_begin_void_slam(dir, arena)
		elif tentacle_cooldown <= 0.0:
			_begin_tentacle_combo(dir, arena)
		else:
			_begin_corridor_rift(dir, arena)
	else:
		# 中远距离：仅此处使用「定向金色回响弹（打网球可弹反）」或「直线裂隙走廊」
		if _last_move_id != "echo_volleys":
			_begin_echo_volleys(dir, arena)
		else:
			_begin_corridor_rift(dir, arena)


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


func _execute_telegraphed_attack(player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	var kind: String = telegraph_kind
	var atk_dir: Vector2 = lunge_dir if lunge_dir.length_squared() > 0.001 else dir
	_hide_cone_telegraph()
	match kind:
		"boss_tentacle_sweep":
			AudioSfx.play("katana_slash", 0.04, 1.5)
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_slash_arc(pos2d, atk_dir.angle(), TENTACLE_RANGE, TENTACLE_ARC_RAD, _combo_swing_sign, GameData.COLOR_GOLD, GameData.COLOR_ABYSS_GREEN, 0.26)
			if _is_point_in_sector(player_pos, atk_dir, TENTACLE_RANGE, TENTACLE_ARC_RAD):
				arena.call("resolve_enemy_melee_attack", self, attack_damage, atk_dir, true)
			if _combo_queue.is_empty():
				_action_cd = _act_recovery_cd()
		"boss_void_slam":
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
			var count: int = 4 if acts.act_number() >= 3 else 3
			var col: Color = GameData.COLOR_ABYSS_CRIMSON if acts.act_number() >= 3 else GameData.COLOR_ABYSS_PURPLE
			for i in range(count):
				var pt: Vector2 = pos2d + atk_dir * (95.0 + float(i) * CORRIDOR_STEP_DIST)
				if arena.get("stage") != null:
					pt = arena.get("stage").resolve_obstacle_push(pt, 32.0)
				arena.call("spawn_hazard_zone", pt, CORRIDOR_ZONE_RADIUS, attack_damage * 0.92, 0.68 + float(i) * 0.24, col)
			_action_cd = _act_recovery_cd()
		"boss_echo_volleys":
			_echo_shots_left = 4 if acts.act_number() >= 2 else 3
			_echo_shot_timer = 0.0
		_:
			super._execute_telegraphed_attack(player_pos, dir, arena)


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
	# 收招硬直期微微低伏并偏暗，给出清晰“现在可以上去猛砍”的视觉信号
	if _sprite != null and _recovery_timer > 0.0 and telegraph_timer <= 0.0 and staggered_timer <= 0.0:
		_sprite.position.y -= 0.12
		_sprite.scale = Vector3(1.06, 0.92, 1.0)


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


## 幕推进：血量跨过剧本阈值时解锁能力并广播一次，演出由 `CombatArena` 负责。
func _step_act(_arena: Node) -> void:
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
	AudioSfx.play("boss_alarm", 0.06, -3.0)
	if arena.get("vfx") == null:
		return true
	var aim_end: Vector2 = pos2d + Vector2.from_angle(_laser_angle) * _laser_reach
	arena.get("vfx").spawn_beam(pos2d, aim_end, GameData.COLOR_ABYSS_CRIMSON, 9.0, LASER_TELEGRAPH)
	arena.get("vfx").spawn_glow(pos2d, GameData.COLOR_ABYSS_CRIMSON, 170.0, LASER_TELEGRAPH, 0.85)
	arena.get("vfx").spawn_text(pos2d + Vector2(0, -80), "核心激光 // 红光不可格挡 · [K]穿光 / 躲柱后", GameData.COLOR_ABYSS_CRIMSON, true)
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
