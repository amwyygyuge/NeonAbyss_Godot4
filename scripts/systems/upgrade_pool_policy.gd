class_name UpgradePoolPolicy
extends RefCounted

## P2 选卡池保护：混合池在已确定路线时过滤 0% 效率阵营，避免三选一出现必休眠死卡。
## 纯阵营终端不受影响（仍由原逻辑回退补位）。

const FREE_REROLLS_PER_OFFERING: int = 1
const PAID_REROLL_BASE_COST: int = 30
const PAID_REROLL_STEP_COST: int = 15
const OFFER_SIZE := 3
const MIXED := "mixed"
const CYBER := "cyber"
const ELDRITCH := "eldritch"
const ACTION_EFFECTS := ["parry_lightning", "iai_extra_waves", "weapon_upgrade", "dash_nova"]


## 首组选一张有独立战斗表现的芯片，另一张留给重选。两阵营各有至少两张。
static func _has_action_effect(card: Dictionary) -> bool:
	var effects: Dictionary = card.effect
	for key in ACTION_EFFECTS:
		if effects.has(key):
			return true
	return false


static func draw_choices(pool: Array[Dictionary], options: Dictionary) -> Array[Dictionary]:
	var mode: String = options.mode
	var avoid: Array[String] = options.avoid
	var primary: Array[Dictionary] = []
	var fallback: Array[Dictionary] = []
	var actions: Array[Dictionary] = []
	for card in pool:
		if mode != MIXED and mode != card.faction:
			fallback.append(card)
		elif options.is_opening and _has_action_effect(card):
			actions.append(card)
		else:
			primary.append(card)

	var choices: Array[Dictionary] = []
	var remaining := avoid_repeat_order(primary, avoid)
	var featured := avoid_repeat_order(actions, avoid)
	if not featured.is_empty():
		choices.append(featured.pop_back())
	if mode == MIXED:
		for faction in [CYBER, ELDRITCH]:
			if not choices.is_empty() and choices[0].faction == faction:
				continue
			_take_faction(remaining, {"faction": faction, "choices": choices})
	_fill_offer(choices, remaining)
	_fill_offer(choices, featured)
	if choices.size() < OFFER_SIZE:
		_fill_offer(choices, avoid_repeat_order(fallback, avoid))
	choices.shuffle()
	return choices


static func _fill_offer(choices: Array[Dictionary], pool: Array[Dictionary]) -> void:
	while choices.size() < OFFER_SIZE and not pool.is_empty():
		choices.append(pool.pop_back())


static func _take_faction(pool: Array[Dictionary], request: Dictionary) -> void:
	for index in range(pool.size() - 1, -1, -1):
		if pool[index].faction == request.faction:
			request.choices.append(pool.pop_at(index))
			return


static func filter_candidates(pool: Array[Dictionary], pool_mode: String, cyber_eff: float, eldritch_eff: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if pool_mode != MIXED:
		return pool.duplicate()
	var cyber_ok: bool = cyber_eff > 0.0
	var eldritch_ok: bool = eldritch_eff > 0.0
	if not cyber_ok and not eldritch_ok:
		return pool.duplicate()
	for upgrade in pool:
		var faction: String = str(upgrade.get("faction", CYBER))
		if (faction == CYBER and cyber_ok) or (faction == ELDRITCH and eldritch_ok):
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
