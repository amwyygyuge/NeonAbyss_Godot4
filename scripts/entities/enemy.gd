class_name EnemyActor
extends Node3D

## 2.5D Diorama Action-Combat Enemies + 2-phase Boss CTHULHU-OS:
## - Stagger Bar + Executable State (pulsing Crimson-Gold floor lock ring & overhead diamond marker for [U] Execution!)
## - Telegraphed Attacks: Cyan-Gold Flash (Parryable with [L]!) vs Crimson-Purple Glitch Flash (Unblockable -> Dodge with [K]!)
## - Bomber Bowling: heavy strike / shotgun / parry launches Neon Bombers at 720 px/s into enemy packs for chain stagger blasts!

signal boss_phase_changed(phase: int)

const S: float = Arena3DStage.WORLD_SCALE

var pos2d: Vector2 = Vector2.ZERO
var enemy_id: String = "cyber_husk"
var display_name: String = ""
var ai_type: String = "chaser"
var is_boss: bool = false
var max_hp: float = 72.0
var hp: float = 72.0
var max_stagger: float = 52.0
var stagger: float = 0.0
var staggered_timer: float = 0.0
var speed: float = 140.0
var radius: float = 17.0
var contact_damage: float = 12.0
var xp_value: int = 15
var score_value: int = 45
var body_color: Color = GameData.COLOR_ABYSS_CRIMSON
var accent_color: Color = GameData.COLOR_ABYSS_GREEN

# Attack telegraph & lunge state (gives crisp parry / dodge windows!)
var telegraph_timer: float = 0.0
var telegraph_duration: float = 0.42
var telegraph_kind: String = "" # "parryable" or "unblockable"
var lunge_timer: float = 0.0
var lunge_dir: Vector2 = Vector2.ZERO
var lunge_hit_done: bool = false
var lunge_parryable: bool = true
var _attack_cycle: int = 0
var _melee_cd: float = 0.0

# Bomber bowling state (when launched into enemy pack!)
var is_launched_bomb: bool = false
var launch_vel: Vector2 = Vector2.ZERO
var launch_timer: float = 0.0
var _launch_trail_cd: float = 0.0

var _shoot_cd: float = 2.0
var _shoot_timer: float = 1.2
var _preferred_dist: float = 280.0
var _explosion_radius: float = 108.0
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
var _boss_pattern_idx: int = 0
var _boss_spiral_angle: float = 0.0

var _sprite: Sprite3D = null
var _contact_shadow: Sprite3D = null
var _bar_mesh: MeshInstance3D = null
var _bar_mat: ShaderMaterial = null
var _hp_trail_ratio: float = 1.0
var _hp_trail_delay: float = 0.0
var _exec_ring: MeshInstance3D = null
var _exec_ring_mat: StandardMaterial3D = null
var _exec_diamond: MeshInstance3D = null
var _exec_diamond_mat: StandardMaterial3D = null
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
	is_boss = bool(cfg.get("is_boss", false))
	max_hp = float(cfg["hp"]) * (1.0 if is_boss else difficulty_scale)
	hp = max_hp
	max_stagger = float(cfg.get("stagger_max", 60.0)) * (1.0 if is_boss else (1.0 + (difficulty_scale - 1.0) * 0.45))
	stagger = 0.0
	staggered_timer = 0.0
	speed = float(cfg["speed"])
	radius = float(cfg["radius"])
	contact_damage = float(cfg["contact_damage"])
	xp_value = int(cfg["xp"])
	score_value = int(cfg["score"])
	body_color = cfg["color"]
	accent_color = cfg["accent"]
	_shoot_cd = float(cfg.get("shoot_cd", 2.0))
	_shoot_timer = randf_range(0.65, _shoot_cd)
	_preferred_dist = float(cfg.get("preferred_dist", 280.0))
	_explosion_radius = float(cfg.get("explosion_radius", 108.0))
	pos2d = spawn_pos
	position = Arena3DStage.to_world(pos2d, 0.0)
	_time = randf() * TAU

	if ai_type == "shooter":
		_hover_height = 0.58
	elif ai_type == "elite_reaper":
		_hover_height = 0.32
	elif is_boss:
		_hover_height = 0.25
	else:
		_hover_height = 0.0

	var cols: int = int(cfg.get("sheet_cols", 10))
	var rows: int = int(cfg.get("sheet_rows", 6))
	_sheet_total_frames = maxi(cols * rows, 1)
	_anim_frame_f = randf() * float(_sheet_total_frames)
	_anim_fps = float(cfg.get("anim_fps", 54.0 if is_boss else 60.0))

	_build_3d_visuals(cfg, cols, rows)


func _build_3d_visuals(cfg: Dictionary, cols: int, rows: int) -> void:
	if ResourceLoader.exists("res://assets/textures/vfx/contact_shadow.png"):
		_contact_shadow = Sprite3D.new()
		_contact_shadow.texture = load("res://assets/textures/vfx/contact_shadow.png") as Texture2D
		_contact_shadow.rotation_degrees.x = -90.0
		_contact_shadow.position = Vector3(0.0, 0.015, 0.0)
		_contact_shadow.pixel_size = clampf(radius * 0.00042, 0.005, 0.028)
		_contact_shadow.shaded = false
		_contact_shadow.transparent = true
		_contact_shadow.modulate = Color(1.0, 1.0, 1.0, 0.55 if _hover_height > 0.2 else 0.80)
		add_child(_contact_shadow)

	_sprite = Sprite3D.new()
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.alpha_scissor_threshold = 0.40
	_sprite.double_sided = true
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.rotation_degrees.x = -32.0

	var target_h_m: float = radius * S * (5.2 if is_boss else 6.6)
	target_h_m = clampf(target_h_m, 0.92, 3.35)

	var sheet_path: String = str(cfg.get("sheet_path", ""))
	var spath: String = str(cfg.get("sprite_path", ""))
	if sheet_path != "" and ResourceLoader.exists(sheet_path):
		var sheet := load(sheet_path) as Texture2D
		if sheet != null:
			_sprite.texture = sheet
			_sprite.hframes = cols
			_sprite.vframes = rows
			_sprite.frame = int(_anim_frame_f) % _sheet_total_frames
			_has_sheet = true
			var cell_h: float = float(sheet.get_height()) / float(rows)
			_sprite.pixel_size = target_h_m / maxf(cell_h, 1.0)
	elif spath != "" and ResourceLoader.exists(spath):
		var tex := load(spath) as Texture2D
		if tex != null:
			_sprite.texture = tex
			_sprite.pixel_size = target_h_m / maxf(float(tex.get_height()), 1.0)

	_sprite_base_y = target_h_m * 0.42 + _hover_height
	_bar_base_y = target_h_m * 0.90 + _hover_height + 0.14
	_sprite.position = Vector3(0.0, _sprite_base_y, 0.0)
	add_child(_sprite)

	# Executable lock-on ring + overhead floating neon diamond (tells player: press [U] to Flash-Execute!)
	_exec_ring = MeshInstance3D.new()
	var erm := TorusMesh.new()
	erm.inner_radius = radius * S * 1.25
	erm.outer_radius = radius * S * 1.52
	erm.rings = 28
	erm.ring_segments = 6
	_exec_ring.mesh = erm
	_exec_ring.scale = Vector3(1.0, 0.16, 1.0)
	_exec_ring.position = Vector3(0.0, 0.07, 0.0)
	_exec_ring_mat = StandardMaterial3D.new()
	_exec_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_exec_ring_mat.albedo_color = Color(1.0, 0.16, 0.30, 0.95) * 2.6
	_exec_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_exec_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_exec_ring.material_override = _exec_ring_mat
	_exec_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exec_ring.visible = false
	add_child(_exec_ring)

	_exec_diamond = MeshInstance3D.new()
	var dm := BoxMesh.new()
	var d_sz: float = 0.24 if is_boss else 0.16
	dm.size = Vector3(d_sz, d_sz, d_sz)
	_exec_diamond.mesh = dm
	_exec_diamond_mat = StandardMaterial3D.new()
	_exec_diamond_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_exec_diamond_mat.albedo_color = Color(1.0, 0.22, 0.34, 1.0) * 3.0
	_exec_diamond_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_exec_diamond_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_exec_diamond.material_override = _exec_diamond_mat
	_exec_diamond.position = Vector3(0.0, _bar_base_y + 0.26, 0.0)
	_exec_diamond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exec_diamond.visible = false
	add_child(_exec_diamond)

	# Overhead HP + Stagger unified shader billboard bar (left-aligned HP + white damage trail + gold stagger!)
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
		_boss_light.position = Vector3(0.0, 1.4, 0.0)
		_boss_light.light_color = GameData.COLOR_ABYSS_PURPLE
		_boss_light.light_energy = 3.8
		_boss_light.omni_range = 7.5
		_boss_light.omni_attenuation = 1.4
		_boss_light.light_volumetric_fog_energy = 2.8
		add_child(_boss_light)

		_boss_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = radius * S * 1.35
		tm.outer_radius = radius * S * 1.44
		tm.rings = 40
		tm.ring_segments = 6
		_boss_ring.mesh = tm
		_boss_ring.scale = Vector3(1.0, 0.14, 1.0)
		_boss_ring.position = Vector3(0.0, 0.04, 0.0)
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = GameData.COLOR_ABYSS_PURPLE * 2.2
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_boss_ring.material_override = rm
		_boss_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_boss_ring)


func is_staggered() -> bool:
	return staggered_timer > 0.0


func is_executable() -> bool:
	if hp <= 0.0 or is_launched_bomb:
		return false
	if staggered_timer > 0.0:
		return true
	if is_boss:
		return false
	if ai_type == "elite_reaper":
		return hp <= max_hp * 0.28
	return hp <= max_hp * 0.38


func is_attacking_parryable() -> bool:
	return (lunge_timer > 0.0 and not lunge_hit_done and lunge_parryable) or (telegraph_timer > 0.0 and telegraph_kind == "parryable" and telegraph_timer <= 0.15)


func add_stagger(amount: float) -> bool:
	if amount <= 0.0 or hp <= 0.0 or staggered_timer > 0.0:
		return false
	stagger = minf(stagger + amount, max_stagger)
	_refresh_bars()
	if stagger >= max_stagger:
		force_stagger(3.6 if not is_boss else 3.0)
		return true
	return false


func force_stagger(duration: float = 3.5) -> void:
	stagger = max_stagger
	staggered_timer = maxf(staggered_timer, duration)
	telegraph_timer = 0.0
	telegraph_kind = ""
	lunge_timer = 0.0
	lunge_hit_done = true
	_refresh_bars()


func launch_as_bomb(dir: Vector2, launch_speed: float = 740.0) -> void:
	if ai_type != "bomber" or is_launched_bomb:
		return
	is_launched_bomb = true
	launch_vel = dir.normalized() * launch_speed
	launch_timer = 0.52
	staggered_timer = 0.0
	telegraph_timer = 0.0
	lunge_timer = 0.0


func take_damage(
	amount: float,
	kb_dir: Vector2 = Vector2.ZERO,
	kb_force: float = 120.0,
	stagger_dmg: float = 0.0,
	hitstun_dur: float = 0.0,
	is_heavy_melee: bool = false
) -> bool:
	var final_dmg: float = amount * (1.28 if staggered_timer > 0.0 else 1.0)
	hp -= final_dmg
	_hp_trail_delay = 0.14
	last_hit_interrupted = false

	# Two-phase visceral hit flash + high-frequency shudder + squash/tilt physical reaction!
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

	# True Action-Game Hitstun & Attack Telegraph Interrupt!
	if hitstun_dur > 0.0 and hp > 0.0 and not is_boss and not is_launched_bomb:
		var stun_mult: float = 0.45 if ai_type == "elite_reaper" else 1.0
		_hitstun_timer = maxf(_hitstun_timer, hitstun_dur * stun_mult)
		# Heavy katana / Iai strikes interrupt regular enemies mid-telegraph or mid-lunge!
		if is_heavy_melee and ai_type != "elite_reaper" and (telegraph_timer > 0.0 or lunge_timer > 0.0):
			telegraph_timer = 0.0
			telegraph_kind = ""
			lunge_timer = 0.0
			lunge_hit_done = true
			last_hit_interrupted = true

	if stagger_dmg > 0.0 and hp > 0.0:
		add_stagger(stagger_dmg)
	_refresh_bars()
	if is_boss and _boss_phase == 1 and hp <= max_hp * 0.5:
		_boss_phase = 2
		if _boss_light != null:
			_boss_light.light_color = GameData.COLOR_ABYSS_CRIMSON
			_boss_light.light_energy = 5.4
		boss_phase_changed.emit(2)
	return hp <= 0.0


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


func step_enemy(delta: float, player_pos: Vector2, madness_ratio: float, arena: Node) -> bool:
	_time += delta
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
	if _hit_shake_timer > 0.0:
		_hit_shake_timer = maxf(0.0, _hit_shake_timer - delta)
	if _melee_cd > 0.0:
		_melee_cd -= delta
	_hit_squash = _hit_squash.lerp(Vector2.ONE, minf(delta * 16.0, 1.0))
	_hit_tilt_z = lerpf(_hit_tilt_z, 0.0, minf(delta * 13.0, 1.0))

	# Smoothly drain white delayed damage trail chunk on overhead HP bar
	if not is_boss and _bar_mesh != null and _bar_mesh.visible:
		var cur_hp_r: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
		if _hp_trail_delay > 0.0:
			_hp_trail_delay -= delta
		elif _hp_trail_ratio > cur_hp_r:
			_hp_trail_ratio = maxf(cur_hp_r, _hp_trail_ratio - delta * 1.35)
		_refresh_bars()

	# Launched Bomber Bowling! Rockets into enemy packs and triggers chain stagger explosion!
	if is_launched_bomb:
		launch_timer -= delta
		pos2d += launch_vel * delta
		_launch_trail_cd -= delta
		if _launch_trail_cd <= 0.0 and arena.get("vfx") != null:
			_launch_trail_cd = 0.028
			arena.get("vfx").spawn_burst(pos2d, Color(1.0, 0.52, 0.12, 1.0), 4, 40.0, 140.0, 4.0)
		var bound_b: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(radius + 12.0, radius + 12.0)
		var hit_wall: bool = absf(pos2d.x) >= bound_b.x or absf(pos2d.y) >= bound_b.y
		var hit_peer: bool = bool(arena.call("check_launched_bomber_collision", self))
		if hit_peer or hit_wall or launch_timer <= 0.0:
			arena.call("detonate_launched_bomber", self)
			return false
		position = Arena3DStage.to_world(pos2d, 0.0)
		if _sprite != null:
			_sprite.modulate = Color(3.2, 1.45, 0.35, 1.0)
			_sprite.rotation.z += delta * 18.0
		return true

	# Staggered stun state (wide open for [U] Execution!)
	if staggered_timer > 0.0:
		staggered_timer -= delta
		if staggered_timer <= 0.0:
			stagger = 0.0
			_refresh_bars()
		if _knockback.length() > 1.0:
			pos2d += _knockback * delta
			_knockback = _knockback.lerp(Vector2.ZERO, minf(delta * 7.5, 1.0))
		_clamp_and_sync_visuals(delta, (player_pos - pos2d).normalized(), arena)
		return true
	elif stagger > 0.0:
		# Slow stagger recovery if left completely alone
		stagger = maxf(0.0, stagger - delta * (14.0 if is_boss else 5.5))
		_refresh_bars()

	# Crisp Action Hitstun: enemy reels backward, freezes walk cycle & pauses aggression!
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
	var aggro_mult: float = 1.0 + madness_ratio * 0.16

	# Active lunge strike (Gold = Parryable, Crimson = Unblockable -> MUST Dodge!)
	if lunge_timer > 0.0:
		lunge_timer -= delta
		pos2d += lunge_dir * (speed * (3.55 if not lunge_parryable else 3.20)) * delta
		if not lunge_hit_done and dist <= radius + 26.0:
			lunge_hit_done = true
			var lunge_dmg: float = contact_damage * (1.55 if not lunge_parryable else 1.25)
			arena.call("resolve_enemy_melee_attack", self, lunge_dmg, lunge_dir, lunge_parryable)
		_clamp_and_sync_visuals(delta, lunge_dir, arena)
		return true

	# Active attack telegraph wind-up
	if telegraph_timer > 0.0:
		telegraph_timer -= delta
		if telegraph_timer <= 0.0:
			_execute_telegraphed_attack(player_pos, dir, arena)
		_clamp_and_sync_visuals(delta, dir, arena)
		return true

	match ai_type:
		"chaser":
			if dist <= 145.0 and _melee_cd <= 0.0:
				_attack_cycle += 1
				var is_red_unblock: bool = (_attack_cycle % 3 == 0)
				_begin_telegraph(0.50 if is_red_unblock else 0.42, "unblockable" if is_red_unblock else "parryable", dir, arena)
				_melee_cd = 1.45
			else:
				pos2d += dir * speed * aggro_mult * delta
		"bomber":
			pos2d += dir * speed * aggro_mult * delta
			if dist <= _explosion_radius * 0.56:
				arena.call("spawn_hazard_zone", pos2d, _explosion_radius, contact_damage * 1.45, 0.52, Color(1.0, 0.45, 0.08, 1.0))
				return false
		"shooter":
			if dist > _preferred_dist + 40.0:
				pos2d += dir * speed * delta
			elif dist < _preferred_dist - 60.0:
				pos2d -= dir * speed * 0.72 * delta
			else:
				var strafe := Vector2(-dir.y, dir.x) * sin(_time * 1.7)
				pos2d += strafe * speed * 0.75 * delta
			_shoot_timer -= delta * aggro_mult
			if _shoot_timer <= 0.0:
				_shoot_timer = _shoot_cd
				_attack_cycle += 1
				_begin_telegraph(0.36, "parryable", dir, arena)
		"hazard_caster":
			if dist > _preferred_dist:
				pos2d += dir * speed * delta
			_shoot_timer -= delta * aggro_mult
			if _shoot_timer <= 0.0:
				_shoot_timer = _shoot_cd
				_begin_telegraph(0.42, "unblockable", dir, arena)
		"elite_reaper":
			if dist <= 168.0 and _melee_cd <= 0.0:
				_attack_cycle += 1
				var red_cleave: bool = (_attack_cycle % 2 == 0)
				_begin_telegraph(0.50 if red_cleave else 0.42, "unblockable" if red_cleave else "parryable", dir, arena)
				_melee_cd = 1.55
			else:
				pos2d += dir * speed * aggro_mult * delta
				_shoot_timer -= delta * aggro_mult
				if _shoot_timer <= 0.0:
					_shoot_timer = _shoot_cd
					_begin_telegraph(0.46, "unblockable", dir, arena)
		"boss":
			_step_boss(delta, player_pos, dir, dist, arena)

	if _knockback.length() > 1.0:
		pos2d += _knockback * delta
		_knockback = _knockback.lerp(Vector2.ZERO, minf(delta * 7.8, 1.0))

	_clamp_and_sync_visuals(delta, dir, arena)
	return true


func _begin_telegraph(dur: float, kind: String, dir: Vector2, arena: Node = null) -> void:
	telegraph_duration = dur
	telegraph_timer = dur
	telegraph_kind = kind
	lunge_dir = dir.normalized()
	if arena != null and arena.get("vfx") != null:
		var is_red: bool = (kind == "unblockable")
		var warn_col: Color = GameData.COLOR_ABYSS_CRIMSON if is_red else GameData.COLOR_GOLD
		arena.get("vfx").spawn_ring(pos2d, radius * 0.6, radius * 2.5, warn_col, 0.24, 3.2)
		if is_red and (ai_type == "chaser" or ai_type == "elite_reaper"):
			arena.get("vfx").spawn_text(pos2d + Vector2(0, -30), "危! 闪避", GameData.COLOR_ABYSS_CRIMSON, true)
			AudioSfx.play("warn_unblock", 0.08, -2.0)
		elif not is_red and (ai_type == "chaser" or ai_type == "elite_reaper"):
			AudioSfx.play("warn_parry", 0.10, -4.0)


func _execute_telegraphed_attack(player_pos: Vector2, dir: Vector2, arena: Node) -> void:
	var kind: String = telegraph_kind
	telegraph_kind = ""
	match ai_type:
		"chaser":
			lunge_timer = 0.24
			lunge_hit_done = false
			lunge_parryable = (kind != "unblockable")
			lunge_dir = dir.normalized()
		"shooter":
			AudioSfx.play("enemy_shoot", 0.12, 0.0)
			if _attack_cycle % 2 == 0:
				# High-velocity twin sniper bolts (great parry targets!)
				for i in [-1, 1]:
					var shot_d: Vector2 = dir.rotated(float(i) * 0.09)
					arena.call("spawn_projectile", pos2d, shot_d, 345.0, 15.0, Color(1.0, 0.22, 0.36, 1.0), false, 7.2, 0, 3.6, false, 0.0)
			else:
				for i in range(-1, 2):
					var shot_d: Vector2 = dir.rotated(float(i) * 0.21)
					arena.call("spawn_projectile", pos2d, shot_d, 305.0, 14.0, Color(1.0, 0.42, 0.12, 1.0), false, 7.2, 0, 3.8, false, 0.0)
		"hazard_caster":
			var lead_pos: Vector2 = player_pos + Vector2(randf_range(-28.0, 28.0), randf_range(-28.0, 28.0))
			arena.call("spawn_hazard_zone", lead_pos, 84.0, 22.0, 0.86, GameData.COLOR_ABYSS_PURPLE)
		"elite_reaper":
			if kind == "parryable" or pos2d.distance_to(player_pos) <= 195.0:
				lunge_timer = 0.28
				lunge_hit_done = false
				lunge_parryable = (kind == "parryable")
				lunge_dir = dir.normalized()
			else:
				AudioSfx.play("enemy_shoot", 0.10, 2.0)
				var ring_count: int = 10
				for i in range(ring_count):
					var ang: float = _time + float(i) * (TAU / float(ring_count))
					arena.call("spawn_projectile", pos2d, Vector2.from_angle(ang), 285.0, 16.0, GameData.COLOR_ABYSS_CRIMSON, false, 7.6, 0, 4.0, false, 0.0)
				arena.call("spawn_hazard_zone", player_pos, 78.0, 20.0, 0.90, GameData.COLOR_ABYSS_CRIMSON)


func _clamp_and_sync_visuals(delta: float, dir: Vector2, arena: Node) -> void:
	var bound: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(radius + 16.0, radius + 16.0)
	pos2d.x = clampf(pos2d.x, -bound.x, bound.x)
	pos2d.y = clampf(pos2d.y, -bound.y, bound.y)
	if not is_boss and _hover_height < 0.2 and arena.get("stage") != null:
		pos2d = arena.get("stage").resolve_obstacle_push(pos2d, radius)

	position = Arena3DStage.to_world(pos2d, 0.0)

	if _sprite != null:
		if not is_boss and _hitstun_timer <= 0.0:
			_sprite.flip_h = dir.x < 0.0
		if _has_sheet:
			var freeze_anim: bool = staggered_timer > 0.0 or _hitstun_timer > 0.0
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
		elif staggered_timer > 0.0:
			jitter_x = sin(_time * 48.0) * 0.04
		_sprite.position = Vector3(jitter_x, _sprite_base_y + bob, jitter_z)
		_sprite.scale = Vector3(_hit_squash.x, _hit_squash.y, 1.0)
		_sprite.rotation.z = _hit_tilt_z

		if _hit_flash > 0.0:
			var flash_ratio: float = _hit_flash / maxf(_hit_flash_max, 0.01)
			if flash_ratio > 0.48:
				# Phase 1: Crisp blinding white impact flash
				_sprite.modulate = Color(4.2, 4.2, 4.2, 1.0)
			else:
				# Phase 2: Visceral neon crimson/magenta trauma flash
				_sprite.modulate = Color(3.2, 0.42, 0.85, 1.0)
		elif staggered_timer > 0.0:
			var p_blink: float = 1.45 + 0.45 * sin(_time * 18.0)
			_sprite.modulate = Color(p_blink * 1.15, p_blink * 0.85, p_blink * 0.35, 1.0)
		elif telegraph_timer > 0.0:
			var t_col: Color = GameData.COLOR_GOLD if telegraph_kind == "parryable" else GameData.COLOR_ABYSS_CRIMSON
			_sprite.modulate = Color(1.0 + t_col.r * 1.2, 1.0 + t_col.g * 1.2, 1.0 + t_col.b * 1.2, 1.0)
		elif is_boss and _boss_phase == 2:
			_sprite.modulate = Color(1.32, 0.82, 1.18, 1.0)
		else:
			_sprite.modulate = Color(1.04, 1.05, 1.08, 1.0)

	# Executable [U] highlight visual (unmistakable red-gold lock-on ring + spinning diamond!)
	var can_exec: bool = is_executable()
	if _exec_ring != null:
		_exec_ring.visible = can_exec
		if can_exec:
			var s_pulse: float = 1.04 + 0.14 * sin(_time * 16.0)
			_exec_ring.scale = Vector3(s_pulse, 0.16, s_pulse)
			_exec_ring.rotation.y = _time * 3.5
			var c_exec: Color = GameData.COLOR_GOLD if staggered_timer > 0.0 else Color(1.0, 0.14, 0.28, 1.0)
			_exec_ring_mat.albedo_color = c_exec * 3.0
	if _exec_diamond != null:
		_exec_diamond.visible = can_exec
		if can_exec:
			_exec_diamond.position.y = _bar_base_y + 0.28 + sin(_time * 10.0) * 0.08
			_exec_diamond.rotation = Vector3(deg_to_rad(45.0), _time * 4.2, deg_to_rad(45.0))
			var c_d: Color = GameData.COLOR_GOLD if staggered_timer > 0.0 else Color(1.0, 0.16, 0.30, 1.0)
			_exec_diamond_mat.albedo_color = c_d * 3.4

	if _boss_ring != null:
		_boss_ring.rotation.y = _time * (1.8 if _boss_phase == 2 else 0.9)


func _step_boss(delta: float, player_pos: Vector2, dir: Vector2, dist: float, arena: Node) -> void:
	if dist > 230.0:
		pos2d += dir * speed * (1.28 if _boss_phase == 2 else 1.0) * delta
	else:
		var orbit := Vector2(-dir.y, dir.x)
		pos2d += orbit * speed * 0.8 * delta

	_boss_spiral_angle += delta * (1.7 if _boss_phase == 2 else 1.05)
	_shoot_timer -= delta
	if _shoot_timer <= 0.0:
		_boss_pattern_idx = (_boss_pattern_idx + 1) % 3
		if _boss_phase == 1:
			_shoot_timer = 1.55
			match _boss_pattern_idx:
				0:
					AudioSfx.play("enemy_shoot", 0.08, 3.0)
					for i in range(12):
						var ang: float = _boss_spiral_angle + float(i) * (TAU / 12.0)
						var c: Color = GameData.COLOR_ABYSS_CRIMSON if i % 2 == 0 else GameData.COLOR_ABYSS_GREEN
						arena.call("spawn_projectile", pos2d, Vector2.from_angle(ang), 245.0, 15.0, c, false, 8.2, 0, 5.2, false, 0.0)
				1:
					AudioSfx.play("enemy_shoot", 0.08, 3.5)
					for i in range(-2, 3):
						arena.call("spawn_projectile", pos2d, dir.rotated(float(i) * 0.16), 340.0, 15.0, GameData.COLOR_ABYSS_CRIMSON, false, 7.8, 0, 4.5, false, 0.0)
				2:
					for i in range(3):
						var offset := Vector2.from_angle(randf() * TAU) * randf_range(0.0, 130.0)
						arena.call("spawn_hazard_zone", player_pos + offset, 78.0, 20.0, 1.0, GameData.COLOR_ABYSS_PURPLE)
		else:
			_shoot_timer = 1.05
			match _boss_pattern_idx:
				0:
					AudioSfx.play("enemy_shoot", 0.08, 3.5)
					for i in range(18):
						var ang: float = _boss_spiral_angle + float(i) * (TAU / 18.0)
						var spd: float = 285.0 if i % 2 == 0 else 210.0
						var c: Color = GameData.COLOR_ABYSS_CRIMSON if i % 2 == 0 else GameData.COLOR_ABYSS_PURPLE
						arena.call("spawn_projectile", pos2d, Vector2.from_angle(ang), spd, 16.0, c, false, 8.2, 0, 5.5, false, 0.0)
				1:
					AudioSfx.play("enemy_shoot", 0.08, 4.0)
					for i in range(-3, 4):
						arena.call("spawn_projectile", pos2d, dir.rotated(float(i) * 0.13), 375.0, 16.0, GameData.COLOR_ABYSS_GREEN, false, 7.8, 0, 4.5, false, 0.0)
				2:
					for i in range(4):
						var offset := Vector2.from_angle(float(i) * (TAU * 0.25) + _time) * 95.0
						arena.call("spawn_hazard_zone", player_pos + offset, 82.0, 22.0, 0.88, GameData.COLOR_ABYSS_CRIMSON)
