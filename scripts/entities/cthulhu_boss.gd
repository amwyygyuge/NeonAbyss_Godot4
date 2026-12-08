class_name CthulhuBoss
extends EnemyActor

## Chapter-one boss extension. Existing spirals/fans/pools remain in base.
var tentacle_cooldown: float = 5.5

func _step_boss(delta: float, player_pos: Vector2, dir: Vector2, dist: float, arena: Node) -> void:
	tentacle_cooldown -= delta
	if tentacle_cooldown <= 0.0 and dist <= 260.0:
		tentacle_cooldown = 6.2 if _boss_phase == 2 else 7.4
		_begin_telegraph(0.55, "boss_tentacle_sweep", dir, arena)
		if arena.get("vfx") != null:
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -68), "重触手横扫! [L]弹反", GameData.COLOR_GOLD, true)
		return
	super._step_boss(delta, player_pos, dir, dist, arena)
