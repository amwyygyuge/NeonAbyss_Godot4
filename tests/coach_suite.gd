extends Node

## 情境教学回归：一次触发、6 秒二次提示、成功解除、存档持久化与重置入口。

const SAVE := "user://coach_isolated.cfg"

var checks: int = 0
var failures: Array[String] = []
var hints: Array[String] = []
var coach: CoachDirector = null


func _ready() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: " + label)


func _run() -> void:
	SaveManager.profile_path = SAVE
	SaveManager.tutorial_seen.clear()
	SaveManager.save_profile()
	SaveManager.load_profile()
	check(SaveManager.tutorial_seen.is_empty(), "fresh profile has no tutorial reads")

	coach = CoachDirector.new()
	add_child(coach)
	coach.bind_seen(SaveManager.tutorial_seen)
	coach.hint_requested.connect(func(text: String) -> void: hints.append(text))

	# 1. 黄光：只提示一次，6 秒后二次提示且只补一次
	coach.notice_telegraph(CoachDirector.KIND_GOLD, Vector2.ZERO)
	check(hints.size() == 1 and hints[0] == str(CoachDirector.RULES["parry"]["text"]), "first gold telegraph hints parry")
	coach.notice_telegraph(CoachDirector.KIND_GOLD, Vector2.ZERO)
	check(hints.size() == 1, "repeat telegraph never re-hints")
	coach.step(CoachDirector.RETRY_DELAY + 0.1)
	check(hints.size() == 2 and hints[1] == str(CoachDirector.RULES["parry"]["retry"]), "unanswered hint retries once after 6s")
	coach.step(CoachDirector.RETRY_DELAY + 0.1)
	check(hints.size() == 2, "retry never repeats forever")
	check(bool(SaveManager.tutorial_seen.get("parry", false)), "firing a hint writes the read flag")

	# 2. 红光闪避：成功解除二次提示
	coach.notice_telegraph(CoachDirector.KIND_CRIMSON, Vector2.ZERO)
	var count: int = hints.size()
	coach.notice_success("dodge")
	coach.step(CoachDirector.RETRY_DELAY + 0.1)
	check(hints.size() == count, "success clears the pending retry")

	# 3. 失衡锁定提示 [U]
	coach.notice_executable()
	check(hints.size() == count + 1, "executable lock hints U")
	coach.notice_success("execute")
	coach.reset()

	# 4. 弹药耗尽 → 回弹解除
	coach.notice_ammo(0.0)
	count = hints.size()
	coach.notice_ammo(35.0)
	coach.step(CoachDirector.RETRY_DELAY + 0.1)
	check(hints.size() == count, "refilled ammo clears the retry")

	# 5. 井潮提示 + 已读表跨局生效
	coach.notice_pit_surge()
	check(bool(SaveManager.tutorial_seen.get("tide", false)), "pit surge marks itself read")
	count = hints.size()
	var fresh := CoachDirector.new()
	add_child(fresh)
	fresh.bind_seen(SaveManager.tutorial_seen)
	fresh.hint_requested.connect(func(text: String) -> void: hints.append(text))
	fresh.notice_telegraph(CoachDirector.KIND_GOLD, Vector2.ZERO)
	fresh.notice_pit_surge()
	check(hints.size() == count, "read rules stay silent on a later run")

	# 6. 重置入口让提示重新可触发
	SaveManager.reset_tutorial_seen()
	check(SaveManager.tutorial_seen.is_empty(), "reset clears every read flag")
	fresh.notice_telegraph(CoachDirector.KIND_GOLD, Vector2.ZERO)
	check(hints.size() == count + 1, "reset re-arms the hint")

	# 7. 开局基础提示只出一次，且没有二次催促
	fresh.notice_success("parry")
	var before_basics: int = hints.size()
	fresh.notice_run_start()
	check(hints.size() == before_basics + 1, "run start hints the basics")
	check(hints[before_basics] == str(CoachDirector.RULES["basics"]["text"]), "basics text matches the rule")
	fresh.notice_run_start()
	fresh.step(CoachDirector.RETRY_DELAY + 0.1)
	check(hints.size() == before_basics + 1, "basics never retries or repeats")

	_test_opening_priority(fresh)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + ".tmp"))
	print("COACH TUTORIAL: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func _test_opening_priority(fresh: CoachDirector) -> void:
	var opening: Array[String] = []
	fresh.opening_hint_changed.connect(func(text: String) -> void: opening.append(text))
	fresh.notice_executable()
	fresh.notice_success("execute")
	fresh.reset()
	var previous: int = hints.size()
	check(fresh.update_opening(true, true), "a first standard execution still slows time after a challenge read the normal hint")
	check(opening.back().contains("[U]") and opening.back().contains("[Y]"), "execution outranks a simultaneous burst and names both controls")
	fresh.notice_telegraph(CoachDirector.KIND_CRIMSON, Vector2.ZERO)
	check(hints.size() == previous and not fresh.is_seen("dodge"), "lower priority prompts cannot overwrite or consume an opening hint")
	check(not fresh.update_opening(false, false) and opening.back() == "", "losing range clears the action instead of queueing a stale burst")
	fresh.update_opening(false, true)
	check(opening.back().contains("[O]") and opening.back().contains("[B]"), "a nearby pack with charge prompts both overdrive controls")
	fresh.step(CoachDirector.OPENING_HOLD + 0.1)
	check(not fresh.update_opening(true, true) and opening.back() == "", "ignoring the hints neither repeats them nor retriggers slow motion")
	fresh.notice_telegraph(CoachDirector.KIND_CRIMSON, Vector2.ZERO)
	check(hints.size() == previous + 1, "ordinary coaching resumes after the opening window")

	fresh.reset()
	fresh.update_opening(false, true)
	fresh.update_opening(true, true)
	fresh.update_opening(false, true)
	check(opening.back() == CoachDirector.OPENING_OVERDRIVE, "an interrupted burst prompt resumes only if enemies are still close and charge is full")
