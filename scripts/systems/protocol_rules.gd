class_name ProtocolRules
extends RefCounted

## Immutable value object: the ancient-pact (古神协议) loadout of one run.
##
## `CombatArena` builds one instance at run start from `SaveManager.active_protocols`
## and hands it to the player and every spawned enemy, so combat code never reads
## the profile mid-fight and one run cannot drift while a pact is toggled.
##
## Neutral (empty) instance = no protocol: every accessor returns its identity value.

const HEAT_CREDIT_STEP: float = 0.15
const HEAT_SCORE_STEP: float = 0.25

const HASTE_SPEED_ADD: float = 0.18
const TIGHT_PARRY_WINDOW_SUB: float = 0.03
const TIGHT_PARRY_RIPOSTE_ADD: float = 0.20
const SAN_DRIFT_SWING_MULT: float = 1.5
const GLASS_HERO_DAMAGE_TAKEN_ADD: float = 0.35
const GLASS_HERO_CRIT_ADD: float = 0.10
const BOSS_FRENZY_HP_ADD: float = 0.30

var ids: Array[String] = []


static func from_active(active_protocols: Array[String]) -> ProtocolRules:
	var rules := ProtocolRules.new()
	for protocol_id in GameData.PROTOCOL_ORDER:
		if protocol_id in active_protocols:
			rules.ids.append(protocol_id)
	return rules


func is_active(protocol_id: String) -> bool:
	return protocol_id in ids


func heat() -> int:
	var total: int = 0
	for protocol_id in ids:
		total += int(GameData.PROTOCOL_DEFS[protocol_id]["heat"])
	return total


func credit_multiplier() -> float:
	return 1.0 + float(heat()) * HEAT_CREDIT_STEP


func score_multiplier() -> float:
	return 1.0 + float(heat()) * HEAT_SCORE_STEP


func enemy_speed_mult() -> float:
	return 1.0 + (HASTE_SPEED_ADD if is_active("proto_haste") else 0.0)


## Faster attack cadence shares the haste pact; enemy cooldowns tick by this.
func enemy_attack_rate_mult() -> float:
	return enemy_speed_mult()


func parry_window_delta() -> float:
	return -TIGHT_PARRY_WINDOW_SUB if is_active("proto_tight_parry") else 0.0


func riposte_damage_mult() -> float:
	return 1.0 + (TIGHT_PARRY_RIPOSTE_ADD if is_active("proto_tight_parry") else 0.0)


func extra_elites_per_wave() -> int:
	return 1 if is_active("proto_elite_surge") else 0


func san_swing_mult() -> float:
	return SAN_DRIFT_SWING_MULT if is_active("proto_san_drift") else 1.0


func damage_taken_mult() -> float:
	return 1.0 + (GLASS_HERO_DAMAGE_TAKEN_ADD if is_active("proto_glass_hero") else 0.0)


func crit_chance_add() -> float:
	return GLASS_HERO_CRIT_ADD if is_active("proto_glass_hero") else 0.0


func boss_hp_mult() -> float:
	return 1.0 + (BOSS_FRENZY_HP_ADD if is_active("proto_boss_frenzy") else 0.0)


func boss_starts_enraged() -> bool:
	return is_active("proto_boss_frenzy")
