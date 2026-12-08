class_name DimensionMarkQueue
extends RefCounted

## Weak references never damage freed enemies or leak targets across runs.
var marks: Array[Dictionary] = []

func reset() -> void:
	marks.clear()

func add(target: EnemyActor, slash_damage: float) -> void:
	marks.append({"target": weakref(target), "timer": 0.42, "damage": slash_damage * 0.65})

func step(delta: float, arena: CombatArena) -> void:
	for i in range(marks.size() - 1, -1, -1):
		var mark: Dictionary = marks[i]
		mark.timer = float(mark.timer) - delta
		if float(mark.timer) > 0.0:
			continue
		marks.remove_at(i)
		var target: EnemyActor = mark.target.get_ref() as EnemyActor
		if target == null or target.is_queued_for_deletion() or target.hp <= 0.0 or not arena._enemies.has(target):
			continue
		arena.vfx.spawn_cross_cut(target.pos2d, PI * 0.25, GameData.COLOR_CYBER_CYAN, 160.0, 0.18)
		arena.vfx.spawn_ring(target.pos2d, 6.0, 76.0, GameData.COLOR_ABYSS_PURPLE, 0.2)
		AudioSfx.play("iai_slash", 0.04, -2.0)
		# The stored amount already derives from the resolved slash; do not multiply crit a second time.
		arena._apply_damage_to_enemy(target, float(mark.damage), Vector2.RIGHT, true, GameData.COLOR_CYBER_CYAN, 24.0)
