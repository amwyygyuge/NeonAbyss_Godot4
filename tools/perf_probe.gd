extends Node

## 可复现的战斗性能探针（非回归套件）：
## 固定种子、固定生成节奏，逐段采样帧时间：idle / 轻量环 / 单效果隔离 / 组合 / 战斗。
## 用法：godot --path . res://tools/perf_probe.tscn
## 输出：PERF_JSON 一行 + /tmp/neon_perf_<renderer>.json
## macOS 上建议用 `open -W -n -a Godot.app --args ...` 启动，避免窗口后台节流。

const WARMUP_MS: int = 400
const PHASES: Array[Dictionary] = [
	{"name": "idle", "ms": 2000, "vfx": false, "enemies": 0},
	{"name": "fx_light", "ms": 3000, "vfx": true, "enemies": 0, "heavy": 9999.0},
	{"name": "fx_slash", "ms": 3000, "vfx": true, "enemies": 0, "light": 9999.0, "heavy": 0.5, "heavy_mix": "slash"},
	{"name": "fx_beam", "ms": 3000, "vfx": true, "enemies": 0, "light": 9999.0, "heavy": 0.5, "heavy_mix": "beam"},
	{"name": "fx_explosion", "ms": 3000, "vfx": true, "enemies": 0, "light": 9999.0, "heavy": 0.5, "heavy_mix": "explosion"},
	{"name": "vfx", "ms": 4000, "vfx": true, "enemies": 0},
	{"name": "vfx_heavy", "ms": 4000, "vfx": true, "enemies": 0, "light": 0.035, "heavy": 0.16},
	{"name": "combat", "ms": 6000, "vfx": true, "enemies": 32},
]

var game: Node = null
var arena: CombatArena = null
var _rng := RandomNumberGenerator.new()
var _report: Dictionary = {}
var _current_cfg: Dictionary = {}
var _phase_name: String = ""
var _phase_start_ms: int = 0
var _samples: Array[float] = []
var _physics_samples: Array[float] = []
var _vfx_light_timer: float = 0.0
var _vfx_heavy_timer: float = 0.0


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	Engine.max_fps = 0
	OS.set_low_processor_usage_mode(false)
	_rng.seed = 20261210
	call_deferred("_run")


func _run() -> void:
	_apply_quality_arg()
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game._start_run()
	arena = game.arena
	arena.director.state = RunDirector.StageState.TERMINAL_CHOICE
	arena.player.god_mode = true
	await get_tree().process_frame
	_ensure_foreground()
	await _prewarm_vfx()
	for phase in PHASES:
		await _run_phase(phase)
	_save_report()
	print("PERF_JSON " + JSON.stringify(_report))
	get_tree().quit()


func _prewarm_vfx() -> void:
	var p: Vector2 = arena.player.pos2d
	arena.vfx.spawn_ring(p, 6.0, 40.0, GameData.COLOR_CYBER_CYAN, 0.2, 1.0)
	arena.vfx.spawn_vertical_ring(p, Vector2.RIGHT, 6.0, 40.0, GameData.COLOR_GOLD, 0.2)
	arena.vfx.spawn_cross_cut(p, 0.5, GameData.COLOR_GOLD, 80.0, 0.2)
	arena.vfx.spawn_beam(p, p + Vector2(200.0, 0.0), GameData.COLOR_CYBER_CYAN, 12.0, 0.2)
	arena.vfx.spawn_slash_arc(p, 0.0, 120.0, 1.6, 1.0, GameData.COLOR_CYBER_CYAN)
	arena.vfx.spawn_explosion(p + Vector2(80.0, 0.0), 80.0, GameData.COLOR_ABYSS_CRIMSON, true, 6)
	arena.vfx.spawn_text(p, "0", Color.WHITE, true)
	arena.vfx.spawn_muzzle_flash_typed(p, Vector2.RIGHT, GameData.COLOR_CYBER_CYAN, "pulse")
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	arena.vfx.clear_all()


const QUALITY_ARG_PREFIX: String = "--quality="


func _apply_quality_arg() -> void:
	for arg in OS.get_cmdline_user_args():
		var text: String = str(arg)
		if text.begins_with(QUALITY_ARG_PREFIX):
			SaveManager.graphics_quality = GraphicsQuality.from_name(text.substr(QUALITY_ARG_PREFIX.length()))


func _ensure_foreground() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	DisplayServer.window_request_attention()


func _run_phase(cfg: Dictionary) -> void:
	_ensure_foreground()
	_prepare_phase(cfg)
	_phase_name = str(cfg["name"])
	_phase_start_ms = Time.get_ticks_msec()
	_samples.clear()
	_physics_samples.clear()
	var duration: int = int(cfg["ms"])
	while Time.get_ticks_msec() - _phase_start_ms < duration:
		await get_tree().process_frame
	_finalize_phase(cfg)
	_phase_name = ""
	_phase_start_ms = 0


func _prepare_phase(cfg: Dictionary) -> void:
	_current_cfg = cfg
	arena.vfx.clear_all()
	arena._clear_entities()
	arena.player.god_mode = true
	_vfx_light_timer = float(cfg.get("light", 0.09))
	_vfx_heavy_timer = float(cfg.get("heavy", 0.52))
	var enemy_count: int = int(cfg.get("enemies", 0))
	for i in range(enemy_count):
		var ang: float = TAU * float(i) / float(maxi(enemy_count, 1))
		var p: Vector2 = arena.player.pos2d + Vector2.from_angle(ang) * _rng.randf_range(260.0, 620.0)
		p = arena.stage.resolve_obstacle_push(p, 30.0)
		var e: EnemyActor = arena._spawn_enemy("cyber_husk", p, 1.0)
		if e != null:
			e.max_hp = 999999.0
			e.hp = 999999.0


func _process(delta: float) -> void:
	if _phase_name == "":
		return
	var elapsed: int = Time.get_ticks_msec() - _phase_start_ms
	if elapsed > WARMUP_MS:
		_samples.append(delta)
		_physics_samples.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
	if not bool(_current_cfg.get("vfx", false)):
		return
	_vfx_light_timer -= delta
	if _vfx_light_timer <= 0.0:
		_vfx_light_timer = float(_current_cfg.get("light", 0.09))
		_spawn_light_vfx()
	_vfx_heavy_timer -= delta
	if _vfx_heavy_timer <= 0.0:
		_vfx_heavy_timer = float(_current_cfg.get("heavy", 0.52))
		_spawn_heavy_vfx()


func _rand_point(spread: float) -> Vector2:
	return arena.player.pos2d + Vector2(_rng.randf_range(-spread, spread), _rng.randf_range(-spread * 0.72, spread * 0.72))


func _spawn_light_vfx() -> void:
	var p: Vector2 = _rand_point(420.0)
	var col: Color = GameData.COLOR_CYBER_CYAN if _rng.randf() < 0.5 else GameData.COLOR_GOLD
	arena.vfx.spawn_ring(p, _rng.randf_range(4.0, 12.0), _rng.randf_range(40.0, 90.0), col, 0.35, 2.0)
	arena.vfx.spawn_vertical_ring(p, Vector2.RIGHT.rotated(_rng.randf_range(0.0, TAU)), 6.0, 60.0, col, 0.28)
	arena.vfx.spawn_cross_cut(p, _rng.randf_range(0.0, TAU), col, 140.0, 0.18)


func _spawn_heavy_vfx() -> void:
	var p: Vector2 = _rand_point(360.0)
	match str(_current_cfg.get("heavy_mix", "full")):
		"explosion":
			arena.vfx.spawn_explosion(p, 110.0, GameData.COLOR_ABYSS_CRIMSON, true, 10)
		"beam":
			arena.vfx.spawn_beam(arena.player.pos2d, p, GameData.COLOR_GOLD, 14.0, 0.34)
		"slash":
			arena.vfx.spawn_slash_arc(arena.player.pos2d, _rng.randf_range(0.0, TAU), 150.0, 1.9, 1.0, GameData.COLOR_CYBER_CYAN)
		_:
			arena.vfx.spawn_explosion(p, 110.0, GameData.COLOR_ABYSS_CRIMSON, true, 10)
			arena.vfx.spawn_beam(arena.player.pos2d, p, GameData.COLOR_GOLD, 14.0, 0.34)
			arena.vfx.spawn_slash_arc(arena.player.pos2d, _rng.randf_range(0.0, TAU), 150.0, 1.9, 1.0, GameData.COLOR_CYBER_CYAN)
			arena.vfx.spawn_text(p, "999", Color.WHITE, true)


func _finalize_phase(cfg: Dictionary) -> void:
	var sorted_samples: Array[float] = _samples.duplicate()
	sorted_samples.sort()
	var count: int = sorted_samples.size()
	var total: float = 0.0
	for s in sorted_samples:
		total += s
	var avg: float = total / float(maxi(count, 1))
	_report[str(cfg["name"])] = {
		"frames": count,
		"focused": DisplayServer.window_is_focused(),
		"avg_ms": avg * 1000.0,
		"p50_ms": _percentile(sorted_samples, 0.50) * 1000.0,
		"p95_ms": _percentile(sorted_samples, 0.95) * 1000.0,
		"p99_ms": _percentile(sorted_samples, 0.99) * 1000.0,
		"max_ms": (_percentile(sorted_samples, 1.0)) * 1000.0,
		"fps": 1.0 / maxf(avg, 0.0001),
		"physics_ms": _mean_ms(_physics_samples),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"fx": {
			"rings": arena.vfx._rings.size(),
			"vrings": arena.vfx._vrings.size(),
			"cuts": arena.vfx._cuts.size(),
			"beams": arena.vfx._beams.size(),
			"lights": arena.vfx._lights.size(),
			"decals": arena.vfx._decals.size(),
			"debris": arena.vfx._debris.size(),
			"sparks": arena.vfx._sparks.size(),
			"smokes": arena.vfx._smokes.size(),
		},
	}


func _mean_ms(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for v in values:
		total += v
	return total / float(values.size()) * 1000.0


func _percentile_ms(values: Array[float], q: float) -> float:
	var sorted_values: Array[float] = values.duplicate()
	sorted_values.sort()
	return _percentile(sorted_values, q) * 1000.0


func _percentile(sorted_values: Array[float], q: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var idx: int = clampi(int(round(q * float(sorted_values.size() - 1))), 0, sorted_values.size() - 1)
	return sorted_values[idx]


func _save_report() -> void:
	_report["meta"] = {
		"renderer": RenderingServer.get_current_rendering_method(),
		"os": OS.get_name(),
		"window": DisplayServer.window_get_size(),
		"vsync": DisplayServer.window_get_vsync_mode(),
		"max_fps": Engine.max_fps,
		"engine": Engine.get_version_info().get("string", ""),
	}
	var method: String = "gl" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "forward"
	var path: String = "/tmp/neon_perf_%s.json" % method
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_report, "\t"))
		f.close()
