class_name CombatTutorial
extends Node

## 训练舱导演：负责课目切换、机偶复位、提示与通关广播。
## 具体战斗事件由 CombatArena 在弹反/闪避/处决成功时转发。

signal step_changed(step: int, total: int, title: String, prompt: String)
signal completed()

const DUMMY_AHEAD: Vector2 = Vector2(0.0, -190.0)
const STEP_DELAY: float = 1.1

var sequence: TutorialSequence = TutorialSequence.new()
var arena: CombatArena = null
var dummy: EnemyActor = null
var active: bool = false

var _advance_timer: float = 0.0
var _pending_advance: bool = false


func begin(p_arena: CombatArena, p_dummy: EnemyActor) -> void:
	arena = p_arena
	dummy = p_dummy
	active = true
	_pending_advance = false
	if dummy != null and not dummy.hit_received.is_connected(_on_dummy_hit):
		dummy.hit_received.connect(_on_dummy_hit)
	_start_current_lesson()


func is_active() -> bool:
	return active


func step(delta: float) -> void:
	if not active or not _pending_advance:
		return
	_advance_timer -= delta
	if _advance_timer > 0.0:
		return
	_pending_advance = false
	_start_current_lesson()


func notify_parried() -> void:
	_try_event("parry")


func notify_dodged() -> void:
	if dummy != null and is_instance_valid(dummy) and dummy.is_training_threat_active():
		_try_event("dodge")


func notify_executed() -> void:
	_try_event("execute")


func abort() -> void:
	if dummy != null and is_instance_valid(dummy) and dummy.hit_received.is_connected(_on_dummy_hit):
		dummy.hit_received.disconnect(_on_dummy_hit)
	active = false
	_pending_advance = false


func _start_current_lesson() -> void:
	if not active or sequence.is_complete():
		return
	var lesson: Dictionary = sequence.current_lesson()
	if dummy != null and is_instance_valid(dummy):
		var spawn_pos: Vector2 = arena.player.pos2d + DUMMY_AHEAD
		spawn_pos = arena.stage.resolve_obstacle_push(spawn_pos, dummy.radius)
		dummy.setup_training(
			str(lesson["id"]),
			spawn_pos,
			float(lesson["dummy_hp"]),
			float(lesson["dummy_stagger"])
		)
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
	if sequence.is_complete():
		active = false
		if dummy != null and is_instance_valid(dummy):
			dummy.set_training_passive()
		completed.emit()
		return
	if dummy != null and is_instance_valid(dummy):
		dummy.set_training_passive()
	_pending_advance = true
	_advance_timer = STEP_DELAY
