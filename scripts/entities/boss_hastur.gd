class_name HasturBoss
extends EnemyActor

## Chapter-two boss: HASTUR // 黄衣之王 — a humanoid stage swordsman, deliberately the
## opposite of Cthulhu's slow bullet patterns:
##   Act 1: three-slash gold combo (parry 3 in a row -> 210 posture break),
##          crimson leap (unblockable, [K] dodge through it), eight gold arc blades.
##   Act 2 (HP <= 50%): stage goes dark and two pale-gold illusions flank the player.
##          Only the true body keeps the deep crimson 黄印 cracks; parrying it (or
##          breaking its posture) shatters every illusion and opens a 5s encore.

enum Act { COMBO, LEAP, WHIRL }

const COMBO_HITS: int = 3
const COMBO_TELEGRAPH: float = 0.32
const COMBO_FULL_PARRY_STAGGER: float = 210.0
const COMBO_FULL_PARRY_STUN: float = 2.6
const LEAP_TELEGRAPH: float = 0.78
const LEAP_DAMAGE_MULT: float = 1.85
const WHIRL_TELEGRAPH: float = 0.52
const WHIRL_BLADES: int = 8
const WHIRL_DAMAGE: float = 17.0
const ILLUSION_COUNT: int = 2
const ENCORE_STAGGER_TIME: float = 5.0
const ACT_COOLDOWN: float = 1.5

var _act: int = Act.COMBO
var _act_count: int = 0
var _act_cd: float = 2.4
var _combo_left: int = 0
var _parried_in_combo: int = 0
var _phase_two_entered: bool = false
var _clones: Array[WeakRef] = []
var _arena: Node = null


func _step_boss(delta: float, player_pos: Vector2, dir: Vector2, dist: float, arena: Node) -> void:
	_arena = arena
	if _boss_phase >= 2 and not _phase_two_entered:
		_enter_phase_two(arena)
	if _combo_left > 0:
		_combo_left -= 1
		_begin_telegraph(COMBO_TELEGRAPH, "hastur_slash", dir, arena)
		return
	_act_cd -= cadence_delta(delta)
	if _act_cd > 0.0:
		_approach(dist, dir, delta)
		return
	_start_next_act(dir, player_pos, arena)


func _start_next_act(dir: Vector2, _player_pos: Vector2, arena: Node) -> void:
	_act_count += 1
	_act = _act_count % 3
	_act_cd = ACT_COOLDOWN
	match _act:
		Act.COMBO:
			_parried_in_combo = 0
			_combo_left = COMBO_HITS - 1
			_begin_telegraph(COMBO_TELEGRAPH, "hastur_slash", dir, arena)
		Act.LEAP:
			_begin_telegraph(LEAP_TELEGRAPH, "hastur_leap", dir, arena)
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_text(pos2d + Vector2(0, -90), "苍白雷霆跃斩！[K] 闪避穿雷", GameData.COLOR_ABYSS_CRIMSON, true)
		Act.WHIRL:
			_begin_telegraph(WHIRL_TELEGRAPH, "hastur_whirl", dir, arena)


func _execute_telegraphed_attack(player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	match telegraph_kind:
		"hastur_slash":
			AudioSfx.play("hastur_slash", 0.06, 0.0)
			lunge_timer = 0.20
			lunge_hit_done = false
			lunge_parryable = true
			lunge_dir = dir.normalized()
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_slash_arc(pos2d, dir.angle(), 230.0, deg_to_rad(130.0), 1.0, GameData.COLOR_GOLD, GameData.COLOR_ABYSS_CRIMSON, 0.22)
		"hastur_leap":
			_lunge_leap(player_pos, dir, arena)
		"hastur_whirl":
			_whirl_blades(arena)
		_:
			super._execute_telegraphed_attack(player_pos, dir, arena)


func _lunge_leap(player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	AudioSfx.play("hastur_leap", 0.04, 1.0)
	var to_player: Vector2 = player_pos - pos2d
	pos2d = player_pos - to_player.normalized() * 60.0 if to_player.length() > 60.0 else player_pos - Vector2(0.0, 60.0)
	lunge_timer = 0.26
	lunge_hit_done = false
	lunge_parryable = false
	lunge_dir = (player_pos - pos2d).normalized() if to_player.length_squared() > 1.0 else dir
	if arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(player_pos, 14.0, 150.0, GameData.COLOR_ABYSS_CRIMSON, 0.30, 5.0)
		arena.get("vfx").spawn_cross_cut(player_pos, 0.0, GameData.COLOR_ABYSS_CRIMSON, 220.0, 0.26)
		arena.get("vfx").spawn_cross_cut(player_pos, PI * 0.5, GameData.COLOR_ABYSS_CRIMSON, 220.0, 0.26)


func _whirl_blades(arena: Node) -> void:
	AudioSfx.play("enemy_shoot", 0.06, 1.5)
	var base_ang: float = randf() * TAU
	for i in range(WHIRL_BLADES):
		var ang: float = base_ang + float(i) * (TAU / float(WHIRL_BLADES))
		var shot_dir := Vector2.from_angle(ang)
		arena.call("spawn_projectile", pos2d + shot_dir * 46.0, shot_dir, 300.0, WHIRL_DAMAGE, GameData.COLOR_GOLD, false, 9.0, 0, 3.4, false, 0.0, 18.0, false, "crescent")


func _approach(dist: float, dir: Vector2, delta: float) -> void:
	if dist > 210.0:
		pos2d += dir * get_move_speed() * delta
	else:
		var orbit := Vector2(-dir.y, dir.x) * (1.0 if _act_count % 2 == 0 else -1.0)
		pos2d += orbit * get_move_speed() * 0.72 * delta


func on_player_parried() -> void:
	super.on_player_parried()
	if _boss_phase < 2:
		_parried_in_combo += 1
		if _parried_in_combo >= COMBO_HITS:
			_parried_in_combo = 0
			_combo_left = 0
			add_stagger(COMBO_FULL_PARRY_STAGGER)
			force_stagger(COMBO_FULL_PARRY_STUN)
		return
	# Act 2: only the true body carries the crimson 黄印 cracks — parrying it ends the play.
	_shatter_illusions()
	force_stagger(ENCORE_STAGGER_TIME)
	if _arena != null and _arena.get("vfx") != null:
		_arena.get("vfx").spawn_text(pos2d + Vector2(0, -110), "识破真身！幻象碎裂 · 谢幕瘫痪 5 秒", GameData.COLOR_GOLD, true)


func _enter_phase_two(arena: Node) -> void:
	_phase_two_entered = true
	# True body keeps deep crimson cracks; illusions stay pale gold so the read is fair.
	body_color = Color(0.62, 0.10, 0.40, 1.0)
	accent_color = Color(0.66, 0.12, 0.42, 1.0)
	if arena.get("vfx") != null:
		arena.vfx.spawn_explosion(pos2d, 190.0, GameData.COLOR_GOLD, true, 14)
		arena.vfx.spawn_ring(pos2d, 20.0, 260.0, GameData.COLOR_ABYSS_CRIMSON, 0.42, 5.0)
	for i in range(ILLUSION_COUNT):
		var ang: float = PI * 0.5 + float(i) * PI + randf_range(-0.3, 0.3)
		var spawn_pos: Vector2 = pos2d + Vector2.from_angle(ang) * 210.0
		var clone: EnemyActor = arena.call("_spawn_enemy", "hastur_illusion", spawn_pos, arena.director.get_wave_difficulty())
		if clone != null:
			_clones.append(weakref(clone))


func _shatter_illusions() -> void:
	for ref in _clones:
		var clone: EnemyActor = ref.get_ref() if ref != null else null
		if not is_instance_valid(clone):
			continue
		if _arena != null and _arena.has_method("_apply_damage_to_enemy"):
			_arena.call("_apply_damage_to_enemy", clone, 99999.0, Vector2.RIGHT, true, GameData.COLOR_GOLD, 60.0)
	_clones.clear()


func on_death(arena: Node) -> void:
	if _arena == null:
		_arena = arena
	_shatter_illusions()
