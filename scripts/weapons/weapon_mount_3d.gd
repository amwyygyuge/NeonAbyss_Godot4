class_name WeaponMount3D
extends Node3D

## Gun-Blade Integrated 2.5D Diorama Weapon Rig:
## - Primary Melee (J): Cyber High-Frequency Katana (point-press combo, Dash-Counter, Bullet-Harvest Wave; no hold repeat or charge slash)
## - Sidearm Quick-Fire (I): Instantly snaps out equipped firearm (Pulse Rifle / Neon Shotgun / Rail Cannon) mid-combo!

const HAND_TEX_PATH := "res://assets/weapons/cyber_grip_hand.png"
const KATANA_TEX_PATH := "res://assets/weapons/weapon_cyber_katana.png"
const WEAPON_SHADER_PATH := "res://shaders/weapon_emissive_2d.gdshader"
## 神经标记只对可受伤目标生效：Boss 转幕无敌等情况下不白扣标记。
const MARK_CHECK_RANGE := 660.0
const MARK_CHECK_CONE_DOT := 0.86

var weapon_id: String = "cyber_katana"
var active_melee_id: String = "cyber_katana"
var sidearm_id: String = "pulse_rifle"
var config: Dictionary = {}

var _pivot: Node3D = null
var _weapon_sprite: Sprite3D = null
var _weapon_shader_mat: ShaderMaterial = null
var _hand_sprite: Sprite3D = null
var _muzzle_marker: Marker3D = null
var _charge_ring: MeshInstance3D = null
var _charge_ring_mat: StandardMaterial3D = null
var _charge_beam: MeshInstance3D = null
var _charge_beam_mat: StandardMaterial3D = null

var _aim_dir: Vector2 = Vector2.RIGHT
var _flipped: bool = false

# Visual draw/recoil state
var _draw_blend: float = 1.0
var _draw_flash: float = 0.0
var _recoil_dist: float = 0.0
var _recoil_rot: float = 0.0
var _equip_pop: float = 1.0
var _is_dead: bool = false
var _death_drop_t: float = 0.0
var _death_drop_vel: Vector3 = Vector3.ZERO
var _sidearm_display_timer: float = 0.0

# Iai melee charge visual
var _iai_charge_ratio: float = 0.0

# Melee katana swing interpolation
var _melee_combo_sign: float = 1.0
var _melee_swing_timer: float = 0.0
var _melee_swing_duration: float = 0.16
var _melee_from_angle: float = -1.25
var _melee_to_angle: float = 1.15
var _melee_current_offset: float = -0.55
var _swing_dir: Vector2 = Vector2.RIGHT

var riposte_ratio: float = 0.0
var _guard_impact: float = 0.0
var _melee_hit_timer: float = 0.0
var _pending_melee: Callable
## 切枪时不再现场 load：开局把所有武器贴图与自发光贴图读进缓存，切换只做赋值。
var _weapon_tex_cache: Dictionary = {}
var _weapon_em_cache: Dictionary = {}

func cancel_pending_melee() -> void:
	_pending_melee = Callable()
	_melee_hit_timer = 0.0
	_melee_swing_timer = 0.0

func step_pending_melee(delta: float) -> void:
	if not _pending_melee.is_valid():
		return
	_melee_hit_timer -= delta
	if _melee_hit_timer <= 0.0:
		var hit: Callable = _pending_melee
		_pending_melee = Callable()
		hit.call()

func trigger_guard_impact() -> void:
	_guard_impact = 0.16
	_recoil_rot = -0.32
	_recoil_dist = 10.0

var melee_cooldown: float = 0.0
var sidearm_cooldown: float = 0.0
var cooldown_timer: float = 0.0 # Backwards compat alias


func _ready() -> void:
	rotation_degrees.x = -32.0

	_pivot = Node3D.new()
	add_child(_pivot)

	_weapon_sprite = Sprite3D.new()
	_weapon_sprite.shaded = true
	_weapon_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_weapon_sprite.alpha_scissor_threshold = 0.42
	_weapon_sprite.double_sided = true
	_weapon_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_weapon_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var w_shader := load(WEAPON_SHADER_PATH) as Shader
	if w_shader != null:
		_weapon_shader_mat = ShaderMaterial.new()
		_weapon_shader_mat.shader = w_shader
		var is_compat: bool = OS.has_feature("web") or (RenderingServer.get_current_rendering_method() == "gl_compatibility")
		_weapon_shader_mat.set_shader_parameter("compat_mode", 1.0 if is_compat else 0.0)
		_weapon_sprite.material_override = _weapon_shader_mat
	_pivot.add_child(_weapon_sprite)

	_hand_sprite = Sprite3D.new()
	_hand_sprite.shaded = true
	_hand_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_hand_sprite.alpha_scissor_threshold = 0.42
	_hand_sprite.double_sided = true
	_hand_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hand_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists(HAND_TEX_PATH):
		_hand_sprite.texture = load(HAND_TEX_PATH) as Texture2D
	_hand_sprite.pixel_size = 0.0020
	_pivot.add_child(_hand_sprite)

	_muzzle_marker = Marker3D.new()
	_pivot.add_child(_muzzle_marker)

	_charge_ring_mat = StandardMaterial3D.new()
	_charge_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_ring_mat.albedo_color = Color(0.55, 0.96, 1.0, 0.0) * 2.5
	_charge_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_charge_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.84
	tm.outer_radius = 1.0
	tm.rings = 28
	tm.ring_segments = 6
	_charge_ring.mesh = tm
	_charge_ring.rotation_degrees.x = 90.0
	_charge_ring.material_override = _charge_ring_mat
	_charge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_ring.visible = false
	_muzzle_marker.add_child(_charge_ring)

	_charge_beam_mat = StandardMaterial3D.new()
	_charge_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_beam_mat.albedo_color = Color(0.55, 0.96, 1.0, 0.0) * 2.4
	_charge_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_charge_beam = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.2, 0.022, 0.022)
	_charge_beam.mesh = bm
	_charge_beam.position = Vector3(2.1, 0.0, 0.0)
	_charge_beam.material_override = _charge_beam_mat
	_charge_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_beam.visible = false
	_muzzle_marker.add_child(_charge_beam)

	_preload_weapon_textures()
	_apply_visual_weapon("cyber_katana")


func _preload_weapon_textures() -> void:
	for wid in GameData.PRIMARY_WEAPONS:
		var cfg: Dictionary = GameData.PRIMARY_WEAPONS[wid]
		var tex_path: String = str(cfg.get("texture_path", ""))
		if tex_path != "" and ResourceLoader.exists(tex_path):
			_weapon_tex_cache[wid] = load(tex_path) as Texture2D
		var em_path: String = tex_path.replace(".png", "_emission.png")
		if em_path != "" and ResourceLoader.exists(em_path):
			_weapon_em_cache[wid] = load(em_path) as Texture2D
	if ResourceLoader.exists(KATANA_TEX_PATH):
		_weapon_tex_cache["cyber_katana"] = load(KATANA_TEX_PATH) as Texture2D
	var katana_em: String = KATANA_TEX_PATH.replace(".png", "_emission.png")
	if ResourceLoader.exists(katana_em):
		_weapon_em_cache["cyber_katana"] = load(katana_em) as Texture2D


func set_active_melee(_new_melee_id: String) -> void:
	active_melee_id = "cyber_katana"
	if _sidearm_display_timer <= 0.0:
		_apply_visual_weapon(active_melee_id)


func equip_sidearm(new_sidearm_id: String) -> void:
	sidearm_id = new_sidearm_id
	_sidearm_display_timer = 0.55
	_apply_visual_weapon(sidearm_id)


func equip_weapon(new_id: String) -> void:
	equip_sidearm(new_id)


func _apply_visual_weapon(vis_id: String) -> void:
	var is_melee_vis: bool = vis_id == "cyber_katana"
	if weapon_id == vis_id and _weapon_sprite.texture != null:
		return
	weapon_id = vis_id
	config = {} if is_melee_vis else GameData.PRIMARY_WEAPONS[vis_id]
	_equip_pop = 0.58
	_draw_flash = 0.18
	var cached: Texture2D = _weapon_tex_cache.get(vis_id, null)
	if cached != null:
		_weapon_sprite.texture = cached
	if _weapon_shader_mat != null:
		if cached != null:
			_weapon_shader_mat.set_shader_parameter("sprite_tex", cached)
		var em_tex: Texture2D = _weapon_em_cache.get(vis_id, null)
		if em_tex != null:
			_weapon_shader_mat.set_shader_parameter("emission_tex", em_tex)
			_weapon_shader_mat.set_shader_parameter("has_emission_tex", true)
		else:
			_weapon_shader_mat.set_shader_parameter("has_emission_tex", false)

	var px_size: float = 0.0026
	if is_melee_vis:
		px_size = 0.0034
	else:
		match weapon_id:
			"pulse_rifle":
				px_size = 0.0025
			"neon_shotgun":
				px_size = 0.0027
			"rail_cannon":
				px_size = 0.0029
	_weapon_sprite.pixel_size = px_size


func trigger_quick_draw() -> void:
	if _draw_blend < 0.75:
		_draw_flash = 0.18
		_equip_pop = 0.80


func cancel_charge() -> void:
	if _iai_charge_ratio > 0.05:
		AudioSfx.stop_charge_loop()
	_iai_charge_ratio = 0.0
	if _charge_ring != null:
		_charge_ring.visible = false
	if _charge_beam != null:
		_charge_beam.visible = false


func set_iai_charge_ratio(r: float) -> void:
	var prev_r: float = _iai_charge_ratio
	_iai_charge_ratio = clampf(r, 0.0, 1.0)
	if _iai_charge_ratio > 0.05:
		if prev_r <= 0.05:
			AudioSfx.start_charge_loop()
		AudioSfx.update_charge_pitch(_iai_charge_ratio)
		_sidearm_display_timer = 0.0
		_apply_visual_weapon("cyber_katana")
	elif prev_r > 0.05:
		AudioSfx.stop_charge_loop()


func reset_weapon_state() -> void:
	cancel_pending_melee()
	riposte_ratio = 0.0
	_guard_impact = 0.0
	melee_cooldown = 0.0
	sidearm_cooldown = 0.0
	cooldown_timer = 0.0
	cancel_charge()
	_recoil_dist = 0.0
	_recoil_rot = 0.0
	_melee_swing_timer = 0.0
	_sidearm_display_timer = 0.0
	_draw_blend = 1.0
	_draw_flash = 0.0
	_is_dead = false
	_death_drop_t = 0.0
	visible = true
	_apply_visual_weapon("cyber_katana")


func get_category() -> String:
	return str(config.get("category", "melee"))


func get_weapon_range() -> float:
	return 190.0 if weapon_id == "cyber_katana" else float(config.get("range", 580.0))


func is_charging() -> bool:
	return _iai_charge_ratio > 0.05


func get_charge_ratio() -> float:
	return _iai_charge_ratio


func get_muzzle_pos2d(fallback_pos: Vector2) -> Vector2:
	if _muzzle_marker != null and is_inside_tree():
		return Arena3DStage.to_2d(_muzzle_marker.global_position)
	return fallback_pos + _aim_dir * 34.0


func trigger_katana_combo(
	combo_step: int,
	is_iai: bool,
	is_overdrive: bool,
	dir: Vector2,
	player: PlayerActor,
	arena: Node
) -> bool:
	if is_iai or melee_cooldown > 0.0 or _pending_melee.is_valid():
		return false
	_aim_dir = dir.normalized()
	_sidearm_display_timer = 0.0
	_apply_visual_weapon("cyber_katana")
	var is_finisher: bool = combo_step >= 3
	var rate_scale: float = maxf(player.get_effective_attack_speed(), 0.35)
	var base_cd: float = 0.28
	var fin_cd: float = 0.42
	if is_iai:
		melee_cooldown = 0.44 / rate_scale
	elif is_finisher:
		melee_cooldown = fin_cd / rate_scale
	else:
		melee_cooldown = base_cd / rate_scale
	cooldown_timer = melee_cooldown

	_melee_swing_duration = clampf((0.20 if (is_iai or is_finisher) else 0.14) / sqrt(rate_scale), 0.08, 0.22)
	_melee_swing_timer = _melee_swing_duration
	var swing_sign: float = 1.0 if ((combo_step % 2) == 1 or is_iai) else -1.0
	_melee_from_angle = (-1.55 if (is_iai or is_finisher) else -1.20) * swing_sign
	_melee_to_angle = (1.50 if (is_iai or is_finisher) else 1.12) * swing_sign
	_melee_current_offset = _melee_from_angle
	_melee_combo_sign = -swing_sign
	_recoil_dist = -8.0 if is_iai else -4.5

	var col := player.get_trail_color()
	var accent := GameData.COLOR_CYBER_MAGENTA if player.is_abyss_frenzy() else GameData.COLOR_CYBER_CYAN

	var dmg_mult_step: float = 1.0
	var stagger_mult: float = 1.0
	var radius_mult: float = 1.0
	var arc_bonus: float = 0.0
	var launches_bomber: bool = false
	var can_cut_bullets: bool = false

	if is_iai:
		dmg_mult_step = 2.15
		stagger_mult = 2.65
		radius_mult = 1.28
		arc_bonus = 40.0
		launches_bomber = true
		can_cut_bullets = true
	elif is_finisher:
		dmg_mult_step = 1.70 * (1.0 + player.finisher_dmg_bonus)
		stagger_mult = 2.75
		radius_mult = 1.17
		arc_bonus = 48.0
		launches_bomber = true
		can_cut_bullets = true
	elif combo_step >= 2:
		dmg_mult_step = 1.20
		stagger_mult = 1.20
		radius_mult = 1.04
		arc_bonus = 6.0

	if is_overdrive:
		radius_mult *= 1.16
		dmg_mult_step *= 1.18

	var parry_riposte: bool = player.consume_parry_counter()
	if player.consume_pursuit():
		const PURSUIT_REACH_MULT := 1.45
		dmg_mult_step *= PlayerActor.PURSUIT_DAMAGE_MULT
		radius_mult *= PURSUIT_REACH_MULT
	var slash_r: float = (92.0 + float(player.pulse_extra_proj) * 8.0) * radius_mult * (1.16 if parry_riposte else 1.0)
	var min_arc: float = 72.0
	var arc_rad: float = deg_to_rad(clampf(78.0 + arc_bonus + float(player.pulse_pierce) * 6.0, min_arc, 200.0))
	var neural_marked_melee: bool = is_finisher and (not parry_riposte) and player.neural_mark_charges > 0 and _has_damageable_in_arc(player, arena, _aim_dir, slash_r, arc_rad) and player.consume_neural_mark()
	if neural_marked_melee:
		dmg_mult_step *= 1.20
	var base_dmg: float = 22.0 * dmg_mult_step * (player.get_riposte_damage_mult() if parry_riposte else 1.0) * (1.0 + float(player.pulse_extra_proj) * 0.08) * player.get_effective_damage_mult()
	var katana_stagger: float = float(GameData.PRIMARY_WEAPONS["cyber_katana"].get("stagger_damage", 8.0))
	var stagger_val: float = (katana_stagger * stagger_mult + (35.0 if parry_riposte else 0.0) + (28.0 if neural_marked_melee else 0.0)) * player.get_effective_stagger_mult()

	var archetype_katana: bool = is_finisher and player.is_archetype_active(BuildArchetypeRules.TAG_KATANA)
	var execution_archetype_crit: bool = player.consume_execution_archetype_crit()
	var force_crit: bool = parry_riposte or neural_marked_melee or archetype_katana or execution_archetype_crit
	var roll: Dictionary = player.roll_damage(base_dmg, force_crit)
	var is_crit_final: bool = bool(roll["crit"]) or force_crit or (is_iai and randf() < 0.35)
	var final_dmg: float = float(roll["damage"]) if bool(roll["crit"]) else (base_dmg * player.get_effective_crit_mult() if is_crit_final else base_dmg)
	var hit_col: Color = GameData.COLOR_GOLD if parry_riposte else (GameData.COLOR_CYBER_CYAN if neural_marked_melee else col)
	var attack_dir: Vector2 = _aim_dir
	_swing_dir = attack_dir
	_melee_hit_timer = clampf((0.025 if parry_riposte else (0.065 if is_finisher else 0.040)) / sqrt(rate_scale), 0.018, 0.075)
	# Cubic swing crosses forward at ~20% of its duration.
	_melee_swing_duration = _melee_hit_timer / 0.20
	_melee_swing_timer = _melee_swing_duration

	if parry_riposte and arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(player.pos2d, 8.0, 66.0, GameData.COLOR_GOLD, 0.20, 3.2)
		arena.get("vfx").spawn_text(player.pos2d + Vector2(0, -36), "◆ 金光反击斩!", GameData.COLOR_GOLD, true)
	elif neural_marked_melee and arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(player.pos2d, 8.0, 60.0, GameData.COLOR_CYBER_CYAN, 0.18, 3.0)
		arena.get("vfx").spawn_text(player.pos2d + Vector2(0, -34), "◎ 神经标记重斩!", GameData.COLOR_CYBER_CYAN, true)

	player._melee_swing_counter += 1
	player.on_weapon_action("melee_heavy" if (parry_riposte or is_finisher) else "melee_slash", swing_sign, _aim_dir, hit_col)
	player._slash_anim_timer = minf(melee_cooldown, maxf(player._slash_anim_timer, _melee_swing_duration))

	_pending_melee = func() -> void:
		if not is_instance_valid(arena) or player.is_dead():
			return
		if arena.has_method("perform_melee_slash"):
			arena.call(
				"perform_melee_slash",
				player.pos2d,
				attack_dir,
				slash_r,
				arc_rad,
				swing_sign,
				final_dmg,
				is_crit_final,
				hit_col,
				accent,
				can_cut_bullets,
				stagger_val,
				launches_bomber,
				"riposte" if parry_riposte else ("heavy" if is_finisher else "slash")
			)

		if parry_riposte and player.has_run_action("act_riposte_wave"):
			arena.call("spawn_projectile", player.pos2d + attack_dir * 26.0, attack_dir, 860.0, final_dmg * 1.2, GameData.COLOR_GOLD, true, 18.0, 2, 0.72, true, 0.0, stagger_val * 0.7, true, "crescent", 0.0, CombatLedger.SOURCE_KATANA_WAVE)

		# Bullet-Harvest Wave (at 3 sliced bullets), Overdrive Finisher Wave, or Iai Afterimage Protocol side-waves!
		var fire_overdrive_wave: bool = is_overdrive and (is_finisher or is_iai)
		if player.consume_wave_slash() or fire_overdrive_wave:
			var wave_dmg: float = final_dmg * (0.85 if fire_overdrive_wave else 1.10)
			var wave_col: Color = GameData.COLOR_ABYSS_PURPLE if fire_overdrive_wave else GameData.COLOR_CYBER_CYAN
			arena.call(
				"spawn_projectile",
				player.pos2d + attack_dir * 26.0,
				attack_dir,
				860.0,
				wave_dmg,
				wave_col,
				true,
				12.0,
				3,
				0.62,
				false,
				0.0,
				stagger_val * 0.70,
				true,
				"wave",
				0.0,
				CombatLedger.SOURCE_KATANA_WAVE
			)
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_vertical_ring(player.pos2d + attack_dir * 22.0, attack_dir, 14.0, 52.0, wave_col, 0.22)

		if is_finisher and player.iai_extra_waves > 0:
			var w_cnt: int = player.iai_extra_waves
			for wi in range(w_cnt):
				var spread_ang: float = (float(wi) - float(w_cnt - 1) * 0.5) * 0.28
				var w_dir: Vector2 = attack_dir.rotated(spread_ang)
				arena.call(
					"spawn_projectile",
					player.pos2d + w_dir * 24.0,
					w_dir,
					840.0,
					final_dmg * 0.58,
					GameData.COLOR_GOLD,
					true,
					10.0,
					2,
					0.55,
					false,
					0.0,
					stagger_val * 0.45,
					true,
					"crescent",
					0.0,
					CombatLedger.SOURCE_KATANA_WAVE
				)
		# 太刀质变：终结重斩追加 2 道残影剑气（不占剑气层数，不重复消耗资源）。
		if archetype_katana:
			const ARCHETYPE_WAVE_COUNT := 2
			const ARCHETYPE_WAVE_DAMAGE_MULT := 0.50
			for wi in range(ARCHETYPE_WAVE_COUNT):
				var arc_spread: float = (float(wi) - 0.5) * 0.30
				var arc_dir: Vector2 = attack_dir.rotated(arc_spread)
				arena.call(
					"spawn_projectile",
					player.pos2d + arc_dir * 26.0,
					arc_dir,
					860.0,
					final_dmg * ARCHETYPE_WAVE_DAMAGE_MULT,
					GameData.COLOR_GOLD,
					true,
					11.0,
					2,
					0.56,
					false,
					0.0,
					stagger_val * 0.35,
					true,
					"crescent",
					0.0,
					CombatLedger.SOURCE_KATANA_WAVE
				)

		# Abyss Frenzy (SAN <= 30) / Abyss Overdrive Signature: Void Tentacle Follow-up Strike!
		var is_abyss_od: bool = player.is_abyss_overdrive()
		if player.is_abyss_frenzy() and (is_finisher or is_iai or is_abyss_od):
			if arena.has_method("spawn_abyss_frenzy_tentacles"):
				arena.call("spawn_abyss_frenzy_tentacles", player.pos2d, attack_dir, final_dmg)
	AudioSfx.play("iai_slash" if parry_riposte else "katana_slash", 0.02, 1.0 if parry_riposte else (-1.0 if is_finisher else -3.0))
	return true


func trigger_sidearm_fire(dir: Vector2, player: PlayerActor, arena: Node) -> bool:
	if sidearm_cooldown > 0.0:
		return false
	var scfg: Dictionary = GameData.PRIMARY_WEAPONS[sidearm_id]
	var is_hc: bool = player.is_hyperclock()
	var cost: float = float(scfg.get("ammo_cost", 10.0)) * player.ammo_cost_mult * (0.40 if is_hc else 1.0)
	if cost > 0.0 and not player.consume_sidearm_ammo(cost):
		return false

	_aim_dir = dir.normalized()
	_sidearm_display_timer = 0.44
	_apply_visual_weapon(sidearm_id)
	player.trigger_quickdraw_buff()
	player.on_sidearm_fired()

	var parry_riposte: bool = player.consume_parry_counter()
	var neural_marked: bool = (not is_hc) and player.neural_mark_charges > 0 and _has_damageable_in_cone(player, arena, dir) and player.consume_neural_mark()
	var super_shot: bool = is_hc or neural_marked or parry_riposte
	var riposte_dmg_mult: float = (player.get_riposte_damage_mult() if parry_riposte else 1.0) * (1.20 if neural_marked else 1.0)

	# 战术超频不再叠加攻速，靠强子弹时间与单发必暴穿透取胜。
	var rate_scale: float = maxf(player.get_effective_attack_speed(), 0.35)
	sidearm_cooldown = (float(scfg.get("base_cooldown", 0.22))) / rate_scale
	cooldown_timer = sidearm_cooldown

	var col: Color = GameData.COLOR_GOLD if parry_riposte else (GameData.COLOR_CYBER_CYAN if super_shot else scfg.get("color", GameData.COLOR_CYBER_CYAN))
	var muzzle_pos: Vector2 = get_muzzle_pos2d(player.pos2d)
	var cat: String = str(scfg.get("category", "gun"))
	var launches_bomber: bool = bool(scfg.get("launches_bomber", false))
	var bonus_stag: float = (35.0 if parry_riposte else 0.0) + (28.0 if neural_marked else (14.0 if is_hc else 0.0))
	var stagger_val: float = (float(scfg.get("stagger_damage", 16.0)) + bonus_stag) * player.get_effective_stagger_mult()

	if parry_riposte and arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(muzzle_pos, 6.0, 62.0, GameData.COLOR_GOLD, 0.20, 3.2)
		arena.get("vfx").spawn_text(player.pos2d + Vector2(0, -36), "◆ 金光反击处决枪!", GameData.COLOR_GOLD, true)
	elif neural_marked and arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(muzzle_pos, 6.0, 56.0, GameData.COLOR_CYBER_CYAN, 0.18, 3.0)
		arena.get("vfx").spawn_text(player.pos2d + Vector2(0, -34), "◎ 神经标记必暴!", GameData.COLOR_CYBER_CYAN, true)

	if cat == "charge_rail":
		var range_len: float = float(scfg.get("range", 800.0))
		var beam_w: float = (float(scfg.get("beam_width", 30.0)) + float(player.pulse_pierce) * 5.0 + (10.0 if super_shot else 0.0))
		var dmg_bonus: float = player.sidearm_dmg_mult * riposte_dmg_mult * (1.0 + float(player.pulse_extra_proj) * 0.20)
		var base_dmg: float = float(scfg.get("base_damage", 165.0)) * dmg_bonus * player.get_effective_damage_mult()
		var roll: Dictionary = player.roll_damage(base_dmg, super_shot)
		var boss_stagger_bonus: float = float(scfg.get("staggered_boss_mult", 1.40))
		arena.call("fire_rail_laser", muzzle_pos, _aim_dir, range_len, beam_w, float(roll["damage"]), bool(roll["crit"]), stagger_val, launches_bomber, boss_stagger_bonus, cost)
		_recoil_dist = float(scfg.get("recoil_kick", 15.0))
		_recoil_rot = float(scfg.get("recoil_rot", 0.26))
		player.on_weapon_action("fire_rail", 2.0, _aim_dir, col)
		AudioSfx.play("laser", 0.07, -0.5)
	else:
		var base_count: int = int(scfg.get("base_projectiles", 1))
		var extra: int = player.pulse_extra_proj * (2 if sidearm_id == "neon_shotgun" else 1)
		var count: int = base_count + extra
		var base_dmg: float = float(scfg.get("base_damage", 18.0)) * player.sidearm_dmg_mult * riposte_dmg_mult * player.get_effective_damage_mult()
		var speed: float = float(scfg.get("base_speed", 880.0)) * player.proj_speed_mult * (1.22 if is_hc else 1.0)
		var spread: float = float(scfg.get("spread_rad", 0.09))
		var pierce: int = int(scfg.get("base_pierce", 0)) + player.pulse_pierce + (2 if super_shot else 0)
		var proj_rad: float = float(scfg.get("proj_radius", 6.0))
		var proj_life: float = float(scfg.get("proj_life", 1.25))
		var homing_val: float = 0.0

		for i in range(count):
			var offset_ang: float = (float(i) - float(count - 1) * 0.5) * spread
			if sidearm_id == "neon_shotgun":
				offset_ang += randf_range(-0.048, 0.048)
			var shot_dir: Vector2 = _aim_dir.rotated(offset_ang)
			var spd_i: float = speed * (randf_range(0.88, 1.12) if (sidearm_id == "neon_shotgun") else 1.0)
			var roll: Dictionary = player.roll_damage(base_dmg, super_shot)
			var bullet_col: Color = GameData.COLOR_GOLD if parry_riposte else (GameData.COLOR_CYBER_CYAN if super_shot else col)
			var sidearm_source: String = CombatLedger.SOURCE_NEON_SHOTGUN if sidearm_id == "neon_shotgun" else CombatLedger.SOURCE_PULSE_RIFLE
			arena.call(
				"spawn_projectile",
				muzzle_pos,
				shot_dir,
				spd_i,
				float(roll["damage"]),
				bullet_col,
				true,
				proj_rad,
				pierce,
				proj_life,
				bool(roll["crit"]),
				homing_val,
				stagger_val,
				launches_bomber,
				"",
				cost / float(count),
				sidearm_source
			)
			if arena.get("vfx") != null:
				var tracer_len: float = 82.0 if sidearm_id == "neon_shotgun" else 120.0
				arena.get("vfx").spawn_bullet_tracer(muzzle_pos, muzzle_pos + shot_dir * tracer_len, bullet_col, 0.055)

		_recoil_dist = float(scfg.get("recoil_kick", 6.5))
		_recoil_rot = float(scfg.get("recoil_rot", 0.14))
		var is_heavy: bool = sidearm_id == "neon_shotgun"
		player.on_weapon_action("fire_gun", 1.65 if is_heavy else 0.85, _aim_dir, col)
		var m_scale: float = float(scfg.get("muzzle_scale", 1.0))
		if arena.has_method("on_player_shot"):
			arena.call("on_player_shot", muzzle_pos, _aim_dir, col, m_scale, 2.2 if is_heavy else 1.0, "shotgun" if is_heavy else "pulse")
		var sfx_key: String = str(scfg.get("sfx", "shoot"))
		AudioSfx.play(sfx_key, 0.09 if is_heavy else 0.12, 0.0 if is_heavy else -1.5)

	if arena.has_method("add_style_points"):
		arena.call("add_style_points", "sidearm_" + sidearm_id, 9.0 if sidearm_id == "pulse_rifle" else 15.0)
	return true


func _has_damageable_in_arc(player: PlayerActor, arena: Node, dir: Vector2, radius: float, arc_rad: float) -> bool:
	if arena == null or not arena.has_method("has_damageable_enemy_in_arc"):
		return true
	return bool(arena.call("has_damageable_enemy_in_arc", player.pos2d, dir, radius, arc_rad))


func _has_damageable_in_cone(player: PlayerActor, arena: Node, dir: Vector2) -> bool:
	if arena == null or not arena.has_method("has_damageable_enemy_in_cone"):
		return true
	return bool(arena.call("has_damageable_enemy_in_cone", player.pos2d, dir, MARK_CHECK_RANGE, MARK_CHECK_CONE_DOT))


func step_mount(
	delta: float,
	aim_dir: Vector2,
	_is_moving: bool,
	is_holstered: bool,
	is_dashing: bool,
	is_hit: bool,
	is_dead: bool,
	time_sec: float,
	body_recoil_3d: Vector3,
	body_tilt_z: float,
	is_slashing_body: bool = false,
	is_guarding: bool = false
) -> void:
	if is_dead:
		if not _is_dead:
			_is_dead = true
			_death_drop_t = 0.0
			_death_drop_vel = Vector3(-0.85 if _flipped else 0.85, 1.35, 0.25)
		cancel_charge()
		_hand_sprite.visible = false
		_death_drop_t += delta
		if _death_drop_t < 0.55:
			_pivot.position += _death_drop_vel * delta
			_death_drop_vel.y -= 5.8 * delta
			if _pivot.position.y < -0.62:
				_pivot.position.y = -0.62
				_death_drop_vel.y = absf(_death_drop_vel.y) * 0.25
			_pivot.rotation.z += (4.0 if not _flipped else -4.0) * delta
		return

	_is_dead = false
	if melee_cooldown > 0.0:
		melee_cooldown = maxf(0.0, melee_cooldown - delta)
	if sidearm_cooldown > 0.0:
		sidearm_cooldown = maxf(0.0, sidearm_cooldown - delta)
	cooldown_timer = minf(melee_cooldown, sidearm_cooldown)

	if _sidearm_display_timer > 0.0:
		_sidearm_display_timer -= delta
		if _sidearm_display_timer <= 0.0 and weapon_id != active_melee_id:
			_apply_visual_weapon(active_melee_id)

	if _melee_swing_timer > 0.0 and weapon_id == "cyber_katana":
		_aim_dir = _swing_dir
	elif aim_dir.length_squared() > 0.001:
		_aim_dir = aim_dir.normalized()
	_flipped = _aim_dir.x < 0.0
	var flip_sign: float = -1.0 if _flipped else 1.0

	_recoil_dist = lerpf(_recoil_dist, 0.0, minf(delta * 16.0, 1.0))
	_recoil_rot = lerpf(_recoil_rot, 0.0, minf(delta * 14.0, 1.0))
	_equip_pop = lerpf(_equip_pop, 1.0, minf(delta * 18.0, 1.0))
	_draw_flash = maxf(0.0, _draw_flash - delta)

	if _melee_swing_timer > 0.0:
		_melee_swing_timer = maxf(0.0, _melee_swing_timer - delta)
		var u: float = 1.0 - (_melee_swing_timer / maxf(_melee_swing_duration, 0.01))
		var ease_u: float = 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 3.0)
		_melee_current_offset = lerpf(_melee_from_angle, _melee_to_angle, ease_u)
	elif riposte_ratio > 0.0 and not is_guarding:
		_melee_current_offset = lerpf(_melee_current_offset, -1.25, minf(delta * 22.0, 1.0))
	elif is_guarding:
		_melee_current_offset = lerpf(_melee_current_offset, 0.92, minf(delta * 26.0, 1.0))
	elif _iai_charge_ratio > 0.05:
		_melee_current_offset = lerpf(_melee_current_offset, -1.75, minf(delta * 18.0, 1.0))
	else:
		var target_rest: float = -0.55 if _melee_combo_sign > 0.0 else 0.55
		_melee_current_offset = lerpf(_melee_current_offset, target_rest, minf(delta * 14.0, 1.0))

	var target_draw: float = 0.0 if ((is_holstered and riposte_ratio <= 0.0) or is_dashing) else 1.0
	var blend_speed: float = 30.0 if target_draw > _draw_blend else 22.0
	_draw_blend = lerpf(_draw_blend, target_draw, minf(delta * blend_speed, 1.0))

	if _draw_blend <= 0.04:
		visible = false
		_weapon_sprite.visible = false
		_hand_sprite.visible = false
		_charge_ring.visible = false
		_charge_beam.visible = false
		return

	visible = true
	_weapon_sprite.visible = true

	var idle_bob: float = sin(time_sec * 3.5) * 0.012
	var drawn_x: float = (0.24 if is_slashing_body else 0.12) * flip_sign
	var drawn_y: float = (0.86 if is_slashing_body else 0.84) + (0.0 if is_slashing_body else idle_bob)
	if is_hit:
		drawn_y = 0.88
	var drawn_z: float = -0.048 if (_aim_dir.y < -0.52) else 0.062

	var planar_angle: float = atan2(-_aim_dir.y, _aim_dir.x)
	var drawn_rot: float = planar_angle + (_recoil_rot * flip_sign) + body_tilt_z * 0.45
	if is_hit:
		drawn_rot = planar_angle + 0.48 * flip_sign
	elif weapon_id == "cyber_katana":
		drawn_rot = planar_angle + _melee_current_offset * flip_sign

	var charge_shake := Vector3.ZERO
	if _iai_charge_ratio > 0.05:
		var amp: float = 0.024 * _iai_charge_ratio
		charge_shake = Vector3(randf_range(-amp, amp), randf_range(-amp, amp), 0.0)

	_guard_impact = maxf(0.0, _guard_impact - delta)
	charge_shake.x += sin(_guard_impact * 160.0) * _guard_impact * 0.22
	position = Vector3(drawn_x, drawn_y, drawn_z) + body_recoil_3d + charge_shake
	_pivot.position = Vector3.ZERO
	_pivot.rotation = Vector3(0.0, 0.0, drawn_rot)

	_hand_sprite.visible = _draw_blend > 0.45

	var recoil_m: float = _recoil_dist * 0.013
	var w_off_x: float = 0.16
	var w_off_y: float = 0.03 * flip_sign
	var hand_x: float = 0.02
	var hand_y: float = -0.025 * flip_sign
	var muzzle_x: float = 0.50
	var muzzle_y: float = 0.04 * flip_sign
	match weapon_id:
		"pulse_rifle":
			w_off_x = 0.16; w_off_y = 0.035 * flip_sign
			hand_x = 0.02; hand_y = -0.025 * flip_sign
			muzzle_x = 0.50; muzzle_y = 0.05 * flip_sign
		"neon_shotgun":
			w_off_x = 0.20; w_off_y = 0.03 * flip_sign
			hand_x = 0.03; hand_y = -0.02 * flip_sign
			muzzle_x = 0.58; muzzle_y = 0.045 * flip_sign
		"rail_cannon":
			w_off_x = 0.24; w_off_y = 0.03 * flip_sign
			hand_x = 0.03; hand_y = -0.02 * flip_sign
			muzzle_x = 0.70; muzzle_y = 0.035 * flip_sign
		"cyber_katana":
			w_off_x = 0.42; w_off_y = 0.01 * flip_sign
			hand_x = 0.0; hand_y = 0.0
			muzzle_x = 0.88; muzzle_y = 0.01 * flip_sign

	var draw_sc: float = lerpf(0.35, 1.0, _draw_blend) * _equip_pop
	_weapon_sprite.flip_v = _flipped
	_weapon_sprite.scale = Vector3(draw_sc, draw_sc, 1.0)
	_weapon_sprite.position = Vector3((w_off_x - recoil_m) * _draw_blend, w_off_y, 0.0)

	_hand_sprite.flip_v = _flipped
	_hand_sprite.scale = Vector3(draw_sc, draw_sc, 1.0)
	_hand_sprite.position = Vector3((hand_x - recoil_m) * _draw_blend, hand_y, 0.016)
	_muzzle_marker.position = Vector3(muzzle_x - recoil_m, muzzle_y, 0.01)

	var alpha_vis: float = clampf(_draw_blend * 1.4, 0.0, 1.0)
	var base_w_tint: Color = config.get("tint", Color(1.06, 1.08, 1.12, 1.0)) if weapon_id == "cyber_katana" else Color(1.06, 1.08, 1.12, 1.0)
	var tint := Color(base_w_tint.r, base_w_tint.g, base_w_tint.b, alpha_vis)
	if is_hit:
		tint = Color(2.8, 0.55, 0.65, alpha_vis)
	elif riposte_ratio > 0.0:
		var glow: float = 2.6 + 0.25 * sin(time_sec * 18.0)
		tint = Color(glow, glow * 0.80, 0.30, alpha_vis)
	elif is_guarding:
		tint = Color(1.4, 2.2, 2.5, alpha_vis)
	elif _iai_charge_ratio > 0.05:
		var g: float = 1.2 + _iai_charge_ratio * 1.6
		tint = Color(g * 1.15, g * 1.02, g * 0.55, alpha_vis)
	elif _draw_flash > 0.0:
		var f: float = 1.0 + (_draw_flash / 0.18) * 0.85
		tint = Color(f, f * 1.12, f * 1.25, alpha_vis)

	_weapon_sprite.modulate = tint
	_hand_sprite.modulate = tint
	if _weapon_shader_mat != null:
		_weapon_shader_mat.set_shader_parameter("riposte_gold", clampf(riposte_ratio, 0.0, 1.0))
		_weapon_shader_mat.set_shader_parameter("charge_boost", maxf(_iai_charge_ratio, 0.55 if is_guarding else 0.0))

	if _iai_charge_ratio > 0.05:
		var c: Color = GameData.COLOR_GOLD if _iai_charge_ratio >= 0.85 else GameData.COLOR_CYBER_CYAN
		_charge_ring.visible = true
		var r_sc: float = lerpf(0.34, 0.06, _iai_charge_ratio)
		_charge_ring.scale = Vector3(r_sc, r_sc, r_sc)
		_charge_ring_mat.albedo_color = Color(c.r * 2.8, c.g * 2.8, c.b * 2.8, 0.42 + _iai_charge_ratio * 0.58)
		_charge_beam.visible = true
		var bw: float = 0.016 + _iai_charge_ratio * 0.036
		_charge_beam.scale = Vector3(1.0, bw / 0.022, bw / 0.022)
		_charge_beam_mat.albedo_color = Color(c.r * 2.5, c.g * 2.5, c.b * 2.5, 0.18 + _iai_charge_ratio * 0.60)
	else:
		_charge_ring.visible = false
		_charge_beam.visible = false


func trigger_dash_thrust(dir: Vector2, player: PlayerActor, arena: Node) -> bool:
	if melee_cooldown > 0.0:
		return false
	_aim_dir = dir.normalized()
	_sidearm_display_timer = 0.0
	_apply_visual_weapon("cyber_katana")
	melee_cooldown = 0.28 / maxf(player.get_effective_attack_speed(), 0.35)
	var riposte: bool = player.consume_parry_counter()
	var pursuit_mult := PlayerActor.PURSUIT_DAMAGE_MULT if player.consume_pursuit() else 1.0
	var roll: Dictionary = player.roll_damage(22.0 * 1.35 * pursuit_mult * player.get_effective_damage_mult() * (player.get_riposte_damage_mult() if riposte else 1.0), riposte)
	player.on_weapon_action("melee_heavy", 1.0, _aim_dir, GameData.COLOR_GOLD if riposte else GameData.COLOR_CYBER_CYAN)
	player._slash_lunge_vel = Vector2.ZERO
	arena.call("perform_dash_thrust", player.pos2d, _aim_dir, float(roll.damage), bool(roll.crit), 52.0 * player.get_effective_stagger_mult())
	if riposte and player.has_run_action("act_riposte_wave"):
		arena.call("spawn_projectile", player.pos2d, _aim_dir, 860.0, float(roll.damage) * 1.2, GameData.COLOR_GOLD, true, 18.0, 2, 0.72, true, 0.0, 35.0, true, "crescent", 0.0, CombatLedger.SOURCE_KATANA_WAVE)
	AudioSfx.play("katana_slash", 0.05, 1.0)
	return true
