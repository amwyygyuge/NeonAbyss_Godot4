extends Node

## 训练舱课目状态机回归：事件错配不推进、连斩三次才前进、四课全通才结束。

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

	print("TUTORIAL SEQUENCE: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
