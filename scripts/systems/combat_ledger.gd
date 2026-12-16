class_name CombatLedger
extends RefCounted

## 本局战斗账本：只做累计与结果快照，不参与伤害计算、不依赖场景节点。
## 逐次命中不进 JSONL；结算时一次性写入 summary，避免刷屏与大量小对象分配。

const SOURCE_OTHER: String = "other"
const SOURCE_KATANA_SLASH: String = "katana_slash"
const SOURCE_KATANA_HEAVY: String = "katana_heavy"
const SOURCE_KATANA_IAI: String = "katana_iai"
const SOURCE_KATANA_RIPOSTE: String = "katana_riposte"
const SOURCE_KATANA_WAVE: String = "katana_wave"
const SOURCE_KATANA_TENTACLE: String = "katana_tentacle"
const SOURCE_DASH_THRUST: String = "dash_thrust"
const SOURCE_DASH_NOVA: String = "dash_nova"
const SOURCE_PULSE_RIFLE: String = "pulse_rifle"
const SOURCE_NEON_SHOTGUN: String = "neon_shotgun"
const SOURCE_RAIL_CANNON: String = "rail_cannon"
const SOURCE_SUPPORT_DRONE: String = "support_drone"
const SOURCE_SUPPORT_LASER: String = "support_laser"
const SOURCE_SUPPORT_TENTACLE: String = "support_tentacle"
const SOURCE_PARRY_REFLECT: String = "parry_reflect"
const SOURCE_PARRY_LIGHTNING: String = "parry_lightning"
const SOURCE_EXECUTION: String = "execution"
const SOURCE_EXECUTION_SHOCKWAVE: String = "execution_shockwave"
const SOURCE_OVERDRIVE_BURST: String = "overdrive_burst"
const SOURCE_RESONANCE_PULSE: String = "resonance_pulse"
const SOURCE_BOMBER_EXPLOSION: String = "bomber_explosion"
const SOURCE_PIT_HAZARD: String = "pit_hazard"
const SOURCE_CANISTER: String = "canister"
const SOURCE_EGG_SAC: String = "egg_sac"
const SOURCE_BOSS_EYE: String = "boss_eye"
const SOURCE_ENEMY_HIT: String = "enemy_hit"
const SOURCE_CONTACT_DAMAGE: String = "contact_damage"

const SOURCE_LABELS: Dictionary = {
	SOURCE_KATANA_SLASH: "太刀连斩",
	SOURCE_KATANA_HEAVY: "终结重斩",
	SOURCE_KATANA_IAI: "居合",
	SOURCE_KATANA_RIPOSTE: "金光反击",
	SOURCE_KATANA_WAVE: "剑气",
	SOURCE_KATANA_TENTACLE: "狂化触手",
	SOURCE_DASH_THRUST: "闪避突刺",
	SOURCE_DASH_NOVA: "冲刺新星",
	SOURCE_PULSE_RIFLE: "脉冲步枪",
	SOURCE_NEON_SHOTGUN: "霓虹霰弹",
	SOURCE_RAIL_CANNON: "轨道炮",
	SOURCE_SUPPORT_DRONE: "战术无人机",
	SOURCE_SUPPORT_LASER: "自律激光",
	SOURCE_SUPPORT_TENTACLE: "深渊触手",
	SOURCE_PARRY_REFLECT: "弹反反伤",
	SOURCE_PARRY_LIGHTNING: "弹反电弧",
	SOURCE_EXECUTION: "处决",
	SOURCE_EXECUTION_SHOCKWAVE: "处决冲击波",
	SOURCE_OVERDRIVE_BURST: "超载爆发",
	SOURCE_RESONANCE_PULSE: "边缘共振",
	SOURCE_BOMBER_EXPLOSION: "自爆虫爆破",
	SOURCE_PIT_HAZARD: "收容井机关",
	SOURCE_CANISTER: "压载罐爆破",
	SOURCE_EGG_SAC: "卵囊爆破",
	SOURCE_BOSS_EYE: "沉眠之眼",
	SOURCE_ENEMY_HIT: "敌方攻击",
	SOURCE_CONTACT_DAMAGE: "接触伤害",
	SOURCE_OTHER: "其他",
}

## 这些来源击杀会视为场地/环境击杀，触发额外奖励并记入结算。
const ENVIRONMENT_SOURCES: Array[String] = [
	SOURCE_BOMBER_EXPLOSION,
	SOURCE_PIT_HAZARD,
	SOURCE_CANISTER,
	SOURCE_EGG_SAC,
]

const BOSS_ACT_KEYS: Array[String] = ["1", "2", "3"]

var damage_by_source: Dictionary = {}
var boss_damage_by_source: Dictionary = {}
var damage_taken_by_source: Dictionary = {}
var total_damage: float = 0.0
var boss_total_damage: float = 0.0
var max_hit: float = 0.0
var boss_start_combat_sec: float = -1.0
var boss_kill_combat_sec: float = -1.0
var boss_duration_by_act: Dictionary = {}
var boss_executions: int = 0
var environment_kills: int = 0
var arena_combo_count: int = 0
var arena_combo_bonus_credits: int = 0

var _boss_act_opened_sec: float = -1.0
var _boss_act_index: int = 1


func reset() -> void:
	damage_by_source.clear()
	boss_damage_by_source.clear()
	damage_taken_by_source.clear()
	total_damage = 0.0
	boss_total_damage = 0.0
	max_hit = 0.0
	boss_start_combat_sec = -1.0
	boss_kill_combat_sec = -1.0
	boss_duration_by_act.clear()
	boss_executions = 0
	environment_kills = 0
	arena_combo_count = 0
	arena_combo_bonus_credits = 0
	_boss_act_opened_sec = -1.0
	_boss_act_index = 1


func record_damage(source: String, amount: float, is_boss: bool = false) -> void:
	if amount <= 0.0:
		return
	var key: String = source if SOURCE_LABELS.has(source) else SOURCE_OTHER
	damage_by_source[key] = float(damage_by_source.get(key, 0.0)) + amount
	total_damage += amount
	max_hit = maxf(max_hit, amount)
	if is_boss:
		boss_damage_by_source[key] = float(boss_damage_by_source.get(key, 0.0)) + amount
		boss_total_damage += amount


func record_damage_taken(source: String, amount: float) -> void:
	if amount <= 0.0:
		return
	var key: String = source if SOURCE_LABELS.has(source) else SOURCE_OTHER
	damage_taken_by_source[key] = float(damage_taken_by_source.get(key, 0.0)) + amount


func record_boss_start(combat_sec: float) -> void:
	boss_start_combat_sec = combat_sec
	boss_kill_combat_sec = -1.0
	boss_duration_by_act.clear()
	_boss_act_index = 1
	_boss_act_opened_sec = combat_sec


func record_boss_act(act: int, combat_sec: float) -> void:
	if boss_start_combat_sec < 0.0 or _boss_act_opened_sec < 0.0:
		return
	_close_boss_act(combat_sec)
	_boss_act_index = maxi(1, act)
	_boss_act_opened_sec = combat_sec


func record_boss_kill(combat_sec: float, is_boss: bool = true) -> void:
	if not is_boss:
		return
	if boss_start_combat_sec >= 0.0 and _boss_act_opened_sec >= 0.0:
		_close_boss_act(combat_sec)
		boss_kill_combat_sec = combat_sec


func record_boss_execution() -> void:
	boss_executions += 1


func record_environment_kill(_source: String) -> void:
	environment_kills += 1


func record_arena_combo(bonus_credits: int) -> void:
	arena_combo_count += 1
	arena_combo_bonus_credits += maxi(0, bonus_credits)


func _close_boss_act(combat_sec: float) -> void:
	var key: String = str(_boss_act_index)
	var spent: float = maxf(0.0, combat_sec - _boss_act_opened_sec)
	boss_duration_by_act[key] = float(boss_duration_by_act.get(key, 0.0)) + spent


func to_summary() -> Dictionary:
	var act_durations: Dictionary = {}
	for key in BOSS_ACT_KEYS:
		if boss_duration_by_act.has(key):
			act_durations[key] = snappedf(float(boss_duration_by_act[key]), 0.01)
	var boss_total_sec: float = -1.0
	if boss_start_combat_sec >= 0.0 and boss_kill_combat_sec >= 0.0:
		boss_total_sec = maxf(0.0, boss_kill_combat_sec - boss_start_combat_sec)
	return {
		"damage_by_source": _rounded_map(damage_by_source),
		"boss_damage_by_source": _rounded_map(boss_damage_by_source),
		"damage_taken_by_source": _rounded_map(damage_taken_by_source),
		"total_damage": snappedf(total_damage, 0.1),
		"boss_total_damage": snappedf(boss_total_damage, 0.1),
		"max_hit": snappedf(max_hit, 0.1),
		"boss_duration_by_act": act_durations,
		"boss_total_sec": snappedf(boss_total_sec, 0.01) if boss_total_sec >= 0.0 else -1.0,
		"boss_executions": boss_executions,
		"environment_kills": environment_kills,
		"arena_combo_count": arena_combo_count,
		"arena_combo_bonus_credits": arena_combo_bonus_credits,
	}


func _rounded_map(source: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in source.keys():
		out[key] = snappedf(float(source[key]), 0.1)
	return out


static func source_label(source: String) -> String:
	return str(SOURCE_LABELS.get(source, source))


## 结算/分析用：按占比排序取前 limit 个伤害来源，输出「太刀连斩 42% (4,120)」。
static func format_source_lines(source_map: Dictionary, total: float = 0.0, limit: int = 4) -> Array[String]:
	var out: Array[String] = []
	var entries: Array[Dictionary] = []
	var sum: float = 0.0
	for key in source_map.keys():
		var amount: float = float(source_map[key])
		if amount <= 0.0:
			continue
		sum += amount
		entries.append({"key": str(key), "amount": amount})
	if entries.is_empty():
		return out
	var denominator: float = total if total > 0.0 else sum
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["amount"]) > float(b["amount"]))
	for i in range(mini(limit, entries.size())):
		var entry: Dictionary = entries[i]
		var pct: int = int(round(float(entry["amount"]) / maxf(denominator, 1.0) * 100.0))
		out.append("%s %d%% (%s)" % [source_label(str(entry["key"])), pct, _format_int(float(entry["amount"]))])
	return out


static func _format_int(value: float) -> String:
	var text: String = str(int(round(value)))
	var out: String = ""
	var count: int = 0
	for i in range(text.length() - 1, -1, -1):
		out = text[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out
