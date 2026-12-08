extends Node

## Pure horizontal unlocks, loadout preferences & run records (Plan A).
## Zero permanent stat inflation: chassis upgrades and action modules live in-run only.

const SAVE_PATH := "user://save_profile.cfg"
const HORIZONTAL_FIELDS := [
	"unlocked_weapons",
	"unlocked_relics",
	"unlocked_stages",
	"equipped_melee",
	"equipped_relic",
	"active_protocols",
	"endless_best_wave",
]

## 通关一章的永久横向解锁。首通结算与 `new_unlocks` 展示都读这一份表，
## 新增章节只加一行，不再复制 if 分支。
const CHAPTER_CLEAR_UNLOCKS: Dictionary = {
	"stage_ch1_cthulhu": ["stage_ch2_hastur", "relic_cthulhu_eye"],
	"stage_ch2_hastur": ["stage_ch3_shub", "relic_pale_mask"],
}

signal profile_updated()

var profile_path: String = SAVE_PATH
var runs_started: int = 0
var runs_cleared: int = 0
var best_score: int = 0
var total_kills: int = 0
var total_parries: int = 0
var total_executions: int = 0
var last_selected_stage: String = RoomLibrary.DEFAULT_STAGE_ID
var stage_best_wave: Dictionary = {}
var stage_cleared: Dictionary = {}

# Horizontal unlocks & loadout selection (saved to user://save_profile.cfg)
var unlocked_weapons: Dictionary = {
	"cyber_katana": true,
	"pulse_rifle": true,
	"neon_shotgun": true,
	"rail_cannon": true,
}
var unlocked_relics: Dictionary = {}
var unlocked_stages: Dictionary = {
	"stage_sector09_helipad": true,
	"stage_ch1_cthulhu": true,
}
var equipped_melee: String = "cyber_katana"
var equipped_relic: String = ""
var active_protocols: Array[String] = []
var endless_best_wave: int = 0
var last_run_summary: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_profile()


func canonical_stage_id(stage_id: String) -> String:
	return "stage_ch1_cthulhu" if stage_id == "stage_sector09_helipad" else stage_id


func load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(profile_path) != OK:
		return
	for field in ["runs_started", "runs_cleared", "best_score", "total_kills", "total_parries", "total_executions"]:
		set(field, maxi(0, int(cfg.get_value("stats", field, 0))))
	last_selected_stage = str(cfg.get_value("meta", "last_selected_stage", RoomLibrary.DEFAULT_STAGE_ID))
	stage_best_wave = cfg.get_value("stages", "best_wave", {})
	stage_cleared = cfg.get_value("stages", "cleared", {})
	# Backward compatibility with pre-expansion per-stage keys
	for sid in RoomLibrary.STAGE_ORDER:
		stage_best_wave[sid] = int(stage_best_wave.get(sid, cfg.get_value("stages", sid + "_best_wave", 0)))
		stage_cleared[sid] = bool(stage_cleared.get(sid, cfg.get_value("stages", sid + "_cleared", false)))
	for field in HORIZONTAL_FIELDS:
		if field == "active_protocols":
			active_protocols.clear()
			for protocol in cfg.get_value("meta", field, []):
				active_protocols.append(str(protocol))
		elif field == "endless_best_wave":
			endless_best_wave = maxi(0, int(cfg.get_value("meta", field, 0)))
		else:
			set(field, cfg.get_value("meta", field, get(field)))
	unlocked_weapons["cyber_katana"] = true
	unlocked_weapons["pulse_rifle"] = true
	unlocked_weapons["neon_shotgun"] = true
	unlocked_stages["stage_ch1_cthulhu"] = true
	unlocked_stages["stage_sector09_helipad"] = true
	# A chapter unlocked but without a built battlefield (roadmap slot) must never
	# stay the selected stage: the arena would silently load chapter 1 instead.
	if not RoomLibrary.is_chapter_launchable(last_selected_stage):
		last_selected_stage = RoomLibrary.DEFAULT_STAGE_ID
	equipped_melee = "cyber_katana"
	unlocked_weapons = {"cyber_katana": true, "pulse_rifle": true, "neon_shotgun": true, "rail_cannon": true}
	if equipped_relic != "" and not is_relic_unlocked(equipped_relic):
		equipped_relic = ""
	profile_updated.emit()


func save_profile() -> void:
	var cfg := ConfigFile.new()
	for field in ["runs_started", "runs_cleared", "best_score", "total_kills", "total_parries", "total_executions"]:
		cfg.set_value("stats", field, get(field))
	cfg.set_value("meta", "last_selected_stage", last_selected_stage)
	for field in HORIZONTAL_FIELDS:
		cfg.set_value("meta", field, get(field))
	cfg.set_value("stages", "best_wave", stage_best_wave)
	cfg.set_value("stages", "cleared", stage_cleared)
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


func _apply_clear_unlocks(canonical_id: String) -> void:
	for unlock_id in CHAPTER_CLEAR_UNLOCKS.get(canonical_id, []):
		if str(unlock_id).begins_with("stage_"):
			unlocked_stages[str(unlock_id)] = true
		else:
			unlocked_relics[str(unlock_id)] = true


func unlock_relic(relic_id: String) -> void:
	unlocked_relics[relic_id] = true
	_commit()


func is_relic_unlocked(relic_id: String) -> bool:
	return bool(unlocked_relics.get(relic_id, false))


func unlock_stage(stage_id: String) -> void:
	unlocked_stages[canonical_stage_id(stage_id)] = true
	_commit()


func is_stage_unlocked(stage_id: String) -> bool:
	return bool(unlocked_stages.get(canonical_stage_id(stage_id), false)) or bool(unlocked_stages.get(stage_id, false))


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


## Rejects roadmap slots and unbuilt chapters so `last_selected_stage` always names
## a battlefield the arena can actually load.
func set_selected_stage(stage_id: String) -> bool:
	if not RoomLibrary.is_chapter_launchable(stage_id):
		return false
	last_selected_stage = stage_id
	_commit()
	return true


func is_stage_cleared(stage_id: String) -> bool:
	return bool(stage_cleared.get(canonical_stage_id(stage_id), false)) or bool(stage_cleared.get(stage_id, false)) or (stage_id == "stage_ch1_cthulhu" and bool(stage_cleared.get("stage_sector09_helipad", false)))


func get_stage_best_wave(stage_id: String) -> int:
	return maxi(int(stage_best_wave.get(stage_id, 0)), int(stage_best_wave.get(canonical_stage_id(stage_id), 0)))


func get_protocol_heat() -> int:
	return ProtocolRules.from_active(active_protocols).heat()


func get_credit_multiplier() -> float:
	return ProtocolRules.from_active(active_protocols).credit_multiplier()


func get_score_multiplier() -> float:
	return ProtocolRules.from_active(active_protocols).score_multiplier()


func is_any_stage_cleared() -> bool:
	for stage_id in RoomLibrary.STAGE_ORDER:
		if is_stage_cleared(stage_id):
			return true
	return false


## 古神协议与无尽深渊共用同一道门槛：至少通关一次任意章节。
func is_protocols_unlocked() -> bool:
	return is_any_stage_cleared()


func is_endless_unlocked() -> bool:
	return is_any_stage_cleared()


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


func record_endless_wave(wave: int) -> void:
	endless_best_wave = maxi(endless_best_wave, wave)
	_commit()


func record_run_start(stage_id: String = RoomLibrary.DEFAULT_STAGE_ID) -> void:
	runs_started += 1
	last_selected_stage = stage_id
	_commit()


func record_run_end(
	stage_id: String,
	victory: bool,
	wave_reached: int,
	run_score: int,
	kills: int,
	parries: int,
	executions: int,
	credits_earned: int = 0,
	credits_spent: int = 0
) -> Dictionary:
	var first_clear: bool = victory and not is_stage_cleared(stage_id)
	var score_mult: float = get_score_multiplier()
	var final_score: int = int(round(float(run_score) * score_mult))
	if victory:
		runs_cleared += 1
		stage_cleared[canonical_stage_id(stage_id)] = true
	stage_best_wave[stage_id] = maxi(get_stage_best_wave(stage_id), wave_reached)
	if stage_id == RoomLibrary.ENDLESS_STAGE_ID:
		endless_best_wave = maxi(endless_best_wave, wave_reached)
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
	var canonical: String = canonical_stage_id(stage_id)
	if victory:
		_apply_clear_unlocks(canonical)
	summary["new_unlocks"] = CHAPTER_CLEAR_UNLOCKS.get(canonical, []) if first_clear else []
	last_run_summary = summary
	_commit()
	return summary.duplicate()
