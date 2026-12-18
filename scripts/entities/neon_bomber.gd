extends EnemyActor

const IGNITION_RANGE := 205.0
const BLAST_RADIUS := 178.0
const PURSUIT_TIME := 0.48
const LOCK_TIME := 0.46
const FUSE := PURSUIT_TIME + LOCK_TIME
const RUSH_SPEED_MULT := 1.65
const WARNING_SOUND := "hazard_warn"
const LOCK_SOUND := "warn_unblock"

var _warning: HazardZone


func _try_begin_special(dir: Vector2, field: CombatArena) -> bool:
	if pos2d.distance_to(field.player.pos2d) > IGNITION_RANGE or not field.try_acquire_attack_token(self, false):
		return false
	_begin_telegraph(FUSE, RED_STRIKE, dir, field)
	telegraph_ranged = true
	# 预警圈属于虫体，死亡或破防时一起撤销，不能留下独立爆炸。
	_warning = HazardZone.new()
	_warning.setup(Vector2.ZERO, BLAST_RADIUS, attack_damage, FUSE, GameData.COLOR_ABYSS_CRIMSON)
	_warning.detonated.connect(field._on_hazard_detonated)
	add_child(_warning)
	AudioSfx.play(WARNING_SOUND)
	return true


func _step_telegraph_movement(delta: float, player_pos: Vector2, _dir: Vector2, _arena: Node) -> void:
	var chase_delta := minf(delta, maxf(0.0, PURSUIT_TIME - _warning.elapsed))
	if chase_delta > 0.0:
		pos2d = pos2d.move_toward(player_pos, get_move_speed() * RUSH_SPEED_MULT * chase_delta)
	_warning.step_zone(delta)
	if not _warning.top_level and _warning.elapsed >= PURSUIT_TIME:
		_lock_blast()


func _lock_blast() -> void:
	# 进入倒计时后，即使虫体被推开，爆心也不能再跟着玩家走。
	var floor_height := _warning.position.y
	_warning.pos2d = pos2d
	_warning.top_level = true
	_warning.global_position = Arena3DStage.to_world(pos2d, floor_height)
	AudioSfx.play(LOCK_SOUND)


func _cancel_attack() -> void:
	super._cancel_attack()
	if is_instance_valid(_warning):
		_warning.queue_free()
		_warning = null


func _execute_telegraphed_attack(_player_pos: Vector2, _dir: Vector2, _arena: Node) -> void:
	# 自爆消耗虫体，不走玩家击杀、环境连锁或赏金结算。
	hp = 0.0
	if not _warning.top_level:
		_lock_blast()
	_warning.detonate()
