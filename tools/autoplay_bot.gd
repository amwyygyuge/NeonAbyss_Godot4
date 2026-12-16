extends Node

## 无头自动对局 bot：用模拟输入走真实战斗/终端/黑市流程，并在结算时写入平衡遥测。
## 用法（--fixed-fps 60 关闭实时同步，headless 下会尽量快地推进模拟时间）：
##   godot --headless --fixed-fps 60 --path . res://tools/autoplay_bot.tscn -- --runs=1 --strategy=auto
## 参数：--runs=N | --strategy=auto|cyber|abyss | --seed=N | --max-sim-sec=S
##      --dev 把遥测写到 user://autoplay_dev_runs.jsonl（默认写生产 user://balance_runs.jsonl）
## 使用隔离存档 user://autoplay_bot_profile.cfg，不触碰真实玩家存档。

const MainScript = preload("res://scripts/core/main.gd")

const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const BOT_PROFILE_PREFIX: String = "user://autoplay_bot_profile_"
const DEV_TELEMETRY_PATH: String = "user://autoplay_dev_runs.jsonl"

const DEFAULT_RUNS: int = 1
const DEFAULT_STRATEGY: String = "auto"
const DEFAULT_MAX_SIM_SEC: float = 1200.0
const STRATEGY_AUTO: String = "auto"
const STRATEGY_CYBER: String = "cyber"
const STRATEGY_ABYSS: String = "abyss"

const ACT_MOVE_LEFT: String = "move_left"
const ACT_MOVE_RIGHT: String = "move_right"
const ACT_MOVE_UP: String = "move_up"
const ACT_MOVE_DOWN: String = "move_down"
const ACT_SIDEARM: String = "sidearm"
const ACT_GUARD: String = "guard"
const ACT_EXECUTE: String = "execute"
const ACT_OVERDRIVE: String = "overdrive"
const PULSE_ACTIONS: Array[String] = [ACT_GUARD, ACT_EXECUTE, ACT_OVERDRIVE]

# Combat thresholds (match game rules without duplicating them as tunables).
const PARRY_FLASH_LEAD: float = 0.15
const PARRY_BOSS_SWEEP_REACH: float = 240.0
const PARRY_MELEE_REACH: float = 105.0
const BOSS_RED_REACH: float = 260.0
const BOSS_RED_DODGE_LEAD: float = 0.55
const BOSS_RED_DASH_LEAD: float = 0.22
const BOSS_DODGE_DIST: float = 235.0
const MELEE_RED_REACH_ADD: float = 132.0
const MELEE_RED_DODGE_LEAD: float = 0.30
const MELEE_RED_DASH_LEAD: float = 0.18
const CORRIDOR_DODGE_LEAD: float = 0.45
const LUNGE_PARRY_DIST: float = 95.0
const HAZARD_MARGIN: float = 24.0
const HAZARD_DASH_LEAD: float = 0.30
const PROJ_LOOKAHEAD_DIST: float = 120.0
const PROJ_PARRY_TIME: float = 0.18
const PROJ_DODGE_TIME: float = 0.16
const PROJ_DASH_DIST: float = 34.0
const LASER_SAFE_RING: float = 150.0
const LASER_DASH_RANGE: float = 320.0

# Movement / engage thresholds.
const MELEE_RANGE_BASE: float = 92.0
const MELEE_RANGE_MARGIN: float = 6.0
const SIDEARM_RANGE: float = 620.0
const EXEC_RANGE: float = 250.0
const KITE_RADIUS: float = 76.0
const KITE_RADIUS_BOSS: float = 120.0
const KITE_TOLERANCE_OUT: float = 26.0
const KITE_TOLERANCE_IN: float = 16.0
const ORBIT_FLIP_SEC: float = 2.2
const BOUNDARY_MARGIN: float = 140.0
const MOVE_AXIS_THRESHOLD: float = 0.25

# Intermission policy.
const LOW_HP_RATIO: float = 0.45
const SAN_CYBER_BIAS: float = 50.0
const TERMINAL_SUPPLY: String = "supply_cache"
const TERMINAL_CYBER_VAULT: String = "cyber_overclock_vault"
const TERMINAL_BLOOD_SACRIFICE: String = "blood_sacrifice"
const TERMINAL_KIND_REWARD: String = "reward_terminal"
const TERMINAL_KIND_SHOP: String = "black_market_shop"
const POOL_CYBER: String = "cyber"
const POOL_ELDRITCH: String = "eldritch"
const POOL_MIXED: String = "mixed"

const CYBER_CARD_ORDER: Array[String] = [
	"cyber_gunblade_core", "cyber_resonance_blade", "cyber_ammo_capacitor",
	"cyber_parry_arc", "cyber_iai_afterimage", "cyber_parry_prism", "cyber_unlock_drone",
]
const ABYSS_CARD_ORDER: Array[String] = [
	"eldritch_blood_lens", "eldritch_frenzy_synapse", "eldritch_flesh_siphon",
	"eldritch_shadow_thruster", "eldritch_tentacle", "eldritch_void_echo", "eldritch_whisper_frenzy",
]

var _game: Node = null
var _arena: CombatArena = null
var _player: PlayerActor = null

var _runs_target: int = DEFAULT_RUNS
var _runs_done: int = 0
var _strategy: String = DEFAULT_STRATEGY
var _max_sim_sec: float = DEFAULT_MAX_SIM_SEC
var _seed: int = 0
var _dev_telemetry: bool = false
var _run_sim_sec: float = 0.0
var _finished: bool = false
var _run_end_handled: bool = false
var _shop_done_wave: int = -1
var _orbit_sign: float = 1.0
var _orbit_flip_timer: float = ORBIT_FLIP_SEC
var _held: Dictionary = {}
var _profile_path: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	_parse_args()
	_prepare_profile()
	# 整进程来源标记：本工具驱动的每一局都记 source=bot，默认人类汇总会自动排除。
	RunTelemetry.source_override = RunTelemetry.SOURCE_BOT
	if _dev_telemetry:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DEV_TELEMETRY_PATH))
		RunTelemetry.path_override = DEV_TELEMETRY_PATH
	if _seed != 0:
		seed(_seed)
	_game = load(MAIN_SCENE_PATH).instantiate()
	add_child(_game)
	_arena = _game.arena
	_player = _arena.player
	_start_next_run()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--runs="):
			_runs_target = maxi(1, int(arg.trim_prefix("--runs=")))
		elif arg.begins_with("--strategy="):
			_strategy = arg.trim_prefix("--strategy=")
		elif arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--max-sim-sec="):
			_max_sim_sec = maxf(30.0, float(arg.trim_prefix("--max-sim-sec=")))
		elif arg == "--dev":
			_dev_telemetry = true


func _prepare_profile() -> void:
	_profile_path = "%s%d.cfg" % [BOT_PROFILE_PREFIX, OS.get_process_id()]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_profile_path))
	SaveManager.profile_path = _profile_path
	SaveManager.runs_started = 0
	SaveManager.runs_cleared = 0
	SaveManager.best_score = 0
	SaveManager.total_kills = 0
	SaveManager.total_parries = 0
	SaveManager.total_executions = 0
	SaveManager.stage_cleared = {}
	SaveManager.unlocked_relics = {}
	SaveManager.equipped_relic = ""
	SaveManager.equipped_melee = "cyber_katana"
	SaveManager.active_protocols.clear()
	SaveManager.tutorial_seen = {}
	SaveManager.combat_tutorial_completed = true
	SaveManager.assist_mode = false
	SaveManager.reduce_flash = false
	SaveManager.run_checkpoint = {}
	SaveManager.daily_best = {}


func _start_next_run() -> void:
	_clear_all_inputs()
	_run_end_handled = false
	_run_sim_sec = 0.0
	_shop_done_wave = -1
	_orbit_sign = 1.0
	_orbit_flip_timer = ORBIT_FLIP_SEC
	_game._start_run(_game.RUN_MODE_STANDARD, true)


func _process(delta: float) -> void:
	if _finished or _game == null:
		return
	_run_sim_sec += delta
	if _run_sim_sec > _max_sim_sec:
		print("[bot] TIMEOUT after %.1fs (wave=%d state=%d)" % [_run_sim_sec, _arena.director.wave_number, int(_game.state)])
		_finish(2)
		return
	_release_pulses()
	match _game.state:
		MainScript.GameState.PLAYING:
			_process_playing(delta)
		MainScript.GameState.LEVEL_UP:
			_clear_holds()
			_handle_level_up()
		MainScript.GameState.SHOP:
			_clear_holds()
			_handle_shop()
		MainScript.GameState.GAME_OVER:
			_clear_holds()
			_handle_game_over()
		_:
			_clear_holds()


func _process_playing(delta: float) -> void:
	if _arena.director.state == RunDirector.StageState.TERMINAL_CHOICE:
		_clear_holds()
		_handle_intermission()
		return
	_step_combat(delta)


# --- Input helpers ---

func _release_pulses() -> void:
	for action in PULSE_ACTIONS:
		Input.action_release(action)


func _set_hold(action: String, want: bool) -> void:
	if bool(_held.get(action, false)) == want:
		return
	_held[action] = want
	if want:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _clear_holds() -> void:
	for action in _held.keys():
		Input.action_release(action)
	_held.clear()


func _clear_all_inputs() -> void:
	_clear_holds()
	_release_pulses()


func _apply_move(mv: Vector2) -> void:
	_set_hold(ACT_MOVE_LEFT, mv.x < -MOVE_AXIS_THRESHOLD)
	_set_hold(ACT_MOVE_RIGHT, mv.x > MOVE_AXIS_THRESHOLD)
	_set_hold(ACT_MOVE_UP, mv.y < -MOVE_AXIS_THRESHOLD)
	_set_hold(ACT_MOVE_DOWN, mv.y > MOVE_AXIS_THRESHOLD)


# --- Meta states (cards / shop / inter-wave terminals) ---

func _handle_level_up() -> void:
	if float(_game._levelup_lock_timer) > 0.0:
		return
	var choices: Array = _game._current_choices
	if choices.is_empty():
		return
	_game._on_upgrade_chosen(_pick_card(choices))


func _pick_card(choices: Array) -> Dictionary:
	for card_id in _card_order():
		for choice in choices:
			if str(choice.get("id", "")) == card_id:
				return choice
	return choices[0]


func _card_order() -> Array[String]:
	if _strategy == STRATEGY_CYBER:
		return CYBER_CARD_ORDER
	if _strategy == STRATEGY_ABYSS:
		return ABYSS_CARD_ORDER
	return CYBER_CARD_ORDER if _player.san >= SAN_CYBER_BIAS else ABYSS_CARD_ORDER


func _handle_shop() -> void:
	var shop = _arena.shop_mgr
	for i in range(shop.shelf.size()):
		var offer: Dictionary = shop.shelf[i]
		if bool(offer.get("sold", false)):
			continue
		if int(offer.get("price", 0)) > int(shop.abyss_credits):
			continue
		_game._on_shop_buy_offer(i)
	if _game.hud.shop_modal.is_open():
		_game.hud.shop_modal.close()
	elif _game.state == MainScript.GameState.SHOP:
		_game._on_shop_closed()


func _handle_intermission() -> void:
	var wave: int = _arena.director.wave_number
	var shop_ready: bool = _shop_done_wave != wave and _arena.shop_mgr.abyss_credits > 0
	var shop_term: RoomInteractable = _find_interactable(TERMINAL_KIND_SHOP) if shop_ready else null
	var target: RoomInteractable = shop_term if shop_term != null else _pick_reward_terminal()
	if target == null:
		return
	_teleport_to(target.pos2d)
	if _arena._nearest_interactable != target:
		return
	var interacted: bool = _arena.try_interact()
	if interacted and target.kind == TERMINAL_KIND_SHOP:
		_shop_done_wave = wave


func _pick_reward_terminal() -> RoomInteractable:
	var terms: Array[RoomInteractable] = []
	for it in _arena._interactables:
		if is_instance_valid(it) and not it.consumed and it.kind == TERMINAL_KIND_REWARD:
			terms.append(it)
	if terms.is_empty():
		return null
	var hp_ratio: float = _player.hp / maxf(_player.max_hp, 1.0)
	var supply: RoomInteractable = _find_terminal_by_id(terms, TERMINAL_SUPPLY)
	if hp_ratio < LOW_HP_RATIO and supply != null:
		return supply
	return _pick_terminal_by_strategy(terms, hp_ratio)


func _pick_terminal_by_strategy(terms: Array[RoomInteractable], hp_ratio: float) -> RoomInteractable:
	match _strategy:
		STRATEGY_CYBER:
			return _pick_route_terminal(terms, TERMINAL_CYBER_VAULT, POOL_CYBER, hp_ratio)
		STRATEGY_ABYSS:
			return _pick_route_terminal(terms, TERMINAL_BLOOD_SACRIFICE, POOL_ELDRITCH, hp_ratio)
		_:
			return _pick_auto_terminal(terms)


func _pick_route_terminal(terms: Array[RoomInteractable], vault_id: String, pool_mode: String, hp_ratio: float) -> RoomInteractable:
	var vault: RoomInteractable = _find_terminal_by_id(terms, vault_id)
	if vault != null and hp_ratio > LOW_HP_RATIO:
		return vault
	var pooled: RoomInteractable = _find_terminal_by_pool(terms, pool_mode)
	return pooled if pooled != null else terms[0]


func _pick_auto_terminal(terms: Array[RoomInteractable]) -> RoomInteractable:
	var preferred_pool: String = POOL_MIXED if _player.get_san_route() == PlayerActor.SanRoute.LIMINAL else POOL_CYBER
	if _player.is_abyss_frenzy():
		preferred_pool = POOL_ELDRITCH
	var first: RoomInteractable = _find_terminal_by_pool(terms, preferred_pool)
	var fallback: RoomInteractable = _find_terminal_by_pool(terms, POOL_CYBER)
	if first != null:
		return first
	return fallback if fallback != null else terms[0]


func _find_terminal_by_id(terms: Array[RoomInteractable], terminal_id: String) -> RoomInteractable:
	for it in terms:
		if str(it.payload.get("terminal_id", "")) == terminal_id:
			return it
	return null


func _find_terminal_by_pool(terms: Array[RoomInteractable], pool_mode: String) -> RoomInteractable:
	for it in terms:
		if str(it.payload.get("pool_mode", "")) == pool_mode:
			return it
	return null


func _find_interactable(kind: String) -> RoomInteractable:
	for it in _arena._interactables:
		if is_instance_valid(it) and not it.consumed and it.kind == kind:
			return it
	return null


func _teleport_to(pos: Vector2) -> void:
	_player.pos2d = pos
	_player.position = Arena3DStage.to_world(pos, 0.0)


func _handle_game_over() -> void:
	if _run_end_handled:
		return
	_run_end_handled = true
	var summary: Dictionary = SaveManager.last_run_summary
	print("[bot] run %d/%d: victory=%s wave=%s route=%s elapsed=%.1fs combat=%.1fs survival=%.1fs sim=%.1fs kills=%s parries=%s execs=%s score=%s" % [
		_runs_done + 1, _runs_target,
		str(summary.get("victory", false)),
		str(summary.get("wave_reached", 0)),
		str(summary.get("route", "?")),
		float(summary.get("elapsed", 0.0)),
		float(summary.get("combat_sec", 0.0)),
		float(summary.get("survival_sec", 0.0)),
		_run_sim_sec,
		str(summary.get("kills", 0)),
		str(summary.get("parries", 0)),
		str(summary.get("executions", 0)),
		str(summary.get("final_score", 0)),
	])
	_runs_done += 1
	if _runs_done < _runs_target:
		_start_next_run()
		return
	_finish(0)


func _finish(code: int) -> void:
	_finished = true
	_clear_all_inputs()
	if _profile_path != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_profile_path))
	print("[bot] finished %d run(s), exit=%d" % [_runs_done, code])
	get_tree().quit(code)


# --- Combat ---

func _step_combat(delta: float) -> void:
	_orbit_flip_timer -= delta
	if _orbit_flip_timer <= 0.0:
		_orbit_flip_timer = ORBIT_FLIP_SEC
		_orbit_sign = -_orbit_sign
	var p: Vector2 = _player.pos2d
	var enemies: Array[EnemyActor] = _live_enemies()
	if enemies.is_empty():
		_apply_move(Vector2.ZERO)
		_set_hold(ACT_SIDEARM, false)
		return
	var nearest: Dictionary = _nearest_enemy(p, enemies)
	var target: EnemyActor = nearest["enemy"]
	var dist: float = float(nearest["dist"])
	var threat: Dictionary = _threat_step(p, enemies)
	var move: Vector2 = _desired_move(p, target, dist)
	if (threat["move"] as Vector2).length_squared() > 0.01:
		move = threat["move"]
	_apply_move(_steer_inside_bounds(p, move))
	_apply_combat_actions(p, target, dist, threat)


func _apply_combat_actions(p: Vector2, target: EnemyActor, dist: float, threat: Dictionary) -> void:
	var wants_guard: bool = bool(threat["guard"])
	if wants_guard and _player._parry_cooldown_timer <= 0.0 and _player._parry_window_timer <= 0.0:
		Input.action_press(ACT_GUARD)
	var dash_dir: Vector2 = threat["dash"]
	if dash_dir.length_squared() > 0.01 and not _player.is_dashing() and _arena._hitstop_timer <= 0.0:
		_player.try_phase_dash(dash_dir, _arena)
	_set_hold(ACT_SIDEARM, dist <= SIDEARM_RANGE and _player.sidearm_ammo > 0.0)
	if dist <= MELEE_RANGE_BASE + target.radius + MELEE_RANGE_MARGIN:
		_player.queue_melee_attack()
	if _player._exec_anim_timer <= 0.0 and _arena.find_executable_target(p, _player.aim_dir, EXEC_RANGE) != null:
		Input.action_press(ACT_EXECUTE)
	if _player.overdrive_meter >= 100.0 and not _player.is_overdrive():
		Input.action_press(ACT_OVERDRIVE)


func _live_enemies() -> Array[EnemyActor]:
	var out: Array[EnemyActor] = []
	for e in _arena._enemies:
		if is_instance_valid(e) and e.hp > 0.0:
			out.append(e)
	return out


func _nearest_enemy(p: Vector2, enemies: Array[EnemyActor]) -> Dictionary:
	var best: EnemyActor = enemies[0]
	var best_d: float = INF
	for e in enemies:
		if e.is_launched_bomb:
			continue
		var d: float = p.distance_to(e.pos2d)
		if d < best_d:
			best_d = d
			best = e
	if best_d == INF:
		best_d = p.distance_to(best.pos2d)
	return {"enemy": best, "dist": best_d}


func _desired_move(p: Vector2, target: EnemyActor, dist: float) -> Vector2:
	var to_t: Vector2 = target.pos2d - p
	var dir: Vector2 = to_t.normalized() if dist > 1.0 else Vector2.RIGHT
	var desired_r: float = KITE_RADIUS_BOSS if target.is_boss else KITE_RADIUS
	var radial: float = 0.0
	if dist > desired_r + KITE_TOLERANCE_OUT:
		radial = 1.0
	elif dist < desired_r - KITE_TOLERANCE_IN:
		radial = -1.0
	var tangent: Vector2 = dir.orthogonal() * _orbit_sign
	return (dir * radial + tangent * 0.9).normalized()


func _steer_inside_bounds(p: Vector2, mv: Vector2) -> Vector2:
	var half: Vector2 = _arena.stage.current_half_size if _arena.stage != null else GameData.ARENA_HALF_SIZE
	var x: float = mv.x
	var y: float = mv.y
	if absf(p.x) > half.x - BOUNDARY_MARGIN:
		x -= signf(p.x)
	if absf(p.y) > half.y - BOUNDARY_MARGIN:
		y -= signf(p.y)
	var out: Vector2 = Vector2(x, y)
	return out.normalized() if out.length_squared() > 0.01 else mv


# --- Threat evaluation ---

func _empty_threat() -> Dictionary:
	return {"move": Vector2.ZERO, "guard": false, "dash": Vector2.ZERO}


func _threat_step(p: Vector2, enemies: Array[EnemyActor]) -> Dictionary:
	var out: Dictionary = _empty_threat()
	for part in [_projectile_threat(p), _enemy_telegraph_threat(p, enemies), _laser_threat(p), _hazard_threat(p)]:
		_merge_threat(out, part as Dictionary)
	return out


func _merge_threat(out: Dictionary, part: Dictionary) -> void:
	var part_move: Vector2 = part["move"]
	var part_dash: Vector2 = part["dash"]
	out["move"] = part_move if part_move.length_squared() > 0.01 else out["move"]
	out["guard"] = bool(out["guard"]) or bool(part["guard"])
	out["dash"] = part_dash if part_dash.length_squared() > 0.01 else out["dash"]


func _hazard_threat(p: Vector2) -> Dictionary:
	var out: Dictionary = _empty_threat()
	for hz in _arena._hazards:
		if not is_instance_valid(hz):
			continue
		var rel: Vector2 = p - hz.pos2d
		var d: float = rel.length()
		if d > hz.radius + HAZARD_MARGIN:
			continue
		var esc: Vector2 = rel / maxf(d, 0.001) if d > 1.0 else _center_dir(p)
		out["move"] = esc
		if hz.elapsed >= hz.delay - HAZARD_DASH_LEAD:
			out["dash"] = esc
	return out


func _center_dir(p: Vector2) -> Vector2:
	return -p.normalized() if p.length_squared() > 1.0 else Vector2.RIGHT


func _laser_threat(p: Vector2) -> Dictionary:
	var out: Dictionary = _empty_threat()
	var boss: Node = _arena._boss_ref
	if boss == null or not is_instance_valid(boss) or not boss.has_method("is_laser_active"):
		return out
	if not bool(boss.call("is_laser_active")):
		return out
	var boss_pos: Vector2 = boss.get("pos2d")
	var center_ang: float = float(boss.get("_laser_center_angle"))
	var safe_pos: Vector2 = boss_pos + Vector2.from_angle(center_ang + PI) * LASER_SAFE_RING
	var to_safe: Vector2 = safe_pos - p
	var safe_dir: Vector2 = to_safe.normalized() if to_safe.length() > 1.0 else Vector2.RIGHT
	out["move"] = safe_dir
	if bool(boss.call("is_laser_lethal")) and p.distance_to(boss_pos) < LASER_DASH_RANGE:
		out["dash"] = safe_dir
	return out


func _enemy_telegraph_threat(p: Vector2, enemies: Array[EnemyActor]) -> Dictionary:
	var out: Dictionary = _empty_threat()
	for e in enemies:
		if not is_instance_valid(e) or e.is_launched_bomb:
			continue
		var rel: Vector2 = p - e.pos2d
		var d: float = rel.length()
		_apply_enemy_telegraph(out, e, d, -rel, rel / maxf(d, 0.001) if d > 1.0 else _center_dir(p))
	return out


func _apply_enemy_telegraph(out: Dictionary, e: EnemyActor, d: float, toward_threat: Vector2, away: Vector2) -> void:
	if e.telegraph_kind == "boss_abyss_charge":
		_apply_charge_evade(out, e, toward_threat)
		return
	if e.lunge_timer > 0.0 and not e.lunge_hit_done and d <= LUNGE_PARRY_DIST:
		if e.lunge_parryable and _player.is_in_front_guard_arc(toward_threat):
			out["guard"] = true
		elif not e.lunge_parryable:
			out["move"] = away
			out["dash"] = away
		return
	if e.telegraph_timer <= 0.0 or e.telegraph_ranged:
		return
	match _telegraph_class(e.telegraph_kind):
		"gold":
			var reach: float = PARRY_BOSS_SWEEP_REACH if e.telegraph_kind == "boss_tentacle_sweep" else PARRY_MELEE_REACH + e.radius
			_apply_gold_window(out, d <= reach, e.telegraph_timer <= PARRY_FLASH_LEAD, toward_threat, away)
		"red":
			_apply_red_telegraph(out, e, d, away)
		"corridor":
			if e.telegraph_timer <= CORRIDOR_DODGE_LEAD:
				out["move"] = away.orthogonal() * _orbit_sign
		_:
			pass


func _telegraph_class(kind: String) -> String:
	if kind == "parryable" or kind == "boss_tentacle_sweep":
		return "gold"
	if kind == "unblockable" or kind == "boss_void_slam" or kind == "boss_abyss_charge":
		return "red"
	if kind == "boss_corridor_rift":
		return "corridor"
	return "other"


func _apply_gold_window(out: Dictionary, in_reach: bool, in_flash_beat: bool, toward_threat: Vector2, away: Vector2) -> void:
	if not in_reach or not in_flash_beat:
		return
	if _player.is_in_front_guard_arc(toward_threat):
		out["guard"] = true
		return
	out["move"] = away
	out["dash"] = away


## 深渊冲锋是直线突进：横向走位并在突进前冲刺，别沿冲锋轴线后退。
func _apply_charge_evade(out: Dictionary, e: EnemyActor, toward_threat: Vector2) -> void:
	var charge_dir: Vector2 = e.lunge_dir if e.lunge_dir.length_squared() > 0.001 else toward_threat
	var side: Vector2 = charge_dir.orthogonal() * _orbit_sign
	if e.lunge_timer > 0.0:
		out["move"] = side
		if not e.lunge_hit_done:
			out["dash"] = side
		return
	if e.telegraph_timer > 0.0 and e.telegraph_timer <= 0.34:
		out["move"] = side
		if e.telegraph_timer <= 0.26:
			out["dash"] = side


func _apply_red_telegraph(out: Dictionary, e: EnemyActor, d: float, away: Vector2) -> void:
	if e.is_boss:
		if d <= BOSS_RED_REACH and e.telegraph_timer <= BOSS_RED_DODGE_LEAD:
			out["move"] = away
			if e.telegraph_timer <= BOSS_RED_DASH_LEAD and d <= BOSS_DODGE_DIST:
				out["dash"] = away
		return
	if d <= MELEE_RED_REACH_ADD + e.radius and e.telegraph_timer <= MELEE_RED_DODGE_LEAD:
		out["move"] = away
		if e.telegraph_timer <= MELEE_RED_DASH_LEAD:
			out["dash"] = away


func _projectile_threat(p: Vector2) -> Dictionary:
	var out: Dictionary = _empty_threat()
	for pr in _arena._projectiles:
		if not is_instance_valid(pr) or pr.is_player:
			continue
		_apply_projectile_threat(out, p, pr)
	return out


func _apply_projectile_threat(out: Dictionary, p: Vector2, pr: Projectile) -> void:
	var rel: Vector2 = p - pr.pos2d
	var d: float = rel.length()
	var spd: float = pr.velocity.length()
	if d > PROJ_LOOKAHEAD_DIST or spd < 1.0 or pr.velocity.dot(rel) <= 0.0:
		return
	var t_hit: float = d / spd
	if t_hit <= PROJ_PARRY_TIME and pr.parryable and _player.is_in_front_guard_arc(-rel):
		if _player._parry_cooldown_timer <= 0.0 and _player._parry_window_timer <= 0.0:
			out["guard"] = true
		return
	if t_hit > PROJ_DODGE_TIME:
		return
	var perp: Vector2 = (pr.velocity / spd).orthogonal()
	if perp.dot(rel) < 0.0:
		perp = -perp
	out["move"] = perp
	if d <= PROJ_DASH_DIST:
		out["dash"] = perp
