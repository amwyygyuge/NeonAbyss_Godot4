extends Node

## 第一章首领三幕回归：阈值、单向推进、能力开关与井潮节奏。
## 幕表是唯一调参入口，本套件同时守住「旧二阶段钩子不得复活已退役的弱点」。

const SAVE := "user://boss_acts_isolated.cfg"

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor


func _ready() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: " + label)


func _run() -> void:
	SaveManager.profile_path = SAVE
	SaveManager.stage_cleared.clear()
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game.set_process(false)
	arena.set_process(false)
	game._start_run()
	arena.set_process(false)

	# 1. 幕表：阈值边界与能力开关
	check(Ch1BossActs.index_for_ratio(1.0) == 0, "full hp sits in act 1")
	check(Ch1BossActs.index_for_ratio(0.71) == 0, "71% still act 1")
	check(Ch1BossActs.index_for_ratio(0.70) == 1, "70% enters act 2")
	check(Ch1BossActs.index_for_ratio(0.40) == 2, "40% enters act 3")
	check(not bool(Ch1BossActs.def_at(0)["laser_enabled"]), "act 1 locks the laser")
	check(bool(Ch1BossActs.def_at(1)["laser_enabled"]), "act 2 unlocks the laser")
	check(bool(Ch1BossActs.def_at(1)["eye_enabled"]) and not bool(Ch1BossActs.def_at(2)["eye_enabled"]), "eye lives only in act 2")
	check(Ch1BossActs.tide_interval_for_ratio(0.30) < Ch1BossActs.tide_interval_for_ratio(1.0), "act 3 tightens the tide")

	# 2. 状态机：单向、每幕只进入一次
	var machine := BossActMachine.new()
	check(machine.act_number() == 1, "machine starts at act 1")
	check(not machine.step(1.0), "act 1 boundary does not re-fire")
	check(machine.step(0.69) and machine.act_number() == 2, "act 2 fires once at the crossing")
	check(not machine.step(0.55), "act 2 does not re-fire")
	check(machine.step(0.20) and machine.act_number() == 3, "act 3 fires once")
	check(not machine.step(0.05) and machine.act_number() == 3, "act 3 stays latched")

	# 3. 首领：视觉二阶段与幕同阈值，信号不重复
	arena.director.state = RunDirector.StageState.BOSS_FIGHT
	arena._boss_triggered = false
	arena.force_spawn_boss()
	var boss: CthulhuBoss = arena._boss_ref as CthulhuBoss
	check(boss != null, "chapter boss subclass spawned")
	var seen: Array[int] = []
	boss.boss_act_changed.connect(func(act: int, _def: Dictionary) -> void: seen.append(act))
	check(is_equal_approx(boss.boss_phase_two_ratio, Ch1BossActs.PHASE_TWO_RATIO), "phase two shares the act threshold")
	boss.hp = boss.max_hp * 0.69
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.acts.act_number() == 2 and seen.has(2), "70% crossing enters act 2 and broadcasts")
	check(boss._boss_phase == 2, "visual phase two fires with act 2")
	boss.hp = boss.max_hp * 0.39
	boss.step_enemy(0.02, player.pos2d, 0.0, arena)
	check(boss.acts.act_number() == 3 and seen.has(3), "40% crossing enters act 3 and broadcasts")
	check(seen.size() == 2, "each act broadcasts exactly once")

	# 4. 章节机制：眼睛只在第二幕，第三幕永久退役
	var m: Ch1CthulhuMechanics = arena.mechanics.find_plugin("ch1_cthulhu") as Ch1CthulhuMechanics
	check(m != null, "chapter mechanics installed")
	m.reset()
	m.on_boss_act_changed(1, Ch1BossActs.def_at(0), boss, arena)
	check(not m.eye_active and not m._eye_retired, "act 1 never opens the eye")
	m.on_boss_act_changed(2, Ch1BossActs.def_at(1), boss, arena)
	check(m.eye_active, "act 2 opens the eye")
	m.on_boss_act_changed(3, Ch1BossActs.def_at(2), boss, arena)
	check(not m.eye_active and m._eye_retired, "act 3 retires the eye")
	m.on_boss_phase_changed(2, boss, arena)
	check(not m.eye_active, "legacy phase hook cannot revive a retired eye")
	check(m.tide_cooldown <= 4.2, "act 3 pulls the next tide inside 4.2s")

	game.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + ".tmp"))
	print("CH1 BOSS ACTS: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
