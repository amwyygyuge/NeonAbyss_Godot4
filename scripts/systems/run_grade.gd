class_name RunGrade
extends RefCounted

## 局末评价：把得分、弹反与斩杀折算成单一档位，供结算页展示。
## 胜利额外加分，但失败局仍可凭技巧拿到高档位（鼓励打满动作而不是只求通关）。

const PARRY_WEIGHT: int = 35
const EXECUTION_WEIGHT: int = 55
const VICTORY_BONUS: int = 3500

const TIERS: Array[Dictionary] = [
	{"id": "S", "label": "S · 深渊主宰", "min_points": 100000},
	{"id": "A", "label": "A · 神经同调", "min_points": 45000},
	{"id": "B", "label": "B · 收容有效", "min_points": 20000},
	{"id": "C", "label": "C · 勉强生还", "min_points": 0},
]
const FALLBACK_TIER: Dictionary = {"id": "C", "label": "C · 勉强生还", "min_points": 0}


static func evaluate(score: int, parries: int, executions: int, victory: bool) -> Dictionary:
	var points: int = score + parries * PARRY_WEIGHT + executions * EXECUTION_WEIGHT
	if victory:
		points += VICTORY_BONUS
	for tier in TIERS:
		if points >= int(tier["min_points"]):
			return {"id": str(tier["id"]), "label": str(tier["label"]), "points": points}
	return {"id": str(FALLBACK_TIER["id"]), "label": str(FALLBACK_TIER["label"]), "points": points}
