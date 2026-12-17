class_name InRunShopManager
extends RefCounted

## Per-run Black Market Shop economy & rotating shelf manager (Plan A).
## All credits, chassis stacks, action modules and supply purchases reset on new run.

signal credits_changed(credits: int)
signal stock_changed()

const BASE_REFRESH_COST: int = 25
const REFRESH_STEP_COST: int = 15

var abyss_credits: int = 0
var credits_earned: int = 0
var credits_spent: int = 0
var refresh_cost: int = BASE_REFRESH_COST
var shelf: Array[Dictionary] = []
var _stock_wave: int = -1


func reset_for_run() -> void:
	abyss_credits = 0
	credits_earned = 0
	credits_spent = 0
	refresh_cost = BASE_REFRESH_COST
	shelf.clear()
	_stock_wave = -1
	credits_changed.emit(abyss_credits)


## 断点续跑：直接恢复本局经济，不经过掉落/倍率。
func restore_economy(credits: int, earned: int, spent: int) -> void:
	abyss_credits = maxi(0, credits)
	credits_earned = maxi(earned, abyss_credits)
	credits_spent = maxi(0, spent)
	credits_changed.emit(abyss_credits)


func add_credits(base_amount: int, apply_protocol_mult: bool = true) -> int:
	if base_amount <= 0:
		return 0
	var mult: float = SaveManager.get_credit_multiplier() if apply_protocol_mult else 1.0
	var gained: int = ceili(float(base_amount) * mult)
	abyss_credits += gained
	credits_earned += gained
	credits_changed.emit(abyss_credits)
	return gained


func can_afford(amount: int) -> bool:
	return amount >= 0 and abyss_credits >= amount


func spend_credits(amount: int) -> bool:
	if amount < 0 or abyss_credits < amount:
		return false
	abyss_credits -= amount
	credits_spent += amount
	credits_changed.emit(abyss_credits)
	return true


func ensure_wave_stock(wave_number: int, player: PlayerActor) -> void:
	if _stock_wave == wave_number and not shelf.is_empty():
		return
	_stock_wave = wave_number
	refresh_cost = BASE_REFRESH_COST
	_roll_stock(player, [])


func refresh_stock(player: PlayerActor) -> bool:
	if not spend_credits(refresh_cost):
		return false
	var prev_ids: Array[String] = []
	for offer in shelf:
		prev_ids.append(str(offer.get("id", "")))
	refresh_cost += REFRESH_STEP_COST
	_roll_stock(player, prev_ids)
	return true


func _roll_stock(player: PlayerActor, avoid_ids: Array[String]) -> void:
	var action_pool: Array[Dictionary] = []
	for aid in GameData.ACTION_UNLOCKS:
		if not player.has_run_action(aid):
			var cfg: Dictionary = GameData.ACTION_UNLOCKS[aid]
			action_pool.append({
				"category": "action",
				"id": str(aid),
				"name": str(cfg.name),
				"desc": str(cfg.desc),
				"base_price": int(cfg.cost),
				"price": int(cfg.cost),
				"sale": false,
				"sold": false,
			})
	var chassis_pool: Array[Dictionary] = []
	for cid in GameData.CHASSIS_UPGRADES:
		var cfg: Dictionary = GameData.CHASSIS_UPGRADES[cid]
		var prices: Array = cfg.prices
		var lv: int = player.get_chassis_level(cid)
		if lv < prices.size():
			var cost: int = int(prices[lv])
			chassis_pool.append({
				"category": "chassis",
				"id": str(cid),
				"name": str(cfg.name),
				"desc": str(cfg.desc),
				"level": lv,
				"max_level": prices.size(),
				"base_price": cost,
				"price": cost,
				"sale": false,
				"sold": false,
			})
	var supply_pool: Array[Dictionary] = []
	for sid in GameData.SHOP_SUPPLIES:
		var cfg: Dictionary = GameData.SHOP_SUPPLIES[sid]
		supply_pool.append({
			"category": "supply",
			"id": str(sid),
			"name": str(cfg.name),
			"desc": str(cfg.desc),
			"base_price": int(cfg.cost),
			"price": int(cfg.cost),
			"sale": false,
			"sold": false,
		})

	action_pool.shuffle()
	chassis_pool.shuffle()
	supply_pool.shuffle()

	var picked: Array[Dictionary] = []
	_take_preferred(picked, action_pool, 2, avoid_ids)
	_take_preferred(picked, chassis_pool, 2, avoid_ids)
	_take_preferred(picked, supply_pool, 2, avoid_ids)

	var remainder: Array[Dictionary] = action_pool + chassis_pool + supply_pool
	remainder.shuffle()
	while picked.size() < 6 and not remainder.is_empty():
		picked.append(remainder.pop_back())

	if not picked.is_empty():
		var sale_idx: int = randi() % picked.size()
		var offer: Dictionary = picked[sale_idx]
		offer["sale"] = true
		offer["price"] = maxi(1, int(round(float(offer["base_price"]) * 0.75)))

	shelf = picked
	stock_changed.emit()


func _take_preferred(dest: Array[Dictionary], pool: Array[Dictionary], count: int, avoid_ids: Array[String]) -> void:
	var taken: int = 0
	if not avoid_ids.is_empty():
		for i in range(pool.size() - 1, -1, -1):
			if taken >= count:
				break
			if str(pool[i].get("id", "")) not in avoid_ids:
				dest.append(pool[i])
				pool.remove_at(i)
				taken += 1
	while taken < count and not pool.is_empty():
		dest.append(pool.pop_back())
		taken += 1


func buy_offer(index: int, player: PlayerActor) -> Dictionary:
	if index < 0 or index >= shelf.size():
		return {"ok": false, "reason": "invalid_index"}
	var offer: Dictionary = shelf[index]
	if bool(offer.get("sold", false)):
		return {"ok": false, "reason": "sold"}
	var price: int = int(offer.get("price", 0))
	if price < 0 or not can_afford(price):
		return {"ok": false, "reason": "insufficient_credits"}
	var applied: bool = _apply_item(str(offer.category), str(offer.id), player)
	if not applied:
		return {"ok": false, "reason": "cannot_apply"}
	spend_credits(price)
	offer["sold"] = true
	stock_changed.emit()
	return {"ok": true, "offer": offer}


func _apply_item(category: String, item_id: String, player: PlayerActor) -> bool:
	match category:
		"action":
			return player.unlock_run_action(item_id)
		"chassis":
			return player.apply_chassis_upgrade(item_id)
		"supply":
			match item_id:
				"supply_medkit":
					player.heal(35.0)
					return true
				"supply_san_cyber":
					player.modify_san(22.0, true)
					player.add_guard_energy(player.max_guard_energy)
					player.add_sidearm_ammo(30.0)
					return true
				"supply_san_abyss":
					player.modify_san(-22.0, true)
					player.add_overdrive(30.0)
					return true
	return false
