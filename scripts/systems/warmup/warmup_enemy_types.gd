class_name WarmupEnemyTypes
extends WarmupStep

## 每种敌人在第一次出现时都要付一次贴图上传 + `paper_diorama` pipeline 编译
## （实测首次 63ms 脚本 + 60-250ms 首帧）。这里把全部类型各画一帧再释放。

const RING_RADIUS_PX: float = 240.0


func label() -> String:
	return "预热敌人材质"


func prepare(arena: CombatArena) -> void:
	var root := _root_under(arena.warmup_root(), "WarmupEnemies")
	var ids: Array = GameData.ENEMIES.keys()
	var count: int = maxi(ids.size(), 1)
	for idx in range(ids.size()):
		var enemy_id: String = str(ids[idx])
		var actor: EnemyActor = EnemyActorFactory.create(enemy_id)
		var angle: float = TAU * float(idx) / float(count)
		actor.setup(enemy_id, Vector2.from_angle(angle) * RING_RADIUS_PX, 1.0)
		actor.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(actor)
		# 死亡溶解副本用 enemy 同一 shader 的独立材质；第一次击杀会新建一份，先画一帧。
		if idx == 0:
			actor.spawn_death_dissolve(root)
