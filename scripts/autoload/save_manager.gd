extends Node

## Pure horizontal unlocks, loadout preferences & run records (Plan A).
## Zero permanent stat inflation: chassis upgrades and action modules live in-run only.

const SAVE_PATH := "user://save_profile.cfg"
const STAGE_ID := "stage_ch1_cthulhu"
## 旧版单战场存档使用停机坪蓝图 ID，读取时仍要认这条记录。
const LEGACY_STAGE_ID := "stage_sector09_helipad"
const HORIZONTAL_FIELDS := [
	"unlocked_weapons",
	"unlocked_relics",
	"equipped_melee",
	"equipped_relic",
	"active_protocols",
	"tutorial_seen",
	"combat_tutorial_completed",
	"combat_tutorial_skipped",
	"first_standard_pending",
	"reduce_flash",
	"graphics_quality",
	"assist_mode",
	"fullscreen",
]

## 首通第一章的永久横向解锁；首通结算与 `new_unlocks` 共用这一份表。
const FIRST_CLEAR_RELICS: Array[String] = ["relic_cthulhu_eye"]

signal profile_updated()

var profile_path: String = SAVE_PATH
var runs_started: int = 0
var runs_cleared: int = 0
var best_score: int = 0
var total_kills: int = 0
var total_parries: int = 0
var total_executions: int = 0
var stage_cleared: Dictionary = {}

# Horizontal unlocks & loadout selection (saved to user://save_profile.cfg)
var unlocked_weapons: Dictionary = {
	"cyber_katana": true,
	"pulse_rifle": true,
	"neon_shotgun": true,
	"rail_cannon": true,
}
var unlocked_relics: Dictionary = {}
var equipped_melee: String = "cyber_katana"
var equipped_relic: String = ""
var active_protocols: Array[String] = []
## 情境教学已读表：每条提示只出现一次，`F1` 面板可整表重置。
var tutorial_seen: Dictionary = {}
## 跳过不算通关。两种出口都只给下一次新开的标准局一次首波引导。
var combat_tutorial_completed: bool = false
var combat_tutorial_skipped: bool = false
var first_standard_pending: bool = false
var reduce_flash: bool = false
var last_run_summary: Dictionary = {}
var graphics_quality: int = GraphicsQuality.DEFAULT_LEVEL
var assist_mode: bool = false
var fullscreen: bool = false
## 每日挑战本地最佳：日期键 -> {score, cleared, wave}，最多保留 30 天。
var daily_best: Dictionary = {}
## 波间断点快照；空字典表示没有可续跑的本局。
var run_checkpoint: Dictionary = {}

const DAILY_HISTORY_LIMIT: int = 30

## 辅助模式阶梯减伤：初始承伤 ×0.70，每连续失败一局再 -5%，最低 ×0.50；胜利后重置。
const ASSIST_BASE_DAMAGE_MULT: float = 0.70
const ASSIST_STEP_REDUCTION: float = 0.05
const ASSIST_MIN_DAMAGE_MULT: float = 0.50
var assist_defeats: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_profile()


func load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(profile_path) != OK:
		return
	for field in ["runs_started", "runs_cleared", "best_score", "total_kills", "total_parries", "total_executions", "assist_defeats"]:
		set(field, maxi(0, int(cfg.get_value("stats", field, 0))))
	stage_cleared = cfg.get_value("stages", "cleared", {})
	# Backward compatibility with the pre-chapter single-stage keys.
	stage_cleared[STAGE_ID] = bool(stage_cleared.get(STAGE_ID, cfg.get_value("stages", STAGE_ID + "_cleared", false)))
	stage_cleared[LEGACY_STAGE_ID] = bool(stage_cleared.get(LEGACY_STAGE_ID, cfg.get_value("stages", LEGACY_STAGE_ID + "_cleared", false)))
	for field in HORIZONTAL_FIELDS:
		if field == "active_protocols":
			active_protocols.clear()
			for protocol in cfg.get_value("meta", field, []):
				active_protocols.append(str(protocol))
		else:
			set(field, cfg.get_value("meta", field, get(field)))
	graphics_quality = GraphicsQuality.clamp_level(int(graphics_quality))
	assist_mode = bool(assist_mode)
	fullscreen = bool(fullscreen)
	var loaded_daily: Variant = cfg.get_value("daily", "best", {})
	daily_best = loaded_daily if loaded_daily is Dictionary else {}
	var loaded_checkpoint: Variant = cfg.get_value("checkpoint", "current", {})
	run_checkpoint = loaded_checkpoint if loaded_checkpoint is Dictionary else {}
	unlocked_weapons = {"cyber_katana": true, "pulse_rifle": true, "neon_shotgun": true, "rail_cannon": true}
	equipped_melee = "cyber_katana"
	if equipped_relic != "" and not is_relic_unlocked(equipped_relic):
		equipped_relic = ""
	profile_updated.emit()


func save_profile() -> void:
	var cfg := ConfigFile.new()
	for field in ["runs_started", "runs_cleared", "best_score", "total_kills", "total_parries", "total_executions", "assist_defeats"]:
		cfg.set_value("stats", field, get(field))
	for field in HORIZONTAL_FIELDS:
		cfg.set_value("meta", field, get(field))
	cfg.set_value("stages", "cleared", stage_cleared)
	cfg.set_value("daily", "best", daily_best)
	cfg.set_value("checkpoint", "current", run_checkpoint)
	var temp_path: String = profile_path + ".tmp"
	var error: Error = cfg.save(temp_path)
	if error == OK:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(profile_path))
	if error != OK:
		push_error("SaveManager: profile write failed (%s)" % error_string(error))


func _commit() -> void:
	save_profile()
	profile_updated.emit()


func unlock_weapon(weapon_id: String) -> void:
	if weapon_id == "cyber_katana" or weapon_id in GameData.SIDEARM_ORDER:
		unlocked_weapons[weapon_id] = true
		_commit()


func is_weapon_unlocked(weapon_id: String) -> bool:
	return weapon_id == "cyber_katana" or weapon_id in GameData.SIDEARM_ORDER


func unlock_relic(relic_id: String) -> void:
	unlocked_relics[relic_id] = true
	_commit()


func is_relic_unlocked(relic_id: String) -> bool:
	return bool(unlocked_relics.get(relic_id, false))


func set_equipped_melee(weapon_id: String) -> bool:
	if weapon_id != "cyber_katana":
		return false
	equipped_melee = weapon_id
	_commit()
	return true


func set_equipped_relic(relic_id: String) -> bool:
	if relic_id != "" and (relic_id not in RelicCatalog.RELIC_ORDER or not is_relic_unlocked(relic_id)):
		return false
	equipped_relic = relic_id
	_commit()
	return true


func is_stage_cleared() -> bool:
	return bool(stage_cleared.get(STAGE_ID, false)) or bool(stage_cleared.get(LEGACY_STAGE_ID, false))


func mark_tutorial_seen(rule_id: String) -> void:
	if bool(tutorial_seen.get(rule_id, false)):
		return
	tutorial_seen[rule_id] = true
	_commit()


func reset_tutorial_seen() -> void:
	if tutorial_seen.is_empty():
		return
	tutorial_seen.clear()
	_commit()


func needs_combat_tutorial() -> bool:
	return not combat_tutorial_completed and not combat_tutorial_skipped


func finish_combat_tutorial(skipped: bool) -> void:
	if combat_tutorial_completed or (skipped and combat_tutorial_skipped):
		return
	if needs_combat_tutorial():
		first_standard_pending = true
	combat_tutorial_completed = not skipped
	combat_tutorial_skipped = skipped
	_commit()


func get_protocol_heat() -> int:
	return ProtocolRules.from_active(active_protocols).heat()


func get_credit_multiplier() -> float:
	return ProtocolRules.from_active(active_protocols).credit_multiplier()


func get_score_multiplier() -> float:
	return ProtocolRules.from_active(active_protocols).score_multiplier()


func has_cleared_stage() -> bool:
	return is_stage_cleared()


## 古神协议以「至少通关一次」为门槛。
func is_protocols_unlocked() -> bool:
	return has_cleared_stage()


func set_protocol_active(protocol_id: String, enabled: bool) -> bool:
	if not GameData.PROTOCOL_DEFS.has(protocol_id) or not is_protocols_unlocked():
		return false
	if (protocol_id in active_protocols) == enabled:
		return true
	if enabled:
		active_protocols.append(protocol_id)
	else:
		active_protocols.erase(protocol_id)
	_commit()
	return true


func clear_protocols() -> void:
	if active_protocols.is_empty():
		return
	active_protocols.clear()
	_commit()


## 与开局计数一起落盘，挑战不消耗首局引导，重开不重复发放。
func record_run_start(standard: bool = true) -> bool:
	var guide_first_wave: bool = standard and first_standard_pending
	if guide_first_wave:
		first_standard_pending = false
	runs_started += 1
	_commit()
	return guide_first_wave


func record_run_end(
	victory: bool,
	wave_reached: int,
	run_score: int,
	kills: int,
	parries: int,
	executions: int,
	credits_earned: int = 0,
	credits_spent: int = 0,
	counts_for_progress: bool = true
) -> Dictionary:
	var first_clear: bool = counts_for_progress and victory and not is_stage_cleared()
	var score_mult: float = get_score_multiplier()
	var final_score: int = int(round(float(run_score) * score_mult))
	if victory and counts_for_progress:
		runs_cleared += 1
		stage_cleared[STAGE_ID] = true
	if assist_mode and counts_for_progress:
		assist_defeats = 0 if victory else assist_defeats + 1
	if counts_for_progress:
		best_score = maxi(best_score, final_score)
	total_kills += kills
	total_parries += parries
	total_executions += executions
	var summary: Dictionary = {
		"first_clear": first_clear,
		"score_mult": score_mult,
		"final_score": final_score,
		"credits_earned": credits_earned,
		"credits_spent": credits_spent,
		"heat": get_protocol_heat(),
	}
	if first_clear:
		for relic_id in FIRST_CLEAR_RELICS:
			unlocked_relics[relic_id] = true
	summary["new_unlocks"] = FIRST_CLEAR_RELICS.duplicate() if first_clear else []
	last_run_summary = summary
	_commit()
	return summary.duplicate()


func set_graphics_quality(level: int) -> void:
	var next_level: int = GraphicsQuality.clamp_level(level)
	if next_level == graphics_quality:
		return
	graphics_quality = next_level
	_commit()


static func assist_damage_mult_for(defeats: int) -> float:
	var steps: int = maxi(0, defeats)
	return maxf(ASSIST_MIN_DAMAGE_MULT, ASSIST_BASE_DAMAGE_MULT - float(steps) * ASSIST_STEP_REDUCTION)


func get_assist_damage_mult() -> float:
	return assist_damage_mult_for(assist_defeats)


func set_assist_mode(enabled: bool) -> void:
	if enabled == assist_mode:
		return
	assist_mode = enabled
	if not enabled:
		assist_defeats = 0
	_commit()


func set_fullscreen(enabled: bool) -> void:
	if enabled == fullscreen:
		return
	fullscreen = enabled
	_commit()


func store_run_checkpoint(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	run_checkpoint = snapshot.duplicate(true)
	_commit()


func clear_run_checkpoint() -> void:
	if run_checkpoint.is_empty():
		return
	run_checkpoint.clear()
	_commit()


func has_run_checkpoint() -> bool:
	return not run_checkpoint.is_empty()


static func today_key() -> String:
	return Time.get_date_string_from_system()


func get_daily_best(date_key: String) -> Dictionary:
	var entry: Variant = daily_best.get(date_key, {})
	return entry if entry is Dictionary else {}


## 返回是否刷新了当日最高分。日期键只保留最近 DAILY_HISTORY_LIMIT 天。
func record_daily_result(date_key: String, score: int, cleared: bool, wave: int) -> bool:
	var prev: Dictionary = get_daily_best(date_key)
	var prev_score: int = int(prev.get("score", 0))
	var is_new_best: bool = score > prev_score
	var entry: Dictionary = {
		"score": maxi(prev_score, score),
		"cleared": bool(prev.get("cleared", false)) or cleared,
		"wave": maxi(int(prev.get("wave", 0)), wave),
	}
	daily_best[date_key] = entry
	_prune_daily_history()
	_commit()
	return is_new_best


func _prune_daily_history() -> void:
	if daily_best.size() <= DAILY_HISTORY_LIMIT:
		return
	var keys: Array = daily_best.keys()
	keys.sort()
	while keys.size() > DAILY_HISTORY_LIMIT:
		daily_best.erase(keys[0])
		keys.remove_at(0)
