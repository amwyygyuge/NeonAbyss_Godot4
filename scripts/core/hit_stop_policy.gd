class_name HitStopPolicy
extends RefCounted

## 顿帧时长表与每类来源节流：
## - 时长集中在这里，调用点只声明语义（melee_heavy / boss_phase / crit_hit ...）
## - 同一来源 100ms 内不重复触发，避免连发暴击把画面抖碎

const SOURCE_COOLDOWN: float = 0.10
const DURATION_BY_KIND: Dictionary = {
	"melee_slash": 0.022,
	"melee_crit": 0.030,
	"melee_heavy": 0.045,
	"melee_riposte": 0.065,
	"guard_block": 0.040,
	"crit_hit": 0.016,
	"rail_hit": 0.028,
	"rail_crit": 0.042,
	"kill": 0.022,
	"elite_kill": 0.055,
	"bomber_kill": 0.030,
	"boss_kill": 0.120,
	"parry_bullet": 0.045,
	"parry_melee": 0.068,
	"execution": 0.085,
	"bomber_launch": 0.032,
	"bomber_detonate": 0.055,
	"shotgun_recoil": 0.018,
	"overdrive_start": 0.060,
	"boss_phase": 0.110,
	"boss_act": 0.070,
	"player_hurt": 0.050,
}

var _last_request: Dictionary = {}


## 返回本次应施加的秒数；未知 kind 或仍在冷却中返回 0。
func request(kind: String, now_sec: float) -> float:
	var duration: float = float(DURATION_BY_KIND.get(kind, 0.0))
	if duration <= 0.0:
		return 0.0
	var last: float = float(_last_request.get(kind, -SOURCE_COOLDOWN))
	if now_sec - last < SOURCE_COOLDOWN:
		return 0.0
	_last_request[kind] = now_sec
	return duration


func reset() -> void:
	_last_request.clear()
