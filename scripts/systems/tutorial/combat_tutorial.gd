class_name CombatTutorial
extends Node

## 训练舱导演：负责课目切换、机偶复位、提示与通关广播。
## 具体战斗事件由 CombatArena 在弹反/闪避/处决成功时转发；「按早/按晚/朝向/距离」
## 这类失败归因由本节点观测机偶前摇与玩家格挡窗的真实时刻推断，
## 提示只在出手瞬间给一次，避免教学刷屏。

signal step_changed(step: int, total: int, title: String, prompt: String)
signal hint_requested(text: String)
signal completed()

const TutorialFeedback = preload("res://scripts/systems/tutorial/tutorial_feedback.gd")

const DUMMY_AHEAD: Vector2 = Vector2(0.0, -190.0)
const STEP_DELAY: float = 1.1
## 处决课目：锁环亮起多久后才提示 [U]，给玩家先看清目标的时间。
const EXEC_READY_DELAY: float = 0.30
## 处决课目：亮环后仍站在射程外的提示延迟。
const EXEC_FAR_DELAY: float = 1.10

var sequence: TutorialSequence = TutorialSequence.new()
var arena: CombatArena = null
var dummy: EnemyActor = null
var active: bool = false

var _advance_timer: float = 0.0
var _pending_advance: bool = false

# --- 观测时钟：机偶前摇、突进、玩家格挡窗的边沿时间（训练世界时间）---
var _time: float = 0.0
var _prev_telegraph: float = 0.0
var _prev_lunge: float = 0.0
var _prev_hit_done: bool = true
var _prev_window: bool = false
var _prev_dashing: bool = false
var _prev_staggered: bool = false

var _attack_active: bool = false
var _attack_kind: String = ""
var _attack_at: float = -1.0
var _telegraph_duration: float = 0.0
var _flash_at: float = -1.0
var _strike_at: float = -1.0
var _attack_closed_at: float = -1.0
var _flash_seen: bool = false
var _parried_this_attack: bool = false

var _press_at: float = -1.0
var _press_window: float = 0.0
var _press_front: bool = true
var _press_dist: float = 0.0
var _press_pending: bool = false

var _feedback_shown: int = 0
var _feedback_at: float = -1000.0
var _cycle_used: bool = false
var _exec_hinted: bool = false
var _exec_far_hinted: bool = false
var _staggered_at: float = -1.0


func begin(p_arena: CombatArena, p_dummy: EnemyActor) -> void:
	arena = p_arena
	dummy = p_dummy
	active = true
	_pending_advance = false
	_time = 0.0
	if dummy != null and not dummy.hit_received.is_connected(_on_dummy_hit):
		dummy.hit_received.connect(_on_dummy_hit)
	_start_current_lesson()


func is_active() -> bool:
	return active


func step(delta: float) -> void:
	if not active:
		return
	_time += delta
	_observe()
	if not _pending_advance:
		return
	_advance_timer -= delta
	if _advance_timer > 0.0:
		return
	_pending_advance = false
	_start_current_lesson()


func notify_parried() -> void:
	if not active or _pending_advance:
		return
	_parried_this_attack = true
	_press_pending = false
	if sequence.record("parry"):
		_finish_current_lesson()


func notify_dodged() -> void:
	if not active or _pending_advance:
		return
	if dummy == null or not is_instance_valid(dummy) or not dummy.is_training_threat_active():
		return
	if sequence.is_complete():
		return
	var code: String = TutorialFeedback.judge_dodge_press(
		dummy.telegraph_timer,
		dummy.lunge_timer > 0.0,
		dummy.lunge_hit_done and dummy.lunge_timer > 0.0
	)
	if code == TutorialFeedback.CODE_DODGE_OK:
		if sequence.record("dodge"):
			_finish_current_lesson()
		return
	if _is_lesson("dodge"):
		_push_hint(code, true)


func notify_executed() -> void:
	if not active or _pending_advance:
		return
	_exec_hinted = true
	if sequence.record("execute"):
		_finish_current_lesson()


func abort() -> void:
	if dummy != null and is_instance_valid(dummy) and dummy.hit_received.is_connected(_on_dummy_hit):
		dummy.hit_received.disconnect(_on_dummy_hit)
	active = false
	_pending_advance = false


func _start_current_lesson() -> void:
	if not active or sequence.is_complete():
		return
	var lesson: Dictionary = sequence.current_lesson()
	_feedback_shown = 0
	_cycle_used = false
	_press_pending = false
	_press_at = -1.0
	_parried_this_attack = false
	_exec_hinted = false
	_exec_far_hinted = false
	_staggered_at = -1.0
	_attack_active = false
	_flash_seen = false
	_flash_at = -1.0
	_strike_at = -1.0
	_attack_closed_at = -1.0
	_restore_player()
	if dummy != null and is_instance_valid(dummy):
		var spawn_pos: Vector2 = arena.player.pos2d + DUMMY_AHEAD
		spawn_pos = arena.stage.resolve_obstacle_push(spawn_pos, dummy.radius)
		dummy.setup_training(
			str(lesson["id"]),
			spawn_pos,
			float(lesson["dummy_hp"]),
			float(lesson["dummy_stagger"])
		)
	_sync_observed_state()
	step_changed.emit(
		sequence.step_number(),
		sequence.total_steps(),
		str(lesson["title"]),
		str(lesson["prompt"])
	)


func _on_dummy_hit(amount: float) -> void:
	if amount > 0.0:
		_try_event("hit")


func _try_event(event: String) -> void:
	if not active or _pending_advance:
		return
	if not sequence.record(event):
		return
	_finish_current_lesson()


func _finish_current_lesson() -> void:
	if arena != null and arena.vfx != null:
		arena.vfx.spawn_text(arena.player.pos2d + Vector2(0.0, -52.0), "训练达成", GameData.COLOR_GOLD, true)
		arena.vfx.spawn_ring(arena.player.pos2d, 8.0, 72.0, GameData.COLOR_GOLD, 0.28, 3.5)
	AudioSfx.play("stagger_break", 0.04, 0.0)
	_restore_player()
	if sequence.is_complete():
		active = false
		_pending_advance = false
		if dummy != null and is_instance_valid(dummy):
			dummy.set_training_passive()
		_sync_observed_state()
		completed.emit()
		return
	if dummy != null and is_instance_valid(dummy):
		dummy.set_training_passive()
	_sync_observed_state()
	_pending_advance = true
	_advance_timer = STEP_DELAY


## --- 时机观测：把「机偶前摇 / 白闪 / 突进 / 命中」和「玩家格挡窗」对齐到同一时钟 ---

func _observe() -> void:
	if arena == null or arena.player == null or dummy == null or not is_instance_valid(dummy):
		return
	var player: PlayerActor = arena.player
	var to_dummy: Vector2 = dummy.pos2d - player.pos2d
	var dist: float = to_dummy.length()
	var reach: float = EnemyActor.PARRY_FLASH_REACH + dummy.radius
	var tele: float = dummy.telegraph_timer
	var lunge: float = dummy.lunge_timer
	var hit_done: bool = dummy.lunge_hit_done

	# 1. 新前摇：每次出手重置一次判定与提示额度
	if tele > 0.0 and _prev_telegraph <= 0.0:
		_attack_active = true
		_attack_kind = dummy.telegraph_kind
		_attack_at = _time
		_telegraph_duration = dummy.telegraph_duration
		_flash_seen = false
		_flash_at = -1.0
		_strike_at = -1.0
		_attack_closed_at = -1.0
		_press_at = -1.0
		_press_pending = false
		_parried_this_attack = false
		_cycle_used = false

	if not _parried_this_attack:
		# 2. 金招最后 0.14s 白闪拍点
		var in_flash_beat: bool = tele > 0.0 and dummy.telegraph_kind == "parryable" and tele <= EnemyActor.PARRY_FLASH_LEAD
		if in_flash_beat and not _flash_seen:
			_flash_seen = true
			_flash_at = _time
		# 3. 前摇结束 → 突进出招
		if _prev_telegraph > 0.0 and tele <= 0.0:
			_strike_at = _time
		# 4. 突进命中玩家：没弹反也没闪避，给一次「漏了」的提示
		if hit_done and not _prev_hit_done:
			_on_strike_landed()
		# 5. 突进结束，本轮出手关闭（之后的按键属于「太晚」）
		if _prev_lunge > 0.0 and lunge <= 0.0:
			_attack_active = false
			_attack_closed_at = _time
	elif _prev_lunge > 0.0:
		_attack_active = false
		_attack_closed_at = _time

	# 6. 玩家格挡窗边沿：白闪前按 / 白闪后按都在窗口关闭时归因
	var window_on: bool = player.is_parry_window_active()
	if window_on and not _prev_window:
		_note_guard_press(player, to_dummy, dist)
	elif not window_on and _prev_window:
		_close_guard_press(reach)

	# 7. 闪避课目：没有威胁时才按 [K] 属于「太晚」
	var dashing: bool = player.is_dashing()
	var late_dodge: bool = dashing and not _prev_dashing and not _attack_active and not _pending_advance
	late_dodge = late_dodge and _is_lesson("dodge") and _attack_closed_at >= 0.0
	if late_dodge and _time - _attack_closed_at <= TutorialFeedback.LATE_GRACE:
		_push_hint(TutorialFeedback.CODE_DODGE_LATE, true)

	# 8. 处决课目：锁环亮起 / 超距 / 消散
	var staggered: bool = dummy.is_staggered()
	if staggered and not _prev_staggered:
		_staggered_at = _time
		_exec_hinted = false
		_exec_far_hinted = false
		_cycle_used = false
	elif staggered and not _exec_hinted and not _pending_advance:
		var waited: float = _time - _staggered_at
		if dist > PlayerActor.EXEC_RANGE_BASE and waited >= EXEC_FAR_DELAY and not _exec_far_hinted:
			_exec_far_hinted = _push_hint(TutorialFeedback.CODE_EXEC_FAR, false)
		elif dist <= PlayerActor.EXEC_RANGE_BASE and waited >= EXEC_READY_DELAY:
			_exec_hinted = _push_hint(TutorialFeedback.CODE_EXEC_READY, false)
	elif not staggered and _prev_staggered and not _pending_advance and _is_lesson("execute") and _exec_hinted:
		_push_hint(TutorialFeedback.CODE_EXEC_LOST, false)

	_prev_telegraph = tele
	_prev_lunge = lunge
	_prev_hit_done = hit_done
	_prev_window = window_on
	_prev_dashing = dashing
	_prev_staggered = staggered


func _note_guard_press(player: PlayerActor, to_dummy: Vector2, dist: float) -> void:
	if not _is_lesson("parry"):
		return
	if not _attack_active:
		# 出手已经结束才补按：明确告诉玩家「晚了」，别让他以为是判定太严。
		if _attack_closed_at >= 0.0 and _time - _attack_closed_at <= TutorialFeedback.LATE_GRACE:
			if _attack_kind == "parryable" and _is_lesson("parry"):
				_push_hint(TutorialFeedback.CODE_PARRY_LATE, true)
		return
	_press_at = _time
	_press_window = player.get_parry_window()
	_press_front = player.is_in_front_guard_arc(to_dummy)
	_press_dist = dist
	_press_pending = true


func _close_guard_press(reach: float) -> void:
	if not _press_pending:
		return
	_press_pending = false
	if _parried_this_attack or not _attack_active or not _is_lesson("parry"):
		return
	var code: String = TutorialFeedback.judge_guard_press(
		_press_at,
		_press_window,
		_flash_time(),
		_strike_time(),
		_press_front,
		_press_dist,
		reach
	)
	_push_hint(code, true)


func _on_strike_landed() -> void:
	if _parried_this_attack:
		return
	if _press_pending:
		return
	if _is_lesson("parry"):
		# 一直按着 [L] 只会变成普通格挡：白闪闪起必须重新按一下才会开弹反窗。
		var holding: bool = arena != null and arena.player != null and arena.player.is_guarding()
		_push_hint(TutorialFeedback.CODE_PARRY_HOLDING if holding else TutorialFeedback.CODE_PARRY_MISSED, true)
	elif _is_lesson("dodge"):
		_push_hint(TutorialFeedback.CODE_DODGE_MISSED, true)
	if arena != null and arena.vfx != null and arena.player != null:
		arena.vfx.spawn_impact_star(arena.player.pos2d, GameData.COLOR_ABYSS_CRIMSON, 0.85, 0.07)


func _flash_time() -> float:
	if _flash_at >= 0.0:
		return _flash_at
	if _attack_at < 0.0:
		return -1.0
	return _attack_at + _telegraph_duration - EnemyActor.PARRY_FLASH_LEAD


func _strike_time() -> float:
	if _strike_at >= 0.0:
		return _strike_at
	if _attack_at < 0.0:
		return -1.0
	return _attack_at + _telegraph_duration


func _is_lesson(lesson_id: String) -> bool:
	return not sequence.is_complete() and str(sequence.current_lesson()["id"]) == lesson_id


## 返回是否真的提示了：处决课目据此确认「已经点过 [U]」，避免被节流吃掉后不再补。
func _push_hint(code: String, consume_cycle: bool) -> bool:
	if code == "" or not active or _pending_advance:
		return false
	if not TutorialFeedback.allows_feedback(_feedback_shown, consume_cycle and _cycle_used, _time, _feedback_at):
		return false
	var body: String = TutorialFeedback.text(code)
	if body == "":
		return false
	_feedback_shown += 1
	_feedback_at = _time
	if consume_cycle:
		_cycle_used = true
	hint_requested.emit(body)
	return true


func _restore_player() -> void:
	if arena == null or arena.player == null or arena.player.is_dead():
		return
	arena.player.heal(arena.player.max_hp)
	arena.player.add_guard_energy(arena.player.max_guard_energy)


func _sync_observed_state() -> void:
	if dummy == null or not is_instance_valid(dummy):
		return
	_prev_telegraph = dummy.telegraph_timer
	_prev_lunge = dummy.lunge_timer
	_prev_hit_done = dummy.lunge_hit_done
	_prev_staggered = dummy.is_staggered()
	if arena != null and arena.player != null:
		_prev_window = arena.player.is_parry_window_active()
		_prev_dashing = arena.player.is_dashing()
