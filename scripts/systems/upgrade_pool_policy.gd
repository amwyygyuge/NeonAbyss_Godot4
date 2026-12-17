class_name UpgradePoolPolicy
extends RefCounted

## P2 选卡池保护：混合池在已确定路线时过滤 0% 效率阵营，避免三选一出现必休眠死卡。
## 纯阵营终端不受影响（仍由原逻辑回退补位）。

const FREE_REROLLS_PER_OFFERING: int = 1
const PAID_REROLL_BASE_COST: int = 30
const PAID_REROLL_STEP_COST: int = 15


static func filter_candidates(pool: Array[Dictionary], pool_mode: String, cyber_eff: float, eldritch_eff: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if pool_mode != "mixed":
		return pool.duplicate()
	var cyber_ok: bool = cyber_eff > 0.0
	var eldritch_ok: bool = eldritch_eff > 0.0
	if not cyber_ok and not eldritch_ok:
		return pool.duplicate()
	for upgrade in pool:
		var faction: String = str(upgrade.get("faction", "cyber"))
		if (faction == "cyber" and cyber_ok) or (faction == "eldritch" and eldritch_ok):
			out.append(upgrade)
	return out if not out.is_empty() else pool.duplicate()


## 重选时优先给上一次没出现的卡（未避开项放在数组尾部，调用方 pop_back 取用）。
static func avoid_repeat_order(pool: Array[Dictionary], avoid_ids: Array[String]) -> Array[Dictionary]:
	var preferred: Array[Dictionary] = []
	var avoided: Array[Dictionary] = []
	for upgrade in pool:
		if avoid_ids.has(str(upgrade.get("id", ""))):
			avoided.append(upgrade)
		else:
			preferred.append(upgrade)
	preferred.shuffle()
	avoided.shuffle()
	var ordered: Array[Dictionary] = avoided + preferred
	return ordered


static func blocked_faction_labels(cyber_eff: float, eldritch_eff: float) -> Array[String]:
	var out: Array[String] = []
	if cyber_eff <= 0.0:
		out.append("蓝")
	if eldritch_eff <= 0.0:
		out.append("紫")
	return out
