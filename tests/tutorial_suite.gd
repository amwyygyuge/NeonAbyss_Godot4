extends Node

## 训练舱课目状态机 + 时机反馈回归：事件错配不推进、连斩三次才前进、四课全通才结束，
## 以及「按早 / 按晚 / 朝向 / 距离」归因与提示节流的边界值。

const TutorialFeedback = preload("res://scripts/systems/tutorial/tutorial_feedback.gd")
const SuiteTelemetry = preload("res://tests/suite_telemetry.gd")
const TEST_SAVE := "user://tutorial_isolated.cfg"

var checks: int = 0
var failures: Array[String] = []


func _ready() -> void:
	SuiteTelemetry.isolate()
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: " + label)


func _run() -> void:
	_test_sequence()
	_test_prompts()
	_test_parry_attribution()
	_test_dodge_attribution()
	_test_feedback_text()
	_test_feedback_throttle()
	_test_timing_invariants()
	await _test_first_run()

	print("TUTORIAL SEQUENCE: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func _test_first_run() -> void:
	SaveManager.profile_path = TEST_SAVE
	SaveManager.combat_tutorial_completed = false
	SaveManager.combat_tutorial_skipped = false
	SaveManager.first_standard_pending = false
	SaveManager.tutorial_seen.clear()
	SaveManager.active_protocols.clear()
	SaveManager.equipped_relic = ""
	SaveManager.runs_started = 0
	SaveManager.run_checkpoint.clear()
	var game: Node = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	var arena: CombatArena = game.arena
	game.set_process(false)
	arena.set_process(false)
	game._start_run(game.RUN_MODE_DAILY)
	check(arena.tutorial != null and game.hud._tutorial_panel.visible, "first challenge opens the training cabin")
	arena.coach.notice_telegraph(CoachDirector.KIND_GOLD, Vector2.ZERO)
	check(SaveManager.tutorial_seen.is_empty(), "training never consumes hidden combat prompts")
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_BACK
	back.pressed = true
	game._unhandled_input(back)
	game._unhandled_input(back)
	check(game._run_mode == game.RUN_MODE_DAILY and SaveManager.runs_started == 1, "controller skip enters the selected challenge exactly once")
	check(arena.player.overdrive_meter < 100.0, "daily challenge does not receive the first standard charge")
	SaveManager.combat_tutorial_skipped = false
	SaveManager.first_standard_pending = false
	SaveManager.load_profile()
	check(SaveManager.combat_tutorial_skipped and not SaveManager.combat_tutorial_completed and SaveManager.first_standard_pending, "skip persists separately from completion and reserves the standard opening")

	game._return_to_title()
	check(game.hud._training_btn.visible, "skipped training remains accessible from the title")
	SaveManager.store_run_checkpoint({"wave": 3})
	game.hud._training_btn.pressed.emit()
	var skip := InputEventKey.new()
	skip.keycode = KEY_R
	skip.pressed = true
	game._unhandled_input(skip)
	check(game.state == game.GameState.TITLE and SaveManager.has_run_checkpoint(), "leaving standalone practice preserves the checkpoint")
	game._start_run()
	check(arena.tutorial == null and arena.player.overdrive_meter == 100.0, "first standard run after skipping has full overdrive")
	_test_opening_fight(game, arena)
	game._start_run()
	check(arena.player.overdrive_meter < 100.0, "restart does not repeat the charge")
	arena._step_director(1.0)
	arena._step_director(1.0)
	var first: EnemyActor = arena._enemies[0]
	check(not first.add_stagger(float(GameData.PRIMARY_WEAPONS["cyber_katana"]["stagger_damage"])), "restart restores normal stagger resistance")

	game._return_to_title()
	game._start_tutorial()
	_finish_lessons(arena.tutorial)
	# 旧训练在这一帧结束，但玩家已回标题并再次进入。旧回调不能跳走。
	game._return_to_title()
	game._start_tutorial()
	await get_tree().process_frame
	check(arena.tutorial != null and arena.tutorial.is_active(), "a stale completion cannot end a newer practice session")
	_finish_lessons(arena.tutorial)
	await get_tree().process_frame
	check(game.state == game.GameState.TITLE and SaveManager.combat_tutorial_completed and not SaveManager.first_standard_pending, "completing replay records progress without rearming the charge")

	SaveManager.combat_tutorial_completed = false
	SaveManager.combat_tutorial_skipped = false
	var starts: int = SaveManager.runs_started
	game._start_run()
	_finish_lessons(arena.tutorial)
	game._unhandled_input(skip)
	await get_tree().process_frame
	check(SaveManager.combat_tutorial_completed and SaveManager.runs_started == starts + 1 and arena.player.overdrive_meter == 100.0, "completion wins over a same-frame skip and grants exactly one standard opening")
	game.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE + ".tmp"))


func _finish_lessons(session: CombatTutorial) -> void:
	for action in ["hit", "hit", "hit", "parry", "dodge"]:
		session.sequence.record(action)
	session.notify_executed()


func _test_opening_fight(game: Node, arena: CombatArena) -> void:
	arena._step_director(1.0)
	arena._step_director(1.0)
	var opener: EnemyActor = arena._enemies[0]
	var katana_hit: float = float(GameData.PRIMARY_WEAPONS["cyber_katana"]["stagger_damage"])
	check(opener.add_stagger(katana_hit) and not arena._enemies[1].add_stagger(katana_hit), "only the opening enemy breaks on one basic cut")
	arena._process(0.06)
	check(arena._slowmo_timer == 0.0 and not game.hud._opening_hint_visible, "far stagger and full charge alone never trigger a cue")
	opener.pos2d = arena.player.pos2d + Vector2.UP * 140.0
	arena._process(0.06)
	var slow: float = arena._slowmo_timer
	check(slow > 0.0 and game.hud._coach_label.text == CoachDirector.OPENING_EXECUTE, "entering execution range starts a brief slow motion and visible cue")
	arena._process(0.06)
	check(arena._slowmo_timer < slow, "the same target cannot renew slow motion every radar tick")
	opener.reset_stagger()
	arena._enemies[1].pos2d = arena.player.pos2d + Vector2.RIGHT * 140.0
	arena._process(0.06)
	game.hud.show_coach_hint("另一条提示")
	check(game.hud._coach_label.text == CoachDirector.OPENING_OVERDRIVE, "approaching pack prompts overdrive even when the execution was missed, with priority over ordinary hints")


func _test_sequence() -> void:
	var seq: TutorialSequence = TutorialSequence.new()
	check(seq.total_steps() == 4, "four tutorial lessons")
	check(str(seq.current_lesson()["id"]) == "attack", "starts with basic attack lesson")
	check(not seq.record("parry"), "wrong event never advances")
	check(not seq.record("hit"), "first hit is not enough")
	check(not seq.record("hit"), "second hit is not enough")
	check(seq.record("hit"), "third hit completes attack lesson")
	check(str(seq.current_lesson()["id"]) == "parry", "advances to parry lesson")

	check(not seq.record("hit"), "parry lesson ignores hits")
	check(seq.record("parry"), "parry completes parry lesson")
	check(str(seq.current_lesson()["id"]) == "dodge", "advances to dodge lesson")
	check(seq.record("dodge"), "dodge completes dodge lesson")
	check(str(seq.current_lesson()["id"]) == "execute", "advances to execute lesson")
	check(seq.record("execute"), "execute completes the tutorial")
	check(seq.is_complete(), "sequence reports completion")
	check(not seq.record("execute"), "completed sequence ignores further events")
	check(seq.step_number() == 4, "step number clamps at the last lesson")


func _test_prompts() -> void:
	var seq: TutorialSequence = TutorialSequence.new()
	var ids: PackedStringArray = PackedStringArray()
	var prompts: Dictionary = {}
	for lesson in TutorialSequence.LESSONS:
		var id: String = str(lesson["id"])
		ids.append(id)
		prompts[id] = str(lesson["prompt"])
		check(not str(lesson["title"]).is_empty(), "lesson %s has a title" % id)
		check(not str(lesson["prompt"]).is_empty(), "lesson %s has a prompt" % id)
	check(",".join(ids) == "attack,parry,dodge,execute", "lesson order stays attack → parry → dodge → execute")
	check(seq.current_lesson()["prompt"] == prompts["attack"], "current prompt tracks the first lesson")

	var parry: String = str(prompts["parry"])
	check(parry.contains("白闪") and parry.contains("[L]"), "parry prompt names the white flash beat and [L]")
	check(not parry.contains("按住"), "parry prompt never tells the player to hold the guard")

	var dodge: String = str(prompts["dodge"])
	check(dodge.contains("红条") and dodge.contains("[K]"), "dodge prompt names the crimson drop and [K]")
	check(dodge.contains("无敌"), "dodge prompt states the dash invulnerability")

	var execute: String = str(prompts["execute"])
	check(execute.contains("[J]") and execute.contains("[U]") and execute.contains("锁环"), "execute prompt names [J] to break and [U] on the lock ring")


func _test_parry_attribution() -> void:
	var reach: float = EnemyActor.PARRY_FLASH_REACH + 18.0

	# 白闪 1.00s 亮起、1.14s 出招，弹反窗 0.18s。
	var flash: float = 1.00
	var strike: float = 1.14
	var window: float = 0.18
	check(TutorialFeedback.judge_guard_press(0.98, window, flash, strike, true, 100.0, reach) == "", "pressing on the white flash never nags")
	check(TutorialFeedback.judge_guard_press(flash - window, window, flash, strike, true, 100.0, reach) == "", "window closing exactly on the flash still works")
	check(TutorialFeedback.judge_guard_press(0.70, window, flash, strike, true, 100.0, reach) == TutorialFeedback.CODE_PARRY_EARLY, "window that closes before the flash reports too early")
	check(TutorialFeedback.judge_guard_press(0.98, window, flash, strike, false, 100.0, reach) == TutorialFeedback.CODE_PARRY_FACING, "wrong facing outranks timing")
	check(TutorialFeedback.judge_guard_press(0.98, window, flash, strike, true, reach + 1.0, reach) == TutorialFeedback.CODE_PARRY_FAR, "out of flash reach reports too far")
	check(TutorialFeedback.judge_guard_press(0.98, window, flash, strike, true, reach, reach) == "", "exactly at reach is not reported as too far")
	check(TutorialFeedback.judge_guard_press(strike + 0.2, window, flash, strike, true, 100.0, reach) == TutorialFeedback.CODE_PARRY_LATE, "pressing after the strike reports too late")
	check(TutorialFeedback.judge_guard_press(strike + TutorialFeedback.LATE_GRACE + 0.01, window, flash, strike, true, 100.0, reach) == "", "stale presses long after the swing stay silent")
	check(TutorialFeedback.judge_guard_press(strike, window, flash, strike, true, 100.0, reach) == "", "pressing exactly on the strike is not scolded")


func _test_dodge_attribution() -> void:
	var ok: String = TutorialFeedback.CODE_DODGE_OK
	check(TutorialFeedback.judge_dodge_press(0.60, false, false) == TutorialFeedback.CODE_DODGE_EARLY, "dashing long before the crimson drop reports too early")
	check(TutorialFeedback.judge_dodge_press(TutorialFeedback.DODGE_EARLY_GRACE, false, false) == ok, "dashing at the grace boundary counts as a dodge")
	check(TutorialFeedback.judge_dodge_press(TutorialFeedback.DODGE_EARLY_GRACE + 0.01, false, false) == TutorialFeedback.CODE_DODGE_EARLY, "just outside the grace still reports too early")
	check(TutorialFeedback.judge_dodge_press(0.0, true, false) == ok, "dashing during the lunge counts as a dodge")
	check(TutorialFeedback.judge_dodge_press(0.0, true, true) == TutorialFeedback.CODE_DODGE_LATE, "dashing after the lunge already landed reports too late")
	check(TutorialFeedback.judge_dodge_press(0.0, false, false) == TutorialFeedback.CODE_DODGE_LATE, "dashing after the crimson window closes reports too late")


func _test_feedback_text() -> void:
	check(TutorialFeedback.text(TutorialFeedback.CODE_DODGE_OK) == "", "success codes stay silent")
	var parry_codes: Array[String] = [
		TutorialFeedback.CODE_PARRY_EARLY,
		TutorialFeedback.CODE_PARRY_LATE,
		TutorialFeedback.CODE_PARRY_FACING,
		TutorialFeedback.CODE_PARRY_FAR,
		TutorialFeedback.CODE_PARRY_MISSED,
		TutorialFeedback.CODE_PARRY_HOLDING,
	]
	for code in parry_codes:
		var body: String = TutorialFeedback.text(code)
		check(body.contains("[L]"), "%s tells the player to press [L]" % code)
	var dodge_codes: Array[String] = [
		TutorialFeedback.CODE_DODGE_EARLY,
		TutorialFeedback.CODE_DODGE_LATE,
		TutorialFeedback.CODE_DODGE_MISSED,
	]
	for code in dodge_codes:
		var body: String = TutorialFeedback.text(code)
		check(body.contains("[K]"), "%s tells the player to press [K]" % code)
	var exec_codes: Array[String] = [
		TutorialFeedback.CODE_EXEC_READY,
		TutorialFeedback.CODE_EXEC_FAR,
		TutorialFeedback.CODE_EXEC_LOST,
	]
	for code in exec_codes:
		var body: String = TutorialFeedback.text(code)
		check(body.contains("[U]"), "%s tells the player to press [U]" % code)
	check(TutorialFeedback.text("unknown_code") == "", "unknown feedback codes resolve to nothing")


func _test_feedback_throttle() -> void:
	var max_n: int = TutorialFeedback.MAX_FEEDBACK_PER_LESSON
	var cool: float = TutorialFeedback.FEEDBACK_COOLDOWN
	check(TutorialFeedback.allows_feedback(0, false, 10.0, -1000.0), "first failure of a lesson is always allowed")
	check(not TutorialFeedback.allows_feedback(1, true, 11.0, 10.0), "a second hint inside the same attack cycle is blocked")
	check(not TutorialFeedback.allows_feedback(1, false, 10.0 + cool * 0.5, 10.0), "hints respect the minimum interval")
	check(TutorialFeedback.allows_feedback(1, false, cool, 0.0), "a new attack cycle after the interval is allowed")
	check(not TutorialFeedback.allows_feedback(max_n, false, 100.0, 0.0), "per-lesson hint budget is capped")
	check(TutorialFeedback.allows_feedback(max_n - 1, false, 100.0, 0.0), "last hint of the budget still goes through")


func _test_timing_invariants() -> void:
	# 玩家在「白闪亮起」时按下，窗口必须覆盖真正出招的时刻，否则提示等于教错。
	check(PlayerActor.PARRY_WINDOW_BASE >= EnemyActor.PARRY_FLASH_LEAD, "base parry window covers the white flash lead")
	check(EnemyActor.PARRY_FLASH_LEAD > 0.0, "enemy exposes a positive white flash lead")
	# 红条提前量必须至少覆盖一次冲刺无敌，否则「按早了」也会被真的打中。
	check(TutorialFeedback.DODGE_EARLY_GRACE >= PlayerActor.PHASE_DASH_DURATION, "dodge grace covers one full dash invulnerability")
