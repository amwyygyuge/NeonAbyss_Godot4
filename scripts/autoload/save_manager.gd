extends Node

## Persistent Meta-Progression & Per-Stage Chapter Records Manager (user://save_profile.cfg).
## Tracks cleared arena chapters, best wave reached per map, meta-currency (Abyss Shards) & combat totals.

const SAVE_PATH := "user://save_profile.cfg"

signal profile_updated()

var runs_started: int = 0
var runs_cleared: int = 0
var best_score: int = 0
var total_kills: int = 0
var total_parries: int = 0
var total_executions: int = 0
var abyss_shards: int = 0
var last_selected_stage: String = RoomLibrary.DEFAULT_STAGE_ID
var stage_best_wave: Dictionary = {}
var stage_cleared: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_profile()


func load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	runs_started = int(cfg.get_value("stats", "runs_started", 0))
	runs_cleared = int(cfg.get_value("stats", "runs_cleared", 0))
	best_score = int(cfg.get_value("stats", "best_score", 0))
	total_kills = int(cfg.get_value("stats", "total_kills", 0))
	total_parries = int(cfg.get_value("stats", "total_parries", 0))
	total_executions = int(cfg.get_value("stats", "total_executions", 0))
	abyss_shards = int(cfg.get_value("meta", "abyss_shards", 0))
	last_selected_stage = str(cfg.get_value("meta", "last_selected_stage", "stage_cyber_ward"))
	for sid in RoomLibrary.STAGE_ORDER:
		stage_best_wave[sid] = int(cfg.get_value("stages", sid + "_best_wave", 0))
		stage_cleared[sid] = bool(cfg.get_value("stages", sid + "_cleared", false))


func save_profile() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "runs_started", runs_started)
	cfg.set_value("stats", "runs_cleared", runs_cleared)
	cfg.set_value("stats", "best_score", best_score)
	cfg.set_value("stats", "total_kills", total_kills)
	cfg.set_value("stats", "total_parries", total_parries)
	cfg.set_value("stats", "total_executions", total_executions)
	cfg.set_value("meta", "abyss_shards", abyss_shards)
	cfg.set_value("meta", "last_selected_stage", last_selected_stage)
	for sid in RoomLibrary.STAGE_ORDER:
		cfg.set_value("stages", sid + "_best_wave", int(stage_best_wave.get(sid, 0)))
		cfg.set_value("stages", sid + "_cleared", bool(stage_cleared.get(sid, false)))
	cfg.save(SAVE_PATH)


func set_selected_stage(stage_id: String) -> void:
	last_selected_stage = stage_id
	save_profile()


func is_stage_cleared(stage_id: String) -> bool:
	return bool(stage_cleared.get(stage_id, false))


func get_stage_best_wave(stage_id: String) -> int:
	return int(stage_best_wave.get(stage_id, 0))


func record_run_start(stage_id: String = "stage_cyber_ward") -> void:
	runs_started += 1
	last_selected_stage = stage_id
	save_profile()
	profile_updated.emit()


func record_run_end(stage_id: String, victory: bool, wave_reached: int, run_score: int, kills: int, parries: int, executions: int) -> int:
	if victory:
		runs_cleared += 1
		stage_cleared[stage_id] = true
	stage_best_wave[stage_id] = maxi(int(stage_best_wave.get(stage_id, 0)), wave_reached)
	best_score = maxi(best_score, run_score)
	total_kills += kills
	total_parries += parries
	total_executions += executions
	var earned_shards: int = wave_reached * 18 + int(kills / 3) + (140 if victory else 0)
	abyss_shards += earned_shards
	save_profile()
	profile_updated.emit()
	return earned_shards
