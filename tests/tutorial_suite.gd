extends Node

## 训练舱课目状态机 + 时机反馈回归：事件错配不推进、连斩三次才前进、四课全通才结束，
## 以及「按早 / 按晚 / 朝向 / 距离」归因与提示节流的边界值。

const TutorialFeedback = preload("res://scripts/systems/tutorial/tutorial_feedback.gd")

var checks: int = 0
var failures: Array[String] = []


func _ready() -> void:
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

	print("TUTORIAL SEQUENCE: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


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
