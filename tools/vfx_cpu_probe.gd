extends Node

## 无渲染 CPU 微基准：隔离 VFX spawn / step 的主线程成本。
## 用法：godot --headless --path . res://tools/vfx_cpu_probe.tscn
## 输出：CPU_JSON 一行

var game: Node = null
var arena: CombatArena = null


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game._start_run()
	arena = game.arena
	arena.director.state = RunDirector.StageState.TERMINAL_CHOICE
	arena.player.god_mode = true
	await get_tree().process_frame
	var vfx: Vfx3DLayer = arena.vfx
	var report: Dictionary = {}
	report["spawn_ring_us"] = _measure(500, func() -> void: vfx.spawn_ring(Vector2.ZERO, 6.0, 40.0, GameData.COLOR_CYBER_CYAN, 0.2, 1.0))
	report["spawn_vertical_ring_us"] = _measure(500, func() -> void: vfx.spawn_vertical_ring(Vector2.ZERO, Vector2.RIGHT, 6.0, 40.0, GameData.COLOR_GOLD, 0.2))
	report["spawn_cross_cut_us"] = _measure(500, func() -> void: vfx.spawn_cross_cut(Vector2.ZERO, 0.5, GameData.COLOR_GOLD, 90.0, 0.2))
	report["spawn_beam_us"] = _measure(100, func() -> void: vfx.spawn_beam(Vector2.ZERO, Vector2(200.0, 0.0), GameData.COLOR_CYBER_CYAN, 12.0, 0.3))
	report["spawn_explosion_us"] = _measure(100, func() -> void: vfx.spawn_explosion(Vector2.ZERO, 90.0, GameData.COLOR_ABYSS_CRIMSON, true, 8))
	vfx.clear_all()
	report["step_120_frames_us"] = _measure_step(vfx, 120)
	print("CPU_JSON " + JSON.stringify(report))
	get_tree().quit()


func _measure(iterations: int, action: Callable) -> float:
	arena.vfx.clear_all()
	var t0: int = Time.get_ticks_usec()
	for i in range(iterations):
		action.call()
	var elapsed: int = Time.get_ticks_usec() - t0
	return float(elapsed) / float(maxi(iterations, 1))


func _measure_step(vfx: Vfx3DLayer, frames: int) -> float:
	vfx.clear_all()
	for i in range(24):
		var p: Vector2 = Vector2.from_angle(float(i) / 24.0 * TAU) * 120.0
		vfx.spawn_ring(p, 6.0, 40.0, GameData.COLOR_CYBER_CYAN, 2.0, 1.0)
		vfx.spawn_vertical_ring(p, Vector2.RIGHT, 6.0, 40.0, GameData.COLOR_GOLD, 2.0)
		vfx.spawn_cross_cut(p, 0.5, GameData.COLOR_GOLD, 90.0, 2.0)
		vfx.spawn_smoke_puff(p, Vector3(0.1, 0.2, 0.0), 0.5, 2.0)
		vfx.spawn_debris(p, GameData.COLOR_ABYSS_CRIMSON, 2, 1.0)
		vfx.spawn_decal(p, GameData.COLOR_ABYSS_CRIMSON, 12.0)
	vfx.spawn_explosion(Vector2.ZERO, 100.0, GameData.COLOR_ABYSS_CRIMSON, true, 10)
	var t0: int = Time.get_ticks_usec()
	for i in range(frames):
		vfx.step_vfx(0.016, Vector2.ZERO)
	var elapsed: int = Time.get_ticks_usec() - t0
	vfx.clear_all()
	return float(elapsed) / float(maxi(frames, 1))
