class_name StageMechanicsRegistry
extends Node3D

## Aggregates every `StageMechanics` plugin and fans arena hooks out to the
## ones active for the running stage. Adding a chapter = appending one script
## path here; `CombatArena` stays chapter-agnostic.

## Loaded at runtime (not `preload`) so the plugin/base/arena class cycle stays
## resolvable while scripts are still being imported.
const MECHANICS_PATHS: Array[String] = [
	"res://scripts/stages/ch1_cthulhu_mechanics.gd",
	"res://scripts/stages/ch2_hastur_mechanics.gd",
]

var _plugins: Array[StageMechanics] = []
var _active: Array[StageMechanics] = []


func _ready() -> void:
	_install_plugins()


func activate_stage(stage_id: String) -> void:
	var canonical: String = SaveManager.canonical_stage_id(stage_id)
	_active.clear()
	for plugin in _plugins:
		plugin.reset()
		if _is_plugin_for_stage(plugin, canonical, stage_id):
			_active.append(plugin)


func find_plugin(mech_plugin_id: String) -> StageMechanics:
	for plugin in _plugins:
		if plugin.plugin_id() == mech_plugin_id:
			return plugin
	return null


func reset() -> void:
	for plugin in _plugins:
		plugin.reset()


func on_wave_start(wave_num: int, arena: CombatArena) -> void:
	for plugin in _active:
		plugin.on_wave_start(wave_num, arena)


func step(delta: float, arena: CombatArena) -> void:
	for plugin in _active:
		plugin.step(delta, arena)


func handle_melee_hit(origin: Vector2, dir: Vector2, radius: float, arc_rad: float, dmg: float, is_heavy_impact: bool, arena: CombatArena) -> int:
	var total_hits: int = 0
	for plugin in _active:
		total_hits += plugin.handle_melee_hit(origin, dir, radius, arc_rad, dmg, is_heavy_impact, arena)
	return total_hits


func handle_point_hit(pos: Vector2, hit_r: float, dmg: float, dir: Vector2, is_heavy_impact: bool, arena: CombatArena) -> bool:
	for plugin in _active:
		if plugin.handle_point_hit(pos, hit_r, dmg, dir, is_heavy_impact, arena):
			return true
	return false


func handle_beam_hit(origin: Vector2, dir: Vector2, length: float, width: float, dmg: float, is_heavy_impact: bool, arena: CombatArena) -> int:
	var total_hits: int = 0
	for plugin in _active:
		total_hits += plugin.handle_beam_hit(origin, dir, length, width, dmg, is_heavy_impact, arena)
	return total_hits


func on_enemy_killed(e: EnemyActor, arena: CombatArena) -> void:
	for plugin in _active:
		plugin.on_enemy_killed(e, arena)


func on_boss_phase_changed(phase: int, boss: EnemyActor, arena: CombatArena) -> void:
	for plugin in _active:
		plugin.on_boss_phase_changed(phase, boss, arena)


func check_dodge_threat(p_pos: Vector2) -> bool:
	for plugin in _active:
		if plugin.check_dodge_threat(p_pos):
			return true
	return false


func is_wave_clear_blocked() -> bool:
	for plugin in _active:
		if plugin.is_wave_clear_blocked():
			return true
	return false


## Active chapter zones multiply each other (two overlapping buffs stack).
func player_parry_stagger_mult(p_pos: Vector2) -> float:
	var mult: float = 1.0
	for plugin in _active:
		mult *= plugin.player_parry_stagger_mult(p_pos)
	return mult


func player_style_mult(p_pos: Vector2) -> float:
	var mult: float = 1.0
	for plugin in _active:
		mult *= plugin.player_style_mult(p_pos)
	return mult


func _install_plugins() -> void:
	for path in MECHANICS_PATHS:
		var script_res: Script = load(path)
		if script_res == null:
			push_error("Stage mechanics script missing: %s" % path)
			continue
		var plugin: StageMechanics = script_res.new()
		add_child(plugin)
		_plugins.append(plugin)


func _is_plugin_for_stage(plugin: StageMechanics, canonical_stage_id: String, raw_stage_id: String) -> bool:
	var stages: PackedStringArray = plugin.supported_stages()
	return stages.has(canonical_stage_id) or stages.has(raw_stage_id)
