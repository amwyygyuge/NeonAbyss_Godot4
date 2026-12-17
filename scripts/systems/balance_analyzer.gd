class_name BalanceAnalyzer
extends RefCounted

## 静态平衡模型：把 GameData / RoomLibrary / 当前玩家状态折算成可比较的
## DPS、威胁、清波时间、生存时间、难度系数与预计时长。
##
## 这是“相对比较器”，不是实机胜率：
## - 用统一参考命中率/输出占比，避免每局操作差异污染比较；
## - 真实数据由 RunTelemetry 收集，二者一起看。

const MELEE_COMBO_DAMAGE: float = 22.0 + 26.4 + 37.4
const MELEE_COMBO_TIME: float = 0.28 + 0.28 + 0.42
const PULSE_DPS_BASE: float = (8.0 * 2.0) / 0.18
const REFERENCE_UPTIME: float = 0.55
const REFERENCE_GUN_MIX: float = 0.20
const REFERENCE_HIT_RATE: float = 0.35
const MELEE_ATTACK_INTERVAL: float = 2.0
const RANGED_TOKEN_CAP: int = 2
const BOSS_ATTACK_INTERVAL: float = 1.2
const BOSS_UPTIME: float = 0.85
const TARGET_WAVE_RATIO: float = 0.55
const TARGET_BOSS_RATIO: float = 0.75
const TERMINAL_OVERHEAD_SEC: float = 18.0
const RESULT_OVERHEAD_SEC: float = 8.0
const CONTACT_DAMAGE_SCALE: float = 0.5
const CONTACT_INTERVAL: float = 0.75
const CONTACT_PLAYER_IFRAME: float = 0.35
const GUARD_EFFECTIVE_HP_PER_POINT: float = 0.8
const WAVE_HP_SCALE_PER_WAVE: float = 0.20
const WAVE_DIFFICULTY_PER_WAVE: float = 0.15
const ATTACK_DIFFICULTY_SCALE: float = 0.22
const CONTACT_DIFFICULTY_SCALE: float = 0.18
const BASE_MELEE_TOKEN_CAP: int = 2
const LATE_MELEE_TOKEN_CAP: int = 3
const LATE_WAVE_TOKEN_THRESHOLD: int = 5
const BOSS_ID: String = "boss_cthulhu_os"
const BOSS_DEFAULT_HP: float = 40000.0
const BOSS_ATTACK_DAMAGE: float = 26.0
const BASE_HP: float = 140.0
const HP_PER_LEVEL: float = 6.0
const DAMAGE_PER_LEVEL: float = 0.03
const MAX_REFERENCE_LEVEL: int = 7


static func analyze_player(player: PlayerActor) -> Dictionary:
	var stats: Dictionary = player.get_build_summary()
	var crit_chance: float = float(stats.get("crit_chance", 0.14))
	var crit_mult: float = float(stats.get("crit_mult", 1.70))
	var crit_factor: float = 1.0 + crit_chance * (crit_mult - 1.0)
	var damage_mult: float = float(stats.get("damage_mult", 1.0))
	var attack_speed: float = float(stats.get("attack_speed", 1.0))
	var melee_raw: float = (MELEE_COMBO_DAMAGE / MELEE_COMBO_TIME) * damage_mult * attack_speed * crit_factor
	var gun_raw: float = PULSE_DPS_BASE * damage_mult * attack_speed * crit_factor * maxf(player.sidearm_dmg_mult, 0.01)
	var sustained: float = melee_raw * (1.0 - REFERENCE_GUN_MIX) + gun_raw * REFERENCE_GUN_MIX
	var damage_taken: float = player.get_effective_damage_taken_mult()
	var effective_hp: float = float(stats.get("max_hp", BASE_HP)) / maxf(damage_taken, 0.01)
	effective_hp += float(stats.get("max_guard_energy", 100.0)) * GUARD_EFFECTIVE_HP_PER_POINT
	return {
		"route": str(stats.get("san_state", "边缘共振")),
		"san": float(stats.get("san", 60.0)),
		"level": int(stats.get("level", 1)),
		"hp": float(stats.get("hp", BASE_HP)),
		"max_hp": float(stats.get("max_hp", BASE_HP)),
		"effective_hp": effective_hp,
		"damage_mult": damage_mult,
		"attack_speed": attack_speed,
		"crit_chance": crit_chance,
		"crit_mult": crit_mult,
		"crit_factor": crit_factor,
		"melee_dps": melee_raw,
		"gun_dps": gun_raw,
		"sustained_dps": sustained,
		"combat_dps": sustained * REFERENCE_UPTIME,
		"guard": float(stats.get("max_guard_energy", 100.0)),
		"chip_eff_cyber": float(stats.get("cyber_chip_eff", 0.0)),
		"chip_eff_eldritch": float(stats.get("eldritch_chip_eff", 0.0)),
	}


static func analyze_run(stage: RoomData, player: PlayerActor) -> Dictionary:
	var state: Dictionary = analyze_player(player)
	var wave_reports: Array[Dictionary] = []
	var total_hp: float = 0.0
	var total_xp: int = 0
	var total_kill_score: int = 0
	var total_kill_credits: int = 0
	var total_wave_credits: int = 0
	var total_clear_time: float = 0.0
	for wave_idx in range(1, stage.get_total_waves()):
		var wave: Dictionary = analyze_wave(stage, wave_idx, player, state)
		wave_reports.append(wave)
		total_hp += float(wave.get("total_hp", 0.0))
		total_xp += int(wave.get("xp", 0))
		total_kill_score += int(wave.get("score", 0))
		total_kill_credits += int(wave.get("kill_credits", 0))
		total_wave_credits += int(wave.get("wave_credits", 0))
		total_clear_time += float(wave.get("clear_time", 0.0))

	var boss: Dictionary = analyze_boss(stage, player, state)
	var terminal_count: int = maxi(stage.get_total_waves() - 1, 0)
	var estimated_duration: float = total_clear_time
	estimated_duration += float(terminal_count) * TERMINAL_OVERHEAD_SEC
	estimated_duration += float(boss.get("clear_time", 0.0))
	estimated_duration += RESULT_OVERHEAD_SEC
	var expected_level: int = level_for_xp(total_xp + int(boss.get("xp", 0)))
	var difficulty_sum: float = 0.0
	var difficulty_peak: float = 0.0
	for wave in wave_reports:
		var coeff: float = float(wave.get("difficulty_coefficient", 0.0))
		difficulty_sum += coeff
		difficulty_peak = maxf(difficulty_peak, coeff)
	var wave_pacing: Array[Dictionary] = []
	for wave in wave_reports:
		wave_pacing.append({
			"wave": int(wave.get("wave", 0)),
			"is_elite": bool(wave.get("is_elite", false)),
			"clear_time": float(wave.get("clear_time", 0.0)),
			"status": BalanceTargets.wave_clear_status(float(wave.get("clear_time", 0.0)), bool(wave.get("is_elite", false))),
		})
	return {
		"player": state,
		"waves": wave_reports,
		"boss": boss,
		"total_hp": total_hp,
		"total_xp": total_xp + int(boss.get("xp", 0)),
		"total_kill_score": total_kill_score + int(boss.get("score", 0)),
		"total_kill_credits": total_kill_credits + int(boss.get("kill_credits", 0)),
		"total_wave_credits": total_wave_credits,
		"estimated_duration_sec": estimated_duration,
		"expected_level": expected_level,
		"average_wave_difficulty": difficulty_sum / float(maxi(wave_reports.size(), 1)),
		"peak_wave_difficulty": difficulty_peak,
		"pacing": {
			"boss_ttk_status": BalanceTargets.boss_ttk_status(float(boss.get("clear_time", 0.0))),
			"run_duration_status": BalanceTargets.run_duration_status(estimated_duration),
			"wave_statuses": wave_pacing,
		},
	}


static func _melee_token_cap(wave_idx: int, player: PlayerActor) -> int:
	var cap: int = LATE_MELEE_TOKEN_CAP if wave_idx >= LATE_WAVE_TOKEN_THRESHOLD else BASE_MELEE_TOKEN_CAP
	return maxi(1, cap + _route_token_delta(player))


static func _route_token_delta(player: PlayerActor) -> int:
	if player.is_cyber_sync():
		return -1
	if player.is_abyss_frenzy():
		return 1
	return 0


static func analyze_wave(stage: RoomData, wave_idx: int, player: PlayerActor, state: Dictionary) -> Dictionary:
	var cfg: Dictionary = stage.waves[clampi(wave_idx - 1, 0, stage.waves.size() - 1)]
	var difficulty: float = 1.0 + float(maxi(wave_idx - 1, 0)) * WAVE_DIFFICULTY_PER_WAVE
	var hp_scale: float = 1.0 + float(clampi(wave_idx - 1, 0, stage.get_total_waves() - 2)) * WAVE_HP_SCALE_PER_WAVE
	var counts: Dictionary = {}
	var total_hp: float = 0.0
	var melee_threat: float = 0.0
	var ranged_threat: float = 0.0
	var contact_threat: float = 0.0
	var melee_count: int = 0
	var ranged_count: int = 0
	var xp: int = 0
	var score: int = 0
	var credits: int = 0
	var elite_count: int = 0
	for batch in cfg.get("batches", []):
		for spawn in batch.get("spawns", []):
			var enemy_id: String = str(spawn.get("id", "cyber_husk"))
			var count: int = int(spawn.get("count", 1))
			counts[enemy_id] = int(counts.get(enemy_id, 0)) + count
			var ecfg: Dictionary = GameData.ENEMIES.get(enemy_id, GameData.ENEMIES["cyber_husk"])
			var hp: float = float(ecfg.get("hp", 100.0)) * hp_scale
			var attack: float = float(ecfg.get("attack_damage", 10.0)) * (1.0 + (difficulty - 1.0) * ATTACK_DIFFICULTY_SCALE)
			var contact: float = float(ecfg.get("contact_damage", 0.0)) * (1.0 + (difficulty - 1.0) * CONTACT_DIFFICULTY_SCALE)
			var is_ranged: bool = str(ecfg.get("ai", "chaser")) in ["shooter", "hazard_caster", "brood_caster"]
			var interval: float = float(ecfg.get("shoot_cd", MELEE_ATTACK_INTERVAL)) if is_ranged else MELEE_ATTACK_INTERVAL
			var threat: float = (attack / maxf(interval, 0.1)) * float(count)
			if is_ranged:
				ranged_threat += threat
				ranged_count += count
			else:
				melee_threat += threat
				melee_count += count
			contact_threat += (contact * CONTACT_DAMAGE_SCALE / CONTACT_INTERVAL) * float(count)
			total_hp += hp * float(count)
			xp += int(ecfg.get("xp", 0)) * count
			score += int(ecfg.get("score", 0)) * count
			credits += int(ecfg.get("credit", 8)) * count
			if enemy_id == "abyss_reaper":
				elite_count += count

	var melee_cap: int = _melee_token_cap(wave_idx, player)
	var ranged_cap: int = maxi(1, RANGED_TOKEN_CAP + _route_token_delta(player))
	var melee_share: float = minf(1.0, float(melee_cap) / float(maxi(melee_count, 1)))
	var ranged_share: float = minf(1.0, float(ranged_cap) / float(maxi(ranged_count, 1)))
	var incoming_dps: float = (melee_threat * melee_share + ranged_threat * ranged_share) * REFERENCE_HIT_RATE
	var contact_dps: float = minf(contact_threat * melee_share, 3.0 / CONTACT_PLAYER_IFRAME)
	var combat_dps: float = maxf(float(state.get("combat_dps", 1.0)), 1.0)
	var clear_time: float = total_hp / combat_dps
	var survival_time: float = float(state.get("effective_hp", 100.0)) / maxf(incoming_dps, 0.1)
	var difficulty_ratio: float = clear_time / maxf(survival_time, 0.1)
	var wave_credit_base: int = 50 if bool(cfg.get("is_elite", false)) else 30
	return {
		"wave": wave_idx,
		"title": str(cfg.get("title", "")),
		"is_elite": bool(cfg.get("is_elite", false)),
		"enemy_counts": counts,
		"elite_count": elite_count,
		"total_hp": total_hp,
		"xp": xp,
		"score": score,
		"kill_credits": credits,
		"wave_credits": wave_credit_base,
		"difficulty": difficulty,
		"hp_scale": hp_scale,
		"melee_threat": melee_threat,
		"ranged_threat": ranged_threat,
		"incoming_dps": incoming_dps,
		"contact_dps": contact_dps,
		"clear_time": clear_time,
		"survival_time": survival_time,
		"difficulty_ratio": difficulty_ratio,
		"difficulty_coefficient": difficulty_ratio / TARGET_WAVE_RATIO,
	}


static func analyze_boss(stage: RoomData, player: PlayerActor, state: Dictionary) -> Dictionary:
	var cfg: Dictionary = GameData.ENEMIES.get(BOSS_ID, {})
	var hp: float = float(cfg.get("hp", BOSS_DEFAULT_HP)) * float(stage.boss_hp_mult)
	hp *= player.protocols.boss_hp_mult()
	var attack: float = BOSS_ATTACK_DAMAGE * player.protocols.damage_taken_mult()
	var incoming_dps: float = (attack / BOSS_ATTACK_INTERVAL) * REFERENCE_HIT_RATE
	var combat_dps: float = maxf(float(state.get("combat_dps", 1.0)) * BOSS_UPTIME, 1.0)
	var clear_time: float = hp / combat_dps
	var survival_time: float = float(state.get("effective_hp", 100.0)) / maxf(incoming_dps, 0.1)
	var ratio: float = clear_time / maxf(survival_time, 0.1)
	return {
		"hp": hp,
		"attack": attack,
		"incoming_dps": incoming_dps,
		"clear_time": clear_time,
		"survival_time": survival_time,
		"difficulty_ratio": ratio,
		"difficulty_coefficient": ratio / TARGET_BOSS_RATIO,
		"xp": int(cfg.get("xp", 400)),
		"score": int(cfg.get("score", 3200)),
		"kill_credits": int(cfg.get("credit", 80)),
	}


static func level_for_xp(total_xp: int) -> int:
	var level: int = 1
	var need: int = 75
	var remain: int = total_xp
	while remain >= need and level < MAX_REFERENCE_LEVEL:
		remain -= need
		level += 1
		need = int(round(float(need) * 1.32 + 35.0))
	return level


static func make_reference_player(player: PlayerActor) -> void:
	player.reset_for_run()
	player.level = MAX_REFERENCE_LEVEL
	player.damage_mult = 1.0 + DAMAGE_PER_LEVEL * float(MAX_REFERENCE_LEVEL - 1)
	player.max_hp = BASE_HP + HP_PER_LEVEL * float(MAX_REFERENCE_LEVEL - 1)
	player.hp = player.max_hp


static func format_report(report: Dictionary, label: String = "") -> String:
	var lines: PackedStringArray = []
	if label != "":
		lines.append("## %s" % label)
	var p: Dictionary = report.get("player", {})
	lines.append("路线：%s | SAN %.1f | 等级 %d" % [str(p.get("route", "")), float(p.get("san", 0.0)), int(report.get("expected_level", 0))])
	lines.append("DPS：近战 %.1f / 枪械 %.1f / 综合 %.1f（战斗占比 %.0f%%）" % [
		float(p.get("melee_dps", 0.0)),
		float(p.get("gun_dps", 0.0)),
		float(p.get("sustained_dps", 0.0)),
		REFERENCE_UPTIME * 100.0,
	])
	lines.append("有效生命：%.1f | 预计时长：%.1f 分钟" % [
		float(p.get("effective_hp", 0.0)),
		float(report.get("estimated_duration_sec", 0.0)) / 60.0,
	])
	lines.append("难度系数：平均 %.2f / 峰值 %.2f / Boss %.2f（1.0 = 目标风险）" % [
		float(report.get("average_wave_difficulty", 0.0)),
		float(report.get("peak_wave_difficulty", 0.0)),
		float(report.get("boss", {}).get("difficulty_coefficient", 0.0)),
	])
	var pacing: Dictionary = report.get("pacing", {})
	lines.append("节奏契约：Boss TTK %s（目标 %.0f–%.0f 秒）| 预计时长 %s（目标 %.0f–%.0f 分钟）" % [
		_pacing_status_label(str(pacing.get("boss_ttk_status", ""))),
		BalanceTargets.BOSS_TTK_MIN_SEC,
		BalanceTargets.BOSS_TTK_MAX_SEC,
		_pacing_status_label(str(pacing.get("run_duration_status", ""))),
		BalanceTargets.RUN_DURATION_MIN_SEC / 60.0,
		BalanceTargets.RUN_DURATION_MAX_SEC / 60.0,
	])
	lines.append("静态模型不含超载、处决、眼睛击破与走位收益；用于路线/波次相对比较。")
	lines.append("")
	lines.append("| 波次 | 敌人HP | 来袭DPS | 清波秒 | 生存秒 | 难度系数 |")
	lines.append("| ---: | ---: | ---: | ---: | ---: | ---: |")
	for w in report.get("waves", []):
		lines.append("| %d | %.0f | %.1f | %.1f | %.1f | %.2f |" % [
			int(w.get("wave", 0)),
			float(w.get("total_hp", 0.0)),
			float(w.get("incoming_dps", 0.0)),
			float(w.get("clear_time", 0.0)),
			float(w.get("survival_time", 0.0)),
			float(w.get("difficulty_coefficient", 0.0)),
		])
	var b: Dictionary = report.get("boss", {})
	lines.append("| Boss | %.0f | %.1f | %.1f | %.1f | %.2f |" % [
		float(b.get("hp", 0.0)),
		float(b.get("incoming_dps", 0.0)),
		float(b.get("clear_time", 0.0)),
		float(b.get("survival_time", 0.0)),
		float(b.get("difficulty_coefficient", 0.0)),
	])
	return "\n".join(lines)


static func _pacing_status_label(status: String) -> String:
	match status:
		BalanceTargets.STATUS_TOO_FAST:
			return "过快"
		BalanceTargets.STATUS_TOO_SLOW:
			return "过慢"
		BalanceTargets.STATUS_IN_RANGE:
			return "区间内"
	return "无样本"
