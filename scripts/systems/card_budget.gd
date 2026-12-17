class_name CardBudget
extends RefCounted

## 卡牌强度预算审计：用真实 PlayerActor / BalanceAnalyzer 逐张装载单层，
## 比较参考构筑的 DPS 与有效生命变化。目标是每层约 8%~12% 等效战力。
##
## 静态模型只覆盖直接数值：弹反、削韧、处决、弹药、召唤物与武器升级
## 不会体现在 sustained_dps / effective_hp 中，因此按 utility 单独列出，
## 不能用本审计直接判定它们的强弱。

const TARGET_MIN_GAIN: float = 0.08
const TARGET_MAX_GAIN: float = 0.12
const UTILITY_GAIN_THRESHOLD: float = 0.03
const BOUNDARY_EPSILON: float = 0.0005

const STATUS_UNDER: String = "under"
const STATUS_IN_BUDGET: String = "in_budget"
const STATUS_OVER: String = "over"
const STATUS_UTILITY: String = "utility"

const CYBER_SAN: float = 80.0
const ELDRITCH_SAN: float = 25.0


static func classify(gain: float) -> String:
	if gain < UTILITY_GAIN_THRESHOLD - BOUNDARY_EPSILON:
		return STATUS_UTILITY
	if gain < TARGET_MIN_GAIN - BOUNDARY_EPSILON:
		return STATUS_UNDER
	if gain > TARGET_MAX_GAIN + BOUNDARY_EPSILON:
		return STATUS_OVER
	return STATUS_IN_BUDGET


static func status_label(status: String) -> String:
	match status:
		STATUS_UNDER:
			return "偏低"
		STATUS_IN_BUDGET:
			return "预算内"
		STATUS_OVER:
			return "超预算"
		STATUS_UTILITY:
			return "功能/召唤"
	return status


## 调用方传入参考玩家；审计会反复重置该玩家的局内状态，结束后再走一次 reset_for_run。
static func audit(player: PlayerActor) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for upgrade in GameData.UPGRADES:
		var faction: String = str(upgrade.get("faction", "cyber"))
		var is_cyber: bool = faction == "cyber"
		BalanceAnalyzer.make_reference_player(player)
		player.restore_san_state(
			CYBER_SAN if is_cyber else ELDRITCH_SAN,
			PlayerActor.SanRoute.CYBER_SYNC if is_cyber else PlayerActor.SanRoute.ABYSS_FRENZY
		)
		var before: Dictionary = BalanceAnalyzer.analyze_player(player)
		player.apply_upgrade(upgrade)
		var after: Dictionary = BalanceAnalyzer.analyze_player(player)
		var dps_gain: float = _relative_gain(float(after.get("sustained_dps", 0.0)), float(before.get("sustained_dps", 0.0)))
		var ehp_gain: float = _relative_gain(float(after.get("effective_hp", 0.0)), float(before.get("effective_hp", 0.0)))
		var gain: float = maxf(dps_gain, ehp_gain)
		rows.append({
			"id": str(upgrade.get("id", "")),
			"name": str(upgrade.get("name", "")),
			"faction": faction,
			"dps_gain": dps_gain,
			"ehp_gain": ehp_gain,
			"gain": gain,
			"status": classify(gain),
		})
	player.reset_for_run()
	return rows


static func format_table(rows: Array[Dictionary]) -> String:
	var lines: PackedStringArray = []
	lines.append("| 卡牌 | 路线 | DPS 增益 | 有效生命增益 | 判定 |")
	lines.append("| :--- | :---: | ---: | ---: | :---: |")
	for row in rows:
		lines.append("| %s | %s | %+.1f%% | %+.1f%% | %s |" % [
			str(row.get("name", "")),
			"蓝" if str(row.get("faction", "")) == "cyber" else "紫",
			float(row.get("dps_gain", 0.0)) * 100.0,
			float(row.get("ehp_gain", 0.0)) * 100.0,
			status_label(str(row.get("status", ""))),
		])
	return "\n".join(lines)


static func _relative_gain(after: float, before: float) -> float:
	if before <= 0.0:
		return 0.0
	return after / before - 1.0
