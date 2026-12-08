class_name StageMechanics
extends Node3D

## Per-chapter battlefield-mechanics plugin contract.
##
## A chapter owns its field hazards, despawnable props, boss weakpoints and
## wave-clear blockers inside ONE subclass of this node. `CombatArena` never
## names a chapter: it fans every hook out through `StageMechanicsRegistry`,
## which activates the plugins declaring the running stage id.
##
## Hooks must be side-effect free when the plugin is inactive; the registry
## simply never calls an inactive plugin, so defaults below are inert.

## Stable id used by tests, the registry and save migrations.
func plugin_id() -> String:
	return ""


## Stage ids this plugin drives (canonical `stage_*` ids, aliases allowed).
func supported_stages() -> PackedStringArray:
	return PackedStringArray()


# --- Lifecycle -------------------------------------------------------------

func reset() -> void:
	pass


func on_wave_start(wave_num: int, arena: CombatArena) -> void:
	pass


func step(delta: float, arena: CombatArena) -> void:
	pass


# --- Combat hooks ----------------------------------------------------------

func handle_melee_hit(origin: Vector2, dir: Vector2, radius: float, arc_rad: float, dmg: float, is_heavy_impact: bool, arena: CombatArena) -> int:
	return 0


func handle_point_hit(pos: Vector2, hit_r: float, dmg: float, dir: Vector2, is_heavy_impact: bool, arena: CombatArena) -> bool:
	return false


func handle_beam_hit(origin: Vector2, dir: Vector2, length: float, width: float, dmg: float, is_heavy_impact: bool, arena: CombatArena) -> int:
	return 0


func on_enemy_killed(e: EnemyActor, arena: CombatArena) -> void:
	pass


func on_boss_phase_changed(phase: int, boss: EnemyActor, arena: CombatArena) -> void:
	pass


## Feeds the perfect-dodge / bullet-time check with chapter-owned threats.
func check_dodge_threat(p_pos: Vector2) -> bool:
	return false


## True while a chapter object (egg sac, tumor...) still owes resolution: the
## wave cannot be cleared before it is dealt with.
func is_wave_clear_blocked() -> bool:
	return false


# --- Player-position modifiers --------------------------------------------

## Multiplier on parry-applied stagger when the player stands at `p_pos`.
## Chapter zones (Carcosa spotlight, ...) raise it; default is neutral.
func player_parry_stagger_mult(_p_pos: Vector2) -> float:
	return 1.0


## Multiplier on style points earned while the player stands at `p_pos`.
func player_style_mult(_p_pos: Vector2) -> float:
	return 1.0
