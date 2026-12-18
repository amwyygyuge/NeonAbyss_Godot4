class_name RunDirector
extends RefCounted

## Mode C+ Multi-Map Boutique Arena Wave Director:
## Single seamless boutique map per run (zero room-loading stutter on WebGL2!):
##   ENTERING -> COMBAT (Wave 1..6 scripted batches) -> TERMINAL_CHOICE (Cyber vs Eldritch / Supply / Vault)
##   -> Next Wave -> ... -> Wave 7 (Stage Boss!) -> VICTORY

enum StageState { ENTERING, COMBAT, TERMINAL_CHOICE, BOSS_FIGHT, VICTORY }

var current_stage: RoomData = null
var stage_id: String = RoomLibrary.DEFAULT_STAGE_ID
var state: StageState = StageState.ENTERING

var wave_number: int = 1        # 1..total_waves (1..6 normal/elite, 7 = Boss)
var total_waves: int = 7
var batch_idx: int = 0
var batch_delay_timer: float = 0.0
var all_batches_spawned: bool = false
var enter_timer: float = 0.0
var current_wave_title: String = ""
var current_wave_is_elite: bool = false

## 默认血量曲线只放大 HP，不动移速/伤害/失衡。
const HP_SCALE_PER_WAVE: float = 0.20
const BOSS_KILL_CREDITS: int = 80


func start_stage(p_stage_id: String = RoomLibrary.DEFAULT_STAGE_ID) -> RoomData:
	stage_id = p_stage_id
	current_stage = RoomLibrary.get_stage(stage_id)
	total_waves = current_stage.get_total_waves()
	wave_number = 1
	_prepare_current_wave()
	return current_stage


func get_wave_difficulty() -> float:
	if current_stage == null:
		return 1.0
	return current_stage.difficulty_base + float(maxi(wave_number - 1, 0)) * current_stage.difficulty_per_wave


func get_wave_hp_scale() -> float:
	return resolve_wave_hp_scale(current_stage, wave_number)


## 首领援军按默认曲线封顶（第 6 波 ×2.0），不继承任何脚本波的特殊倍率。
static func resolve_wave_hp_scale(stage: RoomData, wave: int) -> float:
	if stage == null or stage.waves.is_empty():
		return 1.0
	var index: int = clampi(wave - 1, 0, stage.waves.size() - 1)
	var scale: float = 1.0 + float(index) * HP_SCALE_PER_WAVE
	if wave > stage.waves.size():
		return scale
	return maxf(1.0, float(stage.waves[index].get("hp_scale", scale)))


func get_kill_credits(was_boss: bool, was_elite: bool) -> int:
	return resolve_kill_credits(current_stage, wave_number, was_boss, was_elite)


static func resolve_kill_credits(stage: RoomData, wave: int, was_boss: bool, was_elite: bool) -> int:
	if was_boss:
		return BOSS_KILL_CREDITS
	if was_elite:
		return 24
	if stage != null and wave >= 1 and wave <= stage.waves.size():
		return int(stage.waves[wave - 1].get("mob_credits", 8))
	return 8


func get_header_text() -> String:
	if current_stage == null:
		return "第 1/7 波"
	if wave_number >= total_waves:
		return "%s · 最终首领" % current_stage.display_name
	return "%s · 第 %d/%d 波" % [current_stage.display_name, wave_number, total_waves]


func get_atmosphere_level() -> int:
	if wave_number >= total_waves:
		return 2
	if wave_number >= 4:
		return 1
	return 0


func _prepare_current_wave() -> void:
	batch_idx = 0
	enter_timer = 0.50
	if current_stage == null:
		all_batches_spawned = true
		state = StageState.COMBAT
		return

	if wave_number >= total_waves:
		current_wave_title = "最终波 · 首领降临"
		current_wave_is_elite = true
		all_batches_spawned = true
		state = StageState.BOSS_FIGHT
		return

	var w_cfg: Dictionary = current_stage.waves[clampi(wave_number - 1, 0, current_stage.waves.size() - 1)]
	current_wave_title = str(w_cfg.get("title", "第 %d 波" % wave_number))
	current_wave_is_elite = bool(w_cfg.get("is_elite", false))
	var batches: Array = w_cfg.get("batches", [])
	all_batches_spawned = batches.is_empty()
	batch_delay_timer = float(batches[0].get("delay", 0.40)) if not batches.is_empty() else 0.0
	state = StageState.ENTERING


func advance_to_next_wave() -> bool:
	if wave_number >= total_waves:
		return false
	wave_number += 1
	_prepare_current_wave()
	return true


func jump_to_boss_wave() -> void:
	wave_number = total_waves
	_prepare_current_wave()


func jump_to_wave(target_wave: int) -> void:
	wave_number = clampi(target_wave, 1, total_waves)
	_prepare_current_wave()


func should_spawn_next_batch(delta: float, alive_enemies: int) -> Dictionary:
	if state != StageState.COMBAT or current_stage == null or all_batches_spawned:
		return {}
	var w_idx: int = clampi(wave_number - 1, 0, current_stage.waves.size() - 1)
	var batches: Array = current_stage.waves[w_idx].get("batches", [])
	if batch_idx >= batches.size():
		all_batches_spawned = true
		return {}

	var b: Dictionary = batches[batch_idx]
	var trig_rem: int = int(b.get("trigger_remaining", 0))
	if batch_idx == 0 or alive_enemies <= trig_rem:
		batch_delay_timer -= delta
		if batch_delay_timer <= 0.0:
			batch_idx += 1
			if batch_idx < batches.size():
				batch_delay_timer = float(batches[batch_idx].get("delay", 0.50))
			else:
				all_batches_spawned = true
			return b
	return {}


func generate_inter_wave_terminals() -> Array[Dictionary]:
	# Strategic Hades-style SAN Route choice right inside the arena!
	var ids: Array[String] = []
	if wave_number == total_waves - 1:
		# Pre-Boss Wave 6 cleared: Symmetric Cyber vs Supply vs Eldritch final decision!
		ids = ["cyber_overclock_vault", "supply_cache", "blood_sacrifice"]
	elif current_wave_is_elite:
		# Elite wave cleared: Double-chip Vault + Cyber / Eldritch targeted options
		ids = ["cyber_chip", "elite_vault", "eldritch_pact"]
	elif wave_number == 3:
		# Mid-run sustain checkpoint
		ids = ["cyber_chip", "supply_cache", "eldritch_pact"]
	else:
		# Clean binary SAN Route tension: Cyber (SAN+) vs Eldritch (SAN-)
		ids = ["cyber_chip", "eldritch_pact"]

	var picks: int = 2 if current_wave_is_elite or wave_number == total_waves - 1 else 1
	var out: Array[Dictionary] = []
	for tid in ids:
		out.append({
			"terminal_id": tid,
			"def": RoomLibrary.get_terminal_def(tid),
			"card_picks": picks,
		})
	return out
