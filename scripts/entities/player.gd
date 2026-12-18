class_name PlayerActor
extends Node3D

## 2.5D Pure-Keyboard Hardcore Action Roguelite Protagonist (Gun-Blade Integrated):
## - WASD: 8-way high-mobility movement + Directional Smart Soft-Lock
## - J: Cyber Katana Point-Press Combo (no hold repeat) / 3rd-hit & Iai Bullet-Slice Wave
## - K (or Space): Phase Dash Cancel + invulnerability frames
## - L: Directional Holographic Hex Aegis Guard + Tight 0.18s Sekiro-style Perfect Parry
## - U: Flash Chain Execution (Balanced Heal CD + Ammo/Guard/Overdrive Fountain)
## - I: Instant Sidearm Quick-Fire (1-3 / Q-E switch Pulse / Shotgun / Railgun)
## - O: Abyss Overdrive Burst Mode

signal hp_changed(hp: float, max_hp: float)
signal san_changed(san: float, max_san: float, state_name: String)
signal san_route_changed(route_name: String, route_color: Color, is_cyber: bool)
signal xp_changed(xp: int, xp_next: int, level: int)
signal level_up_requested(level: int)
signal aim_mode_changed(is_forward: bool)
signal primary_weapon_changed(active_id: String, weapon_order: Array[String])
signal combat_meters_changed(ammo: float, max_ammo: float, guard: float, max_guard: float, overdrive: float, od_active: bool, waves: int, exec_ready: bool, is_cyber_ult: bool)
signal resonance_changed(stacks: int)
signal died()
signal clean_parry()

enum AnimState { IDLE, RUN, DASH, HIT, DEATH, BRACE, SLASH }
enum SanRoute { CYBER_SYNC, LIMINAL, ABYSS_FRENZY }
enum OverdriveMode { NONE, HYPERCLOCK, ABYSS }
## 软锁目标选择策略：最近（默认）或朝向扇区优先。
enum SoftLockMode { NEAREST, FORWARD }
## 默认软锁最近敌人；[Tab] 只切换本局模式，回到新局再归位。
const DEFAULT_SOFT_LOCK_MODE: SoftLockMode = SoftLockMode.NEAREST

const S: float = Arena3DStage.WORLD_SCALE
## 主角基础生命：低 SAN（狂化承伤 +20%）下也要留出容错，不再是 4~5 下被打死。
const BASE_MAX_HP: float = 140.0
## 起始副手弹药：压弹矩阵升级仍每次 +15，但基础池收窄以抬高打空压力。
const BASE_MAX_SIDEARM_AMMO: float = 80.0
## 受击无敌帧：挨打后必须留出一步脱身窗口，否则同屏杂兵会把掉血变成无法打断的连拍。
const HIT_INVULN: float = 0.60
## 举盾格挡只给短保护，避免格挡变成无限硬直。
const GUARD_CHIP_INVULN: float = 0.24
## 顿帧期间由 arena 锁存、解冻首帧回放的动作键（J 另有独立一格缓冲）。
const PRESS_DASH: String = "dash"
const PRESS_GUARD: String = "guard"
const PRESS_EXECUTE: String = "execute"
const PRESS_OVERDRIVE: String = "overdrive"
const BUFFERED_PRESS_ACTIONS: Array[String] = [PRESS_DASH, PRESS_GUARD, PRESS_EXECUTE, PRESS_OVERDRIVE]

## 开局 SAN：落在滞回带正中，新局既不是精密义体也不是深渊狂化。
const SAN_INITIAL: float = 50.0
## 滞回 SAN 区间：高 SAN 慢节奏（精密义体） vs 中 SAN 过渡区 vs 低 SAN 高节奏（深渊狂化）。
const SAN_CYBER_ENTER: float = 65.0
const SAN_CYBER_EXIT: float = 58.0
const SAN_ABYSS_ENTER: float = 35.0
const SAN_ABYSS_EXIT: float = 42.0
## 常规战斗最多按一半结算，向两端推进时继续衰减。保留最低比例，持续战斗仍能抵达极值。
const COMBAT_SAN_SCALE_MAX: float = 0.50
const COMBAT_SAN_SCALE_MIN: float = 0.05
const CYBER_FIREWALL_CD: float = 8.0
## 路线切换时芯片效率的神经重构时间：避免 1 点 SAN 直接腰斩整套构筑。
const CHIP_EFF_TRANSITION_SEC: float = 1.5
const CHIP_EFF_RECOMPUTE_STEP: float = 0.02
## 收敛容差：让末帧的亚阈值残余也能落地一次重算，30/60/120fps 收敛一致。
const CHIP_EFF_SNAP_EPSILON: float = 0.001
const ABYSS_DAMAGE_TAKEN_MULT: float = 1.15
const CYBER_GUARD_REGEN_MULT: float = 1.25
const ABYSS_GUARD_REGEN_MULT: float = 0.70
## 方案 B 全局节奏流速：高 SAN 常驻轻度战术时缓，战术超频强子弹时间，低 SAN 战场微提速。
const WORLD_SCALE_CYBER: float = 0.88
const WORLD_SCALE_HYPERCLOCK: float = 0.45
const WORLD_SCALE_ABYSS: float = 1.06

var pos2d: Vector2 = Vector2.ZERO
var max_hp: float = BASE_MAX_HP
var hp: float = BASE_MAX_HP
var max_san: float = 100.0
var san: float = SAN_INITIAL
var _san_route: int = SanRoute.LIMINAL
var _cyber_firewall_cd: float = 0.0
var _chip_eff_cyber: float = 0.5
var _chip_eff_eldritch: float = 0.5
## 上一次真正参与属性重算的芯片效率；滞回/路由切换后由它决定下次重算时机。
var _applied_chip_eff_cyber: float = 0.5
var _applied_chip_eff_eldritch: float = 0.5
var xp: int = 0
var xp_next: int = 75
var level: int = 1
var radius: float = 17.0
var god_mode: bool = false

# Action Combat Resources & Dual-Route SAN Mechanics
var max_sidearm_ammo: float = BASE_MAX_SIDEARM_AMMO
var sidearm_ammo: float = BASE_MAX_SIDEARM_AMMO
var max_guard_energy: float = 100.0
var guard_energy: float = 100.0
var overdrive_meter: float = 0.0
var overdrive_timer: float = 0.0
var overdrive_mode: OverdriveMode = OverdriveMode.NONE
var wave_charges: int = 0
var neural_mark_charges: int = 0
var neural_mark_max: int = 2
var parry_mark_bonus: int = 0
var parry_slowmo_bonus: float = 0.0
var _frenzy_lifesteal_cd: float = 0.0
var frenzy_lifesteal_cd_reduction: float = 0.0
var _meter_emit_timer: float = 0.0
const RESONANCE_MAX_STACKS: int = 3
const DODGE_ARCHETYPE_PURSUIT_EXTRA: float = 0.4
const EXECUTION_ARCHETYPE_LETHAL_RATIO: float = 0.25
## 终局输出上限：避免 3 狂躁 + 3 血瞳 + 风格/超载叠乘把 Boss 压成十秒战。
const ATTACK_SPEED_CAP: float = 1.55
const CRIT_CHANCE_CAP: float = 0.66
const FRENZY_COMBO_BONUS_CAP: float = 0.20
var resonance_stacks: int = 0
var _exec_archetype_crit_ready: bool = false
## 波次异变只在本波生效，每波开始由 Arena 重置，不污染永久属性。
var wave_event_overdrive_mult: float = 1.0
var wave_event_stagger_mult: float = 1.0
var wave_event_parry_add: float = 0.0

# Core Stats & Action Archetype Upgrades
var move_speed: float = 318.0
var magnet_radius: float = 152.0
var damage_mult: float = 1.0
var fire_rate_mult: float = 1.0
var proj_speed_mult: float = 1.0
var crit_chance: float = 0.14
var crit_mult: float = 1.70
var lifesteal_chance: float = 0.0
var madness_power: float = 0.0
var dash_nova_level: int = 0
var invuln_bonus: float = 0.0
var pulse_extra_proj: int = 0
var pulse_pierce: int = 0

var parry_window_bonus: float = 0.0
var protocols: ProtocolRules = ProtocolRules.new()
var parry_lightning_level: int = 0
var parry_split_count: int = 0
var sidearm_dmg_mult: float = 1.0
var quickdraw_crit_bonus: float = 0.0
var quickdraw_crit_mult_bonus: float = 0.0
var _quickdraw_timer: float = 0.0
var iai_speed_mult: float = 1.0
var iai_extra_waves: int = 0
var finisher_dmg_bonus: float = 0.0
var stagger_bonus_mult: float = 1.0
var ammo_cost_mult: float = 1.0
var melee_ammo_bonus: float = 0.0
var staggered_dmg_bonus: float = 0.0
var exec_heal_bonus: float = 0.0
var exec_heal_cd_reduction: float = 0.0
var _exec_heal_cd_timer: float = 0.0
var overdrive_gain_mult: float = 1.0
var overdrive_ext_bonus: float = 0.0
var dash_haste_bonus: float = 0.0
var _dash_haste_timer: float = 0.0
var frenzy_combo_dmg_per_stack: float = 0.0
var chip_dmg_taken_add: float = 0.0
var _frenzy_combo_stacks: int = 0
var _frenzy_combo_timer: float = 0.0

var weapon_levels: Dictionary = {
	"pulse_rifle": 1,
	"arc_drone": 0,
	"rail_laser": 0,
	"abyss_tentacle": 0,
}
var upgrade_stacks: Dictionary = {}
var chassis_levels: Dictionary = {}
var unlocked_run_actions: Dictionary = {}
var revive_available: bool = false
var revive_used: bool = false
var guard_chassis_regen: float = 1.0
var _second_dash_window: float = 0.0
var _second_dash_available: bool = false
var _dash_followup_timer: float = 0.0
var _quick_reload_timer: float = 0.0
var parry_counter_charges: int = 0
var _guard_freeze_timer: float = 0.0

# Gun-Blade Rig & Package 02 Armory/Overclock/Relic State
var weapon_mount: WeaponMount3D = null
var active_melee_id: String = "cyber_katana"
var active_relic_id: String = ""
var sidearm_loadout: Array[String] = ["pulse_rifle", "neon_shotgun", "rail_cannon"]
var active_primary_id: String = "pulse_rifle"
var _primary_index: int = 0
var _melee_swing_counter: int = 0
var _style_rank_id: String = "D"

var soft_lock_mode: SoftLockMode = DEFAULT_SOFT_LOCK_MODE
var aim_dir: Vector2 = Vector2.RIGHT
var facing_angle: float = 0.0
var _move_facing: Vector2 = Vector2.RIGHT
## 本帧实际移动意图（无输入时为零向量）；沉眠之眼用"背离 Boss 撤离"判定背身。
var move_intent: Vector2 = Vector2.ZERO

# Discrete melee combo input & dash counter (legacy charge fields stay inert)
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _attack_buffer_timer: float = 0.0
var _queued_presses: Dictionary = {}
var _j_hold_time: float = 0.0
var _iai_charging: bool = false

# Dash
var dash_cooldown: float = 0.95
const PHASE_DASH_DURATION := 0.18
const DASH_FOLLOWUP_WINDOW := 0.35
const PERFECT_DODGE_WINDOW := 0.10
const PURSUIT_DURATION := 0.85
const PURSUIT_DAMAGE_MULT := 1.40
var _has_dodged_hit := false
var _pursuit_remaining := 0.0

var _dash_cd_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _afterimage_timer: float = 0.0

# Guard & Hardcore Directional Sekiro-Style Parry (145 deg front arc + anti-spam decay + whiff recovery!)
const PARRY_FRONT_COS: float = 0.29 # cos(73 deg) -> 146 deg front holographic curved shield sector
var _parry_window_timer: float = 0.0
var _parry_cooldown_timer: float = 0.0
var _parry_whiff_stun_timer: float = 0.0
var _parry_succeeded_this_window: bool = false
var _parry_spam_count: int = 0
var _parry_spam_decay_timer: float = 0.0
const RIPOSTE_DURATION: float = 1.0
const RIPOSTE_DAMAGE_MULT: float = 1.65
const PARRY_WINDOW_BASE: float = 0.18
## 辅助模式只降低伤害、放宽弹反窗，不改变敌人行为与出招节奏；减伤由 SaveManager 阶梯管理。
const ASSIST_PARRY_WINDOW_ADD: float = 0.03
const LEVEL_HP_GAIN: float = 6.0
const LEVEL_HEAL_GAIN: float = 8.0
const LEVEL_DAMAGE_GAIN: float = 0.03
const LEVEL_AMMO_GAIN: float = 12.0
const XP_GROWTH_FACTOR: float = 1.32
const XP_GROWTH_FLAT: float = 35.0
var assist_mode: bool = false
var parry_counter_timer: float = 0.0 # One shared 1s deadline for J/I, including royal parry.
var _riposte_ring: MeshInstance3D
var _riposte_mat: ShaderMaterial
var _riposte_spark_timer: float = 0.0
var _parry_success_flash: float = 0.0
var _is_guarding: bool = false
var _guard_break_timer: float = 0.0

# Flash Execution & Chain Execution
const EXEC_RANGE_BASE: float = 250.0
const EXEC_CHAIN_LIMIT := 3
const EXEC_CHAIN_MOD := "act_chain_exec"
const EXEC_CHAIN_RANGE := 380.0
const EXEC_CHAIN_MOD_RANGE := 540.0
const EXEC_CHAIN_WINDOW := 0.80
const EXEC_CHAIN_MOD_WINDOW := 1.10
const EXEC_PRESS_BUFFER := 0.16
const EXEC_SAN_SHIFT := 5.0
var _exec_press_timer := 0.0
const EXEC_BASE_COOLDOWN: float = 1.15
const EXEC_INVULN_SEC: float = 0.24
## 深渊 Boss 战补偿：低 SAN 没有精密义体的防火墙/弹反窗，靠更密的嗜血与更强的削韧打血偿。
const ABYSS_BOSS_LIFESTEAL_BONUS: float = 2.0
const ABYSS_BOSS_LIFESTEAL_CD_MULT: float = 0.75
const ABYSS_BOSS_EXEC_HEAL_BONUS: float = 8.0
const PARRY_WHIFF_STUN_DUR: float = 0.12
var _exec_anim_timer: float = 0.0
var _exec_cd_timer: float = 0.0
var _chain_exec_timer: float = 0.0
var _exec_chain_count: int = 0
var _exec_available_now: bool = false

# Style Rank modifiers synced from CombatArena
var style_dmg_bonus: float = 0.0
var style_crit_bonus: float = 0.0
var style_speed_bonus: float = 0.0
var style_stagger_bonus: float = 0.0

# Body animation & coupling timers
var _hit_anim_timer: float = 0.0
var _brace_timer: float = 0.0
var _slash_anim_timer: float = 0.0
var _slash_lunge_vel: Vector2 = Vector2.ZERO
var _is_dead: bool = false
var _death_timer: float = 0.0
var _death_signal_sent: bool = false

var invuln_timer: float = 0.0
var _hit_flash: float = 0.0
var _drone_timer: float = 0.0
var _drone_orbit_angle: float = 0.0
var _laser_timer: float = 1.0
var _tentacle_timer: float = 0.8
var _time: float = 0.0
var _footprint_timer: float = 0.0
var _footprint_right: bool = false
var _last_san_tier: int = 0

# 3D Visuals (Body, Shadows, Directional Holographic Aegis Shield, Overdrive Aura — NO blue aim laser!)
var _sprite: Sprite3D = null
var _sprite_mat: ShaderMaterial = null
var _contact_shadow: Sprite3D = null
var _guard_shield_root: Node3D = null
var _guard_shield: MeshInstance3D = null
var _guard_shield_mat: ShaderMaterial = null
var _guard_arc_floor: MeshInstance3D = null
var _guard_arc_mat: StandardMaterial3D = null
var _guard_deploy_t: float = 0.0
var _guard_hit_ripple: float = 0.0
var _guard_facing_ang: float = 0.0
var _overdrive_ring: MeshInstance3D = null
var _overdrive_ring_mat: StandardMaterial3D = null
var _overdrive_ready_announced: bool = false
var _hero_light: OmniLight3D = null
var _hero_light_boost: float = 0.0
var _hero_light_color: Color = Color(0.28, 0.88, 1.0, 1.0)
var _drone_nodes: Array[Node3D] = []
var _drone_synced_level: int = -1

## 浮游炮美术资产；缺失时回退自发光球体。
const DRONE_MODEL_PATH: String = "res://assets/models/drone_arc_unit.glb"
const DRONE_FALLBACK_RADIUS: float = 0.11
const DRONE_FALLBACK_HEIGHT: float = 0.18
const DRONE_GLB_SCALE: float = 1.0

var _anim_banks: Dictionary = {
	"liminal": {},
	"cyber": {},
	"abyss": {},
}
var _active_visual_form: String = "liminal"
var _anim_bank: Dictionary = {}
var _anim_state: AnimState = AnimState.IDLE
var _current_tex: Texture2D = null
var _current_hframes: int = 4
var _current_vframes: int = 2
var _sprite_pixel_size: float = 0.0057
var _sprite_base_y: float = 0.62
var _anim_frame_f: float = 0.0
var _is_moving: bool = false
var _last_move_vec: Vector2 = Vector2.ZERO
var _recoil_offset: Vector2 = Vector2.ZERO
var _body_tilt_z: float = 0.0


func _ready() -> void:
	_load_animation_bank()
	_build_3d_visuals()
	reset_for_run()


func _load_sheet_set(sheet_defs: Dictionary, target_h_m: float) -> Dictionary:
	var bank: Dictionary = {}
	for state_key in sheet_defs.keys():
		var cfg: Dictionary = sheet_defs[state_key]
		var path: String = str(cfg["path"])
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				var cols: int = int(cfg["cols"])
				var rows: int = int(cfg["rows"])
				var cell_h: float = float(tex.get_height()) / float(maxi(rows, 1))
				var norm_path: String = path.replace(".png", "_normal.png")
				var em_path: String = path.replace(".png", "_emission.png")
				bank[state_key] = {
					"texture": tex,
					"normal": load(norm_path) as Texture2D if ResourceLoader.exists(norm_path) else null,
					"emission": load(em_path) as Texture2D if ResourceLoader.exists(em_path) else null,
					"cols": cols,
					"rows": rows,
					"frames": int(cfg["frames"]),
					"fps": float(cfg["fps"]),
					"loop": bool(cfg["loop"]),
					"pixel_size": target_h_m / maxf(cell_h, 1.0),
					"base_y": target_h_m * 0.43,
				}
	return bank


func _load_animation_bank() -> void:
	var target_h_m: float = 1.48
	_anim_banks["liminal"] = _load_sheet_set(GameData.PLAYER_ANIM_SHEETS, target_h_m)
	_anim_banks["cyber"] = _load_sheet_set(GameData.PLAYER_ANIM_SHEETS_CYBER, target_h_m)
	_anim_banks["abyss"] = _load_sheet_set(GameData.PLAYER_ANIM_SHEETS_ABYSS, target_h_m)
	if (_anim_banks["liminal"] as Dictionary).is_empty() and ResourceLoader.exists("res://assets/sprites/player_sheet.png"):
		var tex := load("res://assets/sprites/player_sheet.png") as Texture2D
		if tex != null:
			_anim_banks["liminal"]["run"] = {
				"texture": tex, "cols": 4, "rows": 3, "frames": 12,
				"fps": 18.0, "loop": true,
				"pixel_size": target_h_m / (float(tex.get_height()) / 3.0),
				"base_y": target_h_m * 0.43,
			}
	_active_visual_form = "liminal"
	_anim_bank = _anim_banks["liminal"]


func _resolve_visual_form() -> String:
	if is_cyber_sync() and not (_anim_banks.get("cyber", {}) as Dictionary).is_empty():
		return "cyber"
	if is_abyss_frenzy() and not (_anim_banks.get("abyss", {}) as Dictionary).is_empty():
		return "abyss"
	return "liminal"


func get_visual_form() -> String:
	return _active_visual_form


func get_loaded_visual_forms() -> Dictionary:
	return {
		"liminal": (_anim_banks.get("liminal", {}) as Dictionary).size(),
		"cyber": (_anim_banks.get("cyber", {}) as Dictionary).size(),
		"abyss": (_anim_banks.get("abyss", {}) as Dictionary).size(),
	}


func _sync_visual_form(preserve_frame: bool = true) -> void:
	var desired: String = _resolve_visual_form()
	if desired == _active_visual_form and not _anim_bank.is_empty():
		return
	_active_visual_form = desired
	var target_bank: Dictionary = _anim_banks.get(desired, {})
	if target_bank.is_empty():
		target_bank = _anim_banks.get("liminal", {})
	_anim_bank = target_bank
	var saved_frame_f: float = _anim_frame_f
	_apply_anim_state(_anim_state, true)
	if preserve_frame and _sprite != null:
		var key: String = _state_to_key(_anim_state)
		var entry: Dictionary = _anim_bank.get(key, _anim_bank.get("run", {}))
		if not entry.is_empty():
			var frames: int = maxi(int(entry["frames"]), 1)
			_anim_frame_f = fmod(saved_frame_f, float(frames)) if bool(entry["loop"]) else minf(saved_frame_f, float(frames - 1))
			_sprite.frame = clampi(int(_anim_frame_f), 0, frames - 1)


func _build_3d_visuals() -> void:
	if ResourceLoader.exists("res://assets/textures/vfx/contact_shadow.png"):
		_contact_shadow = Sprite3D.new()
		_contact_shadow.texture = load("res://assets/textures/vfx/contact_shadow.png") as Texture2D
		_contact_shadow.rotation_degrees.x = -90.0
		_contact_shadow.position = Vector3(0.0, 0.016, 0.0)
		_contact_shadow.pixel_size = 0.0072
		_contact_shadow.shaded = false
		_contact_shadow.transparent = true
		_contact_shadow.modulate = Color(1.0, 1.0, 1.0, 0.82)
		add_child(_contact_shadow)

	_sprite = Sprite3D.new()
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.alpha_scissor_threshold = 0.40
	_sprite.double_sided = true
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.rotation_degrees.x = -32.0
	_sprite.position = Vector3(0.0, _sprite_base_y, 0.0)
	if ResourceLoader.exists("res://shaders/paper_diorama.gdshader"):
		_sprite_mat = ShaderMaterial.new()
		_sprite_mat.shader = load("res://shaders/paper_diorama.gdshader") as Shader
		_sprite_mat.set_shader_parameter("albedo_gain", 1.15)
		_sprite_mat.set_shader_parameter("emission_energy", 0.95)
		_sprite_mat.set_shader_parameter("roughness_val", 0.58)
		_sprite_mat.set_shader_parameter("specular_val", 0.38)
		_sprite_mat.set_shader_parameter("foot_ao_strength", 0.18)
		_sprite_mat.set_shader_parameter("normal_depth", 0.80)
		var is_compat: float = 1.0 if (OS.has_feature("web") or RenderingServer.get_current_rendering_method() == "gl_compatibility") else 0.0
		_sprite_mat.set_shader_parameter("compat_mode", is_compat)
		_sprite.material_override = _sprite_mat
	add_child(_sprite)

	weapon_mount = WeaponMount3D.new()
	add_child(weapon_mount)

	# Directional Holographic Curved Cyber Aegis Shield (projects in front of facing direction!)
	_guard_shield_root = Node3D.new()
	_guard_shield_root.visible = false
	add_child(_guard_shield_root)

	_guard_shield = MeshInstance3D.new()
	_guard_shield.mesh = _build_curved_aegis_mesh(0.58, 1.08, deg_to_rad(118.0), 18)
	_guard_shield.position = Vector3(0.0, 0.70, 0.0)
	_guard_shield.rotation_degrees.z = -12.0
	if ResourceLoader.exists("res://shaders/cyber_guard_shield.gdshader"):
		_guard_shield_mat = ShaderMaterial.new()
		_guard_shield_mat.shader = load("res://shaders/cyber_guard_shield.gdshader") as Shader
		_guard_shield_mat.set_shader_parameter("shield_color", GameData.COLOR_CYBER_CYAN)
		_guard_shield_mat.set_shader_parameter("rim_color", Color(0.85, 0.98, 1.0, 1.0))
		_guard_shield_mat.set_shader_parameter("parry_flash", 0.0)
		_guard_shield_mat.set_shader_parameter("hit_ripple", 0.0)
		_guard_shield_mat.set_shader_parameter("deploy_t", 1.0)
		_guard_shield.material_override = _guard_shield_mat
	_guard_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guard_shield_root.add_child(_guard_shield)

	_guard_arc_floor = MeshInstance3D.new()
	_guard_arc_floor.mesh = _build_curved_floor_arc_mesh(0.50, 0.64, deg_to_rad(126.0), 18)
	_guard_arc_floor.position = Vector3(0.0, 0.04, 0.0)
	_guard_arc_mat = StandardMaterial3D.new()
	_guard_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guard_arc_mat.albedo_color = GameData.COLOR_CYBER_CYAN * 2.4
	_guard_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_guard_arc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_guard_arc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_guard_arc_floor.material_override = _guard_arc_mat
	_guard_arc_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guard_shield_root.add_child(_guard_arc_floor)

	# Abyss Overdrive Floor Aura Ring
	_overdrive_ring = MeshInstance3D.new()
	var om := TorusMesh.new()
	om.inner_radius = 0.56
	om.outer_radius = 0.68
	om.rings = 32
	om.ring_segments = 6
	_overdrive_ring.mesh = om
	_overdrive_ring.scale = Vector3(1.0, 0.14, 1.0)
	_overdrive_ring.position = Vector3(0.0, 0.05, 0.0)
	_overdrive_ring_mat = StandardMaterial3D.new()
	_overdrive_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overdrive_ring_mat.albedo_color = GameData.COLOR_ABYSS_PURPLE * 2.8
	_overdrive_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overdrive_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_overdrive_ring.material_override = _overdrive_ring_mat
	_overdrive_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overdrive_ring.visible = false
	add_child(_overdrive_ring)

	_riposte_ring = MeshInstance3D.new()
	var rip_mesh := TorusMesh.new()
	rip_mesh.inner_radius = 0.78
	rip_mesh.outer_radius = 0.83
	rip_mesh.rings = 64
	rip_mesh.ring_segments = 6
	_riposte_ring.mesh = rip_mesh
	_riposte_ring.position.y = 0.09
	_riposte_ring.scale.y = 0.18
	_riposte_mat = ShaderMaterial.new()
	_riposte_mat.shader = load("res://shaders/riposte_countdown.gdshader")
	_riposte_ring.material_override = _riposte_mat
	_riposte_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_riposte_ring.visible = false
	add_child(_riposte_ring)

	_hero_light = OmniLight3D.new()
	_hero_light.position = Vector3(0.0, 0.32, 0.55)
	_hero_light.light_color = _hero_light_color
	_hero_light.light_energy = 0.45
	_hero_light.omni_range = 3.0
	_hero_light.omni_attenuation = 1.85
	_hero_light.shadow_enabled = false
	add_child(_hero_light)


func _build_curved_aegis_mesh(rad: float, height: float, arc_rad: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h: float = height * 0.5
	var half_arc: float = arc_rad * 0.5
	for i in range(segs):
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(-half_arc, half_arc, u0)
		var a1: float = lerpf(-half_arc, half_arc, u1)
		var p0_b := Vector3(cos(a0) * rad, -half_h, sin(a0) * rad)
		var p0_t := Vector3(cos(a0) * rad, half_h, sin(a0) * rad)
		var p1_b := Vector3(cos(a1) * rad, -half_h, sin(a1) * rad)
		var p1_t := Vector3(cos(a1) * rad, half_h, sin(a1) * rad)

		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_b)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_b)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_t)

		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_b)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_t)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_t)
	st.generate_normals()
	return st.commit()


func _build_curved_floor_arc_mesh(r_in: float, r_out: float, arc_rad: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_arc: float = arc_rad * 0.5
	for i in range(segs):
		var a0: float = lerpf(-half_arc, half_arc, float(i) / float(segs))
		var a1: float = lerpf(-half_arc, half_arc, float(i + 1) / float(segs))
		var i0 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var o0 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var i1 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var o1 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)

		st.add_vertex(i0); st.add_vertex(o0); st.add_vertex(o1)
		st.add_vertex(i0); st.add_vertex(o1); st.add_vertex(i1)
	return st.commit()


func _state_to_key(st: AnimState) -> String:
	match st:
		AnimState.IDLE: return "idle"
		AnimState.RUN: return "run"
		AnimState.DASH: return "dash"
		AnimState.HIT: return "hit"
		AnimState.DEATH: return "death"
		AnimState.BRACE: return "brace"
		AnimState.SLASH: return "slash"
	return "idle"


func _apply_anim_state(new_state: AnimState, force_restart: bool = false) -> void:
	if new_state == _anim_state and not force_restart:
		return
	_anim_state = new_state
	_anim_frame_f = 0.0
	var key: String = _state_to_key(new_state)
	var entry: Dictionary = _anim_bank.get(key, _anim_bank.get("run", {}))
	if entry.is_empty() or _sprite == null:
		return
	_current_tex = entry["texture"]
	_current_hframes = int(entry["cols"])
	_current_vframes = int(entry["rows"])
	_sprite_pixel_size = float(entry["pixel_size"])
	_sprite_base_y = float(entry["base_y"])
	_sprite.texture = _current_tex
	_sprite.hframes = _current_hframes
	_sprite.vframes = _current_vframes
	_sprite.frame = 0
	_sprite.pixel_size = _sprite_pixel_size
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("sprite_tex", _current_tex)
		_sprite_mat.set_shader_parameter("hframes", _current_hframes)
		_sprite_mat.set_shader_parameter("vframes", _current_vframes)
		var norm_tex: Texture2D = entry.get("normal", null)
		if norm_tex != null:
			_sprite_mat.set_shader_parameter("normal_tex", norm_tex)
			_sprite_mat.set_shader_parameter("use_normal_map", true)
		else:
			_sprite_mat.set_shader_parameter("use_normal_map", false)
		var em_tex: Texture2D = entry.get("emission", null)
		if em_tex != null:
			_sprite_mat.set_shader_parameter("emission_tex", em_tex)
			_sprite_mat.set_shader_parameter("use_emission_map", true)
		else:
			_sprite_mat.set_shader_parameter("use_emission_map", false)


func on_weapon_action(action_type: String, intensity: float, dir: Vector2, weapon_col: Color) -> void:
	if _is_dead:
		return
	var flip_sign: float = -1.0 if (dir.x < 0.0) else 1.0
	match action_type:
		"fire_gun":
			_brace_timer = maxf(_brace_timer, 0.24)
			_recoil_offset = (_recoil_offset - dir * (6.8 * intensity)).limit_length(15.0)
			_body_tilt_z = clampf(_body_tilt_z + 0.10 * intensity * flip_sign, -0.24, 0.24)
			_hero_light_color = weapon_col
			_hero_light_boost = maxf(_hero_light_boost, 1.55 * intensity)
		"fire_rail":
			_brace_timer = maxf(_brace_timer, 0.34)
			_recoil_offset = (_recoil_offset - dir * 16.0).limit_length(20.0)
			_body_tilt_z = clampf(0.22 * flip_sign, -0.28, 0.28)
			_hero_light_color = weapon_col
			_hero_light_boost = 2.8
		"melee_slash":
			_slash_anim_timer = 0.20
			_apply_anim_state(AnimState.SLASH, true)
			_slash_lunge_vel = dir.normalized() * (145.0 if intensity > 0.0 else 65.0)
			_recoil_offset = dir * 7.5
			_body_tilt_z = -0.16 * flip_sign * intensity
			_hero_light_color = weapon_col
			_hero_light_boost = 1.8
		"melee_heavy":
			_slash_anim_timer = 0.26
			_apply_anim_state(AnimState.SLASH, true)
			_slash_lunge_vel = dir.normalized() * 220.0
			_recoil_offset = dir * 11.0
			_body_tilt_z = -0.22 * flip_sign
			_hero_light_color = weapon_col
			_hero_light_boost = 2.4
		"iai_slash":
			_slash_anim_timer = 0.28
			_apply_anim_state(AnimState.SLASH, true)
			_slash_lunge_vel = dir.normalized() * 620.0
			invuln_timer = maxf(invuln_timer, 0.14)
			_recoil_offset = dir * 14.0
			_body_tilt_z = -0.26 * flip_sign
			_hero_light_color = GameData.COLOR_GOLD
			_hero_light_boost = 3.0


func reset_for_run() -> void:
	_parry_success_flash = 0.0
	_riposte_ring.visible = false
	weapon_mount.riposte_ratio = 0.0
	pos2d = Vector2.ZERO
	position = Vector3.ZERO
	max_hp = BASE_MAX_HP
	hp = BASE_MAX_HP
	max_san = 100.0
	san = SAN_INITIAL
	_san_route = SanRoute.LIMINAL
	_cyber_firewall_cd = 0.0
	_chip_eff_cyber = 0.5
	_chip_eff_eldritch = 0.5
	_applied_chip_eff_cyber = 0.5
	_applied_chip_eff_eldritch = 0.5
	_sync_visual_form(false)
	xp = 0
	xp_next = 75
	level = 1

	max_sidearm_ammo = BASE_MAX_SIDEARM_AMMO
	sidearm_ammo = BASE_MAX_SIDEARM_AMMO
	max_guard_energy = 100.0
	guard_energy = 100.0
	overdrive_meter = 0.0
	overdrive_timer = 0.0
	overdrive_mode = OverdriveMode.NONE
	resonance_stacks = 0
	_exec_archetype_crit_ready = false
	wave_event_overdrive_mult = 1.0
	wave_event_stagger_mult = 1.0
	wave_event_parry_add = 0.0
	resonance_changed.emit(0)
	wave_charges = 0
	neural_mark_charges = 0
	neural_mark_max = 2
	parry_mark_bonus = 0
	parry_slowmo_bonus = 0.0
	_frenzy_lifesteal_cd = 0.0
	frenzy_lifesteal_cd_reduction = 0.0

	move_speed = 318.0
	magnet_radius = 152.0
	damage_mult = 1.0
	fire_rate_mult = 1.0
	proj_speed_mult = 1.0
	crit_chance = 0.14
	crit_mult = 1.70
	lifesteal_chance = 0.0
	madness_power = 0.0
	dash_nova_level = 0
	invuln_bonus = 0.0
	pulse_extra_proj = 0
	pulse_pierce = 0

	parry_window_bonus = 0.0
	assist_mode = SaveManager.assist_mode
	protocols = ProtocolRules.new()
	parry_lightning_level = 0
	parry_split_count = 0
	sidearm_dmg_mult = 1.0
	quickdraw_crit_bonus = 0.0
	quickdraw_crit_mult_bonus = 0.0
	_quickdraw_timer = 0.0
	iai_speed_mult = 1.0
	iai_extra_waves = 0
	finisher_dmg_bonus = 0.0
	stagger_bonus_mult = 1.0
	ammo_cost_mult = 1.0
	melee_ammo_bonus = 0.0
	staggered_dmg_bonus = 0.0
	exec_heal_bonus = 0.0
	exec_heal_cd_reduction = 0.0
	_exec_heal_cd_timer = 0.0
	overdrive_gain_mult = 1.0
	overdrive_ext_bonus = 0.0
	dash_haste_bonus = 0.0
	_dash_haste_timer = 0.0
	frenzy_combo_dmg_per_stack = 0.0
	chip_dmg_taken_add = 0.0
	_frenzy_combo_stacks = 0
	_frenzy_combo_timer = 0.0

	dash_cooldown = 0.95
	_dash_cd_timer = 0.0
	_reset_dash()
	_combo_step = 0
	_combo_reset_timer = 0.0
	_attack_buffer_timer = 0.0
	_queued_presses.clear()
	_j_hold_time = 0.0
	_iai_charging = false
	_parry_window_timer = 0.0
	_parry_cooldown_timer = 0.0
	_parry_whiff_stun_timer = 0.0
	_parry_succeeded_this_window = false
	_parry_spam_count = 0
	_parry_spam_decay_timer = 0.0
	parry_counter_timer = 0.0
	_is_guarding = false
	_guard_break_timer = 0.0
	_exec_anim_timer = 0.0
	_exec_cd_timer = 0.0
	_chain_exec_timer = 0.0
	_exec_chain_count = 0
	_exec_press_timer = 0.0
	_exec_available_now = false
	style_dmg_bonus = 0.0
	style_crit_bonus = 0.0
	style_speed_bonus = 0.0
	style_stagger_bonus = 0.0
	_hit_anim_timer = 0.0
	_brace_timer = 0.0
	_slash_anim_timer = 0.0
	_slash_lunge_vel = Vector2.ZERO
	_is_dead = false
	_death_timer = 0.0
	_death_signal_sent = false
	invuln_timer = 0.0
	_hit_flash = 0.0
	_drone_timer = 0.0
	_laser_timer = 1.1
	_tentacle_timer = 0.9
	_footprint_timer = 0.0
	_last_san_tier = SanRoute.LIMINAL
	_guard_deploy_t = 0.0
	_guard_hit_ripple = 0.0
	_guard_facing_ang = 0.0
	_overdrive_ready_announced = false
	_recoil_offset = Vector2.ZERO
	_body_tilt_z = 0.0
	_hero_light_boost = 0.0
	weapon_levels = {
		"pulse_rifle": 1,
		"arc_drone": 0,
		"rail_laser": 0,
		"abyss_tentacle": 0,
	}
	upgrade_stacks.clear()
	chassis_levels.clear()
	_drone_synced_level = -1
	unlocked_run_actions.clear()
	guard_chassis_regen = 1.0
	san = SAN_INITIAL
	_last_san_tier = get_san_route()
	revive_available = false
	revive_used = false
	_second_dash_window = 0.0
	_second_dash_available = false
	_quick_reload_timer = 0.0
	parry_counter_charges = 0
	_guard_freeze_timer = 0.0
	soft_lock_mode = DEFAULT_SOFT_LOCK_MODE
	aim_dir = Vector2.RIGHT
	_move_facing = Vector2.RIGHT
	move_intent = Vector2.ZERO
	facing_angle = 0.0
	active_melee_id = "cyber_katana"
	active_relic_id = SaveManager.equipped_relic
	sidearm_loadout = GameData.SIDEARM_ORDER.duplicate()
	_melee_swing_counter = 0
	_style_rank_id = "D"
	_primary_index = 0
	active_primary_id = sidearm_loadout[0]
	if weapon_mount != null:
		weapon_mount.reset_weapon_state()
		weapon_mount.sidearm_id = active_primary_id
		weapon_mount.set_active_melee(active_melee_id)
	_apply_anim_state(AnimState.IDLE, true)
	_sync_drone_meshes()
	emit_all_hud_signals()


func set_room_spawn(spawn_pos: Vector2) -> void:
	_attack_buffer_timer = 0.0
	parry_counter_timer = 0.0
	parry_counter_charges = 0
	weapon_mount.cancel_pending_melee()
	pos2d = spawn_pos
	position = Arena3DStage.to_world(pos2d, 0.0)
	_reset_dash()
	_exec_anim_timer = 0.0
	_slash_anim_timer = 0.0
	_slash_lunge_vel = Vector2.ZERO
	_is_guarding = false
	_parry_window_timer = 0.0
	_iai_charging = false
	_j_hold_time = 0.0
	invuln_timer = maxf(invuln_timer, 0.55)
	aim_dir = Vector2.UP
	_move_facing = Vector2.UP
	facing_angle = -PI * 0.5
	if weapon_mount != null:
		weapon_mount.cancel_charge()
	_apply_anim_state(AnimState.IDLE, true)


func get_build_summary() -> Dictionary:
	return {
		"hp": hp,
		"max_hp": max_hp,
		"san": san,
		"san_state": get_san_state_label(),
		"level": level,
		"damage_mult": get_effective_damage_mult(),
		"attack_speed": get_effective_attack_speed(),
		"move_speed": get_effective_speed(),
		"crit_chance": get_effective_crit_chance(),
		"crit_mult": get_effective_crit_mult(),
		"stagger_mult": get_effective_stagger_mult(),
		"parry_window": get_parry_window(),
		"dash_cd": get_effective_dash_cooldown(),
		"max_sidearm_ammo": max_sidearm_ammo,
		"max_guard_energy": max_guard_energy,
		"route": get_san_route_label(),
		"cyber_chip_eff": get_faction_chip_efficiency("cyber"),
		"eldritch_chip_eff": get_faction_chip_efficiency("eldritch"),
		"cyber_chip_status": get_faction_chip_status_text("cyber"),
		"eldritch_chip_status": get_faction_chip_status_text("eldritch"),
		"upgrade_stacks": upgrade_stacks.duplicate(),
		"weapon_levels": weapon_levels.duplicate(),
		"equipped_melee": active_melee_id,
		"equipped_relic": active_relic_id,
		"chassis_levels": chassis_levels.duplicate(),
		"actions": unlocked_run_actions.duplicate(),
		"archetypes": BuildArchetypeRules.summary_lines(upgrade_stacks, BuildArchetypeRules.efficiency_map(peek_chip_efficiency("cyber"), peek_chip_efficiency("eldritch"))),
		"resonance_stacks": resonance_stacks,
		"revive_available": revive_available,
		"revive_used": revive_used,
	}


func emit_all_hud_signals() -> void:
	hp_changed.emit(hp, max_hp)
	san_changed.emit(san, max_san, get_san_state_label())
	xp_changed.emit(xp, xp_next, level)
	aim_mode_changed.emit(is_forward_lock_mode())
	primary_weapon_changed.emit(active_primary_id, sidearm_loadout)
	_emit_combat_meters()


func _emit_combat_meters() -> void:
	var is_active := is_overdrive()
	var is_cyber_ult := is_hyperclock() if is_active else get_preferred_overdrive_is_hyperclock()
	combat_meters_changed.emit(
		sidearm_ammo, max_sidearm_ammo, guard_energy, max_guard_energy,
		overdrive_meter, is_active, wave_charges, _exec_available_now, is_cyber_ult
	)


func is_forward_lock_mode() -> bool:
	return soft_lock_mode == SoftLockMode.FORWARD


func toggle_aim_mode() -> void:
	soft_lock_mode = SoftLockMode.NEAREST if soft_lock_mode == SoftLockMode.FORWARD else SoftLockMode.FORWARD
	aim_mode_changed.emit(is_forward_lock_mode())
	AudioSfx.play("ui_click", 0.05)


func equip_primary_by_index(idx: int, arena: Node = null) -> void:
	if _is_dead:
		return
	var order: Array[String] = sidearm_loadout
	if idx < 0 or idx >= order.size():
		return
	if idx == _primary_index and active_primary_id == order[idx]:
		return
	_primary_index = idx
	active_primary_id = order[idx]
	trigger_quickdraw_buff()
	if weapon_mount != null:
		weapon_mount.equip_sidearm(active_primary_id)
	var cfg: Dictionary = GameData.PRIMARY_WEAPONS[active_primary_id]
	_hero_light_color = cfg.get("color", GameData.COLOR_CYBER_CYAN)
	_hero_light_boost = 1.25
	AudioSfx.play("weapon_switch", 0.07, 0.0)
	primary_weapon_changed.emit(active_primary_id, order)
	if arena != null and arena.has_method("on_player_weapon_switched"):
		arena.call("on_player_weapon_switched", pos2d, "副手: " + str(cfg["name"]), _hero_light_color)


func cycle_primary_weapon(delta_step: int, arena: Node = null) -> void:
	var n: int = sidearm_loadout.size()
	if n <= 0:
		return
	equip_primary_by_index(posmod(_primary_index + delta_step, n), arena)


func set_style_bonuses(rank_cfg: Dictionary) -> void:
	_style_rank_id = str(rank_cfg.get("id", "D"))
	style_dmg_bonus = float(rank_cfg.get("dmg_bonus", 0.0))
	style_crit_bonus = float(rank_cfg.get("crit_bonus", 0.0))
	style_speed_bonus = float(rank_cfg.get("speed_bonus", 0.0))
	style_stagger_bonus = float(rank_cfg.get("stagger_bonus", 0.0))


func is_overdrive() -> bool:
	return overdrive_timer > 0.0


func is_hyperclock() -> bool:
	return overdrive_timer > 0.0 and overdrive_mode == OverdriveMode.HYPERCLOCK


func is_abyss_overdrive() -> bool:
	return overdrive_timer > 0.0 and overdrive_mode == OverdriveMode.ABYSS


## 纯函数：给定当前路线与 SAN，返回滞回后的路线。卡面预览与真实切换共用同一套边界。
static func _resolve_san_route(cur_route: int, cur_san: float) -> int:
	if cur_san >= SAN_CYBER_ENTER:
		return SanRoute.CYBER_SYNC
	if cur_san <= SAN_ABYSS_ENTER:
		return SanRoute.ABYSS_FRENZY
	if cur_route == SanRoute.CYBER_SYNC and cur_san >= SAN_CYBER_EXIT:
		return SanRoute.CYBER_SYNC
	if cur_route == SanRoute.ABYSS_FRENZY and cur_san <= SAN_ABYSS_EXIT:
		return SanRoute.ABYSS_FRENZY
	return SanRoute.LIMINAL


## 纯函数：某点 SAN 对应的路线（不读也不改当前状态），HUD 阈值与预览都用它。
static func route_for_san(p_san: float) -> int:
	return _resolve_san_route(SanRoute.LIMINAL, p_san)


static func route_label_for(route: int) -> String:
	if route == SanRoute.CYBER_SYNC:
		return "精密义体"
	if route == SanRoute.ABYSS_FRENZY:
		return "深渊狂化"
	return "边缘共振"


## 纯函数：SAN 在低段带内的狂化深度（0..1），HUD 与镜头抖动共用。
static func sweep_ratio_for_san(p_san: float) -> float:
	if p_san <= SAN_ABYSS_ENTER:
		return 1.0
	if p_san >= SAN_ABYSS_EXIT:
		return 0.0
	return (SAN_ABYSS_EXIT - p_san) / (SAN_ABYSS_EXIT - SAN_ABYSS_ENTER)


static func chip_efficiency_for_route(route: int, faction: String) -> float:
	if faction == "cyber":
		if route == SanRoute.CYBER_SYNC:
			return 1.0
		elif route == SanRoute.LIMINAL:
			return 0.5
		return 0.0
	if route == SanRoute.ABYSS_FRENZY:
		return 1.0
	elif route == SanRoute.LIMINAL:
		return 0.5
	return 0.0


## 只看不写：当前路线（不把滞回结果回写字段），预览/HUD 用。
func peek_san_route() -> int:
	return _resolve_san_route(_san_route, san)


func get_san_route() -> int:
	_san_route = _resolve_san_route(_san_route, san)
	return _san_route


func is_cyber_sync() -> bool:
	return get_san_route() == SanRoute.CYBER_SYNC or is_hyperclock()


## SAN 增益只看真实路线: 超频不应把边缘/深渊路线执行处决变成回 SAN 引擎。
func is_cyber_route() -> bool:
	return get_san_route() == SanRoute.CYBER_SYNC


func is_abyss_frenzy() -> bool:
	return get_san_route() == SanRoute.ABYSS_FRENZY or is_abyss_overdrive()


func get_san_world_scale() -> float:
	if is_hyperclock():
		return WORLD_SCALE_HYPERCLOCK
	if is_cyber_sync():
		return WORLD_SCALE_CYBER
	if is_abyss_frenzy():
		return WORLD_SCALE_ABYSS
	return 1.0


## 只看不写：当前（可能仍在重构中的）芯片效率。
func peek_chip_efficiency(faction: String) -> float:
	return _chip_eff_cyber if faction == "cyber" else _chip_eff_eldritch


func get_faction_chip_efficiency(faction: String) -> float:
	return _chip_eff_cyber if faction == "cyber" else _chip_eff_eldritch


func _target_chip_efficiency(faction: String) -> float:
	return chip_efficiency_for_route(get_san_route(), faction)


## 显式校准/测试用：立即把芯片效率对齐当前路线。
func snap_chip_efficiency_to_route() -> void:
	_chip_eff_cyber = _target_chip_efficiency("cyber")
	_chip_eff_eldritch = _target_chip_efficiency("eldritch")
	_sync_applied_chip_efficiency()
	_recompute_upgrade_stats()


## 逐帧神经重构。收敛判定看「上次真正写进属性的效率」与当前效率的差值，
## 而不是「本帧是否跨过目标」，所以 30 / 60 / 120fps 都在同一步数、同一时刻重算。
func _step_chip_efficiency(delta: float) -> void:
	if delta <= 0.0:
		return
	var step: float = delta / CHIP_EFF_TRANSITION_SEC
	_chip_eff_cyber = move_toward(_chip_eff_cyber, _target_chip_efficiency("cyber"), step)
	_chip_eff_eldritch = move_toward(_chip_eff_eldritch, _target_chip_efficiency("eldritch"), step)
	var drift: float = maxf(
		absf(_chip_eff_cyber - _applied_chip_eff_cyber),
		absf(_chip_eff_eldritch - _applied_chip_eff_eldritch)
	)
	if drift < CHIP_EFF_RECOMPUTE_STEP:
		# 亚阈值残余也要落地：到达目标的那一帧必须写进属性，否则 30/60/120fps 收敛不一致。
		if not _chip_efficiency_settled() or drift <= 0.0:
			return
	_recompute_upgrade_stats()


func _chip_efficiency_settled() -> bool:
	return is_equal_approx(_chip_eff_cyber, _target_chip_efficiency("cyber")) \
		and is_equal_approx(_chip_eff_eldritch, _target_chip_efficiency("eldritch"))


func _sync_applied_chip_efficiency() -> void:
	_applied_chip_eff_cyber = _chip_eff_cyber
	_applied_chip_eff_eldritch = _chip_eff_eldritch


## 卡面预览：只看不写。返回该卡装载后的预测 SAN / 路线，以及本次切换对芯片的影响。
## 不写 SAN / 路线 / 芯片效率，也不触发重算，所以预览后无需回滚。
func preview_upgrade_san(upg: Dictionary, stacks: Dictionary = {}) -> Dictionary:
	# 预测用的是「当前构筑 + 这张卡」；stacks 只是覆盖来源（HUD 传入的面板快照），缺省读实时构筑。
	var merged: Dictionary = upgrade_stacks.duplicate()
	for key in stacks.keys():
		merged[key] = int(stacks[key])
	var uid: String = str(upg.get("id", ""))
	if not uid.is_empty():
		merged[uid] = int(merged.get(uid, 0)) + 1
	var delta: float = preview_san_delta(upg)
	var predicted_san: float = clampf(san + delta, 0.0, max_san)
	var current_route: int = peek_san_route()
	var predicted_route: int = _resolve_san_route(current_route, predicted_san)
	var chips: Array[Dictionary] = []
	for faction in ["cyber", "eldritch"]:
		var now_eff: float = peek_chip_efficiency(faction)
		var next_eff: float = chip_efficiency_for_route(predicted_route, faction)
		chips.append({
			"faction": faction,
			"before": now_eff,
			"after": next_eff,
			"before_text": describe_chip_status(now_eff),
			"after_text": describe_chip_status(next_eff),
		})
	var impact: Array[String] = []
	for chip in chips:
		var from_eff: float = float(chip["before"])
		var to_eff: float = float(chip["after"])
		var fac: String = str(chip["faction"])
		var stacks_owned: int = count_faction_stacks(merged, fac)
		if stacks_owned <= 0 or absf(to_eff - from_eff) < 0.001:
			continue
		# 激活/休眠/半激活的每一次跨档都摆出来，掉档是这张卡的隐性代价。
		impact.append("%s芯片 ×%d %s→%s" % [
			"蓝" if fac == "cyber" else "紫",
			stacks_owned,
			describe_chip_status(from_eff),
			describe_chip_status(to_eff),
		])
	var current_eff: Dictionary = BuildArchetypeRules.efficiency_map(
		peek_chip_efficiency("cyber"), peek_chip_efficiency("eldritch")
	)
	var predicted_eff: Dictionary = BuildArchetypeRules.efficiency_map(
		chip_efficiency_for_route(predicted_route, "cyber"),
		chip_efficiency_for_route(predicted_route, "eldritch")
	)
	return {
		"id": uid,
		"delta": delta,
		"predicted_san": predicted_san,
		"route": predicted_route,
		"route_label": route_label_for(predicted_route),
		"route_changed": predicted_route != current_route,
		"current_route_label": route_label_for(current_route),
		"current_san": san,
		"max_san": max_san,
		"chips": chips,
		"impact": impact,
		"synergy": BuildArchetypeRules.preview_lines(merged, current_eff, predicted_eff, upg),
	}


## 卡面预览：该卡装载后 SAN 会变成多少（含协议摇摆倍率、夹取与上限）。
func preview_san_delta(upg: Dictionary) -> float:
	return float(upg.get("san_delta", 0.0)) * protocols.san_swing_mult()


func count_faction_stacks(p_stacks: Dictionary, faction: String) -> int:
	var total: int = 0
	for u in GameData.UPGRADES:
		if str(u.get("faction", "cyber")) != faction:
			continue
		total += int(p_stacks.get(str(u["id"]), 0))
	return total


func describe_chip_status(eff: float) -> String:
	if eff >= 0.99:
		return "激活"
	if eff <= 0.01:
		return "休眠"
	if absf(eff - 0.5) <= 0.02:
		return "半激活50%"
	return "重构中 %d%%" % int(round(eff * 100.0))


func get_faction_chip_status_text(faction: String) -> String:
	return describe_chip_status(get_faction_chip_efficiency(faction))


func get_faction_bias() -> int:
	var cyber_stacks: int = 0
	var eldritch_stacks: int = 0
	for u in GameData.UPGRADES:
		var cnt: int = int(upgrade_stacks.get(str(u["id"]), 0))
		if cnt <= 0:
			continue
		if str(u.get("faction", "cyber")) == "cyber":
			cyber_stacks += cnt
		else:
			eldritch_stacks += cnt
	return cyber_stacks - eldritch_stacks


func get_preferred_overdrive_is_hyperclock() -> bool:
	var route: int = get_san_route()
	if route == SanRoute.CYBER_SYNC:
		return true
	if route == SanRoute.ABYSS_FRENZY:
		return false
	var bias: int = get_faction_bias()
	if bias != 0:
		return bias > 0
	return san >= SAN_INITIAL


func add_neural_mark(cnt: int = 1) -> void:
	if cnt <= 0:
		return
	neural_mark_charges = mini(neural_mark_max, neural_mark_charges + cnt)


func consume_neural_mark() -> bool:
	if neural_mark_charges > 0:
		neural_mark_charges -= 1
		return true
	return false


func on_attack_hit_enemy() -> void:
	if frenzy_combo_dmg_per_stack > 0.0:
		_frenzy_combo_stacks = mini(6, _frenzy_combo_stacks + 1)
		_frenzy_combo_timer = 2.8


func try_frenzy_lifesteal(arena: Node) -> void:
	if not is_abyss_frenzy() or _frenzy_lifesteal_cd > 0.0 or hp >= max_hp:
		return
	var in_boss_fight: bool = arena != null and arena.get("director") != null and arena.director.state == RunDirector.StageState.BOSS_FIGHT
	var base_cd: float = 1.50 if is_abyss_overdrive() else 2.60
	var amt: float = 3.5 if is_abyss_overdrive() else 3.0
	if in_boss_fight:
		base_cd *= ABYSS_BOSS_LIFESTEAL_CD_MULT
		amt += ABYSS_BOSS_LIFESTEAL_BONUS
	_frenzy_lifesteal_cd = maxf(0.85, base_cd - frenzy_lifesteal_cd_reduction)
	heal(amt)
	if arena != null and arena.get("vfx") != null:
		arena.get("vfx").spawn_text(pos2d + Vector2(0, -16), "+%d 嗜血" % int(round(amt)), Color(1.0, 0.28, 0.56, 1.0), false)


func is_parry_window_active() -> bool:
	return _parry_window_timer > 0.0


func is_guarding() -> bool:
	return _is_guarding or _parry_window_timer > 0.0


func is_dashing() -> bool:
	return _dash_timer > 0.0 or _exec_anim_timer > 0.0


func is_dead() -> bool:
	return _is_dead


func get_madness_ratio() -> float:
	if is_hyperclock():
		return 0.0
	if is_abyss_overdrive():
		return 1.0
	if get_san_route() == SanRoute.ABYSS_FRENZY or san <= SAN_ABYSS_EXIT:
		return sweep_ratio_for_san(san)
	return 0.0


func get_san_route_label() -> String:
	return route_label_for(get_san_route())


func get_san_state_label() -> String:
	if is_hyperclock():
		return "战术超频 %.1f 秒" % overdrive_timer
	if is_abyss_overdrive():
		return "深渊降临 %.1f 秒" % overdrive_timer
	return get_san_route_label()


func get_effective_damage_mult() -> float:
	var frenzy_bonus: float = minf(float(_frenzy_combo_stacks) * frenzy_combo_dmg_per_stack, FRENZY_COMBO_BONUS_CAP)
	var bonus: float = style_dmg_bonus + frenzy_bonus
	if is_cyber_sync():
		bonus += 0.18
	elif is_abyss_frenzy():
		bonus += 0.16 + madness_power
	if is_hyperclock():
		bonus += 0.25
	elif is_abyss_overdrive():
		bonus += 0.22
	return damage_mult * (1.0 + bonus)


func get_effective_attack_speed() -> float:
	var m: float = fire_rate_mult * (1.0 + style_speed_bonus * 0.6)
	# 高 SAN 慢节奏沉稳出刀（且战术超频不叠攻速）；低 SAN 全面提速！
	if is_cyber_sync() and not is_abyss_overdrive():
		m *= 0.92
	elif is_abyss_frenzy():
		m *= 1.22
	if is_abyss_overdrive():
		m *= 1.22
	if _dash_haste_timer > 0.0 and dash_haste_bonus > 0.0:
		m *= (1.0 + dash_haste_bonus)
	return minf(m, ATTACK_SPEED_CAP)


func get_effective_stagger_mult() -> float:
	var m: float = stagger_bonus_mult * (1.0 + style_stagger_bonus) * wave_event_stagger_mult
	if is_cyber_sync():
		m *= 1.30
	if is_hyperclock():
		m *= 1.35
	elif is_abyss_overdrive():
		m *= 1.15
	return m


func get_effective_crit_chance() -> float:
	var bonus: float = style_crit_bonus
	if is_cyber_sync():
		bonus += 0.10
	elif is_abyss_frenzy():
		bonus += 0.14
	if is_overdrive():
		bonus += 0.16
	if _quickdraw_timer > 0.0:
		bonus += quickdraw_crit_bonus
	return clampf(crit_chance + bonus + protocols.crit_chance_add(), 0.0, CRIT_CHANCE_CAP)


func get_effective_crit_mult() -> float:
	return crit_mult + (quickdraw_crit_mult_bonus if _quickdraw_timer > 0.0 else 0.0)


## 统一承伤倍率：深渊狂化、芯片代价、协议、辅助模式。格挡削减伤害单独结算。
func get_effective_damage_taken_mult() -> float:
	var mult: float = ABYSS_DAMAGE_TAKEN_MULT if is_abyss_frenzy() else 1.0
	mult *= 1.0 + chip_dmg_taken_add
	mult *= protocols.damage_taken_mult()
	if assist_mode:
		mult *= SaveManager.get_assist_damage_mult()
	return mult


func get_parry_window() -> float:
	var assist_bonus: float = ASSIST_PARRY_WINDOW_ADD if assist_mode else 0.0
	return PARRY_WINDOW_BASE + parry_window_bonus + protocols.parry_window_delta() + assist_bonus + wave_event_parry_add


## 金光反击倍率：协议「铁壁严苛」在基础 1.65 上再加 20%。
func get_riposte_damage_mult() -> float:
	return RIPOSTE_DAMAGE_MULT * protocols.riposte_damage_mult()


func trigger_quickdraw_buff() -> void:
	if quickdraw_crit_bonus > 0.0 or quickdraw_crit_mult_bonus > 0.0:
		_quickdraw_timer = GameData.QUICKDRAW_WINDOW_SEC


func is_in_front_guard_arc(dir_toward_threat: Vector2) -> bool:
	if dir_toward_threat.length_squared() < 0.0001:
		return true
	var shield_fwd: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2.RIGHT
	return shield_fwd.dot(dir_toward_threat.normalized()) >= PARRY_FRONT_COS


func get_effective_speed() -> float:
	var mult: float = 1.0 + style_speed_bonus
	if is_abyss_frenzy():
		mult *= 1.18
	if is_abyss_overdrive():
		mult *= 1.16
	if _parry_whiff_stun_timer > 0.0:
		mult *= 0.25
	elif _is_guarding:
		mult *= 0.45
	elif _iai_charging:
		mult *= 0.34
	return move_speed * mult


func get_effective_dash_cooldown() -> float:
	var cd: float = dash_cooldown
	if is_abyss_frenzy():
		cd *= 0.80
	if is_abyss_overdrive():
		cd *= 0.55
	return maxf(0.24, cd)


func refill_combat_reserves() -> void:
	sidearm_ammo = max_sidearm_ammo
	guard_energy = max_guard_energy
	emit_all_hud_signals()


func reset_wave_event_modifiers() -> void:
	wave_event_overdrive_mult = 1.0
	wave_event_stagger_mult = 1.0
	wave_event_parry_add = 0.0


func add_sidearm_ammo(val: float) -> void:
	sidearm_ammo = clampf(sidearm_ammo + val, 0.0, max_sidearm_ammo)


func consume_sidearm_ammo(cost: float) -> bool:
	# 副手先验弹再消耗共享反击次数，J 抢先出刀或超时都不会留下免费射击。
	if parry_counter_timer > 0.0 and is_cyber_route():
		return true
	if sidearm_ammo < cost:
		return false
	sidearm_ammo = maxf(0.0, sidearm_ammo - cost)
	return true


func add_guard_energy(val: float) -> void:
	guard_energy = clampf(guard_energy + val, 0.0, max_guard_energy)


## 明确承诺满槽的奖励不参与战斗中的充能倍率计算。
func fill_overdrive() -> void:
	if not is_overdrive():
		overdrive_meter = 100.0


func add_overdrive(val: float) -> void:
	if is_overdrive():
		return
	var mult: float = (1.22 if style_dmg_bonus >= 0.20 else 1.0) * overdrive_gain_mult * wave_event_overdrive_mult * 0.82
	overdrive_meter = clampf(overdrive_meter + val * mult, 0.0, 100.0)


func extend_overdrive(sec: float) -> void:
	if is_overdrive():
		var cap_t: float = 5.8 if overdrive_mode == OverdriveMode.HYPERCLOCK else 7.6
		overdrive_timer = minf(overdrive_timer + sec + overdrive_ext_bonus * 0.65, cap_t)


func add_wave_charge(cnt: int = 1) -> void:
	wave_charges = mini(3, wave_charges + cnt)


func consume_wave_slash() -> bool:
	if wave_charges >= 3:
		wave_charges = 0
		return true
	return false


func consume_parry_counter() -> bool:
	if parry_counter_timer > 0.0 and parry_counter_charges > 0:
		parry_counter_charges = maxi(0, parry_counter_charges - 1)
		if parry_counter_charges <= 0:
			parry_counter_timer = 0.0
		return true
	return false


func tick_riposte(delta: float, arena: Node) -> void:
	if parry_counter_timer <= 0.0:
		return
	parry_counter_timer = maxf(0.0, parry_counter_timer - delta)
	if parry_counter_timer <= 0.0:
		parry_counter_charges = 0
		AudioSfx.play("katana_deflect", 0.0, -8.0)
		if arena.get("vfx") != null:
			arena.get("vfx").spawn_ring(pos2d, 45.0, 68.0, GameData.COLOR_GOLD, 0.16, 1.2)
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -30), "反击消散", GameData.COLOR_GOLD, false)


func on_parry_success(arena: Node = null) -> void:
	# High-Skill / High-Reward Riposte: mandatory 0.28s cadence prevents spam, while clean parry unlocks massive punish!
	_parry_succeeded_this_window = true
	_parry_window_timer = 0.0
	_parry_cooldown_timer = 0.28
	_parry_whiff_stun_timer = 0.0
	_parry_spam_count = 0
	_parry_spam_decay_timer = 0.0
	parry_counter_timer = RIPOSTE_DURATION
	_parry_success_flash = 0.18
	_riposte_spark_timer = 0.0
	parry_counter_charges = 1
	clean_parry.emit()
	_dash_cd_timer = 0.0 # Instantly resets Phase Dash for fluid counter-reposition!
	_guard_hit_ripple = 1.0
	invuln_timer = maxf(invuln_timer, 0.12)
	var cyber_mode: bool = is_cyber_sync()
	add_wave_charge(1) # Fuels Bullet-Harvest Sword Wave!
	add_sidearm_ammo(10.0 if cyber_mode else 8.0)
	add_guard_energy(22.0) # Net +4 Guard Energy on clean parry (vs -18 on whiff!)
	add_overdrive(16.0)
	if cyber_mode:
		add_neural_mark(1 + parry_mark_bonus)
	if is_cyber_route():
		modify_combat_san(5.0)
	elif not is_abyss_frenzy():
		modify_combat_san(3.0)
	if is_cyber_route():
		weapon_mount.melee_cooldown = 0.0
		weapon_mount.sidearm_cooldown = 0.0
		if arena != null and arena.get("vfx") != null:
			arena.vfx.spawn_text(pos2d + Vector2.UP * 86.0, "刀枪就绪 · 反击免弹", GameData.COLOR_CYBER_CYAN, true)
	_hero_light_color = GameData.COLOR_GOLD
	_hero_light_boost = 3.5


func roll_damage(base_dmg: float, force_crit: bool = false) -> Dictionary:
	var is_crit: bool = force_crit or (randf() < clampf(get_effective_crit_chance(), 0.0, 1.0))
	var dmg: float = base_dmg * (get_effective_crit_mult() if is_crit else 1.0)
	return {"damage": dmg, "crit": is_crit}


## 芯片、祭坛、补给和 Boss 特殊机制按原值结算。
func modify_san(delta_san: float, bypass_firewall: bool = false) -> void:
	_apply_san_delta(delta_san, bypass_firewall, 1.0)


func modify_combat_san(delta_san: float, bypass_firewall: bool = false) -> void:
	var remaining: float = max_san - san if delta_san > 0.0 else san
	var san_scale: float = clampf(remaining / max_san, COMBAT_SAN_SCALE_MIN, COMBAT_SAN_SCALE_MAX)
	_apply_san_delta(delta_san, bypass_firewall, san_scale)


## 防火墙按原始冲击大小区分受击与凝视，战斗衰减只改变最终数值。
func _apply_san_delta(delta_san: float, bypass_firewall: bool, san_scale: float) -> void:
	if _is_dead:
		return
	if is_hyperclock() and delta_san < 0.0 and not bypass_firewall:
		return
	var eff_delta: float = delta_san * protocols.san_swing_mult()
	if not bypass_firewall and delta_san < 0.0 and get_san_route() == SanRoute.CYBER_SYNC:
		if delta_san <= -2.0 and _cyber_firewall_cd <= 0.0:
			# 神经防火墙只拦截离散大额侵蚀，不被凝视类持续微额 tick 浪费冷却。
			_cyber_firewall_cd = CYBER_FIREWALL_CD
			san_changed.emit(san, max_san, get_san_state_label())
			return
		elif delta_san > -2.0:
			eff_delta *= 0.50
	san = clampf(san + eff_delta * san_scale, 0.0, max_san)
	var new_route: int = get_san_route()
	if new_route != _last_san_tier:
		_last_san_tier = new_route
		_reset_resonance()
		# 路由刚切换：重构从旧档开始，重算基准跟着当前效率走，避免重复重算。
		_sync_applied_chip_efficiency()
		_sync_visual_form(true)
		if new_route == SanRoute.CYBER_SYNC:
			AudioSfx.play("level_up", 0.05, -2.5)
			san_route_changed.emit("◆ 精密义体 // 蓝芯片满效 · 紫芯片休眠", GameData.COLOR_CYBER_CYAN, true)
		elif new_route == SanRoute.ABYSS_FRENZY:
			AudioSfx.play("overdrive", 0.04, -1.0)
			san_route_changed.emit("◇ 深渊狂化 // 紫芯片满效 · 蓝芯片休眠", GameData.COLOR_ABYSS_PURPLE, false)
	else:
		_sync_visual_form(true)
	san_changed.emit(san, max_san, get_san_state_label())


func heal(amount: float) -> void:
	if _is_dead:
		return
	hp = minf(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)


func _reset_dash() -> void:
	_dash_timer = 0.0
	_dash_followup_timer = 0.0
	_has_dodged_hit = false
	_pursuit_remaining = 0.0


func get_trail_color() -> Color:
	match get_san_route():
		SanRoute.CYBER_SYNC:
			return GameData.COLOR_CYBER_CYAN
		SanRoute.ABYSS_FRENZY:
			return GameData.COLOR_ABYSS_PURPLE
		_:
			return GameData.COLOR_CYBER_WHITE


## 处决无敌不走这条奖励路径。同一次冲刺穿过弹群只判定一次。
func try_perfect_dodge(arena: Node) -> void:
	if _has_dodged_hit or _dash_timer <= 0.0 or _dash_timer < PHASE_DASH_DURATION - PERFECT_DODGE_WINDOW:
		return
	if _exec_anim_timer > 0.0 or invuln_timer > 0.0 or _is_dead or god_mode:
		return
	_has_dodged_hit = true
	_pursuit_remaining = PURSUIT_DURATION
	if is_archetype_active(BuildArchetypeRules.TAG_DODGE):
		_dash_cd_timer = 0.0
		_pursuit_remaining = maxf(_pursuit_remaining, PURSUIT_DURATION + DODGE_ARCHETYPE_PURSUIT_EXTRA)
	add_wave_charge()
	arena.on_perfect_dodge(_dash_dir)
	add_resonance_stack(arena)


func consume_pursuit() -> bool:
	if _pursuit_remaining <= 0.0:
		return false
	_pursuit_remaining = 0.0
	return true
func get_archetype_stacks() -> Dictionary:
	return BuildArchetypeRules.calculate_effective_stacks(
		upgrade_stacks,
		BuildArchetypeRules.efficiency_map(peek_chip_efficiency("cyber"), peek_chip_efficiency("eldritch"))
	)


func is_archetype_active(tag: String) -> bool:
	return int(get_archetype_stacks().get(tag, 0)) >= BuildArchetypeRules.THRESHOLD


func get_execute_lethal_ratio() -> float:
	return EXECUTION_ARCHETYPE_LETHAL_RATIO if is_archetype_active(BuildArchetypeRules.TAG_EXECUTION) else 0.20


func arm_execution_archetype_crit() -> void:
	if is_archetype_active(BuildArchetypeRules.TAG_EXECUTION):
		_exec_archetype_crit_ready = true


func consume_execution_archetype_crit() -> bool:
	if not _exec_archetype_crit_ready:
		return false
	_exec_archetype_crit_ready = false
	return is_archetype_active(BuildArchetypeRules.TAG_EXECUTION)


func _reset_resonance() -> void:
	if resonance_stacks == 0:
		return
	resonance_stacks = 0
	resonance_changed.emit(0)


## 边缘共振专属：弹反 / 完美闪避 / 处决各叠 1 层；满 3 层自动释放双相脉冲。
func add_resonance_stack(arena: Node = null) -> void:
	if _is_dead or get_san_route() != SanRoute.LIMINAL:
		return
	resonance_stacks += 1
	if resonance_stacks >= RESONANCE_MAX_STACKS:
		resonance_stacks = 0
		resonance_changed.emit(0)
		if arena != null and arena.has_method("trigger_resonance_pulse"):
			arena.call("trigger_resonance_pulse", pos2d)
		return
	resonance_changed.emit(resonance_stacks)



func take_damage(amount: float, arena: Node, is_parryable: bool = true, attacker: Node = null, hit_dir: Vector2 = Vector2.ZERO) -> bool:
	if is_dashing():
		if amount > 0.0:
			try_perfect_dodge(arena)
		return false
	if _is_dead or god_mode or invuln_timer > 0.0 or hp <= 0.0:
		return false

	# Compute direction from hero toward incoming attack source for 145 deg front-shield validation
	var threat_dir: Vector2 = Vector2.ZERO
	if attacker != null and is_instance_valid(attacker) and attacker.get("pos2d") != null:
		threat_dir = (attacker.get("pos2d") as Vector2) - pos2d
	elif hit_dir.length_squared() > 0.01:
		threat_dir = -hit_dir
	var in_front_arc: bool = is_in_front_guard_arc(threat_dir)

	# 1. Sekiro-style Directional Front-Arc Perfect Parry interception!
	if _parry_window_timer > 0.0 and is_parryable and in_front_arc:
		on_parry_success(arena)
		if arena.has_method("on_player_parry_melee"):
			arena.call("on_player_parry_melee", pos2d, attacker, hit_dir)
		return false

	# 2. Sustained Neural Guard damage reduction (front 145 deg arc only; costs Guard Energy)
	if _is_guarding and is_parryable and in_front_arc and guard_energy > 4.0:
		var energy_cost: float = amount * 1.75
		guard_energy = maxf(0.0, guard_energy - energy_cost)
		var chip_dmg: float = maxf(1.0, amount * 0.22)
		hp = maxf(hp - chip_dmg, 1.0)
		hp_changed.emit(hp, max_hp)
		invuln_timer = GUARD_CHIP_INVULN
		_guard_hit_ripple = 1.0
		_guard_freeze_timer = 0.6
		weapon_mount.trigger_guard_impact()
		var block_dir: Vector2 = -hit_dir.normalized() if hit_dir.length_squared() > 0.01 else aim_dir
		_guard_facing_ang = block_dir.angle()
		_recoil_offset = (_recoil_offset + hit_dir.normalized() * 12.0).limit_length(16.0)
		_hero_light_color = GameData.COLOR_CYBER_CYAN
		_hero_light_boost = 2.4
		AudioSfx.play("guard_block", 0.08, 0.0)
		if arena.has_method("add_shake"):
			arena.call("add_shake", 4.2)
		if arena.has_method("trigger_hitstop"):
			arena.call("trigger_hitstop", "guard_block")
		if arena.get("vfx") != null:
			var shield_pos: Vector2 = pos2d + block_dir * 26.0
			arena.get("vfx").spawn_vertical_ring(shield_pos, block_dir, 10.0, 48.0, GameData.COLOR_CYBER_CYAN, 0.18)
			arena.get("vfx").spawn_directional_sparks(shield_pos, block_dir, GameData.COLOR_CYBER_CYAN, 14, 0.85, 160.0, 420.0)
			arena.get("vfx").spawn_impact_star(shield_pos, GameData.COLOR_CYBER_CYAN, 0.95, 0.07)
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -26), "护盾 -%d" % int(round(chip_dmg)), GameData.COLOR_CYBER_CYAN, false)
		if guard_energy <= 0.0:
			_is_guarding = false
			_guard_break_timer = 0.9
			AudioSfx.play("stagger_break", 0.05, -2.0)
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_text(pos2d + Vector2(0, -40), "护盾破碎！", GameData.COLOR_ABYSS_CRIMSON, true)
		return true

	# 3. Direct hit: apply route defenses before combat SAN drift.
	var dmg_taken: float = amount * get_effective_damage_taken_mult()
	var was_cyber_sync: bool = (get_san_route() == SanRoute.CYBER_SYNC)
	hp = maxf(hp - dmg_taken, 0.0)
	invuln_timer = HIT_INVULN + invuln_bonus
	_hit_flash = 0.22
	_attack_buffer_timer = 0.0
	weapon_mount.cancel_pending_melee()
	_hit_anim_timer = 0.24
	_brace_timer = 0.0
	_slash_anim_timer = 0.0
	_iai_charging = false
	_j_hold_time = 0.0
	_is_guarding = false
	if weapon_mount != null:
		weapon_mount.cancel_charge()
	var knock_dir: Vector2 = -threat_dir.normalized() if threat_dir.length_squared() > 0.001 else (hit_dir.normalized() if hit_dir.length_squared() > 0.001 else -aim_dir.normalized())
	_slash_lunge_vel = knock_dir * 340.0
	_recoil_offset = (_recoil_offset + knock_dir * 16.0).limit_length(22.0)
	var fw_before: float = _cyber_firewall_cd
	modify_combat_san(-4.0)
	if was_cyber_sync and fw_before <= 0.0 and _cyber_firewall_cd > 0.0 and arena.get("vfx") != null:
		arena.get("vfx").spawn_text(pos2d + Vector2(0, -40), "◎ 神经防火墙抵消理智流失", GameData.COLOR_CYBER_CYAN, false)
	hp_changed.emit(hp, max_hp)
	if arena.has_method("on_player_damaged"):
		arena.call("on_player_damaged", dmg_taken, threat_dir)
	if hp <= 0.0 and revive_available and not revive_used:
		revive_used = true
		revive_available = false
		hp = max_hp * 0.4
		invuln_timer = 1.4
		_hit_anim_timer = 0.0
		hp_changed.emit(hp, max_hp)
		AudioSfx.play("level_up", 0.04)
		if arena.has_method("on_player_neural_restart"):
			arena.call("on_player_neural_restart", pos2d)
		_apply_anim_state(AnimState.IDLE, true)
		return true
	if hp <= 0.0:
		_is_dead = true
		clear_queued_presses()
		_death_timer = 0.88
		_death_signal_sent = false
		AudioSfx.stop_charge_loop()
		AudioSfx.play("player_death", 0.03, 0.5)
		_apply_anim_state(AnimState.DEATH, true)
	else:
		AudioSfx.play("hurt", 0.06, 4.5)
		_apply_anim_state(AnimState.HIT, true)
	return true


func add_xp(amount: int) -> void:
	if _is_dead:
		return
	xp += amount
	var leveled: bool = false
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		leveled = true
		xp_next = int(round(float(xp_next) * XP_GROWTH_FACTOR + XP_GROWTH_FLAT))
		# Hades-style non-interrupting combat growth (core 3-choice chips come from Room Clear Terminals!)
		max_hp += LEVEL_HP_GAIN
		hp = minf(hp + LEVEL_HEAL_GAIN, max_hp)
		add_sidearm_ammo(LEVEL_AMMO_GAIN)
		hp_changed.emit(hp, max_hp)
		AudioSfx.play("level_up", 0.04, 1.5)
		level_up_requested.emit(level)
	if leveled:
		_recompute_upgrade_stats()
	xp_changed.emit(xp, xp_next, level)


## 断点续跑：只重放等级带来的永久成长，不触发升级提示与音效。
func replay_level_growth(target_level: int) -> void:
	var changed: bool = false
	while level < target_level:
		level += 1
		changed = true
		max_hp += LEVEL_HP_GAIN
		hp = minf(hp + LEVEL_HEAL_GAIN, max_hp)
	if changed:
		_recompute_upgrade_stats()


func _scale_int_upgrade(total_raw: int, eff_scale: float) -> int:
	if eff_scale <= 0.0 or total_raw <= 0:
		return 0
	if eff_scale >= 0.99:
		return total_raw
	return maxi(1, int(floor(float(total_raw) * eff_scale + 0.01)))


## 方案 A 状态激活型软互斥重算引擎：
## 按当前 SAN 路线实时合成所有蓝/紫芯片的正收益与副作用（100%激活 / 50%半激活 / 0%休眠），零漂移且完全可逆。
func _recompute_upgrade_stats() -> void:
	_sync_applied_chip_efficiency()
	var guard_lv: int = get_chassis_level("max_guard")
	var ammo_lv: int = get_chassis_level("max_ammo")

	var move_speed_delta: float = 0.0
	var dash_cd_delta: float = 0.0
	var fire_rate_delta: float = 0.0
	var damage_delta: float = float(maxi(0, level - 1)) * LEVEL_DAMAGE_GAIN
	var proj_speed_delta: float = 0.0
	var magnet_delta: float = 0.0
	var crit_chance_delta: float = 0.0
	var crit_mult_delta: float = 0.0
	var lifesteal_delta: float = 0.0
	var madness_power_delta: float = 0.0
	var invuln_delta: float = 0.0
	var parry_window_delta: float = 0.0
	var parry_slowmo_delta: float = 0.0
	var sidearm_dmg_delta: float = 0.0
	var quickdraw_crit_delta: float = 0.0
	var quickdraw_crit_mult_delta: float = 0.0
	var iai_speed_delta: float = 0.0
	var finisher_dmg_delta: float = 0.0
	var stagger_delta: float = 0.0
	var ammo_cost_factor: float = 1.0
	var melee_ammo_delta: float = float(ammo_lv) * 0.5
	var staggered_dmg_delta: float = 0.0
	var exec_heal_delta: float = 0.0
	var exec_heal_cd_delta: float = 0.0
	var frenzy_ls_cd_delta: float = 0.0
	var overdrive_gain_delta: float = 0.0
	var overdrive_ext_delta: float = 0.0
	var dash_haste_delta: float = 0.0
	var frenzy_combo_delta: float = 0.0
	var max_ammo_delta: float = 0.0
	var max_guard_delta: float = 0.0
	var dmg_taken_delta: float = 0.0

	var new_pulse_extra: int = 0
	var new_pulse_pierce: int = 0
	var new_dash_nova: int = 0
	var new_parry_lightning: int = 0
	var new_parry_split: int = 0
	var new_neural_mark_cap: int = 2
	var new_parry_mark_bonus: int = 0
	var new_iai_extra_waves: int = 0
	var new_weapon_levels: Dictionary = {}

	for upg in GameData.UPGRADES:
		var uid: String = str(upg["id"])
		var cnt: int = int(upgrade_stacks.get(uid, 0))
		if cnt <= 0:
			continue
		var eff_scale: float = get_faction_chip_efficiency(str(upg.get("faction", "cyber")))
		if eff_scale <= 0.0:
			continue
		var w: float = float(cnt) * eff_scale
		var eff: Dictionary = upg.get("effect", {})
		if eff.has("fire_rate_mult"): fire_rate_delta += float(eff["fire_rate_mult"]) * w
		if eff.has("damage_mult"): damage_delta += float(eff["damage_mult"]) * w
		if eff.has("proj_speed_mult"): proj_speed_delta += float(eff["proj_speed_mult"]) * w
		if eff.has("move_speed_mult"): move_speed_delta += float(eff["move_speed_mult"]) * w
		if eff.has("dash_cd_mult"): dash_cd_delta += float(eff["dash_cd_mult"]) * w
		if eff.has("magnet_add"): magnet_delta += float(eff["magnet_add"]) * w
		if eff.has("crit_chance"): crit_chance_delta += float(eff["crit_chance"]) * w
		if eff.has("crit_mult"): crit_mult_delta += float(eff["crit_mult"]) * w
		if eff.has("lifesteal_chance"): lifesteal_delta += float(eff["lifesteal_chance"]) * w
		if eff.has("madness_power"): madness_power_delta += float(eff["madness_power"]) * w
		if eff.has("invuln_add"): invuln_delta += float(eff["invuln_add"]) * w
		if eff.has("parry_window_add"): parry_window_delta += float(eff["parry_window_add"]) * w
		if eff.has("parry_slowmo_add"): parry_slowmo_delta += float(eff["parry_slowmo_add"]) * w
		if eff.has("sidearm_dmg_mult"): sidearm_dmg_delta += float(eff["sidearm_dmg_mult"]) * w
		if eff.has("quickdraw_crit"): quickdraw_crit_delta += float(eff["quickdraw_crit"]) * w
		if eff.has("quickdraw_crit_mult"): quickdraw_crit_mult_delta += float(eff["quickdraw_crit_mult"]) * w
		if eff.has("iai_speed_mult"): iai_speed_delta += float(eff["iai_speed_mult"]) * w
		if eff.has("finisher_dmg_mult"): finisher_dmg_delta += float(eff["finisher_dmg_mult"]) * w
		if eff.has("stagger_mult"): stagger_delta += float(eff["stagger_mult"]) * w
		if eff.has("ammo_cost_reduction"):
			ammo_cost_factor *= pow(maxf(0.1, 1.0 - float(eff["ammo_cost_reduction"])), w)
		if eff.has("melee_ammo_bonus"): melee_ammo_delta += float(eff["melee_ammo_bonus"]) * w
		if eff.has("staggered_dmg_mult"): staggered_dmg_delta += float(eff["staggered_dmg_mult"]) * w
		if eff.has("exec_heal_add"): exec_heal_delta += float(eff["exec_heal_add"]) * w
		if eff.has("exec_heal_cd_sub"): exec_heal_cd_delta += float(eff["exec_heal_cd_sub"]) * w
		if eff.has("frenzy_lifesteal_cd_sub"): frenzy_ls_cd_delta += float(eff["frenzy_lifesteal_cd_sub"]) * w
		if eff.has("overdrive_gain_mult"): overdrive_gain_delta += float(eff["overdrive_gain_mult"]) * w
		if eff.has("overdrive_ext_add"): overdrive_ext_delta += float(eff["overdrive_ext_add"]) * w
		if eff.has("dash_haste_bonus"): dash_haste_delta += float(eff["dash_haste_bonus"]) * w
		if eff.has("frenzy_combo_dmg"): frenzy_combo_delta += float(eff["frenzy_combo_dmg"]) * w
		if eff.has("max_ammo_add"): max_ammo_delta += float(eff["max_ammo_add"]) * w
		if eff.has("max_guard_add"): max_guard_delta += float(eff["max_guard_add"]) * w
		if eff.has("dmg_taken_add"): dmg_taken_delta += float(eff["dmg_taken_add"]) * w

		if eff.has("pulse_extra_proj"): new_pulse_extra += _scale_int_upgrade(int(eff["pulse_extra_proj"]) * cnt, eff_scale)
		if eff.has("pulse_pierce"): new_pulse_pierce += _scale_int_upgrade(int(eff["pulse_pierce"]) * cnt, eff_scale)
		if eff.has("dash_nova"): new_dash_nova += _scale_int_upgrade(int(eff["dash_nova"]) * cnt, eff_scale)
		if eff.has("parry_lightning"): new_parry_lightning += _scale_int_upgrade(int(eff["parry_lightning"]) * cnt, eff_scale)
		if eff.has("parry_split"): new_parry_split += _scale_int_upgrade(int(eff["parry_split"]) * cnt, eff_scale)
		if eff.has("neural_mark_cap_add"): new_neural_mark_cap += _scale_int_upgrade(int(eff["neural_mark_cap_add"]) * cnt, eff_scale)
		if eff.has("parry_mark_bonus"): new_parry_mark_bonus += _scale_int_upgrade(int(eff["parry_mark_bonus"]) * cnt, eff_scale)
		if eff.has("iai_extra_waves"): new_iai_extra_waves += _scale_int_upgrade(int(eff["iai_extra_waves"]) * cnt, eff_scale)
		if eff.has("weapon_upgrade"):
			var wid: String = str(eff["weapon_upgrade"])
			new_weapon_levels[wid] = int(new_weapon_levels.get(wid, 0)) + cnt

	move_speed = maxf(180.0, 318.0 * maxf(0.65, 1.0 + move_speed_delta))
	dash_cooldown = clampf(0.95 * maxf(0.45, 1.0 + dash_cd_delta), 0.38, 1.50)
	fire_rate_mult = maxf(0.60, 1.0 + fire_rate_delta)
	damage_mult = maxf(0.50, 1.0 + damage_delta)
	proj_speed_mult = maxf(0.50, 1.0 + proj_speed_delta)
	magnet_radius = 152.0 + magnet_delta
	crit_chance = clampf(0.14 + crit_chance_delta, 0.0, 1.0)
	crit_mult = maxf(1.20, 1.70 + crit_mult_delta)
	lifesteal_chance = maxf(0.0, lifesteal_delta)
	madness_power = maxf(0.0, madness_power_delta)
	invuln_bonus = maxf(0.0, invuln_delta)
	parry_window_bonus = maxf(0.0, parry_window_delta)
	parry_slowmo_bonus = maxf(0.0, parry_slowmo_delta)
	sidearm_dmg_mult = maxf(0.50, 1.0 + sidearm_dmg_delta)
	quickdraw_crit_bonus = maxf(0.0, quickdraw_crit_delta)
	quickdraw_crit_mult_bonus = maxf(0.0, quickdraw_crit_mult_delta)
	iai_speed_mult = maxf(0.50, 1.0 + iai_speed_delta)
	finisher_dmg_bonus = maxf(0.0, finisher_dmg_delta)
	stagger_bonus_mult = maxf(0.50, 1.0 + stagger_delta)
	ammo_cost_mult = maxf(0.42, ammo_cost_factor)
	melee_ammo_bonus = maxf(0.0, melee_ammo_delta)
	staggered_dmg_bonus = maxf(0.0, staggered_dmg_delta)
	exec_heal_bonus = maxf(0.0, exec_heal_delta)
	exec_heal_cd_reduction = maxf(0.0, exec_heal_cd_delta)
	frenzy_lifesteal_cd_reduction = maxf(0.0, frenzy_ls_cd_delta)
	overdrive_gain_mult = maxf(0.50, 1.0 + overdrive_gain_delta)
	overdrive_ext_bonus = maxf(0.0, overdrive_ext_delta)
	dash_haste_bonus = maxf(0.0, dash_haste_delta)
	frenzy_combo_dmg_per_stack = maxf(0.0, frenzy_combo_delta)
	if frenzy_combo_dmg_per_stack <= 0.0:
		_frenzy_combo_stacks = 0
	chip_dmg_taken_add = maxf(0.0, dmg_taken_delta)

	pulse_extra_proj = new_pulse_extra
	pulse_pierce = new_pulse_pierce
	dash_nova_level = new_dash_nova
	parry_lightning_level = new_parry_lightning
	parry_split_count = new_parry_split
	neural_mark_max = new_neural_mark_cap
	neural_mark_charges = mini(neural_mark_charges, neural_mark_max)
	parry_mark_bonus = new_parry_mark_bonus
	iai_extra_waves = new_iai_extra_waves
	weapon_levels = new_weapon_levels

	max_sidearm_ammo = maxf(35.0, BASE_MAX_SIDEARM_AMMO + float(ammo_lv) * 15.0 + max_ammo_delta)
	sidearm_ammo = minf(sidearm_ammo, max_sidearm_ammo)
	max_guard_energy = maxf(45.0, 100.0 + float(guard_lv) * 15.0 + max_guard_delta)
	guard_energy = minf(guard_energy, max_guard_energy)

	_sync_drone_meshes()
	emit_all_hud_signals()


func apply_upgrade(upg: Dictionary) -> void:
	var id: String = str(upg["id"])
	if int(upgrade_stacks.get(id, 0)) >= int(upg.get("max_stacks", 1)):
		return
	upgrade_stacks[id] = int(upgrade_stacks.get(id, 0)) + 1
	var san_delta: float = float(upg.get("san_delta", 0.0))
	if san_delta != 0.0:
		modify_san(san_delta, true)
	var eff: Dictionary = upg.get("effect", {})
	if eff.has("max_hp"):
		max_hp += float(eff["max_hp"])
		hp_changed.emit(hp, max_hp)
	if eff.has("heal"):
		heal(float(eff["heal"]))
	_recompute_upgrade_stats()


func _sync_drone_meshes() -> void:
	var drone_lv: int = int(weapon_levels.get("arc_drone", 0))
	if drone_lv == _drone_synced_level:
		return
	_drone_synced_level = drone_lv
	for n in _drone_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_drone_nodes.clear()
	if drone_lv <= 0:
		return
	var drone_count: int = int(GameData.WEAPONS["arc_drone"]["base_count"]) + (drone_lv - 1)
	for i in range(drone_count):
		var model := AssetLibrary.model_or_null(DRONE_MODEL_PATH, DRONE_GLB_SCALE)
		if model != null:
			add_child(model)
			_drone_nodes.append(model)
			continue
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = DRONE_FALLBACK_RADIUS
		sp.height = DRONE_FALLBACK_HEIGHT
		mi.mesh = sp
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.15, 0.12, 0.22, 1.0)
		mat.emission_enabled = true
		mat.emission = GameData.COLOR_CYBER_MAGENTA
		mat.emission_energy_multiplier = 2.6
		mat.metallic = 0.7
		mat.roughness = 0.25
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		_drone_nodes.append(mi)


func queue_melee_attack() -> void:
	# One-slot request; holding the key never calls this again.
	_attack_buffer_timer = 0.18
	_is_guarding = false


func queue_action_press(action: String) -> void:
	if BUFFERED_PRESS_ACTIONS.has(action):
		_queued_presses[action] = true


func _consume_action_press(action: String) -> bool:
	if not _queued_presses.has(action):
		return false
	_queued_presses.erase(action)
	return true


func clear_queued_presses() -> void:
	_queued_presses.clear()
	_exec_press_timer = 0.0


func _spawn_footstep_fx(arena: Node, move_vec: Vector2) -> void:
	var vfx = arena.get("vfx")
	if vfx == null:
		return
	var norm_m: Vector2 = move_vec.normalized()
	vfx.spawn_footprint(pos2d, norm_m, _footprint_right)
	if is_cyber_sync():
		vfx.spawn_directional_sparks(pos2d, -norm_m, GameData.COLOR_CYBER_CYAN, 2, 0.35, 30.0, 75.0)
	elif is_abyss_frenzy():
		vfx.spawn_directional_sparks(pos2d, -norm_m, GameData.COLOR_ABYSS_CRIMSON if is_abyss_overdrive() else GameData.COLOR_ABYSS_PURPLE, 3, 0.48, 45.0, 125.0)
	var stage_ref = arena.get("stage")
	if stage_ref != null and bool(stage_ref.call("is_raining")):
		vfx.spawn_water_splash(pos2d, 0.7)


func step_player(delta: float, arena: Node) -> void:
	_time += delta
	_drone_orbit_angle += delta * 2.8

	if _is_dead:
		_riposte_ring.visible = false
		_step_animation(delta)
		if weapon_mount != null:
			weapon_mount.step_mount(delta, aim_dir, false, false, false, false, true, _time, Vector3.ZERO, 0.0, false, false)
		if _guard_shield_root != null:
			_guard_shield_root.visible = false
		if _overdrive_ring != null:
			_overdrive_ring.visible = false
		_death_timer -= delta
		if _death_timer <= 0.0 and not _death_signal_sent:
			_death_signal_sent = true
			died.emit()
		return

	_second_dash_window = maxf(0.0, _second_dash_window - delta)
	_dash_followup_timer = maxf(0.0, _dash_followup_timer - delta)
	_pursuit_remaining = maxf(0.0, _pursuit_remaining - delta)
	_quick_reload_timer = maxf(0.0, _quick_reload_timer - delta)
	# Tick timers & lean passive regen
	if invuln_timer > 0.0: invuln_timer -= delta
	_step_chip_efficiency(delta)
	if _hit_flash > 0.0: _hit_flash -= delta
	if _hit_anim_timer > 0.0: _hit_anim_timer -= delta
	if _brace_timer > 0.0: _brace_timer -= delta
	if _slash_anim_timer > 0.0: _slash_anim_timer -= delta
	if _dash_cd_timer > 0.0: _dash_cd_timer -= delta
	if _attack_buffer_timer > 0.0: _attack_buffer_timer -= delta
	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_step = 0
	_parry_success_flash = maxf(0.0, _parry_success_flash - delta)
	if weapon_mount != null:
		weapon_mount.step_pending_melee(delta)
	if _parry_cooldown_timer > 0.0: _parry_cooldown_timer -= delta
	if _parry_whiff_stun_timer > 0.0: _parry_whiff_stun_timer -= delta
	if _parry_spam_decay_timer > 0.0:
		_parry_spam_decay_timer -= delta
		if _parry_spam_decay_timer <= 0.0:
			_parry_spam_count = 0
	if _parry_window_timer > 0.0:
		_parry_window_timer -= delta
		if _parry_window_timer <= 0.0:
			_parry_window_timer = 0.0
			if not _parry_succeeded_this_window:
				# Whiffed Parry Punishment: 0.95s parry CD + 0.12s brief recovery (dash-cancellable!) + anti-spam decay
				_parry_cooldown_timer = 0.95
				_parry_whiff_stun_timer = PARRY_WHIFF_STUN_DUR
				_parry_spam_count = mini(2, _parry_spam_count + 1)
				_parry_spam_decay_timer = 1.40
	if _guard_break_timer > 0.0: _guard_break_timer -= delta
	if _exec_anim_timer > 0.0: _exec_anim_timer -= delta
	if _exec_cd_timer > 0.0: _exec_cd_timer -= delta
	if _quickdraw_timer > 0.0: _quickdraw_timer -= delta
	if _exec_heal_cd_timer > 0.0: _exec_heal_cd_timer -= delta
	if _frenzy_lifesteal_cd > 0.0: _frenzy_lifesteal_cd -= delta
	if _cyber_firewall_cd > 0.0: _cyber_firewall_cd = maxf(0.0, _cyber_firewall_cd - delta)
	if _dash_haste_timer > 0.0: _dash_haste_timer = maxf(0.0, _dash_haste_timer - delta)
	if _frenzy_combo_timer > 0.0:
		_frenzy_combo_timer -= delta
		if _frenzy_combo_timer <= 0.0:
			_frenzy_combo_stacks = 0
	if _chain_exec_timer > 0.0:
		_chain_exec_timer -= delta
		if _chain_exec_timer <= 0.0:
			_exec_chain_count = 0

	if overdrive_timer > 0.0:
		overdrive_timer = maxf(0.0, overdrive_timer - delta)
		var max_od_t: float = 5.5 if overdrive_mode == OverdriveMode.HYPERCLOCK else 6.8
		overdrive_meter = clampf((overdrive_timer / max_od_t) * 100.0, 0.0, 100.0)
		if overdrive_timer <= 0.0:
			overdrive_mode = OverdriveMode.NONE
			san_changed.emit(san, max_san, get_san_state_label())

	var guard_regen_mult: float = CYBER_GUARD_REGEN_MULT if is_cyber_sync() else (ABYSS_GUARD_REGEN_MULT if is_abyss_frenzy() else 1.0)
	_guard_freeze_timer = maxf(0.0, _guard_freeze_timer - delta)
	if not _is_guarding and _parry_window_timer <= 0.0 and _guard_freeze_timer <= 0.0:
		add_guard_energy(delta * (16.0 if _guard_break_timer <= 0.0 else 12.0) * guard_regen_mult * guard_chassis_regen)
	elif _is_guarding:
		guard_energy = maxf(0.0, guard_energy - delta * 8.0)

	# 1. Pure-Keyboard WASD Movement Input
	var move_vec := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	)
	var has_move_input: bool = move_vec.length_squared() > 0.01
	if has_move_input:
		move_vec = move_vec.normalized()
		_last_move_vec = move_vec
		_move_facing = move_vec
	move_intent = move_vec if has_move_input else Vector2.ZERO

	# 2. Pure-Keyboard Directional Smart Soft-Lock
	var soft_target: Node3D = null
	if arena.has_method("find_soft_lock_target"):
		soft_target = arena.call("find_soft_lock_target", pos2d, _move_facing, 640.0, soft_lock_mode)
	if soft_target != null and is_instance_valid(soft_target):
		var t_pos: Vector2 = soft_target.get("pos2d")
		var to_t: Vector2 = t_pos - pos2d
		if to_t.length_squared() > 4.0:
			aim_dir = to_t.normalized()
	elif has_move_input:
		aim_dir = _move_facing
	facing_angle = aim_dir.angle()

	# 3. [O] DUAL-MODE OVERDRIVE ACTIVATION (Route or build preference: HYPERCLOCK 5.5s vs ABYSS 6.8s!)
	if (Input.is_action_just_pressed("overdrive") or _consume_action_press(PRESS_OVERDRIVE)) and not is_overdrive() and overdrive_meter >= 100.0:
		var use_hyperclock: bool = get_preferred_overdrive_is_hyperclock()
		if use_hyperclock:
			overdrive_mode = OverdriveMode.HYPERCLOCK
			overdrive_timer = 5.5
			overdrive_meter = 100.0
			if get_san_route() == SanRoute.CYBER_SYNC or get_faction_bias() > 0:
				modify_combat_san(8.0)
			add_sidearm_ammo(30.0)
			add_guard_energy(55.0)
			add_neural_mark(1)
			invuln_timer = maxf(invuln_timer, 0.40)
			if arena.has_method("on_player_overdrive_start"):
				arena.call("on_player_overdrive_start", pos2d, true)
		else:
			overdrive_mode = OverdriveMode.ABYSS
			overdrive_timer = 6.8
			overdrive_meter = 100.0
			if get_san_route() == SanRoute.ABYSS_FRENZY:
				modify_combat_san(-12.0, true)
			add_sidearm_ammo(20.0)
			add_guard_energy(45.0)
			invuln_timer = maxf(invuln_timer, 0.40)
			if arena.has_method("on_player_overdrive_start"):
				arena.call("on_player_overdrive_start", pos2d, false)
		san_changed.emit(san, max_san, get_san_state_label())

	_step_execution(delta, arena)

	# 5. [K / Space] PHASE DASH + invulnerability (blocked during parry whiff recovery!)
	if Input.is_action_just_pressed("dash") or _consume_action_press(PRESS_DASH):
		try_phase_dash(move_vec if has_move_input else aim_dir, arena)

	# 6. [L] DIRECTIONAL NEURAL GUARD & SEKIIRO-STYLE ANTI-SPAM PARRY (145 deg front arc + whiff stun!)
	var guard_held: bool = Input.is_action_pressed("guard")
	if (Input.is_action_just_pressed("guard") or _consume_action_press(PRESS_GUARD)) and _dash_timer <= 0.0 and _exec_anim_timer <= 0.0 and _parry_whiff_stun_timer <= 0.0:
		if _parry_cooldown_timer <= 0.0 and _guard_break_timer <= 0.0 and guard_energy >= 18.0:
			guard_energy = maxf(0.0, guard_energy - 18.0)
			var route_parry_bonus: float = 0.045 if is_cyber_sync() else 0.0
			var spam_mult: float = 1.0 if _parry_spam_count == 0 else (0.62 if _parry_spam_count == 1 else 0.38)
			_parry_succeeded_this_window = false
			_parry_window_timer = (get_parry_window() + route_parry_bonus) * spam_mult
			_parry_cooldown_timer = 0.95 # Shortens to 0.28s ONLY if you cleanly parry an attack!
			_iai_charging = false
			_j_hold_time = 0.0
			if weapon_mount != null:
				weapon_mount.cancel_charge()
			_brace_timer = maxf(_brace_timer, 0.22)
			_attack_buffer_timer = 0.0
			_slash_anim_timer = 0.0
			_slash_lunge_vel = Vector2.ZERO
			_guard_deploy_t = 1.0
			_guard_facing_ang = facing_angle
			weapon_mount.cancel_pending_melee()
			AudioSfx.play("guard_block", 0.04, 0.5)
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_ring(pos2d, 10.0, 48.0, GameData.COLOR_GOLD, 0.14, 2.4)

	if _parry_window_timer > 0.0 and arena.has_method("sweep_active_parry"):
		var parried_cnt: int = int(arena.call("sweep_active_parry", pos2d, 46.0))
		if parried_cnt > 0:
			on_parry_success(arena)

	_is_guarding = guard_held and _parry_window_timer <= 0.0 and _parry_whiff_stun_timer <= 0.0 and _guard_break_timer <= 0.0 and guard_energy > 0.0 and _dash_timer <= 0.0 and _exec_anim_timer <= 0.0

	# 7. [J] KATANA 3-HIT COMBO (one press = one swing, one-slot 0.18s buffer, no hold repeat!)
	var j_just_pressed: bool = Input.is_action_just_pressed("attack")

	if j_just_pressed:
		queue_melee_attack()

	if _dash_timer <= 0.0 and _exec_anim_timer <= 0.0 and _parry_whiff_stun_timer <= 0.0 and not _is_guarding:
		if _attack_buffer_timer > 0.0 and weapon_mount != null and weapon_mount.melee_cooldown <= 0.0:
			_attack_buffer_timer = 0.0
			_combo_step = (_combo_step % get_melee_combo_max()) + 1
			_combo_reset_timer = 0.62
			if has_run_action("act_dash_thrust") and _dash_followup_timer > 0.0:
				# 突刺同步结算命中，先让深渊突进判定，再关闭窗口（含落空）。
				weapon_mount.trigger_dash_thrust(aim_dir, self, arena)
				_dash_followup_timer = 0.0
			else:
				weapon_mount.trigger_katana_combo(_combo_step, false, is_overdrive(), aim_dir, self, arena)

	# 8. [I] SIDEARM QUICK-FIRE
	var sidearm_intent: bool = Input.is_action_pressed("sidearm")
	if sidearm_intent and _dash_timer <= 0.0 and _exec_anim_timer <= 0.0 and not _is_guarding:
		if weapon_mount != null:
			var fired: bool = weapon_mount.trigger_sidearm_fire(aim_dir, self, arena)
			if not fired and Input.is_action_just_pressed("sidearm") and weapon_mount.sidearm_cooldown <= 0.0:
				if arena.get("vfx") != null:
					arena.get("vfx").spawn_text(pos2d + Vector2(0, -28), "砍怪充能!", Color(1.0, 0.48, 0.25, 1.0), false)

	if Input.is_action_just_pressed("toggle_aim_mode"):
		toggle_aim_mode()

	# 9. Apply Movement & Lunge Velocity
	var is_dashing_now: bool = _dash_timer > 0.0
	var slash_active: bool = _slash_anim_timer > 0.0

	if is_dashing_now:
		_dash_timer -= delta
		if _dash_timer <= 0.0 and (has_run_action("act_dash_thrust") or get_san_route() == SanRoute.ABYSS_FRENZY):
			_dash_followup_timer = DASH_FOLLOWUP_WINDOW
		pos2d += _dash_dir * (get_effective_speed() * 3.10) * delta
		_afterimage_timer -= delta
		if _afterimage_timer <= 0.0:
			_afterimage_timer = 0.028
			_emit_afterimage(arena)
	elif slash_active:
		pos2d += (_slash_lunge_vel + move_vec * get_effective_speed() * 0.48) * delta
	else:
		pos2d += move_vec * get_effective_speed() * delta
		pos2d += _slash_lunge_vel * delta
	_slash_lunge_vel = _slash_lunge_vel.lerp(Vector2.ZERO, minf(delta * 16.0, 1.0))

	var room_half: Vector2 = arena.get("stage").current_half_size if arena.get("stage") != null else GameData.ARENA_HALF_SIZE
	var bound: Vector2 = room_half - Vector2(36.0, 36.0)
	pos2d.x = clampf(pos2d.x, -bound.x, bound.x)
	pos2d.y = clampf(pos2d.y, -bound.y, bound.y)
	if arena.get("stage") != null:
		pos2d = arena.get("stage").resolve_obstacle_push(pos2d, radius)

	_is_moving = has_move_input and not is_dashing_now and not slash_active
	if _is_moving:
		_footprint_timer -= delta
		if _footprint_timer <= 0.0:
			_footprint_timer = 0.19
			_footprint_right = not _footprint_right
			AudioSfx.play("footstep", 0.16, 0.0)
			_spawn_footstep_fx(arena, move_vec)

	_recoil_offset = _recoil_offset.lerp(Vector2.ZERO, minf(delta * 18.0, 1.0))
	_body_tilt_z = lerpf(_body_tilt_z, 0.0, minf(delta * 15.0, 1.0))
	_hero_light_boost = lerpf(_hero_light_boost, 0.0, minf(delta * 11.0, 1.0))
	position = Arena3DStage.to_world(pos2d, 0.0)

	# 10. Resolve 7-state Body Animation Machine
	var is_sprinting_vis: bool = has_move_input and (not slash_active) and (_brace_timer <= 0.0) and (not _is_guarding) and (_parry_window_timer <= 0.0) and (not _iai_charging) and (not is_dashing_now)
	if is_dashing_now or _exec_anim_timer > 0.0:
		_apply_anim_state(AnimState.DASH)
	elif _hit_anim_timer > 0.0:
		_apply_anim_state(AnimState.HIT)
	elif slash_active:
		_apply_anim_state(AnimState.SLASH)
	elif _is_guarding or _parry_window_timer > 0.0 or _brace_timer > 0.0 or _iai_charging:
		_apply_anim_state(AnimState.BRACE)
	elif is_sprinting_vis:
		_apply_anim_state(AnimState.RUN)
	else:
		_apply_anim_state(AnimState.IDLE)

	_step_animation(delta)

	# 11. Step Coupled 3D Weapon Rig
	var body_recoil_3d := Vector3(_recoil_offset.x * S, 0.0, _recoil_offset.y * S)
	if weapon_mount != null:
		weapon_mount.step_mount(
			delta,
			aim_dir,
			is_sprinting_vis,
			is_sprinting_vis,
			is_dashing_now,
			_hit_anim_timer > 0.0,
			false,
			_time,
			body_recoil_3d,
			_body_tilt_z,
			_anim_state == AnimState.SLASH,
			_is_guarding or _parry_window_timer > 0.0
		)

	# 12. Visual Overlays: Directional Holographic Curved Aegis Shield & Overdrive Aura
	var guard_active: bool = _parry_window_timer > 0.0 or _is_guarding or _parry_success_flash > 0.0
	_guard_hit_ripple = maxf(0.0, _guard_hit_ripple - delta * 3.8)
	if guard_active:
		_guard_deploy_t = minf(1.0, _guard_deploy_t + delta * 35.0)
		_guard_facing_ang = lerp_angle(_guard_facing_ang, facing_angle, minf(delta * 20.0, 1.0))
	else:
		_guard_deploy_t = maxf(0.0, _guard_deploy_t - delta * 10.0)

	if _guard_shield_root != null:
		var show_sh: bool = _guard_deploy_t > 0.03
		_guard_shield_root.visible = show_sh
		if show_sh:
			var is_p: bool = _parry_window_timer > 0.0
			var parry_f: float = clampf(_parry_window_timer / maxf(get_parry_window(), 0.05), 0.0, 1.0) if is_p else 0.0
			parry_f = maxf(parry_f, _parry_success_flash / 0.18)
			_guard_shield_root.rotation.y = -_guard_facing_ang
			var sc_pop: float = 1.0 + parry_f * 0.14 + _guard_hit_ripple * 0.10
			_guard_shield_root.scale = Vector3(sc_pop, sc_pop, sc_pop)
			if _guard_shield_mat != null:
				_guard_shield_mat.set_shader_parameter("parry_flash", parry_f)
				_guard_shield_mat.set_shader_parameter("hit_ripple", _guard_hit_ripple)
				_guard_shield_mat.set_shader_parameter("deploy_t", _guard_deploy_t)
				_guard_shield_mat.set_shader_parameter("time_sec", _time)
			if _guard_arc_mat != null:
				var arc_col: Color = GameData.COLOR_GOLD if is_p else GameData.COLOR_CYBER_CYAN
				_guard_arc_mat.albedo_color = Color(arc_col.r * (3.2 if is_p else 2.0), arc_col.g * (3.2 if is_p else 2.0), arc_col.b * (3.2 if is_p else 2.0), _guard_deploy_t * 0.85)

	if _overdrive_ring != null:
		_overdrive_ring.visible = is_overdrive() or wave_charges >= 3 or neural_mark_charges > 0
		if _overdrive_ring.visible:
			var c_od: Color = GameData.COLOR_CYBER_CYAN if is_hyperclock() else (GameData.COLOR_ABYSS_PURPLE if is_abyss_overdrive() else GameData.COLOR_CYBER_CYAN)
			_overdrive_ring_mat.albedo_color = c_od * 2.8
			_overdrive_ring.rotation.y = -_time * (6.2 if is_overdrive() else 4.5)
			var s_od: float = 1.05 + 0.10 * sin(_time * 14.0)
			_overdrive_ring.scale = Vector3(s_od, 0.14, s_od)

	_update_riposte_visuals(delta, arena)
	_sync_visual_form(true)
	if _hero_light != null:
		var base_col: Color = GameData.COLOR_CYBER_CYAN if is_cyber_sync() else (GameData.COLOR_ABYSS_PURPLE if is_abyss_frenzy() else Color(0.28, 0.88, 1.0))
		_hero_light.light_color = GameData.COLOR_GOLD if parry_counter_timer > 0.0 else _hero_light_color.lerp(base_col, 0.35)
		_hero_light.light_energy = (1.15 if is_overdrive() else 0.48) + _hero_light_boost * 0.48 + (1.4 if parry_counter_timer > 0.0 else 0.0)

	# On-character one-shot pop alert when Overdrive hits 100% (announces route-specific Ultimate!)
	if overdrive_meter >= 100.0 and not is_overdrive() and not _overdrive_ready_announced:
		_overdrive_ready_announced = true
		if arena.get("vfx") != null:
			var pref_hc: bool = get_preferred_overdrive_is_hyperclock()
			var ult_col: Color = GameData.COLOR_CYBER_CYAN if pref_hc else GameData.COLOR_ABYSS_PURPLE
			var ult_txt: String = "◆ 战术超频就绪 [O]!" if pref_hc else "◆ 深渊降临就绪 [O]!"
			arena.get("vfx").spawn_ring(pos2d, 10.0, 96.0, ult_col, 0.30, 3.8)
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -44), ult_txt, ult_col, true)
	elif overdrive_meter < 95.0:
		_overdrive_ready_announced = false

	# Autonomous orbiting support weapons
	for i in range(_drone_nodes.size()):
		var dn := _drone_nodes[i]
		var ang: float = _drone_orbit_angle + float(i) * (TAU / float(maxi(_drone_nodes.size(), 1)))
		dn.position = Vector3(cos(ang) * 0.56, 0.82 + sin(_time * 5.0 + float(i)) * 0.08, sin(ang) * 0.56)
	_step_support_weapons(delta, arena, soft_target)

	_meter_emit_timer -= delta
	if _meter_emit_timer <= 0.0:
		_meter_emit_timer = 0.05
		_emit_combat_meters()


func _update_riposte_visuals(delta: float, arena: Node) -> void:
	var ready: bool = parry_counter_timer > 0.0 and not _is_dead
	_riposte_ring.visible = ready
	weapon_mount.riposte_ratio = parry_counter_timer / RIPOSTE_DURATION if ready else 0.0
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("telegraph_color", GameData.COLOR_GOLD)
		_sprite_mat.set_shader_parameter("telegraph_amount", 0.85 if ready else 0.0)
	if ready:
		_riposte_mat.set_shader_parameter("remaining", parry_counter_timer / RIPOSTE_DURATION)
		_riposte_spark_timer -= delta
		if _riposte_spark_timer <= 0.0:
			_riposte_spark_timer = 0.10
			arena.get("vfx").spawn_directional_sparks(pos2d + aim_dir * 22.0, aim_dir, GameData.COLOR_GOLD, 3, 0.5, 45.0, 100.0)


func get_execution_range() -> float:
	if _chain_exec_timer <= 0.0:
		return EXEC_RANGE_BASE if _exec_cd_timer <= 0.0 else 0.0
	elif _exec_chain_count >= EXEC_CHAIN_LIMIT:
		return 0.0
	return EXEC_CHAIN_MOD_RANGE if has_run_action(EXEC_CHAIN_MOD) else EXEC_CHAIN_RANGE


func _step_execution(delta: float, arena: Node) -> void:
	# 同一次按键可能同时被输入队列和帧采样捕获，必须先消费队列。
	var has_press := _consume_action_press(PRESS_EXECUTE) or Input.is_action_just_pressed(PRESS_EXECUTE)
	_exec_press_timer = EXEC_PRESS_BUFFER if has_press else maxf(0.0, _exec_press_timer - delta)
	var reach := get_execution_range()
	_exec_available_now = false
	if reach <= 0.0 or not arena.has_method("find_executable_target"):
		return
	var target: Node3D = arena.call("find_executable_target", pos2d, _move_facing, reach)
	var has_target := is_instance_valid(target)
	# 首领核心破裂已有专属横幅，不再提示普通三连。
	_exec_available_now = has_target and not (target is CthulhuBoss and target.can_lethal_execute())
	if has_target and _exec_press_timer > 0.0 and _exec_anim_timer <= 0.0:
		_exec_press_timer = 0.0
		_perform_flash_execute(target, arena)


func _perform_flash_execute(target: Node3D, arena: Node) -> void:
	if get_execution_range() <= 0.0:
		return
	_exec_available_now = false
	_attack_buffer_timer = 0.0
	weapon_mount.cancel_pending_melee()
	var start_pos: Vector2 = pos2d
	var t_pos: Vector2 = target.get("pos2d")
	var dir: Vector2 = (t_pos - start_pos).normalized() if start_pos.distance_squared_to(t_pos) > 4.0 else aim_dir
	aim_dir = dir
	facing_angle = dir.angle()

	var exec_after_col := get_trail_color()
	const AFTERIMAGES_BY_CHAIN := [3, 5, 7]
	var trail_count: int = AFTERIMAGES_BY_CHAIN[_exec_chain_count]
	for step_i in range(trail_count):
		var interp: Vector2 = start_pos.lerp(t_pos, float(step_i) / float(trail_count))
		if arena.has_method("spawn_player_afterimage_3d"):
			arena.call(
				"spawn_player_afterimage_3d",
				interp,
				_current_tex,
				dir.x < 0.0,
				_sprite.frame if _sprite != null else 0,
				_current_hframes,
				_current_vframes,
				_sprite_pixel_size,
				exec_after_col
			)

	var raw_dest: Vector2 = t_pos + dir * 48.0
	var dest: Vector2 = raw_dest
	if arena.get("stage") != null:
		dest = arena.get("stage").get_safe_landing_pos(start_pos, raw_dest, radius)
	else:
		var bound: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(40.0, 40.0)
		dest.x = clampf(dest.x, -bound.x, bound.x)
		dest.y = clampf(dest.y, -bound.y, bound.y)
	pos2d = dest
	position = Arena3DStage.to_world(pos2d, 0.0)

	invuln_timer = maxf(invuln_timer, EXEC_INVULN_SEC)
	_exec_anim_timer = 0.14
	_exec_cd_timer = EXEC_BASE_COOLDOWN
	_slash_anim_timer = 0.24
	_iai_charging = false
	_j_hold_time = 0.0
	_is_guarding = false
	_exec_chain_count += 1
	_chain_exec_timer = EXEC_CHAIN_MOD_WINDOW if has_run_action(EXEC_CHAIN_MOD) else EXEC_CHAIN_WINDOW
	_apply_anim_state(AnimState.SLASH, true)

	_grant_execution_rewards(target, arena)
	if arena.has_method("resolve_flash_execution"):
		arena.call("resolve_flash_execution", start_pos, t_pos, dest, target, _exec_chain_count)


func _grant_execution_rewards(target: Node3D, arena: Node) -> void:
	var is_boss_target: bool = bool(target.get("is_boss"))
	if is_boss_target:
		var boss_heal: float = 10.0 + exec_heal_bonus
		if is_abyss_frenzy():
			boss_heal += ABYSS_BOSS_EXEC_HEAL_BONUS
		heal(boss_heal)
	elif _exec_heal_cd_timer <= 0.0:
		var heal_amt: float = 5.0 + exec_heal_bonus
		heal(heal_amt)
		_exec_heal_cd_timer = maxf(1.2, 6.5 - exec_heal_cd_reduction)
		if arena.get("vfx") != null:
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -18), "+%d 生命" % int(round(heal_amt)), Color(0.28, 1.0, 0.56, 1.0), false)
	add_sidearm_ammo(12.0)
	add_guard_energy(34.0)
	add_overdrive(20.0)
	extend_overdrive(0.85)
	if is_cyber_route():
		modify_combat_san(EXEC_SAN_SHIFT)
	elif is_abyss_frenzy():
		# 深渊路线的处决侵蚀必须绕过超频/神经防火墙,否则超频会把低 SAN 锁在安全区。
		modify_combat_san(-EXEC_SAN_SHIFT, true)
	_dash_cd_timer = 0.0


func _emit_afterimage(arena: Node) -> void:
	if arena != null and arena.has_method("spawn_player_afterimage_3d"):
		var eff_col := GameData.COLOR_ABYSS_CRIMSON if is_abyss_overdrive() else get_trail_color()
		arena.call(
			"spawn_player_afterimage_3d",
			pos2d,
			_current_tex,
			_sprite.flip_h if _sprite != null else false,
			_sprite.frame if _sprite != null else 0,
			_current_hframes,
			_current_vframes,
			_sprite_pixel_size,
			eff_col
		)


func _step_animation(delta: float) -> void:
	if _sprite == null:
		return
	_sync_visual_form(true)
	var key: String = _state_to_key(_anim_state)
	var entry: Dictionary = _anim_bank.get(key, _anim_bank.get("run", {}))
	if not entry.is_empty():
		var frames: int = maxi(int(entry["frames"]), 1)
		var fps: float = float(entry["fps"])
		var loop_anim: bool = bool(entry["loop"])
		if _anim_state == AnimState.RUN:
			fps *= clampf(get_effective_speed() / 285.0, 0.85, 1.65)
		elif _anim_state == AnimState.SLASH:
			fps *= clampf(sqrt(get_effective_attack_speed()), 0.9, 1.8)
		_anim_frame_f += delta * fps
		if loop_anim:
			_anim_frame_f = fmod(_anim_frame_f, float(frames))
		else:
			_anim_frame_f = minf(_anim_frame_f, float(frames - 1))
		_sprite.frame = clampi(int(_anim_frame_f), 0, frames - 1)

	if _anim_state == AnimState.DASH:
		_sprite.flip_h = _dash_dir.x < 0.0
	elif _anim_state == AnimState.RUN:
		_sprite.flip_h = _last_move_vec.x < 0.0
	elif not _is_dead:
		_sprite.flip_h = aim_dir.x < 0.0
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("flip_x", 1.0 if _sprite.flip_h else 0.0)

	var bob_y: float = sin(_time * 13.0) * 0.022 if _anim_state == AnimState.RUN else sin(_time * 3.0) * 0.010
	var tilt_target: float = _body_tilt_z
	if _anim_state == AnimState.DASH:
		tilt_target = -0.22 if (_dash_dir.x >= 0.0) else 0.22
	elif _anim_state == AnimState.RUN:
		tilt_target = (-0.075 if (_last_move_vec.x >= 0.0) else 0.075)
	_sprite.rotation.z = lerpf(_sprite.rotation.z, tilt_target, minf(delta * 18.0, 1.0))
	_sprite.position = Vector3(_recoil_offset.x * S, _sprite_base_y + bob_y, _recoil_offset.y * S)

	if _is_dead:
		_sprite.modulate = Color(1.0, 0.55, 0.65, clampf(_death_timer / 0.88, 0.35, 1.0))
	elif _hit_flash > 0.0:
		_sprite.modulate = Color(3.6, 0.45, 0.65, 1.0)
	elif _parry_window_timer > 0.0:
		_sprite.modulate = Color(1.8, 1.55, 0.85, 1.0)
	elif parry_counter_timer > 0.0:
		_sprite.modulate = Color(2.2, 1.7, 0.55, 1.0)
	elif is_hyperclock():
		_sprite.modulate = Color(0.88, 1.38, 1.55, 1.0)
	elif is_abyss_overdrive():
		_sprite.modulate = Color(1.48, 0.68, 1.38, 1.0)
	elif invuln_timer > 0.0 and int(floor(_time * 24.0)) % 2 == 0:
		_sprite.modulate = Color(0.55, 1.45, 1.75, 0.72)
	else:
		_sprite.modulate = Color(1.05, 1.06, 1.10, 1.0)


func _step_support_weapons(delta: float, arena: Node, nearest: Node3D) -> void:
	var rate_scale: float = maxf(get_effective_attack_speed(), 0.35)

	var drone_lv: int = int(weapon_levels.get("arc_drone", 0))
	var cyber_eff: float = get_faction_chip_efficiency("cyber")
	if drone_lv > 0 and cyber_eff > 0.0:
		_drone_timer -= delta
		if _drone_timer <= 0.0 and nearest != null and is_instance_valid(nearest):
			var cfg_d: Dictionary = GameData.WEAPONS["arc_drone"]
			var eff_cd_mult: float = 1.0 if cyber_eff >= 0.99 else 1.25
			var eff_dmg_mult: float = 1.0 if cyber_eff >= 0.99 else 0.65
			_drone_timer = maxf(0.55, (float(cfg_d["base_cooldown"]) * eff_cd_mult / rate_scale) * pow(0.94, float(drone_lv - 1)))
			var drone_count: int = int(cfg_d["base_count"]) + (drone_lv - 1)
			var base_d_dmg: float = float(cfg_d["base_damage"]) * eff_dmg_mult * (1.0 + float(drone_lv - 1) * 0.15) * get_effective_damage_mult()
			var t_pos: Vector2 = nearest.get("pos2d")
			if pos2d.distance_to(t_pos) <= float(cfg_d["range"]):
				AudioSfx.play("drone_shot", 0.14, -4.0)
				for i in range(drone_count):
					var ang: float = _drone_orbit_angle + float(i) * (TAU / float(drone_count))
					var d_pos: Vector2 = pos2d + Vector2.from_angle(ang) * 38.0
					var dir: Vector2 = (t_pos - d_pos).normalized()
					# 无人机定位为低伤辅助控场/补削韧：不触发暴击，不喧宾夺主抢主武器输出。
					arena.call("spawn_projectile", d_pos, dir, float(cfg_d["base_speed"]), base_d_dmg, GameData.COLOR_CYBER_MAGENTA, true, 4.2, 0, 0.78, false, 0.0, 4.5 * eff_dmg_mult, false, "drone_slow", 0.0, CombatLedger.SOURCE_SUPPORT_DRONE)

	var laser_lv: int = int(weapon_levels.get("rail_laser", 0))
	if laser_lv > 0 and cyber_eff > 0.0:
		_laser_timer -= delta
		if _laser_timer <= 0.0 and nearest != null and is_instance_valid(nearest):
			var cfg_l: Dictionary = GameData.WEAPONS["rail_laser"]
			_laser_timer = maxf(0.85, (float(cfg_l["base_cooldown"]) / rate_scale) * pow(0.88, float(laser_lv - 1)))
			var t_pos: Vector2 = nearest.get("pos2d")
			var dir: Vector2 = (t_pos - pos2d).normalized()
			var l_dmg: float = float(cfg_l["base_damage"]) * (1.0 + float(laser_lv - 1) * 0.35) * get_effective_damage_mult()
			var roll: Dictionary = roll_damage(l_dmg)
			AudioSfx.play("laser", 0.06, -1.0)
			arena.call("fire_rail_laser", pos2d, dir, float(cfg_l["range"]), float(cfg_l["width"]) + float(laser_lv - 1) * 4.0, float(roll["damage"]), bool(roll["crit"]), 40.0, true, 1.25, 0.0, CombatLedger.SOURCE_SUPPORT_LASER)

	var tent_lv: int = int(weapon_levels.get("abyss_tentacle", 0))
	var eldritch_eff: float = get_faction_chip_efficiency("eldritch")
	if tent_lv > 0 and eldritch_eff > 0.0:
		_tentacle_timer -= delta
		if _tentacle_timer <= 0.0:
			var cfg_t: Dictionary = GameData.WEAPONS["abyss_tentacle"]
			var eff_cd_mult: float = 1.0 if eldritch_eff >= 0.99 else 1.25
			var eff_dmg_mult: float = 1.0 if eldritch_eff >= 0.99 else 0.65
			var strikes: int = int(cfg_t["base_strikes"]) + (tent_lv - 1)
			var mad_r: float = get_madness_ratio()
			var t_dmg: float = float(cfg_t["base_damage"]) * eff_dmg_mult * (1.0 + float(tent_lv - 1) * 0.30 + mad_r * 0.35) * get_effective_damage_mult()
			var hit_any: bool = bool(arena.call("fire_abyss_tentacles", pos2d, strikes, float(cfg_t["range"]) + float(tent_lv - 1) * 24.0, t_dmg, self))
			if hit_any:
				var mad_tempo: float = 1.0 + mad_r * 0.30
				_tentacle_timer = maxf(0.45, (float(cfg_t["base_cooldown"]) * eff_cd_mult / (rate_scale * mad_tempo)) * pow(0.88, float(tent_lv - 1)))
				AudioSfx.play("tentacle", 0.10, -2.0)
			else:
				_tentacle_timer = 0.25


func has_run_action(action_id: String) -> bool:
	return bool(unlocked_run_actions.get(action_id, false))

func has_relic(relic_id: String) -> bool:
	return active_relic_id == relic_id and relic_id != ""

func get_melee_combo_max() -> int:
	return 3

func get_chassis_level(chassis_id: String) -> int:
	return int(chassis_levels.get(chassis_id, 0))

func unlock_run_action(action_id: String) -> bool:
	if not GameData.ACTION_UNLOCKS.has(action_id) or has_run_action(action_id):
		return false
	unlocked_run_actions[action_id] = true
	return true

func apply_chassis_upgrade(chassis_id: String) -> bool:
	if not GameData.CHASSIS_UPGRADES.has(chassis_id):
		return false
	var max_lv: int = GameData.CHASSIS_UPGRADES[chassis_id]["prices"].size()
	var lv: int = get_chassis_level(chassis_id)
	if lv >= max_lv:
		return false
	lv += 1
	chassis_levels[chassis_id] = lv
	match chassis_id:
		"max_hp":
			max_hp += 12.0
			hp = minf(hp + 12.0, max_hp)
			hp_changed.emit(hp, max_hp)
		"max_guard":
			guard_chassis_regen = 1.0 + float(lv) * 0.08
			_recompute_upgrade_stats()
			guard_energy = minf(guard_energy + 15.0, max_guard_energy)
		"max_ammo":
			_recompute_upgrade_stats()
			sidearm_ammo = minf(sidearm_ammo + 15.0, max_sidearm_ammo)
		"revive_core":
			revive_available = true
	emit_all_hud_signals()
	return true
func restore_revive_state(available: bool, used: bool) -> void:
	revive_used = used
	revive_available = available and not used
	emit_all_hud_signals()


## 读档恢复：按快照里的路线重建滞回起点（旧档没存路线就按 SAN 推断），再对齐芯片。
## 少了这一步，从快照回到 SAN 40 会被当成「以 LIMINAL 为起点」重新判定，丢掉深渊路线的滞回。
func restore_san_state(value: float, route_hint: int = -1) -> void:
	san = clampf(value, 0.0, max_san)
	_san_route = route_hint if route_hint >= 0 else route_for_san(san)
	resonance_stacks = 0
	_exec_archetype_crit_ready = false
	resonance_changed.emit(0)
	_last_san_tier = get_san_route()
	_cyber_firewall_cd = 0.0
	snap_chip_efficiency_to_route()
	_sync_visual_form(true)
	san_changed.emit(san, max_san, get_san_state_label())


## 校准仪只在显式预设间跳：60 均衡 / 80 精密 / 25 狂化。
func apply_san_calibration(target_san: float) -> bool:
	if not has_run_action("act_san_preset") or target_san not in [60.0, 80.0, 25.0]:
		return false
	san = clampf(target_san, 0.0, max_san)
	_reset_resonance()
	_san_route = route_for_san(san)
	var new_route: int = get_san_route()
	_last_san_tier = new_route
	snap_chip_efficiency_to_route()
	_sync_visual_form(true)
	san_changed.emit(san, max_san, get_san_state_label())
	if new_route == SanRoute.CYBER_SYNC:
		san_route_changed.emit("◆ 精密义体协议校准 // 蓝芯片满效 · 紫芯片休眠", GameData.COLOR_CYBER_CYAN, true)
	elif new_route == SanRoute.ABYSS_FRENZY:
		san_route_changed.emit("◇ 深渊狂化校准 // 紫芯片满效 · 蓝芯片休眠", GameData.COLOR_ABYSS_PURPLE, false)
	return true



func on_sidearm_fired() -> void:
	_quick_reload_timer = 0.45

func on_melee_hit(arena: Node) -> void:
	if _dash_followup_timer > 0.0 and _dash_cd_timer > 0.0 and get_san_route() == SanRoute.ABYSS_FRENZY:
		_dash_followup_timer = 0.0
		_dash_cd_timer *= 0.5
		if arena.get("vfx") != null:
			arena.vfx.spawn_ring(pos2d, 54.0, 12.0, GameData.COLOR_ABYSS_PURPLE, 0.18, 2.4)
			arena.vfx.spawn_text(pos2d + Vector2.UP * 66.0, "突进命中 · 闪避冷却减半", GameData.COLOR_ABYSS_PURPLE, true)
	if has_run_action("act_quick_reload") and _quick_reload_timer > 0.0:
		_quick_reload_timer = 0.0
		add_sidearm_ammo(18.0)
		if weapon_mount != null:
			weapon_mount.sidearm_cooldown = 0.0
		if arena.get("vfx") != null:
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -40), "◆ 瞬切装填!", GameData.COLOR_GOLD, true)

func try_phase_dash(direction: Vector2, arena: Node) -> bool:
	var second_dash: bool = has_run_action("act_double_dash") and _second_dash_available and _second_dash_window > 0.0
	if _is_dead or _dash_timer > 0.0 or _exec_anim_timer > 0.0:
		return false
	if second_dash and guard_energy < 14.0:
		return false
	if not second_dash and _dash_cd_timer > 0.0:
		return false
	_parry_whiff_stun_timer = 0.0
	_dash_dir = direction.normalized()
	if _dash_dir.length() < 0.1:
		_dash_dir = Vector2.RIGHT
	if second_dash:
		guard_energy -= 14.0
		_second_dash_available = false
		_second_dash_window = 0.0
	else:
		_second_dash_available = has_run_action("act_double_dash")
		_second_dash_window = 0.63
	_attack_buffer_timer = 0.0
	weapon_mount.cancel_pending_melee()
	_dash_timer = PHASE_DASH_DURATION
	_has_dodged_hit = false
	_dash_cd_timer = get_effective_dash_cooldown()
	if dash_haste_bonus > 0.0:
		_dash_haste_timer = GameData.DASH_HASTE_WINDOW_SEC
	_hit_anim_timer = 0.0
	_slash_anim_timer = 0.0
	_brace_timer = 0.0
	_iai_charging = false
	_j_hold_time = 0.0
	_is_guarding = false
	_parry_window_timer = 0.0
	_slash_lunge_vel = Vector2.ZERO
	if weapon_mount != null:
		weapon_mount.cancel_charge()
	_afterimage_timer = 0.0
	_apply_anim_state(AnimState.DASH, true)
	AudioSfx.play("dash", 0.08)

	if arena.has_method("on_player_dash_start"):
		arena.call("on_player_dash_start", pos2d, _dash_dir)
	if dash_nova_level > 0 and arena.has_method("fire_dash_nova"):
		arena.call("fire_dash_nova", pos2d, dash_nova_level)

	return true
