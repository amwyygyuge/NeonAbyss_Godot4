class_name EnemyActor
extends Node3D

## 2.5D Hardcore Action Enemy & 2-Phase Boss CTHULHU-OS:
## - Unified Billboard Shader HP Bar (left-aligned HP + white delayed damage trail + gold stagger fill!)
## - Visceral melee hit reaction (hitstun, strong knockback, squash/stretch, recoil tilt, 2-phase white->crimson flash)
## - Clean gold (parryable) vs crimson (unblockable) attack telegraphs (body glow only, no ground ring/sound clutter)
## - Stagger -> Executable [U] red-gold lock-on ring + spinning diamond, Bomber Bowling physics

signal boss_phase_changed(phase: int)
## 章节首领的幕推进广播（普通敌人从不发射）；`def` 是幕数据，含横幅文案。
signal boss_act_changed(act: int, def: Dictionary)
## 训练机偶专用：每次实际吃伤害时上报，教程只按命中次数推进。
signal hit_received(amount: float)

const S: float = Arena3DStage.WORLD_SCALE

## 首领通用节奏（默认二阶段提速）；章节首领可覆盖成自己的幕表。
const BOSS_PHASE2_MOVE_MULT: float = 1.28
const BOSS_PHASE1_SPIRAL: float = 1.05
const BOSS_PHASE2_SPIRAL: float = 1.70
const BOSS_PHASE1_PATTERN_CD: float = 1.55
const BOSS_PHASE2_PATTERN_CD: float = 1.05
## 首领弹幕前摇：先蓄能再开火，贴身近战也能读到弹幕即将到来。
const BOSS_PATTERN_TELEGRAPH: float = 0.55
const BOSS_PATTERN_TELEGRAPH_PHASE2: float = 0.48

## 两套伤害通道分开缩放：接触只做走位税，预警招式才是真实威胁。
const DIFFICULTY_CONTACT_SCALE: float = 0.18
const DIFFICULTY_ATTACK_SCALE: float = 0.22
## 接触税节拍：同一敌人 0.75s 内只结算一次，玩家侧另有 0.35s 全局无敌。
const CONTACT_HIT_INTERVAL: float = 0.75
## 红色不可格挡突进比金色可弹反突进更疼。
const LUNGE_DMG_MULT_PARRYABLE: float = 1.0
const LUNGE_DMG_MULT_UNBLOCKABLE: float = 1.25
## 邪眼无人机双发齐射单发更轻：三连发靠弹数叠加压力。
const SHOOTER_TWIN_SHOT_MULT: float = 0.85
## 收割者环形弹幕靠密度施压，单发低于突进。
const REAPER_RING_DMG_MULT: float = 0.70
## 远程弹幕前摇可读性：枪口蓄能球，贴身近战也不怕被刀光遮住。
const RANGED_TELEGRAPH_AI: Array[String] = ["shooter", "hazard_caster", "brood_caster"]
## 血量 <=20% 才触发一击斩杀；高于 20% 但架势打空时触发破防重创 + 晕眩 + 重置架势条。
const EXEC_LOW_HP_RATIO: float = 0.20
## 深渊印记只在低 SAN 路线由重击/弹反施加，三层转化成短暂处决窗口。
const ABYSS_MARK_MAX_STACKS: int = 3
const ABYSS_MARK_DURATION: float = 2.8
const ABYSS_TRANSFORM_DURATION: float = 2.4
const ABYSS_TRANSFORM_STAGGER_SEC: float = 1.8
## 金招最后 0.14 秒爆白闪，锚定按 [L] 弹反的精准拍点。
const PARRY_FLASH_LEAD: float = 0.14
## 未拿到攻击令牌的近战怪在外围环伺游走，不贴脸堆叠。
const OUTER_ORBIT_MIN: float = 195.0
const OUTER_ORBIT_MAX: float = 265.0
const CHARGE_ORB_RADIUS: float = 0.075
const CHARGE_ORB_FORWARD_SCALE: float = 1.6
const CHARGE_ORB_MIN_SCALE: float = 0.45
const CHARGE_ORB_GROWTH: float = 1.05
const CHARGE_ORB_ALPHA_MIN: float = 0.50
const CHARGE_ORB_ALPHA_MAX: float = 0.95
## 理智幻影是贴身骚扰，不是处决级威胁。
const PHANTOM_CONTACT_DAMAGE: float = 4.0
const PHANTOM_ATTACK_DAMAGE: float = 14.0
## 同波敌人接近时按实例 id 各取一个扇区角，避免多只共用同一条 nav 射线叠成一坨。
const FLANK_MAX_ANGLE: float = 0.96
const FLANK_RADIUS: float = 300.0
## 黄金比例步进：连续实例 id 在扇区内低差异分布，相邻出生的敌人不会拿到同一角度。
const FLANK_SEED_STEP: float = 0.6180339887

var pos2d: Vector2 = Vector2.ZERO
var enemy_id: String = "cyber_husk"
var display_name: String = ""
var ai_type: String = "chaser"
## 训练关当前课目：passive / parry / dodge / execute；普通敌人始终为空。
var training_lesson: String = ""
var is_boss: bool = false
var is_phantom: bool = false
var _phantom_life: float = 0.0
var cryo_timer: float = 0.0
var drone_slow_timer: float = 0.0
var bleed_timer: float = 0.0
var bleed_dps: float = 0.0
var front_armor_ratio: float = 0.0
var facing_dir: Vector2 = Vector2.RIGHT
var _deep_one_combo_left: int = 0
var _deep_one_stealthed: bool = false
var _deep_one_ripple_cd: float = 0.0
var max_hp: float = 88.0
var hp: float = 88.0
var max_stagger: float = 60.0
var stagger: float = 0.0
var staggered_timer: float = 0.0
## 首领被处决后短暂不可再次处决：允许继续输出/削韧，但不允许 [U] 连点锁死首领。
var execution_lock_timer: float = 0.0
var abyss_mark_stacks: int = 0
var abyss_mark_timer: float = 0.0
var abyss_transformed_timer: float = 0.0
var stun_timer: float = 0.0
var speed: float = 152.0
var radius: float = 17.0
var contact_damage: float = 5.0
var attack_damage: float = 18.0
var _flank_angle: float = 0.0
var xp_value: int = 18
var score_value: int = 55
var body_color: Color = GameData.COLOR_ABYSS_CRIMSON
var accent_color: Color = GameData.COLOR_ABYSS_GREEN

# Attack Telegraph & Lunge State
var telegraph_timer: float = 0.0
var telegraph_duration: float = 0.56
var telegraph_kind: String = "" # "parryable" (Gold) or "unblockable" (Crimson)
var telegraph_ranged: bool = false
var _parry_flash_triggered: bool = false
var _has_attack_token: bool = false
var _orbit_sign: float = 1.0
var _charge_orb: MeshInstance3D = null
var _charge_orb_mat: StandardMaterial3D = null
var _tele_ground_root: Node3D = null
var _tele_ground_bg: MeshInstance3D = null
var _tele_ground_bg_mat: StandardMaterial3D = null
var _tele_ground_fill: MeshInstance3D = null
var _tele_ground_fill_mat: StandardMaterial3D = null
var lunge_timer: float = 0.0
var lunge_dir: Vector2 = Vector2.ZERO
var lunge_hit_done: bool = false
var lunge_parryable: bool = true
var _attack_cycle: int = 0
var _melee_cd: float = 0.0
var _contact_cd: float = 0.0

# 本局的古神协议与攻击节奏：由 `CombatArena._apply_run_modifiers` 在出生时注入。
var protocols: ProtocolRules = ProtocolRules.new()
var attack_rate_mult: float = 1.0
var _placeholder_rig: PlaceholderRig = null

# Bomber Bowling State
var is_launched_bomb: bool = false
var launch_vel: Vector2 = Vector2.ZERO
var launch_timer: float = 0.0
var _launch_trail_cd: float = 0.0

var _shoot_cd: float = 2.0
var _shoot_timer: float = 1.2
var _preferred_dist: float = 280.0
var _explosion_radius: float = 114.0

# Visceral Hit Feedback States
var _hit_flash: float = 0.0
var _hit_flash_max: float = 0.16
var _hitstun_timer: float = 0.0
var _hit_shake_timer: float = 0.0
var _hit_tilt_z: float = 0.0
var _hit_squash: Vector2 = Vector2.ONE
var last_hit_interrupted: bool = false

var _time: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _boss_phase: int = 1
## 二阶段入场阈值：默认半血；第一章首领改成七成血以对齐三幕剧本。
var boss_phase_two_ratio: float = 0.5
var _boss_pattern_idx: int = 0
var _pending_boss_pattern: int = -1
var _boss_spiral_angle: float = 0.0

var _sprite: Sprite3D = null
var _sprite_mat: ShaderMaterial = null
var _contact_shadow: Sprite3D = null
var _ground_glow: Sprite3D = null
var _ground_glow_mat: StandardMaterial3D = null
var _ground_glow_base_col: Color = Color(0.58, 0.22, 0.96, 0.45)
var _pulse_phase: float = 0.0
var _bar_mesh: MeshInstance3D = null
var _bar_mat: ShaderMaterial = null
var _hp_trail_ratio: float = 1.0
var _hp_trail_delay: float = 0.0
var _exec_ring: MeshInstance3D = null
var _exec_ring_mat: Material = null
var _exec_diamond: MeshInstance3D = null
var _exec_diamond_mat: Material = null
var _boss_ring_mat: Material = null
var _boss_light: OmniLight3D = null
var _boss_ring: MeshInstance3D = null

var _has_sheet: bool = false
var _sheet_total_frames: int = 60
var _anim_frame_f: float = 0.0
var _anim_fps: float = 60.0
var _hover_height: float = 0.0
var _sprite_base_y: float = 0.60
var _bar_base_y: float = 1.15


func setup(id: String, spawn_pos: Vector2, difficulty_scale: float = 1.0) -> void:
	enemy_id = id
	var cfg: Dictionary = GameData.ENEMIES.get(id, GameData.ENEMIES["cyber_husk"])
	display_name = str(cfg["name"])
	ai_type = str(cfg["ai"])
	front_armor_ratio = float(cfg.get("front_armor_ratio", 0.0))
	is_boss = bool(cfg.get("is_boss", false))
	max_hp = float(cfg["hp"])
	hp = max_hp
	max_stagger = float(cfg.get("stagger_max", 60.0)) * (1.0 if is_boss else (0.85 + 0.15 * difficulty_scale))
	stagger = 0.0
	staggered_timer = 0.0
	stun_timer = 0.0
	execution_lock_timer = 0.0
	abyss_mark_stacks = 0
	abyss_mark_timer = 0.0
	abyss_transformed_timer = 0.0
	speed = float(cfg["speed"]) * (1.0 + (difficulty_scale - 1.0) * 0.16)
	radius = float(cfg["radius"])
	var diff_span: float = difficulty_scale - 1.0
	contact_damage = float(cfg["contact_damage"]) * (1.0 + diff_span * DIFFICULTY_CONTACT_SCALE)
	attack_damage = float(cfg["attack_damage"]) * (1.0 + diff_span * DIFFICULTY_ATTACK_SCALE)
	xp_value = int(cfg["xp"])
	score_value = int(cfg["score"])
	body_color = cfg["color"]
	accent_color = cfg["accent"]
	_shoot_cd = float(cfg.get("shoot_cd", 2.0))
	_shoot_timer = randf_range(0.55, _shoot_cd)
	_melee_cd = randf_range(0.35, 0.95)
	_preferred_dist = float(cfg.get("preferred_dist", 280.0))
	_explosion_radius = float(cfg.get("explosion_radius", 114.0))
	_anim_fps = float(cfg.get("anim_fps", 56.0))
	_anim_frame_f = randf_range(0.0, 60.0)

	pos2d = spawn_pos
	position = Arena3DStage.to_world(pos2d, 0.0)
	var flank_seed: float = fposmod(float(get_instance_id()) * FLANK_SEED_STEP, 1.0)
	_flank_angle = lerpf(-FLANK_MAX_ANGLE, FLANK_MAX_ANGLE, flank_seed)
	_orbit_sign = 1.0 if (get_instance_id() % 2 == 0) else -1.0
	_has_attack_token = false
	_parry_flash_triggered = false
	_build_3d_visuals(cfg)


## 波次血量倍率在出生后统一施加：只改 HP，不动难度已经算好的移速/伤害/失衡。
## 首领血量由 `ENEMIES` 基础值与 `boss_hp_mult` 决定，不吃波次倍率。
func apply_wave_hp_scale(scale: float) -> void:
	if is_boss or scale <= 1.0:
		return
	max_hp *= scale
	hp = max_hp


func _build_3d_visuals(cfg: Dictionary) -> void:
	var target_h_m: float = clampf(radius * S * 4.5, 1.05, 1.85)
	_hover_height = 0.0
	if is_boss:
		target_h_m = 2.95
		_hover_height = 0.20
	elif enemy_id == "eyeball_drone":
		target_h_m = 1.25
		_hover_height = 0.42
	elif enemy_id == "abyss_reaper":
		target_h_m = 2.05
	elif enemy_id == "tentacle_host":
		target_h_m = 1.88
	elif enemy_id == "cyber_husk":
		target_h_m = 1.48
	elif enemy_id == "neon_bomber":
		target_h_m = 1.12

	if ResourceLoader.exists("res://assets/textures/vfx/contact_shadow.png"):
		_contact_shadow = Sprite3D.new()
		_contact_shadow.texture = load("res://assets/textures/vfx/contact_shadow.png") as Texture2D
		_contact_shadow.rotation_degrees.x = -90.0
		_contact_shadow.position = Vector3(0.0, 0.015, 0.0)
		_contact_shadow.pixel_size = (radius * S * 2.55) / 128.0
		_contact_shadow.shaded = false
		_contact_shadow.transparent = true
		_contact_shadow.modulate = Color(1.0, 1.0, 1.0, 0.65 if _hover_height > 0.1 else 0.85)
		add_child(_contact_shadow)

	_sprite = Sprite3D.new()
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.alpha_scissor_threshold = 0.42
	_sprite.double_sided = true
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.rotation_degrees.x = -32.0

	var cols: int = int(cfg.get("sheet_cols", 4))
	var rows: int = int(cfg.get("sheet_rows", 3))
	_sheet_total_frames = maxi(cols * rows, 1)
	_anim_frame_f = randf_range(0.0, float(_sheet_total_frames))
	_pulse_phase = randf_range(0.0, TAU)

	var sheet_path: String = str(cfg.get("sheet_path", ""))
	var spath: String = str(cfg.get("sprite_path", ""))
	var active_tex_path: String = ""
	if sheet_path != "" and ResourceLoader.exists(sheet_path):
		var sheet := load(sheet_path) as Texture2D
		if sheet != null:
			_sprite.texture = sheet
			_sprite.hframes = cols
			_sprite.vframes = rows
			_sprite.frame = int(_anim_frame_f) % _sheet_total_frames
			_has_sheet = true
			active_tex_path = sheet_path
			var cell_h: float = float(sheet.get_height()) / float(rows)
			_sprite.pixel_size = target_h_m / maxf(cell_h, 1.0)
	elif spath != "" and ResourceLoader.exists(spath):
		var tex := load(spath) as Texture2D
		if tex != null:
			_sprite.texture = tex
			active_tex_path = spath
			_sprite.pixel_size = target_h_m / maxf(float(tex.get_height()), 1.0)

	# 美术资产未落盘时：用主题色体块替身，保证敌人可见可打，绝不套用别家精灵表。
	_sprite.visible = _sprite.texture != null
	if _sprite.texture == null:
		_build_placeholder_body(target_h_m)

	# Upgraded 2.5D Diorama Shader: 2D sculpted normals + selective HDR emission + dual neon rim + foot AO
	if _sprite.texture != null and ResourceLoader.exists("res://shaders/paper_diorama.gdshader"):
		_sprite_mat = ShaderMaterial.new()
		_sprite_mat.shader = load("res://shaders/paper_diorama.gdshader") as Shader
		_sprite_mat.set_shader_parameter("sprite_tex", _sprite.texture)
		_sprite_mat.set_shader_parameter("hframes", cols if _has_sheet else 1)
		_sprite_mat.set_shader_parameter("vframes", rows if _has_sheet else 1)
		_sprite_mat.set_shader_parameter("pulse_phase", _pulse_phase)

		var norm_path: String = active_tex_path.replace(".png", "_normal.png")
		if active_tex_path != "" and ResourceLoader.exists(norm_path):
			_sprite_mat.set_shader_parameter("normal_tex", load(norm_path) as Texture2D)
			_sprite_mat.set_shader_parameter("use_normal_map", true)
			_sprite_mat.set_shader_parameter("normal_depth", 1.15)
		else:
			_sprite_mat.set_shader_parameter("use_normal_map", false)

		var em_path: String = active_tex_path.replace(".png", "_emission.png")
		if active_tex_path != "" and ResourceLoader.exists(em_path):
			_sprite_mat.set_shader_parameter("emission_tex", load(em_path) as Texture2D)
			_sprite_mat.set_shader_parameter("use_emission_map", true)
		else:
			_sprite_mat.set_shader_parameter("use_emission_map", false)

		var em_energy: float = 1.25
		var rough_v: float = 0.62
		var spec_v: float = 0.36
		var foot_ao: float = 0.22
		var gain_v: float = 1.18
		var norm_d: float = 0.82
		var glow_col := Color(0.95, 0.22, 0.45, 0.14)
		match enemy_id:
			"cyber_husk":
				em_energy = 1.65
				rough_v = 0.54
				spec_v = 0.44
				foot_ao = 0.20
				gain_v = 1.62
				norm_d = 0.85
				glow_col = Color(0.92, 0.18, 0.40, 0.12)
			"neon_bomber":
				em_energy = 0.72
				rough_v = 0.48
				spec_v = 0.50
				foot_ao = 0.20
				gain_v = 1.12
				norm_d = 0.88
				glow_col = Color(1.0, 0.50, 0.08, 0.18)
			"eyeball_drone":
				em_energy = 1.12
				rough_v = 0.46
				spec_v = 0.52
				foot_ao = 0.06
				gain_v = 1.15
				norm_d = 0.90
				glow_col = Color(0.42, 1.0, 0.14, 0.16)
			"tentacle_host":
				em_energy = 1.35
				rough_v = 0.44
				spec_v = 0.52
				foot_ao = 0.24
				gain_v = 1.18
				norm_d = 0.88
				glow_col = Color(0.60, 0.20, 1.0, 0.16)
			"abyss_reaper":
				em_energy = 1.55
				rough_v = 0.50
				spec_v = 0.48
				foot_ao = 0.10
				gain_v = 1.48
				norm_d = 0.86
				glow_col = Color(1.0, 0.14, 0.32, 0.18)
			"boss_cthulhu_os":
				em_energy = 1.35
				rough_v = 0.48
				spec_v = 0.50
				foot_ao = 0.08
				gain_v = 1.25
				norm_d = 0.90
				glow_col = Color(0.66, 0.18, 1.0, 0.22)

		_ground_glow_base_col = glow_col
		_sprite_mat.set_shader_parameter("albedo_gain", gain_v)
		_sprite_mat.set_shader_parameter("emission_energy", em_energy)
		_sprite_mat.set_shader_parameter("roughness_val", rough_v)
		_sprite_mat.set_shader_parameter("specular_val", spec_v)
		_sprite_mat.set_shader_parameter("foot_ao_strength", foot_ao)
		_sprite_mat.set_shader_parameter("normal_depth", norm_d)
		_sprite_mat.set_shader_parameter("dissolve_color", accent_color)
		var is_compat: float = 1.0 if (OS.has_feature("web") or RenderingServer.get_current_rendering_method() == "gl_compatibility") else 0.0
		_sprite_mat.set_shader_parameter("compat_mode", is_compat)
		_sprite.material_override = _sprite_mat

	# Subtle additive neon floor pool under enemies -> visually couples sprites onto wet PBR tiles
	if not is_boss and ResourceLoader.exists("res://assets/textures/vfx/ground_glow.png"):
		var glow_tex := load("res://assets/textures/vfx/ground_glow.png") as Texture2D
		if glow_tex != null:
			_ground_glow = Sprite3D.new()
			_ground_glow.texture = glow_tex
			_ground_glow.rotation_degrees.x = -90.0
			_ground_glow.position = Vector3(0.0, 0.024, 0.0)
			_ground_glow.pixel_size = (radius * S * 5.2) / 256.0
			_ground_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_ground_glow_mat = StandardMaterial3D.new()
			_ground_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_ground_glow_mat.albedo_texture = glow_tex
			_ground_glow_mat.albedo_color = _ground_glow_base_col
			_ground_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_ground_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_ground_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			_ground_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_ground_glow.material_override = _ground_glow_mat
			add_child(_ground_glow)

	_sprite_base_y = target_h_m * 0.42 + _hover_height
	_bar_base_y = target_h_m * 0.90 + _hover_height + 0.14
	_sprite.position = Vector3(0.0, _sprite_base_y, 0.0)
	add_child(_sprite)
	_build_charge_orb()
	_build_telegraph_visuals()

	# Executable [U] Cyber Lock-On Ring + Overhead Targeting Reticle
	var exec_sh := load("res://shaders/exec_lock_reticle.gdshader") as Shader
	_exec_ring = MeshInstance3D.new()
	if exec_sh != null:
		var er_plane := PlaneMesh.new()
		var er_d: float = radius * S * 3.15
		er_plane.size = Vector2(er_d, er_d)
		_exec_ring.mesh = er_plane
		var er_sm := ShaderMaterial.new()
		er_sm.shader = exec_sh
		er_sm.set_shader_parameter("mode", 1)
		er_sm.set_shader_parameter("ring_color", Color(1.0, 0.16, 0.30, 1.0))
		er_sm.set_shader_parameter("urgency", 0.9)
		_exec_ring_mat = er_sm
	else:
		var erm := TorusMesh.new()
		erm.inner_radius = radius * S * 1.25
		erm.outer_radius = radius * S * 1.52
		erm.rings = 28
		erm.ring_segments = 6
		_exec_ring.mesh = erm
		_exec_ring.scale = Vector3(1.0, 0.16, 1.0)
		var er_std := StandardMaterial3D.new()
		er_std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		er_std.albedo_color = Color(1.0, 0.16, 0.30, 0.95) * 2.6
		er_std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		er_std.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_exec_ring_mat = er_std
	_exec_ring.position = Vector3(0.0, 0.06, 0.0)
	_exec_ring.material_override = _exec_ring_mat
	_exec_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exec_ring.visible = false
	add_child(_exec_ring)

	_exec_diamond = MeshInstance3D.new()
	if exec_sh != null:
		var dq := QuadMesh.new()
		var q_sz: float = 0.68 if is_boss else 0.44
		dq.size = Vector2(q_sz, q_sz)
		_exec_diamond.mesh = dq
		_exec_diamond.rotation_degrees.x = -32.0
		var d_sm := ShaderMaterial.new()
		d_sm.shader = exec_sh
		d_sm.set_shader_parameter("mode", 0)
		d_sm.set_shader_parameter("ring_color", Color(1.0, 0.22, 0.34, 1.0))
		d_sm.set_shader_parameter("urgency", 1.0)
		_exec_diamond_mat = d_sm
	else:
		var dm := BoxMesh.new()
		var d_sz: float = 0.24 if is_boss else 0.16
		dm.size = Vector3(d_sz, d_sz, d_sz)
		_exec_diamond.mesh = dm
		var d_std := StandardMaterial3D.new()
		d_std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		d_std.albedo_color = Color(1.0, 0.22, 0.34, 1.0) * 3.0
		d_std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		d_std.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_exec_diamond_mat = d_std
	_exec_diamond.material_override = _exec_diamond_mat
	_exec_diamond.position = Vector3(0.0, _bar_base_y + 0.32, 0.0)
	_exec_diamond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exec_diamond.visible = false
	add_child(_exec_diamond)

	# Unified Shader Billboard HP + White Damage Trail + Gold Stagger Bar
	if not is_boss:
		var bw: float = clampf(radius * S * 3.3, 0.56, 1.18)
		_bar_mesh = MeshInstance3D.new()
		var q_bar := QuadMesh.new()
		q_bar.size = Vector2(bw, 0.115)
		_bar_mesh.mesh = q_bar
		if ResourceLoader.exists("res://shaders/enemy_bar_3d.gdshader"):
			_bar_mat = ShaderMaterial.new()
			_bar_mat.shader = load("res://shaders/enemy_bar_3d.gdshader") as Shader
			_bar_mat.set_shader_parameter("hp_ratio", 1.0)
			_bar_mat.set_shader_parameter("hp_trail", 1.0)
			_bar_mat.set_shader_parameter("stagger_ratio", 0.0)
			_bar_mat.set_shader_parameter("is_staggered", 0.0)
			_bar_mat.set_shader_parameter("hit_pulse", 0.0)
			_bar_mat.set_shader_parameter("hp_color", Color(1.0, 0.22, 0.34, 1.0) if ai_type != "elite_reaper" else Color(1.0, 0.24, 0.72, 1.0))
			_bar_mat.set_shader_parameter("stagger_color", GameData.COLOR_GOLD)
			_bar_mesh.material_override = _bar_mat
		_bar_mesh.position = Vector3(0.0, _bar_base_y, 0.0)
		_bar_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bar_mesh.visible = false
		add_child(_bar_mesh)
	else:
		_boss_light = OmniLight3D.new()
		_boss_light.position = Vector3(0.0, 1.15, 0.0)
		_boss_light.light_color = GameData.COLOR_ABYSS_PURPLE
		_boss_light.light_energy = 3.2
		_boss_light.omni_range = 5.8
		_boss_light.omni_attenuation = 1.4
		_boss_light.light_volumetric_fog_energy = 2.8
		add_child(_boss_light)

		_boss_ring = MeshInstance3D.new()
		if exec_sh != null:
			var bp := PlaneMesh.new()
			var bd: float = radius * S * 3.05
			bp.size = Vector2(bd, bd)
			_boss_ring.mesh = bp
			var bsm := ShaderMaterial.new()
			bsm.shader = exec_sh
			bsm.set_shader_parameter("mode", 1)
			bsm.set_shader_parameter("ring_color", GameData.COLOR_ABYSS_PURPLE)
			bsm.set_shader_parameter("urgency", 0.35)
			_boss_ring_mat = bsm
		else:
			var tm := TorusMesh.new()
			tm.inner_radius = radius * S * 1.35
			tm.outer_radius = radius * S * 1.44
			tm.rings = 40
			tm.ring_segments = 6
			_boss_ring.mesh = tm
			_boss_ring.scale = Vector3(1.0, 0.14, 1.0)
			var rm := StandardMaterial3D.new()
			rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.albedo_color = GameData.COLOR_ABYSS_PURPLE * 2.2
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_boss_ring_mat = rm
		_boss_ring.position = Vector3(0.0, 0.04, 0.0)
		_boss_ring.material_override = _boss_ring_mat
		_boss_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_boss_ring)


func is_staggered() -> bool:
	return staggered_timer > 0.0


func _build_charge_orb() -> void:
	if not (ai_type in RANGED_TELEGRAPH_AI):
		return
	var sphere := SphereMesh.new()
	sphere.radius = CHARGE_ORB_RADIUS
	sphere.height = CHARGE_ORB_RADIUS * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	_charge_orb = MeshInstance3D.new()
	_charge_orb.mesh = sphere
	_charge_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_orb_mat = StandardMaterial3D.new()
	_charge_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_orb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_orb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_charge_orb_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_charge_orb_mat.no_depth_test = true
	_charge_orb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_charge_orb_mat.albedo_color = Color(GameData.COLOR_GOLD.r, GameData.COLOR_GOLD.g, GameData.COLOR_GOLD.b, CHARGE_ORB_ALPHA_MIN)
	_charge_orb.material_override = _charge_orb_mat
	_charge_orb.visible = false
	add_child(_charge_orb)


func _build_telegraph_visuals() -> void:
	# 地面攻击轨（近战突进预警：底条标出攻击方向与射程，内条随蓄力进度向前填充）
	_tele_ground_root = Node3D.new()
	_tele_ground_root.position = Vector3(0.0, 0.045, 0.0)
	_tele_ground_root.visible = false
	add_child(_tele_ground_root)

	var strip_len: float = clampf(get_move_speed() * 3.35 * 0.24 * S, 1.45, 2.85)
	var strip_w: float = maxf(radius * S * 1.9, 0.48)

	var bg_plane := PlaneMesh.new()
	bg_plane.size = Vector2(strip_len, strip_w)
	_tele_ground_bg_mat = StandardMaterial3D.new()
	_tele_ground_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tele_ground_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tele_ground_bg_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_tele_ground_bg_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_tele_ground_bg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tele_ground_bg_mat.albedo_color = Color(1.0, 0.82, 0.24, 0.26)
	_tele_ground_bg = MeshInstance3D.new()
	_tele_ground_bg.mesh = bg_plane
	_tele_ground_bg.position = Vector3(strip_len * 0.5, 0.0, 0.0)
	_tele_ground_bg.material_override = _tele_ground_bg_mat
	_tele_ground_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tele_ground_root.add_child(_tele_ground_bg)

	var fill_plane := PlaneMesh.new()
	fill_plane.size = Vector2(strip_len, strip_w * 0.72)
	_tele_ground_fill_mat = StandardMaterial3D.new()
	_tele_ground_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tele_ground_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tele_ground_fill_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_tele_ground_fill_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_tele_ground_fill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tele_ground_fill_mat.albedo_color = Color(1.0, 0.88, 0.30, 0.72)
	_tele_ground_fill = MeshInstance3D.new()
	_tele_ground_fill.mesh = fill_plane
	_tele_ground_fill.position = Vector3(0.0, 0.008, 0.0)
	_tele_ground_fill.material_override = _tele_ground_fill_mat
	_tele_ground_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tele_ground_root.add_child(_tele_ground_fill)


func can_lethal_execute() -> bool:
	if hp <= 0.0 or is_launched_bomb or is_boss:
		return false
	return hp <= max_hp * EXEC_LOW_HP_RATIO


func is_executable() -> bool:
	if hp <= 0.0 or is_launched_bomb or execution_lock_timer > 0.0:
		return false
	if staggered_timer > 0.0:
		return true
	return can_lethal_execute()

func is_abyss_transformed() -> bool:
	return abyss_transformed_timer > 0.0

func add_abyss_mark() -> int:
	if hp <= 0.0 or is_boss or is_phantom or is_launched_bomb or is_abyss_transformed():
		return abyss_mark_stacks
	abyss_mark_timer = ABYSS_MARK_DURATION
	abyss_mark_stacks = mini(ABYSS_MARK_MAX_STACKS, abyss_mark_stacks + 1)
	if abyss_mark_stacks >= ABYSS_MARK_MAX_STACKS:
		abyss_mark_stacks = 0
		abyss_mark_timer = 0.0
		abyss_transformed_timer = ABYSS_TRANSFORM_DURATION
		force_stagger(ABYSS_TRANSFORM_STAGGER_SEC)
	return ABYSS_MARK_MAX_STACKS

func consume_abyss_transformation() -> bool:
	if not is_abyss_transformed():
		return false
	abyss_transformed_timer = 0.0
	return true

func is_stunned() -> bool:
	return stun_timer > 0.0


func reset_stagger() -> void:
	stagger = 0.0
	staggered_timer = 0.0
	_refresh_bars()


func lock_execution(duration: float) -> void:
	execution_lock_timer = maxf(execution_lock_timer, duration)


func apply_stun(duration: float = 2.2) -> void:
	if hp <= 0.0:
		return
	stun_timer = maxf(stun_timer, duration)
	telegraph_timer = 0.0
	telegraph_kind = ""
	_pending_boss_pattern = -1
	lunge_timer = 0.0
	lunge_hit_done = true
	_refresh_bars()


## 教程专用复位：同一只机偶在四节课间复用，避免反复生成/销毁。
func setup_training(lesson: String, spawn_pos: Vector2, hp_value: float, stagger_value: float) -> void:
	training_lesson = lesson
	pos2d = spawn_pos
	position = Arena3DStage.to_world(pos2d, 0.0)
	max_hp = maxf(hp_value, 1.0)
	hp = max_hp
	max_stagger = maxf(stagger_value, 1.0)
	stagger = 0.0
	staggered_timer = 0.0
	stun_timer = 0.0
	telegraph_timer = 0.0
	telegraph_kind = ""
	telegraph_ranged = false
	lunge_timer = 0.0
	lunge_hit_done = true
	_hitstun_timer = 0.0
	_knockback = Vector2.ZERO
	_hp_trail_ratio = 1.0
	_hp_trail_delay = 0.0
	_parry_flash_triggered = false
	_has_attack_token = false
	_melee_cd = 0.85
	_attack_cycle = 0
	attack_damage = 0.0
	contact_damage = 0.0
	_refresh_bars()


func set_training_passive() -> void:
	training_lesson = "passive"
	telegraph_timer = 0.0
	telegraph_kind = ""
	lunge_timer = 0.0
	lunge_hit_done = true
	_parry_flash_triggered = false


func is_training_threat_active() -> bool:
	return telegraph_timer > 0.0 or lunge_timer > 0.0


func is_attacking_parryable() -> bool:
	return (lunge_timer > 0.0 and not lunge_hit_done and lunge_parryable) or (telegraph_timer > 0.0 and telegraph_kind == "parryable" and telegraph_timer <= 0.15)


## Posture-only reward: a perfect parry never deals lethal damage, but it must visibly
## disrupt the attacker's own pattern. Subclasses extend this for signature moves.
func on_player_parried() -> void:
	if is_boss:
		_shoot_timer = maxf(_shoot_timer, 2.0)


func add_stagger(amount: float) -> bool:
	if amount <= 0.0 or hp <= 0.0 or staggered_timer > 0.0:
		return false
	stagger = minf(stagger + amount, max_stagger)
	_refresh_bars()
	if stagger >= max_stagger:
		force_stagger(3.5 if not is_boss else 2.8)
		return true
	return false


func force_stagger(duration: float = 3.5) -> void:
	stagger = max_stagger
	staggered_timer = maxf(staggered_timer, duration)
	telegraph_timer = 0.0
	telegraph_kind = ""
	_pending_boss_pattern = -1
	lunge_timer = 0.0
	lunge_hit_done = true
	_refresh_bars()


func setup_as_phantom(spawn_pos: Vector2) -> void:
	setup("cyber_husk", spawn_pos, 1.0)
	is_phantom = true
	_phantom_life = 5.6
	display_name = "深渊理智幻影"
	max_hp = 1.0
	hp = 1.0
	max_stagger = 20.0
	speed = 278.0
	contact_damage = PHANTOM_CONTACT_DAMAGE
	attack_damage = PHANTOM_ATTACK_DAMAGE
	xp_value = 0
	score_value = 0
	body_color = GameData.COLOR_ABYSS_PURPLE
	accent_color = GameData.COLOR_CYBER_MAGENTA
	_melee_cd = 0.05


func launch_as_bomb(dir: Vector2, launch_speed: float = 740.0) -> void:
	if ai_type != "bomber" or is_launched_bomb:
		return
	is_launched_bomb = true
	launch_vel = dir.normalized() * launch_speed
	launch_timer = 0.52
	staggered_timer = 0.0
	telegraph_timer = 0.0
	lunge_timer = 0.0


func apply_cryo(duration: float = 4.0) -> void:
	cryo_timer = maxf(cryo_timer, duration)


func apply_drone_slow(duration: float = 1.8) -> void:
	drone_slow_timer = maxf(drone_slow_timer, duration)


func apply_bleed(dps: float, duration: float = 3.0) -> void:
	bleed_dps = maxf(bleed_dps, dps)
	bleed_timer = maxf(bleed_timer, duration)


func take_damage(
	amount: float,
	kb_dir: Vector2 = Vector2.ZERO,
	kb_force: float = 120.0,
	stagger_dmg: float = 0.0,
	hitstun_dur: float = 0.0,
	is_heavy_melee: bool = false,
	ignores_armor: bool = false
) -> bool:
	var armor_mult: float = 1.0
	if front_armor_ratio > 0.0 and not ignores_armor and staggered_timer <= 0.0 and kb_dir.length_squared() > 0.001:
		var incoming_from_front: bool = facing_dir.normalized().dot(-kb_dir.normalized()) >= 0.50
		if incoming_from_front:
			armor_mult = clampf(1.0 - front_armor_ratio, 0.1, 1.0)
	# 首领失衡窗口只吃 1.10 倍：一次弹反 + 轨道炮无法直接打空血条；杂兵保留完整 1.28 处决窗口。
	var stagger_hit_mult: float = ((1.10 if is_boss else 1.28) if staggered_timer > 0.0 else 1.0)
	var final_dmg: float = amount * armor_mult * stagger_hit_mult
	hp -= final_dmg
	hit_received.emit(amount)
	_hp_trail_delay = 0.14
	last_hit_interrupted = false

	_hit_flash_max = 0.20 if is_heavy_melee else 0.15
	_hit_flash = _hit_flash_max
	_hit_shake_timer = maxf(_hit_shake_timer, 0.19 if is_heavy_melee else 0.12)

	var dir_n: Vector2 = kb_dir.normalized() if kb_dir.length_squared() > 0.001 else Vector2.RIGHT
	var tilt_sign: float = -1.0 if dir_n.x >= 0.0 else 1.0
	if is_boss:
		_hit_squash = Vector2(1.10, 0.92) if is_heavy_melee else Vector2(1.06, 0.95)
		_hit_tilt_z = clampf(_hit_tilt_z + tilt_sign * (0.12 if is_heavy_melee else 0.07), -0.18, 0.18)
	else:
		_hit_squash = Vector2(1.36, 0.70) if is_heavy_melee else Vector2(1.24, 0.80)
		_hit_tilt_z = clampf(_hit_tilt_z + tilt_sign * (0.52 if is_heavy_melee else 0.34), -0.62, 0.62)

	if not is_boss and not is_launched_bomb:
		var kb_scale: float = 0.55 if ai_type == "elite_reaper" else 1.0
		_knockback = (_knockback * 0.35 + dir_n * (kb_force * kb_scale)).limit_length(640.0)

	if hitstun_dur > 0.0 and hp > 0.0 and not is_boss and not is_launched_bomb:
		var stun_mult: float = 0.45 if ai_type == "elite_reaper" else 1.0
		_hitstun_timer = maxf(_hitstun_timer, hitstun_dur * stun_mult)
		if is_heavy_melee and ai_type != "elite_reaper" and (telegraph_timer > 0.0 or lunge_timer > 0.0):
			telegraph_timer = 0.0
			telegraph_kind = ""
			lunge_timer = 0.0
			lunge_hit_done = true
			last_hit_interrupted = true

	if stagger_dmg > 0.0 and hp > 0.0:
		var cryo_stag_mult: float = 1.40 if cryo_timer > 0.0 else 1.0
		add_stagger(stagger_dmg * cryo_stag_mult)
	_refresh_bars()
	if is_boss and _boss_phase == 1 and hp <= max_hp * boss_phase_two_ratio:
		force_boss_phase_two()
	return hp <= 0.0


## 二阶段入场：血量过半自动触发；古神协议「狂怒」在首领出生时直接调用。
func force_boss_phase_two() -> void:
	if _boss_phase >= 2:
		return
	_boss_phase = 2
	if _boss_light != null:
		_boss_light.light_color = GameData.COLOR_ABYSS_CRIMSON
		_boss_light.light_energy = 5.4
	boss_phase_changed.emit(2)


func _refresh_bars() -> void:
	if is_boss or _bar_mesh == null:
		return
	var show_bars: bool = (hp < max_hp or stagger > 1.0) and hp > 0.0
	_bar_mesh.visible = show_bars
	if show_bars and _bar_mat != null:
		var hp_r: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
		var st_r: float = clampf(stagger / maxf(max_stagger, 1.0), 0.0, 1.0)
		_hp_trail_ratio = maxf(_hp_trail_ratio, hp_r)
		_bar_mat.set_shader_parameter("hp_ratio", hp_r)
		_bar_mat.set_shader_parameter("hp_trail", _hp_trail_ratio)
		_bar_mat.set_shader_parameter("stagger_ratio", st_r)
		_bar_mat.set_shader_parameter("is_staggered", 1.0 if staggered_timer > 0.0 else 0.0)
		_bar_mat.set_shader_parameter("hit_pulse", clampf(_hit_flash / maxf(_hit_flash_max, 0.01), 0.0, 1.0))


## 接近方向：远距离仍走 nav 射线；进入近战半径后各自偏转固定扇区角，形成包抄而不是排队。
func _flank_approach(nav_dir: Vector2, dist: float) -> Vector2:
	if dist > FLANK_RADIUS:
		return nav_dir
	return nav_dir.rotated(_flank_angle)


## 接触税入口：由竞技场在物理重叠时调用。玩家侧决定是否轻量受击。
func try_contact_hit(player: PlayerActor, arena: Node) -> bool:
	if _contact_cd > 0.0 or is_launched_bomb or contact_damage <= 0.0:
		return false
	if not player.take_contact_damage(contact_damage, self, arena):
		return false
	_contact_cd = CONTACT_HIT_INTERVAL
	return true


func step_enemy(delta: float, player_pos: Vector2, madness_ratio: float, arena: Node) -> bool:
	_time += delta
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
	if _hit_shake_timer > 0.0:
		_hit_shake_timer = maxf(0.0, _hit_shake_timer - delta)
	if _melee_cd > 0.0:
		_melee_cd -= cadence_delta(delta)
	if _contact_cd > 0.0:
		_contact_cd = maxf(0.0, _contact_cd - delta)
	if execution_lock_timer > 0.0:
		execution_lock_timer = maxf(0.0, execution_lock_timer - delta)
	if abyss_mark_timer > 0.0:
		abyss_mark_timer = maxf(0.0, abyss_mark_timer - delta)
		if abyss_mark_timer <= 0.0:
			abyss_mark_stacks = 0
	if abyss_transformed_timer > 0.0:
		abyss_transformed_timer = maxf(0.0, abyss_transformed_timer - delta)
	if cryo_timer > 0.0:
		cryo_timer = maxf(0.0, cryo_timer - delta)
	if drone_slow_timer > 0.0:
		drone_slow_timer = maxf(0.0, drone_slow_timer - delta)
	if bleed_timer > 0.0:
		bleed_timer = maxf(0.0, bleed_timer - delta)
		hp -= bleed_dps * delta
		_refresh_bars()
		if hp <= 0.0:
			arena.call("_on_enemy_killed", self, Vector2.RIGHT, false)
			return false
	_hit_squash = _hit_squash.lerp(Vector2.ONE, minf(delta * 16.0, 1.0))
	_hit_tilt_z = lerpf(_hit_tilt_z, 0.0, minf(delta * 13.0, 1.0))

	if not is_boss and _bar_mesh != null and _bar_mesh.visible:
		var cur_hp_r: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
		if _hp_trail_delay > 0.0:
			_hp_trail_delay -= delta
		elif _hp_trail_ratio > cur_hp_r:
			_hp_trail_ratio = maxf(cur_hp_r, _hp_trail_ratio - delta * 1.35)
		_refresh_bars()

	# Launched Bomber Bowling!
	if is_launched_bomb:
		launch_timer -= delta
		pos2d += launch_vel * delta
		_launch_trail_cd -= delta
		if _launch_trail_cd <= 0.0 and arena.get("vfx") != null:
			_launch_trail_cd = 0.028
			arena.get("vfx").spawn_burst(pos2d, Color(1.0, 0.52, 0.12, 1.0), 4, 40.0, 140.0, 4.0)
		var room_half_b: Vector2 = arena.get("stage").current_half_size if arena.get("stage") != null else GameData.ARENA_HALF_SIZE
		var bound_b: Vector2 = room_half_b - Vector2(radius + 12.0, radius + 12.0)
		var hit_wall: bool = absf(pos2d.x) >= bound_b.x or absf(pos2d.y) >= bound_b.y
		if not hit_wall and arena.get("stage") != null and arena.get("stage").point_in_wall(pos2d, radius * 0.7):
			hit_wall = true
		var hit_peer: bool = bool(arena.call("check_launched_bomber_collision", self))
		if hit_peer or hit_wall or launch_timer <= 0.0:
			arena.call("detonate_launched_bomber", self)
			return false
		position = Arena3DStage.to_world(pos2d, 0.0)
		if _sprite != null:
			_sprite.modulate = Color(3.2, 1.45, 0.35, 1.0)
			_sprite.rotation.z += delta * 18.0
		return true

	# 失衡窗口：标记可触发 [U]（>20%血破防重创+晕眩；<=20%血直接斩杀）。
	if staggered_timer > 0.0:
		staggered_timer -= delta
		if staggered_timer <= 0.0:
			stagger = 0.0
			_refresh_bars()
	elif stagger > 0.0 and stun_timer <= 0.0:
		stagger = maxf(0.0, stagger - delta * (14.0 if is_boss else 5.5))
		_refresh_bars()

	# Real Stun (from non-lethal stagger break [U]): completely halts movement & attacks!
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
		if _has_attack_token and arena != null and arena.has_method("release_attack_token"):
			arena.call("release_attack_token", self)
		if _knockback.length() > 1.0:
			pos2d += _knockback * delta
			_knockback = _knockback.lerp(Vector2.ZERO, minf(delta * 7.2, 1.0))
		_clamp_and_sync_visuals(delta, (player_pos - pos2d).normalized(), arena)
		return true

	# Action Hitstun: reels backward, freezes animation & pauses aggression!
	if _hitstun_timer > 0.0:
		_hitstun_timer = maxf(0.0, _hitstun_timer - delta)
		if _knockback.length() > 1.0:
			pos2d += _knockback * delta
			_knockback = _knockback.lerp(Vector2.ZERO, minf(delta * 7.2, 1.0))
		_clamp_and_sync_visuals(delta, (player_pos - pos2d).normalized(), arena)
		return true

	var to_player: Vector2 = player_pos - pos2d
	var dist: float = maxf(to_player.length(), 0.001)
	var dir: Vector2 = to_player / dist
	var nav_dir: Vector2 = dir
	if not is_boss and _hover_height < 0.2 and arena.get("stage") != null and arena.get("stage").nav != null:
		nav_dir = arena.get("stage").nav.get_flow_dir(pos2d, player_pos)
	facing_dir = dir
	var aggro_mult: float = 1.0 + madness_ratio * 0.24

	# Active lunge strike (Gold = Parryable, Crimson = Unblockable)
	if lunge_timer > 0.0:
		lunge_timer -= delta
		pos2d += lunge_dir * (get_move_speed() * (3.55 if not lunge_parryable else 3.20)) * delta
		if not lunge_hit_done and dist <= radius + 26.0:
			lunge_hit_done = true
			var lunge_dmg: float = attack_damage * (LUNGE_DMG_MULT_UNBLOCKABLE if not lunge_parryable else LUNGE_DMG_MULT_PARRYABLE)
			arena.call("resolve_enemy_melee_attack", self, lunge_dmg, lunge_dir, lunge_parryable)
		if lunge_timer <= 0.0 and _has_attack_token and arena.has_method("release_attack_token"):
			arena.call("release_attack_token", self)
		_clamp_and_sync_visuals(delta, lunge_dir, arena)
		return true

	# Sanity Phantom (low SAN <= 35): sprints in, counterable via Parry / Dash-Through / Slash!
	if is_phantom:
		_phantom_life -= delta
		if _phantom_life <= 0.0:
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_ring(pos2d, 6.0, 44.0, GameData.COLOR_ABYSS_PURPLE, 0.22, 2.2)
			return false

	# Active attack telegraph wind-up
	if telegraph_timer > 0.0:
		var tele_dt: float = delta
		# 低 SAN 战场加速（world_scale > 1）下，金招最后 0.14s 弹反拍点窗按真实时长走，避免手感变短。
		if telegraph_timer <= PARRY_FLASH_LEAD and (telegraph_kind == "parryable" or telegraph_kind == "boss_tentacle_sweep"):
			var ws: float = float(arena.call("get_current_world_scale")) if arena != null and arena.has_method("get_current_world_scale") else 1.0
			if ws > 1.0:
				tele_dt = delta / ws
		telegraph_timer -= tele_dt
		# 金招最后 0.14s 爆纯白闪星，精确锚定按 [L] 弹反拍点
		if not _parry_flash_triggered and telegraph_timer > 0.0 and telegraph_timer <= PARRY_FLASH_LEAD and (telegraph_kind == "parryable" or telegraph_kind == "boss_tentacle_sweep"):
			_parry_flash_triggered = true
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_impact_star(pos2d, Color(1.0, 0.98, 0.88, 1.0), 1.35 if is_boss else 0.95, 0.09, _bar_base_y + 0.34)
		if telegraph_timer <= 0.0:
			_execute_telegraphed_attack(player_pos, dir, arena)
			if lunge_timer <= 0.0 and _has_attack_token and arena.has_method("release_attack_token"):
				arena.call("release_attack_token", self)
		_clamp_and_sync_visuals(delta, dir, arena)
		return true

	if is_phantom:
		if dist <= 165.0 and _melee_cd <= 0.0:
			_begin_telegraph(0.54, "parryable", dir, arena)
			_melee_cd = 2.0
		else:
			pos2d += nav_dir * get_move_speed() * delta
		_clamp_and_sync_visuals(delta, dir, arena)
		return true

	match ai_type:
		"chaser":
			if dist <= 155.0 and _melee_cd <= 0.0 and _try_request_token(arena, false):
				_attack_cycle += 1
				var is_red_unblock: bool = (_attack_cycle % 3 == 0)
				_begin_telegraph(0.68 if is_red_unblock else 0.56, "unblockable" if is_red_unblock else "parryable", dir, arena)
				_melee_cd = 1.45
			else:
				_step_melee_positioning(nav_dir, dir, dist, aggro_mult, delta, arena)
		"bomber":
			pos2d += _flank_approach(nav_dir, dist) * get_move_speed() * aggro_mult * delta
			if dist <= _explosion_radius * 0.56:
				arena.call("spawn_hazard_zone", pos2d, _explosion_radius, attack_damage, 0.52, Color(1.0, 0.45, 0.08, 1.0))
				return false
		"shooter":
			if dist > _preferred_dist + 40.0:
				pos2d += nav_dir * get_move_speed() * delta
			elif dist < _preferred_dist - 60.0:
				pos2d -= dir * get_move_speed() * 0.72 * delta
			else:
				var strafe := Vector2(-dir.y, dir.x) * sin(_time * 1.7)
				pos2d += strafe * get_move_speed() * 0.75 * delta
			_shoot_timer -= cadence_delta(delta) * aggro_mult
			if _shoot_timer <= 0.0 and _try_request_token(arena, true):
				_shoot_timer = _shoot_cd
				_attack_cycle += 1
				_begin_telegraph(0.52, "parryable", dir, arena)
		"hazard_caster":
			if dist > _preferred_dist:
				pos2d += nav_dir * get_move_speed() * delta
			_shoot_timer -= cadence_delta(delta) * aggro_mult
			if _shoot_timer <= 0.0 and _try_request_token(arena, true):
				_shoot_timer = _shoot_cd
				_begin_telegraph(0.54, "unblockable", dir, arena)
		"elite_reaper":
			if dist <= 172.0 and _melee_cd <= 0.0 and _try_request_token(arena, false):
				_attack_cycle += 1
				var red_cleave: bool = (_attack_cycle % 2 == 0)
				_begin_telegraph(0.68 if red_cleave else 0.56, "unblockable" if red_cleave else "parryable", dir, arena)
				_melee_cd = 1.55
			else:
				_step_melee_positioning(nav_dir, dir, dist, aggro_mult, delta, arena)
				_shoot_timer -= cadence_delta(delta) * aggro_mult
				if _shoot_timer <= 0.0 and _try_request_token(arena, true):
					_shoot_timer = _shoot_cd
					_begin_telegraph(0.58, "unblockable", dir, arena)
					telegraph_ranged = true
		"deep_one":
			_deep_one_stealthed = dist > 190.0 and telegraph_timer <= 0.0 and lunge_timer <= 0.0
			if _deep_one_stealthed:
				_deep_one_ripple_cd -= delta
				if _deep_one_ripple_cd <= 0.0 and arena.get("vfx") != null:
					_deep_one_ripple_cd = 0.34
					arena.get("vfx").spawn_ring(pos2d, 4.0, 26.0, Color(0.18, 0.96, 0.78, 0.75), 0.35, 2.0)
			if _deep_one_combo_left > 0 and _melee_cd <= 0.0:
				_deep_one_combo_left -= 1
				_deep_one_stealthed = false
				_begin_telegraph(0.38, "parryable", dir, arena)
				_melee_cd = 0.44 if _deep_one_combo_left > 0 else 1.65
			elif dist <= 165.0 and _melee_cd <= 0.0 and _try_request_token(arena, false):
				_deep_one_stealthed = false
				_deep_one_combo_left = 1
				_begin_telegraph(0.48, "parryable", dir, arena)
				_melee_cd = 0.44
			else:
				_step_melee_positioning(nav_dir, dir, dist, aggro_mult, delta, arena)
		"brood_caster":
			if dist > _preferred_dist + 40.0:
				pos2d += nav_dir * get_move_speed() * delta
			elif dist < _preferred_dist - 60.0:
				pos2d -= dir * get_move_speed() * 0.65 * delta
			_shoot_timer -= cadence_delta(delta) * aggro_mult
			if _shoot_timer <= 0.0 and _try_request_token(arena, true):
				_shoot_timer = _shoot_cd
				_begin_telegraph(0.54, "parryable", dir, arena)
		"boss":
			_step_boss(delta, player_pos, dir, dist, arena)
		"training":
			_step_training(delta, dir, dist, arena)

	if _knockback.length() > 1.0:
		pos2d += _knockback * delta
		_knockback = _knockback.lerp(Vector2.ZERO, minf(delta * 7.8, 1.0))

	_clamp_and_sync_visuals(delta, dir, arena)
	return true


## 训练机偶：不追伤害，只按课目摆出可读动作；攻击伤害在 setup_training 里归零。
func _step_training(delta: float, dir: Vector2, dist: float, arena: Node) -> void:
	if training_lesson != "parry" and training_lesson != "dodge":
		return
	var desired_dist: float = 150.0 if training_lesson == "parry" else 190.0
	if dist > desired_dist:
		pos2d += dir * get_move_speed() * 0.72 * delta
		return
	if _melee_cd > 0.0 or not _try_request_token(arena, false):
		return
	var kind: String = "parryable" if training_lesson == "parry" else "unblockable"
	_begin_telegraph(0.78, kind, dir, arena)
	_melee_cd = 2.35


func _try_request_token(arena: Node, is_ranged: bool) -> bool:
	if arena == null or not arena.has_method("try_acquire_attack_token"):
		return true
	return bool(arena.call("try_acquire_attack_token", self, is_ranged))


func _step_melee_positioning(nav_dir: Vector2, dir: Vector2, dist: float, aggro_mult: float, delta: float, arena: Node) -> void:
	var can_press_in: bool = _has_attack_token or (_melee_cd <= 0.15 and arena != null and arena.has_method("has_attack_slot_available") and bool(arena.call("has_attack_slot_available", self, false)))
	if can_press_in or dist > OUTER_ORBIT_MAX:
		pos2d += _flank_approach(nav_dir, dist) * get_move_speed() * aggro_mult * delta
		return
	# 未拿到攻击令牌的近战怪在 195~265px 外围环伺游走，给正面 1~2 只交锋让出清晰空间
	var tangent := Vector2(-dir.y, dir.x) * _orbit_sign
	if dist < OUTER_ORBIT_MIN:
		pos2d += (tangent * 0.65 - dir * 0.75).normalized() * get_move_speed() * 0.72 * delta
	else:
		pos2d += tangent * get_move_speed() * 0.68 * delta


func _begin_telegraph(dur: float, kind: String, dir: Vector2, arena: Node = null) -> void:
	telegraph_duration = dur
	telegraph_timer = dur
	telegraph_kind = kind
	telegraph_ranged = ai_type in RANGED_TELEGRAPH_AI
	_parry_flash_triggered = false
	_pending_boss_pattern = -1
	lunge_dir = dir.normalized()
	if arena != null and arena.get("coach") != null:
		arena.coach.notice_telegraph(kind, pos2d)


func _execute_telegraphed_attack(player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	var kind: String = telegraph_kind
	match ai_type:
		"training":
			lunge_timer = 0.24
			lunge_hit_done = false
			lunge_parryable = (kind == "parryable")
			lunge_dir = dir.normalized()
		"deep_one":
			lunge_timer = 0.22
			lunge_hit_done = false
			lunge_parryable = true
			lunge_dir = dir
		"brood_caster":
			AudioSfx.play("enemy_shoot", 0.08, -1.0)
			for bi in range(-1, 2):
				var bdir: Vector2 = dir.rotated(float(bi) * 0.24)
				arena.call("spawn_projectile", pos2d + bdir * 26.0, bdir, 215.0, attack_damage, GameData.COLOR_ABYSS_GREEN, false, 8.2, 0, 4.6, false, 0.0, 12.0, false, "eldritch_orb")
		"boss":
			if _pending_boss_pattern >= 0:
				var pattern: int = _pending_boss_pattern
				_pending_boss_pattern = -1
				_fire_boss_pattern(pattern, player_pos, dir, arena)
			elif kind == "boss_tentacle_sweep":
				lunge_timer = 0.26
				lunge_hit_done = false
				lunge_parryable = true
				lunge_dir = dir
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_slash_arc(pos2d, dir.angle(), 210.0, deg_to_rad(140.0), 1.0, GameData.COLOR_GOLD, GameData.COLOR_ABYSS_GREEN, 0.26)
				if pos2d.distance_to(player_pos) <= 215.0:
					arena.call("resolve_enemy_melee_attack", self, attack_damage, dir, true)
					lunge_hit_done = true
		"chaser":
			lunge_timer = 0.24
			lunge_hit_done = false
			lunge_parryable = (kind != "unblockable")
			lunge_dir = dir.normalized()
		"shooter":
			AudioSfx.play("enemy_shoot", 0.12, 0.0)
			var muzzle_p: Vector2 = pos2d + dir * (radius * 0.95)
			if _attack_cycle % 2 == 0:
				var col_g := Color(0.45, 1.0, 0.18, 1.0)
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_muzzle_flash(muzzle_p, dir, col_g, 0.95)
					arena.get("vfx").spawn_ring(muzzle_p, 4.0, 26.0, col_g, 0.16, 2.2)
				for i in [-1, 1]:
					var shot_d: Vector2 = dir.rotated(float(i) * 0.09)
					arena.call("spawn_projectile", muzzle_p, shot_d, 355.0, attack_damage * SHOOTER_TWIN_SHOT_MULT, col_g, false, 7.6, 0, 3.6, false, 0.0, 12.0, false, "eyeball_bolt")
			else:
				var col_r := Color(1.0, 0.24, 0.34, 1.0)
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_muzzle_flash(muzzle_p, dir, col_r, 1.05)
					arena.get("vfx").spawn_directional_sparks(muzzle_p, dir, col_r, 5, 0.55, 90.0, 220.0)
				for i in range(-1, 2):
					var shot_d: Vector2 = dir.rotated(float(i) * 0.21)
					arena.call("spawn_projectile", muzzle_p, shot_d, 315.0, attack_damage, col_r, false, 7.6, 0, 3.8, false, 0.0, 12.0, false, "eyeball_bolt")
		"hazard_caster":
			var lead_pos: Vector2 = player_pos + Vector2(randf_range(-28.0, 28.0), randf_range(-28.0, 28.0))
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_ring(pos2d, 10.0, 48.0, GameData.COLOR_ABYSS_PURPLE, 0.24, 2.5)
			arena.call("spawn_hazard_zone", lead_pos, 84.0, attack_damage, 0.86, GameData.COLOR_ABYSS_PURPLE)
		"elite_reaper":
			if kind == "parryable" or pos2d.distance_to(player_pos) <= 195.0:
				lunge_timer = 0.28
				lunge_hit_done = false
				lunge_parryable = (kind == "parryable")
				lunge_dir = dir.normalized()
			else:
				AudioSfx.play("enemy_shoot", 0.10, 2.0)
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_ring(pos2d, 12.0, 74.0, GameData.COLOR_ABYSS_CRIMSON, 0.26, 3.2)
					arena.get("vfx").spawn_glow(pos2d, GameData.COLOR_ABYSS_CRIMSON, 78.0, 0.22, 0.65)
				var ring_count: int = 10
				for i in range(ring_count):
					var ang: float = _time + float(i) * (TAU / float(ring_count))
					var s_dir := Vector2.from_angle(ang)
					arena.call("spawn_projectile", pos2d + s_dir * (radius * 0.85), s_dir, 295.0, attack_damage * REAPER_RING_DMG_MULT, GameData.COLOR_ABYSS_CRIMSON, false, 8.2, 0, 4.0, false, 0.0, 14.0, false, "reaper_crescent")
				arena.call("spawn_hazard_zone", player_pos, 78.0, attack_damage, 0.90, GameData.COLOR_ABYSS_CRIMSON)


func _clamp_and_sync_visuals(delta: float, dir: Vector2, arena: Node) -> void:
	var room_half: Vector2 = arena.get("stage").current_half_size if arena.get("stage") != null else GameData.ARENA_HALF_SIZE
	var bound: Vector2 = room_half - Vector2(radius + 16.0, radius + 16.0)
	pos2d.x = clampf(pos2d.x, -bound.x, bound.x)
	pos2d.y = clampf(pos2d.y, -bound.y, bound.y)
	if not is_boss and _hover_height < 0.2 and arena.get("stage") != null:
		pos2d = arena.get("stage").resolve_obstacle_push(pos2d, radius)

	position = Arena3DStage.to_world(pos2d, 0.0)

	if _sprite != null:
		if not is_boss and _hitstun_timer <= 0.0 and stun_timer <= 0.0:
			_sprite.flip_h = dir.x < 0.0
		if _has_sheet:
			var freeze_anim: bool = staggered_timer > 0.0 or _hitstun_timer > 0.0 or stun_timer > 0.0
			var fps: float = 0.0 if freeze_anim else ((68.0 if _boss_phase == 2 else _anim_fps) if is_boss else _anim_fps)
			var total_f: float = float(_sheet_total_frames)
			_anim_frame_f = fmod(_anim_frame_f + delta * fps, total_f)
			_sprite.frame = int(_anim_frame_f) % _sheet_total_frames
		var bob: float = sin(_time * 4.2) * (0.11 if _hover_height > 0.2 else 0.015)
		var jitter_x: float = 0.0
		var jitter_z: float = 0.0
		if _hit_shake_timer > 0.0:
			var shake_amp: float = clampf(_hit_shake_timer / 0.16, 0.25, 1.0) * (0.06 if is_boss else 0.11)
			jitter_x = sin(_time * 95.0) * shake_amp
			jitter_z = cos(_time * 112.0) * shake_amp * 0.55
		elif stun_timer > 0.0:
			jitter_x = sin(_time * 32.0) * 0.055
		elif staggered_timer > 0.0:
			jitter_x = sin(_time * 48.0) * 0.04
		_sprite.position = Vector3(jitter_x, _sprite_base_y + bob, jitter_z)
		_sprite.scale = Vector3(_hit_squash.x, _hit_squash.y, 1.0)
		_sprite.rotation.z = _hit_tilt_z

		if _hit_flash > 0.0:
			var flash_ratio: float = _hit_flash / maxf(_hit_flash_max, 0.01)
			if flash_ratio > 0.48:
				_sprite.modulate = Color(4.2, 4.2, 4.2, 1.0)
			else:
				_sprite.modulate = Color(3.2, 0.42, 0.85, 1.0)
		elif stun_timer > 0.0:
			var s_blink: float = 1.25 + 0.35 * sin(_time * 14.0)
			_sprite.modulate = Color(s_blink * 1.15, s_blink * 1.05, s_blink * 0.45, 1.0)
		elif staggered_timer > 0.0:
			var p_blink: float = 1.45 + 0.45 * sin(_time * 18.0)
			_sprite.modulate = Color(p_blink * 1.15, p_blink * 0.85, p_blink * 0.35, 1.0)
		elif telegraph_timer > 0.0:
			_sprite.modulate = Color(1.08, 1.08, 1.10, 0.88 if is_phantom else 1.0)
		elif cryo_timer > 0.0:
			_sprite.modulate = Color(0.55, 1.25, 1.75, 0.28 if _deep_one_stealthed else 1.0)
		elif _deep_one_stealthed:
			_sprite.modulate = Color(0.32, 0.95, 0.82, 0.28)
		elif is_phantom:
			var ph_a: float = 0.56 + 0.14 * sin(_time * 12.0)
			_sprite.modulate = Color(1.45, 0.42, 1.85, ph_a)
		elif is_boss and _boss_phase == 2:
			_sprite.modulate = Color(1.32, 0.82, 1.18, 1.0)
		else:
			_sprite.modulate = Color(1.04, 1.05, 1.08, 1.0)

		if _sprite_mat != null:
			_sprite_mat.set_shader_parameter("flip_x", 1.0 if _sprite.flip_h else 0.0)
			if telegraph_timer > 0.0:
				var is_gold_col: bool = telegraph_kind in ["parryable", "boss_tentacle_sweep", "boss_echo_volleys"]
				var t_col: Color = GameData.COLOR_GOLD if is_gold_col else GameData.COLOR_ABYSS_CRIMSON
				var t_prog: float = 1.0 - clampf(telegraph_timer / maxf(telegraph_duration, 0.05), 0.0, 1.0)
				var t_amt: float = clampf(0.42 + t_prog * 0.58 + 0.14 * sin(_time * 28.0), 0.0, 1.0)
				_sprite_mat.set_shader_parameter("telegraph_color", t_col)
				_sprite_mat.set_shader_parameter("telegraph_amount", t_amt)
			else:
				_sprite_mat.set_shader_parameter("telegraph_amount", 0.0)

	if _ground_glow != null and _ground_glow_mat != null:
		var g_pulse: float = 0.86 + 0.16 * sin(_time * 3.8 + _pulse_phase)
		if telegraph_timer > 0.0:
			var tc: Color = GameData.COLOR_GOLD if (telegraph_kind == "parryable" or telegraph_kind == "boss_tentacle_sweep") else GameData.COLOR_ABYSS_CRIMSON
			_ground_glow_mat.albedo_color = Color(tc.r, tc.g, tc.b, 0.68)
			_ground_glow.scale = Vector3(1.22, 1.22, 1.0)
		elif staggered_timer > 0.0:
			_ground_glow_mat.albedo_color = Color(GameData.COLOR_GOLD.r, GameData.COLOR_GOLD.g, GameData.COLOR_GOLD.b, 0.56 * g_pulse)
			_ground_glow.scale = Vector3(1.12, 1.12, 1.0)
		else:
			_ground_glow_mat.albedo_color = Color(_ground_glow_base_col.r, _ground_glow_base_col.g, _ground_glow_base_col.b, _ground_glow_base_col.a * g_pulse)
			_ground_glow.scale = Vector3(g_pulse, g_pulse, 1.0)

	if _charge_orb != null:
		var orb_on: bool = telegraph_timer > 0.0
		_charge_orb.visible = orb_on
		if orb_on:
			var orb_prog: float = 1.0 - clampf(telegraph_timer / maxf(telegraph_duration, 0.05), 0.0, 1.0)
			var orb_dir: Vector2 = lunge_dir if lunge_dir.length_squared() > 0.001 else dir
			_charge_orb.position = Vector3(orb_dir.x, 0.0, orb_dir.y) * (radius * S * CHARGE_ORB_FORWARD_SCALE) + Vector3(0.0, _sprite_base_y, 0.0)
			_charge_orb.scale = Vector3.ONE * (CHARGE_ORB_MIN_SCALE + orb_prog * CHARGE_ORB_GROWTH)
			var orb_col: Color = GameData.COLOR_GOLD if telegraph_kind == "parryable" else GameData.COLOR_ABYSS_CRIMSON
			var orb_alpha: float = lerpf(CHARGE_ORB_ALPHA_MIN, CHARGE_ORB_ALPHA_MAX, orb_prog)
			_charge_orb_mat.albedo_color = Color(orb_col.r, orb_col.g, orb_col.b, orb_alpha)

	# 地面突进预警轨（底条标方向与射程，内条随蓄力填充，金招最后 0.14s 闪白提示弹反拍点）
	var tele_active: bool = telegraph_timer > 0.0
	var is_gold_tele: bool = (telegraph_kind == "parryable" or telegraph_kind == "boss_tentacle_sweep")
	var tele_prog: float = 1.0 - clampf(telegraph_timer / maxf(telegraph_duration, 0.05), 0.0, 1.0) if tele_active else 0.0
	if _tele_ground_root != null:
		var show_ground: bool = tele_active and (not telegraph_ranged) and (not is_boss)
		_tele_ground_root.visible = show_ground
		if show_ground:
			var g_dir: Vector2 = lunge_dir if lunge_dir.length_squared() > 0.001 else dir
			_tele_ground_root.rotation.y = -g_dir.angle()
			var base_col: Color = GameData.COLOR_GOLD if is_gold_tele else GameData.COLOR_ABYSS_CRIMSON
			var in_beat: bool = is_gold_tele and telegraph_timer <= PARRY_FLASH_LEAD
			_tele_ground_bg_mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, 0.30 if is_gold_tele else 0.38)
			var fill_c: Color = Color(1.0, 0.98, 0.88, 0.92) if in_beat else Color(base_col.r * 1.35, base_col.g * 1.35, base_col.b * 1.35, 0.68 + tele_prog * 0.24)
			_tele_ground_fill_mat.albedo_color = fill_c
			var strip_len: float = (_tele_ground_bg.mesh as PlaneMesh).size.x
			var fill_scale: float = maxf(0.06, tele_prog)
			_tele_ground_fill.scale = Vector3(fill_scale, 1.0, 1.0)
			_tele_ground_fill.position.x = strip_len * fill_scale * 0.5

	if _placeholder_rig != null:
		_placeholder_rig.update_visuals(
			delta, _time, _hit_flash, _hit_flash_max,
			staggered_timer > 0.0, telegraph_timer > 0.0, telegraph_kind,
			telegraph_timer, telegraph_duration,
			is_boss and _boss_phase == 2
		)

	var can_exec: bool = is_executable()
	var lethal_now: bool = can_lethal_execute()
	if _exec_ring != null:
		_exec_ring.visible = can_exec
		if can_exec:
			var s_pulse: float = 1.03 + 0.08 * sin(_time * 14.0)
			var c_exec: Color = Color(1.0, 0.14, 0.28, 1.0) if lethal_now else GameData.COLOR_GOLD
			if _exec_ring_mat is ShaderMaterial:
				_exec_ring.scale = Vector3(s_pulse, 1.0, s_pulse)
				var rsm := _exec_ring_mat as ShaderMaterial
				rsm.set_shader_parameter("time_sec", _time)
				rsm.set_shader_parameter("ring_color", c_exec)
			elif _exec_ring_mat is StandardMaterial3D:
				_exec_ring.scale = Vector3(s_pulse, 0.16, s_pulse)
				_exec_ring.rotation.y = _time * 3.5
				(_exec_ring_mat as StandardMaterial3D).albedo_color = c_exec * 3.0
	if _exec_diamond != null:
		_exec_diamond.visible = can_exec
		if can_exec:
			var c_d: Color = Color(1.0, 0.16, 0.30, 1.0) if lethal_now else GameData.COLOR_GOLD
			_exec_diamond.position.y = _bar_base_y + 0.32 + sin(_time * 9.0) * 0.06
			if _exec_diamond_mat is ShaderMaterial:
				var dsm := _exec_diamond_mat as ShaderMaterial
				dsm.set_shader_parameter("time_sec", _time)
				dsm.set_shader_parameter("ring_color", c_d)
			elif _exec_diamond_mat is StandardMaterial3D:
				_exec_diamond.rotation = Vector3(deg_to_rad(45.0), _time * 4.2, deg_to_rad(45.0))
				(_exec_diamond_mat as StandardMaterial3D).albedo_color = c_d * 3.4

	if _boss_ring != null:
		if _boss_ring_mat is ShaderMaterial:
			var bsm := _boss_ring_mat as ShaderMaterial
			bsm.set_shader_parameter("time_sec", _time * (1.8 if _boss_phase == 2 else 1.0))
			bsm.set_shader_parameter("ring_color", GameData.COLOR_ABYSS_CRIMSON if _boss_phase == 2 else GameData.COLOR_ABYSS_PURPLE)
			bsm.set_shader_parameter("urgency", 0.85 if _boss_phase == 2 else 0.35)
		else:
			_boss_ring.rotation.y = _time * (1.8 if _boss_phase == 2 else 0.9)


func spawn_death_dissolve(parent_node: Node, kill_dir: Vector2 = Vector2.RIGHT) -> void:
	if parent_node == null or _sprite == null or _sprite.texture == null or _sprite_mat == null:
		return
	var ghost := Sprite3D.new()
	ghost.texture = _sprite.texture
	ghost.hframes = _sprite.hframes
	ghost.vframes = _sprite.vframes
	ghost.frame = _sprite.frame
	ghost.flip_h = _sprite.flip_h
	ghost.pixel_size = _sprite.pixel_size
	ghost.double_sided = true
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.global_transform = _sprite.global_transform
	# 致命一击瞬间强烈过曝白闪，再沿打击方向击飞倾倒、亮色爆裂解体
	ghost.modulate = Color(3.6, 3.6, 3.6, 1.0)

	var mat := _sprite_mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("flip_x", 1.0 if ghost.flip_h else 0.0)
	mat.set_shader_parameter("telegraph_amount", 0.0)
	mat.set_shader_parameter("dissolve_amount", 0.0)
	mat.set_shader_parameter("dissolve_color", accent_color.lerp(Color(1.0, 0.92, 0.72, 1.0), 0.35))
	ghost.material_override = mat
	parent_node.add_child(ghost)

	var dir_n: Vector2 = kill_dir.normalized() if kill_dir.length_squared() > 0.001 else Vector2.RIGHT
	var fling_dist: float = 0.55 if is_boss else 1.45
	var end_pos: Vector3 = ghost.position + Vector3(dir_n.x * fling_dist, 0.0, dir_n.y * fling_dist)
	var flip_rot: float = (-1.35 if dir_n.x >= 0.0 else 1.35) if not is_boss else 0.25
	var dur: float = 0.52 if is_boss else 0.36

	var tw := ghost.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ghost, "modulate", Color(1.5, 1.25, 1.35, 1.0), 0.09)
	tw.tween_property(ghost, "position:x", end_pos.x, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "position:z", end_pos.z, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "position:y", ghost.position.y + (0.42 if is_boss else 0.28), dur * 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "rotation:z", ghost.rotation.z + flip_rot, dur * 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("dissolve_amount", v), 0.0, 1.0, dur).set_delay(0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ghost.queue_free)


func _step_boss(delta: float, player_pos: Vector2, dir: Vector2, dist: float, arena: Node) -> void:
	if dist > 230.0:
		pos2d += dir * get_move_speed() * boss_move_mult() * delta
	else:
		var orbit := Vector2(-dir.y, dir.x)
		pos2d += orbit * get_move_speed() * 0.8 * delta

	_boss_spiral_angle += delta * boss_spiral_speed()
	_shoot_timer -= cadence_delta(delta)
	if _shoot_timer > 0.0:
		return
	_boss_pattern_idx = (_boss_pattern_idx + 1) % 3
	var windup: float = BOSS_PATTERN_TELEGRAPH_PHASE2 if _boss_phase == 2 else BOSS_PATTERN_TELEGRAPH
	_shoot_timer = maxf(0.2, boss_pattern_cooldown() - windup)
	var kind: String = "unblockable" if _boss_pattern_idx == 2 else "parryable"
	var cue_col: Color = GameData.COLOR_ABYSS_CRIMSON if kind == "unblockable" else GameData.COLOR_GOLD
	_begin_telegraph(windup, kind, dir, arena)
	_pending_boss_pattern = _boss_pattern_idx
	AudioSfx.play("warn_parry" if kind == "parryable" else "warn_unblock", 0.04, 0.0)
	if arena.get("vfx") != null:
		arena.get("vfx").spawn_ring(pos2d, 18.0, 132.0, cue_col, 0.30, 4.0)


func _fire_boss_pattern(pattern_idx: int, player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	if _boss_phase == 1:
		match pattern_idx:
			0:
				AudioSfx.play("enemy_shoot", 0.08, 3.0)
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_ring(pos2d, 18.0, 96.0, GameData.COLOR_ABYSS_PURPLE, 0.28, 3.5)
				for i in range(12):
					var ang: float = _boss_spiral_angle + float(i) * (TAU / 12.0)
					var s_d := Vector2.from_angle(ang)
					var c: Color = GameData.COLOR_ABYSS_CRIMSON if i % 2 == 0 else GameData.COLOR_ABYSS_GREEN
					arena.call("spawn_projectile", pos2d + s_d * 42.0, s_d, 255.0, 16.0, c, false, 8.6, 0, 5.2, false, 0.0, 14.0, false, "eldritch_orb")
			1:
				AudioSfx.play("enemy_shoot", 0.08, 3.5)
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_muzzle_flash(pos2d + dir * 44.0, dir, GameData.COLOR_ABYSS_CRIMSON, 1.55)
				for i in range(-2, 3):
					var s_d := dir.rotated(float(i) * 0.16)
					arena.call("spawn_projectile", pos2d + s_d * 44.0, s_d, 355.0, 16.0, GameData.COLOR_ABYSS_CRIMSON, false, 8.2, 0, 4.5, false, 0.0, 14.0, false, "eyeball_bolt")
			2:
				for i in range(3):
					var offset := Vector2.from_angle(randf() * TAU) * randf_range(0.0, 130.0)
					arena.call("spawn_hazard_zone", player_pos + offset, 80.0, 22.0, 0.96, GameData.COLOR_ABYSS_PURPLE)
	else:
		match pattern_idx:
			0:
				AudioSfx.play("enemy_shoot", 0.08, 3.5)
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_ring(pos2d, 20.0, 118.0, GameData.COLOR_ABYSS_CRIMSON, 0.30, 4.0)
				for i in range(18):
					var ang: float = _boss_spiral_angle + float(i) * (TAU / 18.0)
					var s_d := Vector2.from_angle(ang)
					var spd: float = 295.0 if i % 2 == 0 else 220.0
					var c: Color = GameData.COLOR_ABYSS_CRIMSON if i % 2 == 0 else GameData.COLOR_ABYSS_PURPLE
					var st: String = "reaper_crescent" if i % 2 == 0 else "eldritch_orb"
					arena.call("spawn_projectile", pos2d + s_d * 46.0, s_d, spd, 18.0, c, false, 8.6, 0, 5.5, false, 0.0, 16.0, false, st)
			1:
				AudioSfx.play("enemy_shoot", 0.08, 4.0)
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_muzzle_flash(pos2d + dir * 46.0, dir, GameData.COLOR_ABYSS_GREEN, 1.7)
				for i in range(-3, 4):
					var s_d := dir.rotated(float(i) * 0.13)
					arena.call("spawn_projectile", pos2d + s_d * 46.0, s_d, 385.0, 18.0, GameData.COLOR_ABYSS_GREEN, false, 8.2, 0, 4.5, false, 0.0, 15.0, false, "eyeball_bolt")
			2:
				for i in range(4):
					var offset := Vector2.from_angle(float(i) * (TAU * 0.25) + _time) * 95.0
					arena.call("spawn_hazard_zone", player_pos + offset, 84.0, 24.0, 0.84, GameData.COLOR_ABYSS_CRIMSON)


func get_move_speed() -> float:
	var mult: float = (0.65 if cryo_timer > 0.0 else 1.0) * (0.82 if drone_slow_timer > 0.0 else 1.0)
	return speed * mult


## 攻击节奏（协议「疾风深渊」）：冷却只按这个速率走，移动速度另由 speed 承担。
func cadence_delta(delta: float) -> float:
	return delta * attack_rate_mult


## 首领走位倍率：默认二阶段 +28%，章节首领按幕表覆盖。
func boss_move_mult() -> float:
	return BOSS_PHASE2_MOVE_MULT if _boss_phase == 2 else 1.0


func boss_spiral_speed() -> float:
	return BOSS_PHASE2_SPIRAL if _boss_phase == 2 else BOSS_PHASE1_SPIRAL


func boss_pattern_cooldown() -> float:
	return BOSS_PHASE2_PATTERN_CD if _boss_phase == 2 else BOSS_PHASE1_PATTERN_CD


func _build_placeholder_body(target_h_m: float) -> void:
	_placeholder_rig = PlaceholderRig.create(_placeholder_archetype(), target_h_m, radius, body_color, accent_color, is_boss)
	add_child(_placeholder_rig)


## 缺美术时按行为选剪影骨架，保证形体可读（人形剑客 / 壮硕体）。
func _placeholder_archetype() -> String:
	if ai_type in ["chaser", "elite_reaper"] or is_boss:
		return PlaceholderRig.ARCH_HUMANOID
	return PlaceholderRig.ARCH_BRUTE
