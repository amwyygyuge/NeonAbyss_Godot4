extends EnemyActor

const SWEEP_REACH := 175.0
const SWEEP_ARC := deg_to_rad(140.0)
const SWEEP_WINDUP := 0.52
const CAST_WINDUP := 0.54
const SWEEP_RECOVERY := 1.1
const SWEEP_DURATION := 0.22
const SWING_SIGN := 1.0
var _should_slam := false
var _is_slam := false
const SLAM_RADIUS := 155.0
const SLAM_DELAY := 0.70
const MARK_RADIUS := 86.0
const MARK_DELAY := 0.64
const LEAD_DISTANCE := 172.0
const LEAD_DELAY := 0.86
const WHIP_DURATION := 0.28
const RING_WIDTH := 3.0


func _build_telegraph_visuals() -> void:
	super._build_telegraph_visuals()
	var sector := _create_sector_mesh(SWEEP_REACH * S, SWEEP_ARC)
	_tele_ground_bg.mesh = sector
	_tele_ground_bg.position.x = 0.0
	_tele_ground_fill.mesh = sector
	_tele_ground_bg_mat.no_depth_test = true
	_tele_ground_fill_mat.no_depth_test = true
	const SECTOR_ALPHA := 0.55
	_tele_ground_bg.transparency = SECTOR_ALPHA
	_tele_ground_fill.transparency = SECTOR_ALPHA


func _set_telegraph_fill(progress: float) -> void:
	_tele_ground_fill.scale = Vector3(progress, 1.0, progress)


func _try_begin_special(dir: Vector2, field: CombatArena) -> bool:
	var is_close := pos2d.distance_to(field.player.pos2d) <= SWEEP_REACH
	var can_sweep := is_close and not _should_slam
	var cooldown := _melee_cd if can_sweep else _shoot_timer
	if cooldown > 0.0 or not field.try_acquire_attack_token(self, not can_sweep):
		return false
	_is_slam = is_close and _should_slam
	_begin_telegraph(SWEEP_WINDUP if can_sweep else CAST_WINDUP, GOLD_STRIKE if can_sweep else RED_STRIKE, dir, field)
	telegraph_ranged = not can_sweep
	return true


func _cancel_attack() -> void:
	super._cancel_attack()
	_should_slam = false
	_melee_cd = SWEEP_RECOVERY
	_tele_ground_root.visible = false


func _in_parry_range(player_pos: Vector2) -> bool:
	# 命中和白闪弹反共用起手朝向，背身和扇区外都不能蹭到反击。
	var offset := player_pos - pos2d
	return offset.length_squared() <= SWEEP_REACH * SWEEP_REACH and absf(lunge_dir.angle_to(offset)) <= SWEEP_ARC * 0.5


func _sweep(player_pos: Vector2, field: CombatArena) -> void:
	var tip := pos2d + lunge_dir * SWEEP_REACH
	field.vfx.spawn_tentacle_whip(pos2d, tip, GameData.COLOR_GOLD, WHIP_DURATION)
	field.vfx.spawn_slash_arc(pos2d, lunge_dir.angle(), SWEEP_REACH, SWEEP_ARC, SWING_SIGN, GameData.COLOR_GOLD, GameData.COLOR_ABYSS_PURPLE, SWEEP_DURATION)
	if _in_parry_range(player_pos):
		field.resolve_enemy_melee_attack(self, attack_damage, lunge_dir, true)


func _execute_telegraphed_attack(player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	var field := arena as CombatArena
	_should_slam = telegraph_kind == GOLD_STRIKE
	_melee_cd = SWEEP_RECOVERY
	_shoot_timer = SWEEP_RECOVERY if _should_slam else _shoot_cd
	if _should_slam:
		_sweep(player_pos, field)
		return
	elif _is_slam:
		field.vfx.spawn_ring(pos2d, radius, SLAM_RADIUS, GameData.COLOR_ABYSS_CRIMSON, WHIP_DURATION, RING_WIDTH)
		field.spawn_hazard_zone(pos2d, SLAM_RADIUS, attack_damage, SLAM_DELAY, GameData.COLOR_ABYSS_CRIMSON)
		return

	var movement := field.player.move_intent.normalized()
	var lane := dir if movement.is_zero_approx() else movement
	var limit: Vector2 = field.stage.current_half_size - Vector2.ONE * MARK_RADIUS
	var lead := player_pos + lane * LEAD_DISTANCE
	# 靠墙时向场内封路，避免两个预警圈重叠。
	var next := lead if lead == lead.clamp(-limit, limit) else player_pos.move_toward(Vector2.ZERO, LEAD_DISTANCE)
	for delay in [MARK_DELAY, LEAD_DELAY]:
		var point := player_pos if delay == MARK_DELAY else next
		field.vfx.spawn_tentacle_whip(pos2d, point, GameData.COLOR_ABYSS_PURPLE, WHIP_DURATION)
		field.spawn_hazard_zone(point, MARK_RADIUS, attack_damage, delay, GameData.COLOR_ABYSS_PURPLE)
