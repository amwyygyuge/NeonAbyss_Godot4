class_name UpgradePoolPolicy
extends RefCounted

## P2 选卡池保护：混合池在已确定路线时过滤 0% 效率阵营，避免三选一出现必休眠死卡。
## 纯阵营终端不受影响（仍由原逻辑回退补位）。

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


static func blocked_faction_labels(cyber_eff: float, eldritch_eff: float) -> Array[String]:
	var out: Array[String] = []
	if cyber_eff <= 0.0:
		out.append("蓝")
	if eldritch_eff <= 0.0:
		out.append("紫")
	return out
