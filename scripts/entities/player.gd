class_name PlayerActor
extends Node3D

## High-Octane Keyboard Action-Roguelite Protagonist (WASD + J/K/L/U/I/O):
## - WASD: 8-way high-speed movement + directional soft-lock targeting (zero mouse needed!)
## - J: 3-hit Cyber Katana Combo (tap) / Hold-J Iai Breaker Lunge-Slash / Bullet-Harvest Wave (at 3 sliced bullets)
## - K / Space: Phase Dash (cancels any recovery!) + Perfect Dodge triggers Bullet-Time & Dash-Counter!
## - L: Neural Guard & Sekiro-style Perfect Parry (0.22s window reflects bullets, staggers melee, launches bombers!)
## - U: Flash-Execute staggered/low-HP enemies (invuln blink, heals HP/Ammo/Guard/SAN, shockwave -> Chain Execute!)
## - I: Instant Sidearm Quick-Fire (Pulse Rifle / Neon Shotgun / Rail Cannon via Q/E or 1-3, powered by melee ammo!)
## - O: Abyss Overdrive (burn SAN at 100% meter for 8s hyper-frenzy; kills extend duration!)

signal hp_changed(hp: float, max_hp: float)
signal san_changed(san: float, max_san: float, state_name: String)
signal xp_changed(xp: int, xp_next: int, level: int)
signal level_up_requested(level: int)
signal aim_mode_changed(is_auto: bool)
signal primary_weapon_changed(weapon_id: String, weapon_order: Array[String])
signal combat_meters_changed(
	ammo: float, max_ammo: float,
	guard_e: float, max_guard: float,
	overdrive: float, overdrive_active: bool,
	wave_charges: int, exec_available: bool
)
signal died()

enum AnimState { IDLE, RUN, BRACE, SLASH, DASH, HIT, DEATH }

const S: float = Arena3DStage.WORLD_SCALE

var pos2d: Vector2 = Vector2.ZERO
var max_hp: float = 100.0
var hp: float = 100.0
var max_san: float = 100.0
var san: float = 100.0
var xp: int = 0
var xp_next: int = 75
var level: int = 1
var radius: float = 17.0
var graze_radius: float = 42.0

# Combat Action Meters (Fuel the relentless loop!)
var max_sidearm_ammo: float = 100.0
var sidearm_ammo: float = 100.0
var max_guard_energy: float = 100.0
var guard_energy: float = 100.0
var overdrive_meter: float = 0.0
var overdrive_timer: float = 0.0
var wave_charges: int = 0 # 0..3 from slicing enemy bullets -> next J fires Neon Slash Wave!
var _meter_emit_timer: float = 0.0

# Stats modified by upgrades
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
var graze_retaliate_level: int = 0
var invuln_bonus: float = 0.0

var pulse_extra_proj: int = 0
var pulse_pierce: int = 0

# Action Archetype Upgrade Stats (Parry / Iai / Gun-Blade / Dodge / Execution / Overdrive)
var parry_window_bonus: float = 0.0
var parry_lightning_level: int = 0
var parry_split_count: int = 0
var sidearm_dmg_mult: float = 1.0
var quickdraw_crit_bonus: float = 0.0
var _quickdraw_timer: float = 0.0
var iai_speed_mult: float = 1.0
var iai_extra_waves: int = 0
var stagger_bonus_mult: float = 1.0
var slowmo_bonus: float = 0.0
var ammo_cost_mult: float = 1.0
var melee_ammo_bonus: float = 0.0
var staggered_dmg_bonus: float = 0.0
var exec_heal_bonus: float = 0.0
var exec_heal_cd_reduction: float = 0.0
var _exec_heal_cd_timer: float = 0.0
var overdrive_gain_mult: float = 1.0
var overdrive_ext_bonus: float = 0.0

var weapon_levels: Dictionary = {
	"pulse_rifle": 1,
	"arc_drone": 0,
	"rail_laser": 0,
	"abyss_tentacle": 0,
}
var upgrade_stacks: Dictionary = {}

# Gun-Blade Rig: J = Katana, I = Sidearm (Q/E or 1-3 cycles sidearm)
var weapon_mount: WeaponMount3D = null
var active_primary_id: String = "pulse_rifle" # Currently equipped sidearm ID
var _primary_index: int = 0

var auto_aim: bool = true # Soft-lock pure keyboard mode always active
var aim_dir: Vector2 = Vector2.RIGHT
var facing_angle: float = 0.0
var _move_facing: Vector2 = Vector2.RIGHT

# Melee Combo, Hold-J Iai Charge & Dash-Counter
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _attack_buffer_timer: float = 0.0
var _j_hold_time: float = 0.0
var _iai_charging: bool = false
var _dash_counter_timer: float = 0.0

# Dash / Perfect Dodge
var dash_cooldown: float = 0.95
var _dash_cd_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _afterimage_timer: float = 0.0

# Guard & Sekiro-style Perfect Parry
var _parry_window_timer: float = 0.0
var _parry_cooldown_timer: float = 0.0
var _is_guarding: bool = false
var _guard_break_timer: float = 0.0

# Flash Execution & Chain Execution
var _exec_anim_timer: float = 0.0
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

# 3D Visuals (Body, Shadows, Directional Holographic Aegis Shield, Overdrive Aura)
var _sprite: Sprite3D = null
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
var _hero_light: OmniLight3D = null
var _hero_light_boost: float = 0.0
var _hero_light_color: Color = Color(0.28, 0.88, 1.0, 1.0)
var _drone_nodes: Array[MeshInstance3D] = []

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
	_apply_anim_state(AnimState.IDLE, true)


func _load_animation_bank() -> void:
	var target_h_m: float = 1.38
	for state_key in GameData.PLAYER_ANIM_SHEETS.keys():
		var cfg: Dictionary = GameData.PLAYER_ANIM_SHEETS[state_key]
		var path: String = str(cfg["path"])
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				var cols: int = int(cfg["cols"])
				var rows: int = int(cfg["rows"])
				var cell_h: float = float(tex.get_height()) / float(maxi(rows, 1))
				_anim_bank[state_key] = {
					"texture": tex,
					"cols": cols,
					"rows": rows,
					"frames": int(cfg["frames"]),
					"fps": float(cfg["fps"]),
					"loop": bool(cfg["loop"]),
					"pixel_size": target_h_m / maxf(cell_h, 1.0),
					"base_y": target_h_m * 0.43,
				}
	if _anim_bank.is_empty() and ResourceLoader.exists("res://assets/sprites/player_sheet.png"):
		var tex := load("res://assets/sprites/player_sheet.png") as Texture2D
		if tex != null:
			_anim_bank["run"] = {
				"texture": tex, "cols": 4, "rows": 3, "frames": 12,
				"fps": 18.0, "loop": true,
				"pixel_size": target_h_m / (float(tex.get_height()) / 3.0),
				"base_y": target_h_m * 0.43,
			}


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
	_sprite.alpha_scissor_threshold = 0.42
	_sprite.double_sided = true
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.rotation_degrees.x = -32.0
	_sprite.position = Vector3(0.0, _sprite_base_y, 0.0)
	add_child(_sprite)

	weapon_mount = WeaponMount3D.new()
	add_child(weapon_mount)

	# Directional Holographic Curved Cyber Aegis Shield (projects in front of facing direction, NEVER wraps body in a bubble!)
	_guard_shield_root = Node3D.new()
	_guard_shield_root.visible = false
	add_child(_guard_shield_root)

	_guard_shield = MeshInstance3D.new()
	_guard_shield.mesh = _build_curved_aegis_mesh(0.58, 1.08, deg_to_rad(118.0), 18)
	_guard_shield.position = Vector3(0.0, 0.70, 0.0)
	_guard_shield.rotation_degrees.z = -12.0 # Subtle tactical lean toward diorama camera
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

	# Sleek curved ground projector arc right beneath the holographic shield wall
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
		AnimState.BRACE: return "brace"
		AnimState.SLASH: return "slash"
		AnimState.DASH: return "dash"
		AnimState.HIT: return "hit"
		AnimState.DEATH: return "death"
	return "idle"


func _apply_anim_state(new_state: AnimState, force: bool = false) -> void:
	if _anim_state == new_state and not force:
		return
	_anim_state = new_state
	_anim_frame_f = 0.0
	if _sprite == null:
		return
	var key: String = _state_to_key(new_state)
	if not _anim_bank.has(key):
		key = "idle" if _anim_bank.has("idle") else ("run" if _anim_bank.has("run") else "")
	if key == "":
		return
	var data: Dictionary = _anim_bank[key]
	_current_tex = data["texture"]
	_current_hframes = int(data["cols"])
	_current_vframes = int(data["rows"])
	_sprite_pixel_size = float(data["pixel_size"])
	_sprite_base_y = float(data["base_y"])

	_sprite.texture = _current_tex
	_sprite.hframes = _current_hframes
	_sprite.vframes = _current_vframes
	_sprite.frame = 0
	_sprite.pixel_size = _sprite_pixel_size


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
			_slash_lunge_vel = dir.normalized() * 220.0
			_recoil_offset = dir * 7.5
			_body_tilt_z = -0.16 * flip_sign
			_hero_light_color = weapon_col
			_hero_light_boost = 1.8
		"melee_heavy":
			_slash_anim_timer = 0.26
			_apply_anim_state(AnimState.SLASH, true)
			_slash_lunge_vel = dir.normalized() * 310.0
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
	pos2d = Vector2.ZERO
	position = Vector3.ZERO
	max_hp = 100.0
	hp = 100.0
	max_san = 100.0
	san = 100.0
	xp = 0
	xp_next = 75
	level = 1
	max_sidearm_ammo = 100.0
	sidearm_ammo = 100.0
	max_guard_energy = 100.0
	guard_energy = 100.0
	overdrive_meter = 0.0
	overdrive_timer = 0.0
	wave_charges = 0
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
	graze_retaliate_level = 0
	invuln_bonus = 0.0
	pulse_extra_proj = 0
	pulse_pierce = 0
	parry_window_bonus = 0.0
	parry_lightning_level = 0
	parry_split_count = 0
	sidearm_dmg_mult = 1.0
	quickdraw_crit_bonus = 0.0
	_quickdraw_timer = 0.0
	iai_speed_mult = 1.0
	iai_extra_waves = 0
	stagger_bonus_mult = 1.0
	slowmo_bonus = 0.0
	ammo_cost_mult = 1.0
	melee_ammo_bonus = 0.0
	staggered_dmg_bonus = 0.0
	exec_heal_bonus = 0.0
	exec_heal_cd_reduction = 0.0
	_exec_heal_cd_timer = 0.0
	overdrive_gain_mult = 1.0
	overdrive_ext_bonus = 0.0
	dash_cooldown = 0.95
	_dash_cd_timer = 0.0
	_dash_timer = 0.0
	_combo_step = 0
	_combo_reset_timer = 0.0
	_attack_buffer_timer = 0.0
	_j_hold_time = 0.0
	_iai_charging = false
	_dash_counter_timer = 0.0
	_parry_window_timer = 0.0
	_parry_cooldown_timer = 0.0
	_is_guarding = false
	_guard_break_timer = 0.0
	_exec_anim_timer = 0.0
	_chain_exec_timer = 0.0
	_exec_chain_count = 0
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
	_last_san_tier = 0
	_guard_deploy_t = 0.0
	_guard_hit_ripple = 0.0
	_guard_facing_ang = 0.0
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
	auto_aim = true
	aim_dir = Vector2.RIGHT
	_move_facing = Vector2.RIGHT
	facing_angle = 0.0
	_primary_index = 0
	active_primary_id = GameData.SIDEARM_ORDER[0]
	if weapon_mount != null:
		weapon_mount.reset_weapon_state()
		weapon_mount.sidearm_id = active_primary_id
	_apply_anim_state(AnimState.IDLE, true)
	_sync_drone_meshes()
	emit_all_hud_signals()


func emit_all_hud_signals() -> void:
	hp_changed.emit(hp, max_hp)
	san_changed.emit(san, max_san, get_san_state_label())
	xp_changed.emit(xp, xp_next, level)
	aim_mode_changed.emit(auto_aim)
	primary_weapon_changed.emit(active_primary_id, GameData.SIDEARM_ORDER)
	combat_meters_changed.emit(
		sidearm_ammo, max_sidearm_ammo,
		guard_energy, max_guard_energy,
		overdrive_meter, is_overdrive(),
		wave_charges, _exec_available_now
	)


func equip_primary_by_index(idx: int, arena: Node = null) -> void:
	if _is_dead:
		return
	var order: Array[String] = GameData.SIDEARM_ORDER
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
	var n: int = GameData.SIDEARM_ORDER.size()
	if n <= 0:
		return
	equip_primary_by_index(posmod(_primary_index + delta_step, n), arena)


func toggle_aim_mode() -> void:
	# Pure keyboard soft-lock stays enabled; Tab toggles aggressive forward-cone vs nearest-360 bias
	auto_aim = not auto_aim
	AudioSfx.play("ui_click", 0.05)
	aim_mode_changed.emit(auto_aim)


func set_style_bonuses(rank_cfg: Dictionary) -> void:
	style_dmg_bonus = float(rank_cfg.get("dmg_bonus", 0.0))
	style_crit_bonus = float(rank_cfg.get("crit_bonus", 0.0))
	style_speed_bonus = float(rank_cfg.get("speed_bonus", 0.0))
	style_stagger_bonus = float(rank_cfg.get("stagger_bonus", 0.0))


func is_overdrive() -> bool:
	return overdrive_timer > 0.0


func is_parry_active() -> bool:
	return _parry_window_timer > 0.0


func is_guarding() -> bool:
	return _is_guarding or _parry_window_timer > 0.0


func is_dashing() -> bool:
	return _dash_timer > 0.0 or _exec_anim_timer > 0.0


func is_dead() -> bool:
	return _is_dead


func get_madness_ratio() -> float:
	var base_m: float = clampf((70.0 - san) / 70.0, 0.0, 1.0)
	return maxf(base_m, 0.82 if is_overdrive() else 0.0)


func get_san_state_label() -> String:
	if is_overdrive():
		return "深渊超载 OVERDRIVE (%.1fs)" % overdrive_timer
	if san >= 60.0:
		return "清醒 STABLE"
	elif san >= 30.0:
		return "异化 FRACTURED (+12%伤/暴)"
	else:
		return "狂暴 FRENZY (+28%伤/+22%暴)"


func get_effective_damage_mult() -> float:
	var bonus: float = style_dmg_bonus
	if san < 30.0:
		bonus += 0.28 + madness_power
	elif san < 60.0:
		bonus += 0.12 + madness_power * 0.45
	if is_overdrive():
		bonus += 0.28
	return damage_mult * (1.0 + bonus)


func get_effective_attack_speed() -> float:
	var m: float = fire_rate_mult * (1.0 + style_speed_bonus * 0.6)
	if is_overdrive():
		m *= 1.28
	return m


func get_effective_stagger_mult() -> float:
	var m: float = stagger_bonus_mult * (1.0 + style_stagger_bonus)
	if is_overdrive():
		m *= 1.28
	return m


func get_effective_crit_chance() -> float:
	var bonus: float = style_crit_bonus
	if san < 30.0:
		bonus += 0.22
	elif san < 60.0:
		bonus += 0.10
	if is_overdrive():
		bonus += 0.16
	if _quickdraw_timer > 0.0:
		bonus += quickdraw_crit_bonus
	return clampf(crit_chance + bonus, 0.0, 0.92)


func trigger_quickdraw_buff() -> void:
	if quickdraw_crit_bonus > 0.0:
		_quickdraw_timer = 1.50


func get_effective_speed() -> float:
	var mult: float = 1.0 + style_speed_bonus
	if san < 30.0:
		mult *= 1.10
	if is_overdrive():
		mult *= 1.18
	if _is_guarding:
		mult *= 0.45
	elif _iai_charging:
		mult *= 0.34
	return move_speed * mult


func add_sidearm_ammo(val: float) -> void:
	sidearm_ammo = clampf(sidearm_ammo + val, 0.0, max_sidearm_ammo)


func consume_sidearm_ammo(cost: float) -> bool:
	if sidearm_ammo < cost:
		return false
	sidearm_ammo = maxf(0.0, sidearm_ammo - cost)
	return true


func add_guard_energy(val: float) -> void:
	guard_energy = clampf(guard_energy + val, 0.0, max_guard_energy)


func add_overdrive(val: float) -> void:
	if is_overdrive():
		return
	var mult: float = (1.35 if style_dmg_bonus >= 0.20 else 1.0) * overdrive_gain_mult
	overdrive_meter = clampf(overdrive_meter + val * mult, 0.0, 100.0)


func extend_overdrive(sec: float) -> void:
	if is_overdrive():
		overdrive_timer = minf(overdrive_timer + sec + overdrive_ext_bonus, 9.5)


func add_wave_charge(cnt: int = 1) -> void:
	wave_charges = mini(3, wave_charges + cnt)


func consume_wave_slash() -> bool:
	if wave_charges >= 3:
		wave_charges = 0
		return true
	return false


func on_parry_success() -> void:
	_parry_cooldown_timer = 0.0
	_parry_window_timer = maxf(_parry_window_timer, 0.14)
	_guard_hit_ripple = 1.0
	invuln_timer = maxf(invuln_timer, 0.24)
	add_sidearm_ammo(35.0)
	add_guard_energy(38.0)
	add_overdrive(22.0)
	modify_san(4.0)
	_hero_light_color = GameData.COLOR_GOLD
	_hero_light_boost = 3.2


func modify_san(delta_val: float) -> void:
	san = clampf(san + delta_val, 0.0, max_san)
	var new_tier: int = 0 if san >= 60.0 else (1 if san >= 30.0 else 2)
	if new_tier > _last_san_tier:
		if new_tier == 2:
			AudioSfx.play("overdrive", 0.04, -1.0)
		elif new_tier == 1:
			AudioSfx.play("slowmo", 0.05, -5.0)
	_last_san_tier = new_tier
	san_changed.emit(san, max_san, get_san_state_label())


func heal(amount: float) -> void:
	if _is_dead:
		return
	hp = minf(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)


func take_damage(amount: float, arena: Node, is_parryable: bool = true, attacker: Node = null, hit_dir: Vector2 = Vector2.ZERO) -> bool:
	if _is_dead or invuln_timer > 0.0 or is_dashing() or hp <= 0.0:
		return false

	# 1. Sekiro-style Perfect Parry interception!
	if _parry_window_timer > 0.0 and is_parryable:
		on_parry_success()
		if arena.has_method("on_player_parry_melee"):
			arena.call("on_player_parry_melee", pos2d, attacker, hit_dir)
		return false

	# 2. Sustained Neural Guard damage reduction (costs Guard Energy)
	if _is_guarding and is_parryable and guard_energy > 4.0:
		var energy_cost: float = amount * 1.45
		guard_energy = maxf(0.0, guard_energy - energy_cost)
		var chip_dmg: float = maxf(1.0, amount * 0.22)
		hp = maxf(hp - chip_dmg, 1.0)
		hp_changed.emit(hp, max_hp)
		invuln_timer = 0.24
		_guard_hit_ripple = 1.0
		var block_dir: Vector2 = -hit_dir.normalized() if hit_dir.length_squared() > 0.01 else aim_dir
		_guard_facing_ang = block_dir.angle()
		_recoil_offset = (_recoil_offset + hit_dir.normalized() * 12.0).limit_length(16.0)
		_hero_light_color = GameData.COLOR_CYBER_CYAN
		_hero_light_boost = 2.4
		AudioSfx.play("guard_block", 0.08, 0.0)
		if arena.has_method("add_shake"):
			arena.call("add_shake", 4.2)
		if arena.has_method("trigger_hitstop"):
			arena.call("trigger_hitstop", 0.024)
		if arena.get("vfx") != null:
			var shield_pos: Vector2 = pos2d + block_dir * 26.0
			arena.get("vfx").spawn_vertical_ring(shield_pos, block_dir, 10.0, 48.0, GameData.COLOR_CYBER_CYAN, 0.18)
			arena.get("vfx").spawn_directional_sparks(shield_pos, block_dir, GameData.COLOR_CYBER_CYAN, 14, 0.85, 160.0, 420.0)
			arena.get("vfx").spawn_impact_star(shield_pos, GameData.COLOR_CYBER_CYAN, 0.95, 0.07)
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -26), "GUARD -%d" % int(round(chip_dmg)), GameData.COLOR_CYBER_CYAN, false)
		if guard_energy <= 0.0:
			_is_guarding = false
			_guard_break_timer = 0.9
			AudioSfx.play("stagger_break", 0.05, -2.0)
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_text(pos2d + Vector2(0, -40), "GUARD BREAK!", GameData.COLOR_ABYSS_CRIMSON, true)
		return true

	# 3. Direct Hit!
	hp = maxf(hp - amount, 0.0)
	invuln_timer = 0.50 + invuln_bonus
	_hit_flash = 0.22
	_hit_anim_timer = 0.24
	_brace_timer = 0.0
	_slash_anim_timer = 0.0
	_iai_charging = false
	_j_hold_time = 0.0
	_is_guarding = false
	if weapon_mount != null:
		weapon_mount.cancel_charge()
	modify_san(-6.0)
	hp_changed.emit(hp, max_hp)
	if arena.has_method("on_player_damaged"):
		arena.call("on_player_damaged", amount)
	if hp <= 0.0:
		_is_dead = true
		_death_timer = 0.88
		_death_signal_sent = false
		AudioSfx.stop_charge_loop()
		AudioSfx.play("player_death", 0.03, 0.5)
		_apply_anim_state(AnimState.DEATH, true)
	else:
		AudioSfx.play("hurt", 0.08, 1.5)
		_apply_anim_state(AnimState.HIT, true)
	return true


func add_xp(amount: int) -> void:
	if _is_dead:
		return
	xp += amount
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		xp_next = int(round(float(xp_next) * 1.28 + 30.0))
		AudioSfx.play("level_up", 0.04, 1.5)
		level_up_requested.emit(level)
	xp_changed.emit(xp, xp_next, level)


func apply_upgrade(upg: Dictionary) -> void:
	var id: String = str(upg["id"])
	upgrade_stacks[id] = int(upgrade_stacks.get(id, 0)) + 1
	var san_delta: float = float(upg.get("san_delta", 0.0))
	if san_delta != 0.0:
		modify_san(san_delta)
	var eff: Dictionary = upg.get("effect", {})
	if eff.has("fire_rate_mult"):
		fire_rate_mult += float(eff["fire_rate_mult"])
	if eff.has("damage_mult"):
		damage_mult += float(eff["damage_mult"])
	if eff.has("pulse_extra_proj"):
		pulse_extra_proj += int(eff["pulse_extra_proj"])
	if eff.has("pulse_pierce"):
		pulse_pierce += int(eff["pulse_pierce"])
	if eff.has("proj_speed_mult"):
		proj_speed_mult += float(eff["proj_speed_mult"])
	if eff.has("max_hp"):
		max_hp += float(eff["max_hp"])
		hp_changed.emit(hp, max_hp)
	if eff.has("heal"):
		heal(float(eff["heal"]))
	if eff.has("move_speed_mult"):
		move_speed *= (1.0 + float(eff["move_speed_mult"]))
	if eff.has("dash_cd_mult"):
		dash_cooldown = maxf(0.38, dash_cooldown * (1.0 + float(eff["dash_cd_mult"])))
	if eff.has("magnet_add"):
		magnet_radius += float(eff["magnet_add"])
	if eff.has("crit_chance"):
		crit_chance += float(eff["crit_chance"])
	if eff.has("crit_mult"):
		crit_mult += float(eff["crit_mult"])
	if eff.has("lifesteal_chance"):
		lifesteal_chance += float(eff["lifesteal_chance"])
	if eff.has("dash_nova"):
		dash_nova_level += int(eff["dash_nova"])
	if eff.has("madness_power"):
		madness_power += float(eff["madness_power"])
	if eff.has("graze_retaliate"):
		graze_retaliate_level += int(eff["graze_retaliate"])
	if eff.has("invuln_add"):
		invuln_bonus += float(eff["invuln_add"])
	if eff.has("parry_window_add"):
		parry_window_bonus += float(eff["parry_window_add"])
	if eff.has("parry_lightning"):
		parry_lightning_level += int(eff["parry_lightning"])
	if eff.has("parry_split"):
		parry_split_count += int(eff["parry_split"])
	if eff.has("sidearm_dmg_mult"):
		sidearm_dmg_mult += float(eff["sidearm_dmg_mult"])
	if eff.has("quickdraw_crit"):
		quickdraw_crit_bonus += float(eff["quickdraw_crit"])
	if eff.has("iai_speed_mult"):
		iai_speed_mult += float(eff["iai_speed_mult"])
	if eff.has("iai_extra_waves"):
		iai_extra_waves += int(eff["iai_extra_waves"])
	if eff.has("stagger_mult"):
		stagger_bonus_mult += float(eff["stagger_mult"])
	if eff.has("slowmo_add"):
		slowmo_bonus += float(eff["slowmo_add"])
	if eff.has("ammo_cost_reduction"):
		ammo_cost_mult = maxf(0.42, ammo_cost_mult * (1.0 - float(eff["ammo_cost_reduction"])))
	if eff.has("melee_ammo_bonus"):
		melee_ammo_bonus += float(eff["melee_ammo_bonus"])
	if eff.has("staggered_dmg_mult"):
		staggered_dmg_bonus += float(eff["staggered_dmg_mult"])
	if eff.has("exec_heal_add"):
		exec_heal_bonus += float(eff["exec_heal_add"])
	if eff.has("exec_heal_cd_sub"):
		exec_heal_cd_reduction += float(eff["exec_heal_cd_sub"])
	if eff.has("overdrive_gain_mult"):
		overdrive_gain_mult += float(eff["overdrive_gain_mult"])
	if eff.has("overdrive_ext_add"):
		overdrive_ext_bonus += float(eff["overdrive_ext_add"])
	if eff.has("weapon_upgrade"):
		var wid: String = str(eff["weapon_upgrade"])
		weapon_levels[wid] = int(weapon_levels.get(wid, 0)) + 1
		if wid == "arc_drone":
			_sync_drone_meshes()


func _sync_drone_meshes() -> void:
	for n in _drone_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_drone_nodes.clear()
	var drone_lv: int = int(weapon_levels.get("arc_drone", 0))
	if drone_lv <= 0:
		return
	var drone_count: int = int(GameData.WEAPONS["arc_drone"]["base_count"]) + (drone_lv - 1)
	for i in range(drone_count):
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.11
		sp.height = 0.18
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


func on_graze(arena: Node) -> void:
	if _is_dead:
		return
	modify_san(-1.0)
	_dash_cd_timer = maxf(0.0, _dash_cd_timer - 0.30)
	add_sidearm_ammo(8.0)
	add_overdrive(6.0)
	AudioSfx.play("graze", 0.12, -2.0)
	if arena.has_method("add_style_points"):
		arena.call("add_style_points", "graze", 8.0)
	if graze_retaliate_level > 0 and arena.has_method("fire_graze_retaliation"):
		arena.call("fire_graze_retaliation", pos2d, graze_retaliate_level)


func step_player(delta: float, arena: Node) -> void:
	_time += delta
	_drone_orbit_angle += delta * 2.8

	if _is_dead:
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

	# Tick timers & passive meter regeneration
	if invuln_timer > 0.0: invuln_timer -= delta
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
	if _dash_counter_timer > 0.0: _dash_counter_timer -= delta
	if _parry_window_timer > 0.0: _parry_window_timer -= delta
	if _parry_cooldown_timer > 0.0: _parry_cooldown_timer -= delta
	if _guard_break_timer > 0.0: _guard_break_timer -= delta
	if _exec_anim_timer > 0.0: _exec_anim_timer -= delta
	if _quickdraw_timer > 0.0: _quickdraw_timer -= delta
	if _exec_heal_cd_timer > 0.0: _exec_heal_cd_timer -= delta
	if _chain_exec_timer > 0.0:
		_chain_exec_timer -= delta
		if _chain_exec_timer <= 0.0:
			_exec_chain_count = 0

	if overdrive_timer > 0.0:
		overdrive_timer = maxf(0.0, overdrive_timer - delta)
		overdrive_meter = (overdrive_timer / 8.0) * 100.0
		if overdrive_timer <= 0.0:
			san_changed.emit(san, max_san, get_san_state_label())

	# Passive sidearm ammo & guard energy recovery (lean passive regen -> earn resources in combat!)
	add_sidearm_ammo(delta * (11.0 if is_overdrive() else 4.5))
	if not _is_guarding and _parry_window_timer <= 0.0:
		add_guard_energy(delta * (20.0 if _guard_break_timer <= 0.0 else 12.0))
	elif _is_guarding:
		guard_energy = maxf(0.0, guard_energy - delta * 18.0)
		if guard_energy <= 0.0:
			_is_guarding = false
			_guard_break_timer = 0.85

	# 1. WASD 8-Way Movement Input
	var move_vec := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	)
	if move_vec.length() > 1.0:
		move_vec = move_vec.normalized()
	_last_move_vec = move_vec
	var has_move_input: bool = move_vec.length() > 0.1
	if has_move_input:
		_move_facing = move_vec.normalized()

	# 2. Pure Keyboard Directional Soft-Lock Aim Resolution!
	var soft_target: Node3D = null
	if arena.has_method("find_soft_lock_target"):
		soft_target = arena.call("find_soft_lock_target", pos2d, _move_facing, 560.0, auto_aim) as Node3D
	if soft_target != null and is_instance_valid(soft_target):
		var t_pos: Vector2 = soft_target.get("pos2d")
		if pos2d.distance_squared_to(t_pos) > 4.0:
			aim_dir = (t_pos - pos2d).normalized()
	else:
		aim_dir = _move_facing
	facing_angle = aim_dir.angle()

	# Check if any executable target is currently in [U] Flash-Execute reach
	var exec_range: float = 440.0 if _chain_exec_timer > 0.0 else 360.0
	var exec_target: Node3D = null
	if arena.has_method("find_executable_target"):
		exec_target = arena.call("find_executable_target", pos2d, _move_facing, exec_range) as Node3D
	_exec_available_now = exec_target != null and is_instance_valid(exec_target)

	# 3. [O] ABYSS OVERDRIVE Activation!
	if Input.is_action_just_pressed("overdrive") and overdrive_meter >= 99.5 and not is_overdrive():
		overdrive_timer = 8.0
		overdrive_meter = 100.0
		modify_san(-minf(18.0, maxf(0.0, san - 10.0)))
		invuln_timer = maxf(invuln_timer, 0.45)
		AudioSfx.play("overdrive", 0.04, 1.5)
		if arena.has_method("on_player_overdrive_start"):
			arena.call("on_player_overdrive_start", pos2d)
		san_changed.emit(san, max_san, get_san_state_label())

	# 4. [U] FLASH EXECUTION (Invuln blink instant kill / chain execute!)
	if Input.is_action_just_pressed("execute") and _exec_available_now and _dash_timer <= 0.0:
		_perform_flash_execute(exec_target, arena)

	# 5. [K / Space] PHASE DASH (Cancels ANY attack/charge/guard recovery + Perfect Dodge Bullet-Time!)
	if Input.is_action_just_pressed("dash") and _dash_cd_timer <= 0.0 and _dash_timer <= 0.0:
		_dash_dir = move_vec.normalized() if has_move_input else aim_dir.normalized()
		if _dash_dir.length() < 0.1:
			_dash_dir = Vector2.RIGHT
		_dash_timer = 0.18
		_dash_cd_timer = dash_cooldown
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

		# Check Perfect Dodge (Evading bullet / lunging enemy / imminent hazard!)
		var perfect_dodge: bool = false
		if arena.has_method("check_perfect_dodge_threat"):
			perfect_dodge = bool(arena.call("check_perfect_dodge_threat", pos2d))
		if perfect_dodge:
			_dash_cd_timer = 0.14 # Crisp dash refresh!
			_dash_counter_timer = 1.65 # Arms guaranteed crit Dash-Counter!
			add_sidearm_ammo(22.0 + float(graze_retaliate_level) * 8.0)
			add_overdrive(16.0 + float(graze_retaliate_level) * 4.0)
			if graze_retaliate_level > 0 and arena.has_method("fire_graze_retaliation"):
				arena.call("fire_graze_retaliation", pos2d, graze_retaliate_level)
			if arena.has_method("on_player_perfect_dodge"):
				arena.call("on_player_perfect_dodge", pos2d, _dash_dir)
		else:
			if arena.has_method("on_player_dash_start"):
				arena.call("on_player_dash_start", pos2d, _dash_dir)
		if dash_nova_level > 0 and arena.has_method("fire_dash_nova"):
			arena.call("fire_dash_nova", pos2d, dash_nova_level)

	# 6. [L] NEURAL GUARD & HARDCORE SEKIIRO-STYLE PERFECT PARRY
	var guard_held: bool = Input.is_action_pressed("guard")
	if Input.is_action_just_pressed("guard") and _dash_timer <= 0.0 and _exec_anim_timer <= 0.0:
		if _parry_cooldown_timer <= 0.0 and _guard_break_timer <= 0.0 and guard_energy >= 12.0:
			# Hardcore Risk-Reward: 0.18s tight window, costs 12 guard energy & 0.62s whiff cooldown;
			# Successful parry instantly refunds energy & resets cooldown!
			guard_energy = maxf(0.0, guard_energy - 12.0)
			_parry_window_timer = 0.18 + parry_window_bonus
			_parry_cooldown_timer = 0.62
			_iai_charging = false
			_j_hold_time = 0.0
			if weapon_mount != null:
				weapon_mount.cancel_charge()
			_brace_timer = maxf(_brace_timer, 0.22)
			AudioSfx.play("guard_block", 0.12, -5.0)
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_ring(pos2d, 12.0, 66.0, GameData.COLOR_GOLD, 0.16, 2.8)

	# Active parry sweep during the tight window (actively deflects incoming bullets, lunges & bombers!)
	if _parry_window_timer > 0.0 and arena.has_method("sweep_active_parry"):
		var parried_cnt: int = int(arena.call("sweep_active_parry", pos2d, aim_dir, 90.0))
		if parried_cnt > 0:
			on_parry_success()

	_is_guarding = guard_held and _parry_window_timer <= 0.0 and _guard_break_timer <= 0.0 and guard_energy > 0.0 and _dash_timer <= 0.0 and _exec_anim_timer <= 0.0

	# 7. [J] KATANA 3-HIT COMBO + HOLD-J IAI BREAKER
	var j_just_pressed: bool = Input.is_action_just_pressed("attack")
	var j_held: bool = Input.is_action_pressed("attack")
	var j_just_released: bool = Input.is_action_just_released("attack")

	if j_just_pressed:
		_attack_buffer_timer = 0.18
		_j_hold_time = 0.0
		_is_guarding = false

	if _dash_timer <= 0.0 and _exec_anim_timer <= 0.0 and not _is_guarding:
		# Tap J fires snappy 3-hit combo with ZERO delay!
		if _attack_buffer_timer > 0.0 and weapon_mount != null and weapon_mount.melee_cooldown <= 0.0:
			_attack_buffer_timer = 0.0
			_combo_step = (_combo_step % 3) + 1
			_combo_reset_timer = 0.62
			var use_counter: bool = _dash_counter_timer > 0.0
			if use_counter:
				_dash_counter_timer = 0.0
			weapon_mount.trigger_katana_combo(_combo_step, false, use_counter, is_overdrive(), aim_dir, self, arena)

		# Hold J charges Iai Breaker (scales with iai_speed_mult from Iai Afterimage Protocol!)
		var iai_charge_need: float = 0.48 / maxf(iai_speed_mult, 0.5)
		if j_held:
			_j_hold_time += delta
			if _j_hold_time >= 0.22:
				_iai_charging = true
				var ratio: float = clampf((_j_hold_time - 0.24) / iai_charge_need, 0.0, 1.0)
				if weapon_mount != null:
					weapon_mount.set_iai_charge_ratio(ratio)
				if ratio >= 1.0:
					_release_iai_breaker(arena)
		elif j_just_released and _iai_charging:
			if _j_hold_time >= 0.24 + iai_charge_need * 0.72:
				_release_iai_breaker(arena)
			else:
				_iai_charging = false
				if weapon_mount != null:
					weapon_mount.cancel_charge()
		elif not j_held and _iai_charging:
			_iai_charging = false
			if weapon_mount != null:
				weapon_mount.cancel_charge()

	# 8. [I] SIDEARM QUICK-FIRE (Seamless gun-blade weave!)
	var sidearm_intent: bool = Input.is_action_pressed("sidearm")
	if sidearm_intent and _dash_timer <= 0.0 and _exec_anim_timer <= 0.0 and not _is_guarding and not _iai_charging:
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
		pos2d += _dash_dir * (get_effective_speed() * 3.10) * delta
		_afterimage_timer -= delta
		if _afterimage_timer <= 0.0:
			_afterimage_timer = 0.028
			_emit_afterimage(arena, GameData.COLOR_GOLD if _dash_counter_timer > 0.0 else GameData.COLOR_CYBER_CYAN)
	elif slash_active:
		# Crisp forward slash step + light 22% steering during attack frames
		pos2d += (_slash_lunge_vel + move_vec * get_effective_speed() * 0.22) * delta
	else:
		pos2d += move_vec * get_effective_speed() * delta
		pos2d += _slash_lunge_vel * delta
	_slash_lunge_vel = _slash_lunge_vel.lerp(Vector2.ZERO, minf(delta * 16.0, 1.0))

	# Clamp inside arena bounds & slide smoothly around 3D props
	var bound: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(36.0, 36.0)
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
			if arena.get("vfx") != null:
				arena.get("vfx").spawn_footprint(pos2d, move_vec.normalized(), _footprint_right)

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

	# 12. Visual Overlays: Directional Holographic Curved Aegis Shield & Overdrive Aura (NO blue aim laser!)
	var guard_active: bool = _parry_window_timer > 0.0 or _is_guarding
	_guard_hit_ripple = maxf(0.0, _guard_hit_ripple - delta * 3.8)
	if guard_active:
		_guard_deploy_t = minf(1.0, _guard_deploy_t + delta * 11.5)
		_guard_facing_ang = lerp_angle(_guard_facing_ang, facing_angle, minf(delta * 20.0, 1.0))
	else:
		_guard_deploy_t = maxf(0.0, _guard_deploy_t - delta * 10.0)

	if _guard_shield_root != null:
		var show_sh: bool = _guard_deploy_t > 0.03
		_guard_shield_root.visible = show_sh
		if show_sh:
			var is_p: bool = _parry_window_timer > 0.0
			var parry_f: float = clampf(_parry_window_timer / 0.22, 0.0, 1.0) if is_p else 0.0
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
		_overdrive_ring.visible = is_overdrive() or _dash_counter_timer > 0.0 or wave_charges >= 3
		if _overdrive_ring.visible:
			var c_od: Color = GameData.COLOR_ABYSS_PURPLE if is_overdrive() else (GameData.COLOR_GOLD if _dash_counter_timer > 0.0 else GameData.COLOR_CYBER_CYAN)
			_overdrive_ring_mat.albedo_color = c_od * 2.8
			_overdrive_ring.rotation.y = -_time * 4.5
			var s_od: float = 1.05 + 0.10 * sin(_time * 14.0)
			_overdrive_ring.scale = Vector3(s_od, 0.14, s_od)

	if _hero_light != null:
		var base_col: Color = GameData.COLOR_ABYSS_PURPLE if is_overdrive() else Color(0.28, 0.88, 1.0)
		_hero_light.light_color = _hero_light_color.lerp(base_col, 0.35)
		_hero_light.light_energy = (1.1 if is_overdrive() else 0.45) + _hero_light_boost * 0.48

	# Autonomous orbiting support weapons
	for i in range(_drone_nodes.size()):
		var dn := _drone_nodes[i]
		var ang: float = _drone_orbit_angle + float(i) * (TAU / float(maxi(_drone_nodes.size(), 1)))
		dn.position = Vector3(cos(ang) * 0.56, 0.82 + sin(_time * 5.0 + float(i)) * 0.08, sin(ang) * 0.56)
	_step_support_weapons(delta, arena, soft_target)

	# Throttled HUD combat meter updates (20Hz)
	_meter_emit_timer -= delta
	if _meter_emit_timer <= 0.0:
		_meter_emit_timer = 0.05
		combat_meters_changed.emit(
			sidearm_ammo, max_sidearm_ammo,
			guard_energy, max_guard_energy,
			overdrive_meter, is_overdrive(),
			wave_charges, _exec_available_now
		)


func _release_iai_breaker(arena: Node) -> void:
	_iai_charging = false
	_j_hold_time = 0.0
	if weapon_mount != null:
		weapon_mount.cancel_charge()
		weapon_mount.trigger_katana_combo(3, true, false, is_overdrive(), aim_dir, self, arena)
	for k in range(3):
		_emit_afterimage(arena, GameData.COLOR_GOLD)


func _perform_flash_execute(target: Node3D, arena: Node) -> void:
	var start_pos: Vector2 = pos2d
	var t_pos: Vector2 = target.get("pos2d")
	var dir: Vector2 = (t_pos - start_pos).normalized() if start_pos.distance_squared_to(t_pos) > 4.0 else aim_dir
	aim_dir = dir
	facing_angle = dir.angle()

	# Leave glowing neon trail along flash path
	for step_i in range(4):
		var interp: Vector2 = start_pos.lerp(t_pos, float(step_i) / 4.0)
		if arena.has_method("spawn_player_afterimage_3d"):
			arena.call(
				"spawn_player_afterimage_3d",
				interp,
				_current_tex,
				dir.x < 0.0,
				_sprite.frame if _sprite != null else 0,
				_current_hframes,
				_current_vframes,
				_sprite_pixel_size
			)

	# Blink slightly past enemy for samurai flash-cut feel!
	var dest: Vector2 = t_pos + dir * 48.0
	var bound: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(40.0, 40.0)
	dest.x = clampf(dest.x, -bound.x, bound.x)
	dest.y = clampf(dest.y, -bound.y, bound.y)
	pos2d = dest
	position = Arena3DStage.to_world(pos2d, 0.0)

	invuln_timer = maxf(invuln_timer, 0.34)
	_exec_anim_timer = 0.14
	_slash_anim_timer = 0.24
	_iai_charging = false
	_j_hold_time = 0.0
	_is_guarding = false
	_exec_chain_count += 1
	_chain_exec_timer = 0.90
	_apply_anim_state(AnimState.SLASH, true)

	# Balanced Resource Fountain: Ammo/Guard/Overdrive always refresh, HP heal obeys 6.5s cooldown!
	var is_boss_target: bool = bool(target.get("is_boss"))
	if is_boss_target:
		heal(10.0 + exec_heal_bonus)
	elif _exec_heal_cd_timer <= 0.0:
		var heal_amt: float = 5.0 + exec_heal_bonus
		heal(heal_amt)
		_exec_heal_cd_timer = maxf(1.8, 6.5 - exec_heal_cd_reduction)
		if arena.get("vfx") != null:
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -18), "+%d HP" % int(round(heal_amt)), Color(0.28, 1.0, 0.56, 1.0), false)
	add_sidearm_ammo(42.0)
	add_guard_energy(34.0)
	add_overdrive(20.0)
	extend_overdrive(0.85)
	modify_san(4.0)
	_dash_cd_timer = 0.0

	if arena.has_method("resolve_flash_execution"):
		arena.call("resolve_flash_execution", start_pos, t_pos, dest, target, _exec_chain_count)


func _emit_afterimage(arena: Node, _col: Color) -> void:
	if arena.has_method("spawn_player_afterimage_3d"):
		arena.call(
			"spawn_player_afterimage_3d",
			pos2d,
			_current_tex,
			_sprite.flip_h if _sprite != null else false,
			_sprite.frame if _sprite != null else 0,
			_current_hframes,
			_current_vframes,
			_sprite_pixel_size
		)


func _step_animation(delta: float) -> void:
	if _sprite == null:
		return
	var key: String = _state_to_key(_anim_state)
	var data: Dictionary = _anim_bank.get(key, _anim_bank.get("run", {}))
	if data.is_empty():
		return

	if _anim_state == AnimState.DASH:
		if absf(_dash_dir.x) > 0.08:
			_sprite.flip_h = _dash_dir.x < 0.0
	elif _anim_state == AnimState.RUN:
		if absf(_last_move_vec.x) > 0.08:
			_sprite.flip_h = _last_move_vec.x < 0.0
	elif _anim_state != AnimState.DEATH:
		if absf(aim_dir.x) > 0.05:
			_sprite.flip_h = aim_dir.x < 0.0

	var total_frames: int = int(data["frames"])
	var fps: float = float(data["fps"])
	var is_loop: bool = bool(data["loop"])

	if _anim_state == AnimState.RUN:
		var speed_ratio: float = clampf(get_effective_speed() / 295.0, 0.78, 1.75)
		_anim_frame_f = fposmod(_anim_frame_f + delta * fps * speed_ratio, float(total_frames))
	elif is_loop:
		_anim_frame_f = fposmod(_anim_frame_f + delta * fps, float(total_frames))
	else:
		_anim_frame_f = minf(_anim_frame_f + delta * fps, float(total_frames - 1))

	_sprite.frame = clampi(int(_anim_frame_f), 0, total_frames - 1)

	var charge_vib := Vector3.ZERO
	if _iai_charging:
		charge_vib = Vector3(randf_range(-0.02, 0.02), 0.0, randf_range(-0.02, 0.02))

	var breath: float = sin(_time * 3.5) * 0.012 if (_anim_state == AnimState.IDLE or _anim_state == AnimState.BRACE) else 0.0
	_sprite.position = Vector3(_recoil_offset.x * S, _sprite_base_y + breath, _recoil_offset.y * S) + charge_vib
	_sprite.rotation = Vector3(deg_to_rad(-32.0), 0.0, _body_tilt_z)

	if _is_dead:
		_sprite.modulate = Color(0.88, 0.88, 0.96, 1.0)
	elif _dash_timer > 0.0 or _exec_anim_timer > 0.0:
		_sprite.modulate = Color(0.75, 1.95, 2.35, 0.92)
	elif _parry_window_timer > 0.0:
		_sprite.modulate = Color(2.2, 1.9, 0.85, 1.0)
	elif _hit_flash > 0.0:
		_sprite.modulate = Color(3.2, 0.55, 0.65, 1.0)
	elif is_overdrive():
		_sprite.modulate = Color(1.45, 0.95, 1.65, 1.0)
	else:
		var blink_alpha: float = 0.52 if (invuln_timer > 0.0 and int(_time * 20.0) % 2 == 0) else 1.0
		_sprite.modulate = Color(1.06, 1.08, 1.12, blink_alpha)


func _step_support_weapons(delta: float, arena: Node, nearest_enemy: Node3D) -> void:
	var rate_scale: float = maxf(get_effective_attack_speed(), 0.25)

	var drone_lv: int = int(weapon_levels.get("arc_drone", 0))
	if drone_lv > 0:
		_drone_timer -= delta
		if _drone_timer <= 0.0:
			var cfg: Dictionary = GameData.WEAPONS["arc_drone"]
			_drone_timer = float(cfg["base_cooldown"]) / (rate_scale * (1.0 + 0.12 * float(drone_lv - 1)))
			var drone_count: int = int(cfg["base_count"]) + (drone_lv - 1)
			var base_dmg: float = float(cfg["base_damage"]) * (1.0 + 0.25 * float(drone_lv - 1)) * get_effective_damage_mult()
			var drone_fired: bool = false
			for i in range(drone_count):
				var dpos: Vector2 = get_drone_world_pos(i, drone_count)
				var t: Node3D = arena.call("find_nearest_enemy", dpos, float(cfg["range"])) as Node3D
				if t != null:
					var t_pos: Vector2 = t.get("pos2d")
					var dir: Vector2 = (t_pos - dpos).normalized()
					var roll: Dictionary = roll_damage(base_dmg)
					arena.call(
						"spawn_projectile",
						dpos, dir, float(cfg["base_speed"]) * proj_speed_mult,
						float(roll["damage"]), GameData.COLOR_CYBER_MAGENTA,
						true, 5.5, 0, 0.95, bool(roll["crit"]), 3.0, 8.0, false
					)
					drone_fired = true
			if drone_fired:
				AudioSfx.play("drone_shot", 0.12, 0.0)

	var laser_lv: int = int(weapon_levels.get("rail_laser", 0))
	if laser_lv > 0:
		_laser_timer -= delta
		if _laser_timer <= 0.0:
			var cfg: Dictionary = GameData.WEAPONS["rail_laser"]
			var laser_dir: Vector2 = aim_dir
			if nearest_enemy != null and is_instance_valid(nearest_enemy):
				var t_pos: Vector2 = nearest_enemy.get("pos2d")
				laser_dir = (t_pos - pos2d).normalized()
				_laser_timer = float(cfg["base_cooldown"]) / (rate_scale * (1.0 + 0.14 * float(laser_lv - 1)))
				var base_dmg: float = float(cfg["base_damage"]) * (1.0 + 0.35 * float(laser_lv - 1)) * get_effective_damage_mult()
				var width: float = float(cfg["width"]) + float(laser_lv - 1) * 6.0
				var roll: Dictionary = roll_damage(base_dmg)
				arena.call("fire_rail_laser", pos2d, laser_dir, float(cfg["range"]), width, float(roll["damage"]), bool(roll["crit"]), 34.0, false)
				AudioSfx.play("laser", 0.08, -1.0)

	var tent_lv: int = int(weapon_levels.get("abyss_tentacle", 0))
	if tent_lv > 0:
		_tentacle_timer -= delta
		if _tentacle_timer <= 0.0:
			var cfg: Dictionary = GameData.WEAPONS["abyss_tentacle"]
			var strikes: int = int(cfg["base_strikes"]) + (tent_lv - 1)
			var range_r: float = float(cfg["range"]) + float(tent_lv - 1) * 32.0
			var madness_bonus: float = 1.0 + get_madness_ratio() * 0.65
			var base_dmg: float = float(cfg["base_damage"]) * (1.0 + 0.32 * float(tent_lv - 1)) * get_effective_damage_mult() * madness_bonus
			var hit_any: bool = bool(arena.call("fire_abyss_tentacles", pos2d, strikes, range_r, base_dmg, self))
			if hit_any:
				_tentacle_timer = float(cfg["base_cooldown"]) / (rate_scale * (1.0 + 0.10 * float(tent_lv - 1)))
				AudioSfx.play("tentacle", 0.12, -1.0)
			else:
				_tentacle_timer = 0.25


func roll_damage(base_dmg: float) -> Dictionary:
	var is_crit: bool = randf() < get_effective_crit_chance()
	var dmg: float = base_dmg * (crit_mult if is_crit else 1.0)
	return {"damage": dmg, "crit": is_crit}


func get_drone_world_pos(index: int, total: int) -> Vector2:
	var ang: float = _drone_orbit_angle + float(index) * (TAU / float(maxi(total, 1)))
	return pos2d + Vector2.from_angle(ang) * 56.0
