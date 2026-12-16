class_name Ch1CthulhuMechanics
extends StageMechanics

## Chapter 1 (CTHULHU-OS) Dedicated Battlefield Mechanics (Package 04):
## 1. Abyssal Dream Tide (Wave 3+, every 16s from central pit, blocked by pillars)
## 2. Kickable Abyssal Canisters (2 per wave, launched at 760px/s by heavy/shotgun/rail, 155px 85 dmg + 75 stagger)
## 3. Star-Spawn Egg Sacs (30 HP, 4.2s hatch timer -> 2 spawn_larva unless destroyed for +15 ammo/+15 XP)
## 4. Boss Phase 2 R'lyeh Gaze / Slumbering Eye (420 HP weakpoint, -7 SAN/s when facing Boss, shatter -> -10% HP & 4.5s stagger)

const S: float = Arena3DStage.WORLD_SCALE
const CANISTER_GLB_PATH: String = "res://assets/models/prop_ballast_canister.glb"
const EYE_GLB_PATH: String = "res://assets/models/boss_sleeping_eye.glb"
## 罐体 GLB 高 1.1u，缩到约 1.0u 贴合原碰撞半径 22px。
const CANISTER_GLB_SCALE: float = 0.9
## 眼球 GLB 直径 2.4u，缩到约 1.05u 贴合缩小后的 Boss 身高。
const EYE_GLB_SCALE: float = 0.44
const EYE_HEIGHT: float = 2.35
const EGG_SAC_GLB_PATH: String = "res://assets/models/prop_egg_sac.glb"
const EGG_SAC_GLB_SCALE: float = 1.0
## 凝视判定：瞄准 Boss 方向点积超过 0.35 视为面向；移动方向点积低于 -0.35 视为背身撤离。
const GAZE_FACING_DOT: float = 0.35
const GAZE_RETREAT_DOT: float = -0.35
## 凝视反馈节流：锁定提示只在「开始被凝视」那一下响一次，侵蚀数字每 1.2s 跳一次。
const GAZE_CUE_INTERVAL: float = 1.2
const GAZE_TETHER_INTERVAL: float = 0.45
## 眼睑开合表现：睁眼进度沿用转幕无敌窗口（无敌结束即完全睁开），闭合/再睁都提前预警。
const EYE_CLOSED_SCALE: float = 0.34
const EYE_CLOSING_WARN_SEC: float = 2.0
const EYE_REOPEN_WARN_SEC: float = 1.2
## 再睁时的短促「撑开眼皮」坡道：无无敌窗口可借时也不让眼球凭空弹出来。
const EYE_WAKE_RAMP: float = 0.55
const EYE_SAN_DRAIN_PER_SEC: float = 7.0
const TIDE_HINT_INTERVAL: float = 12.0


var tide_cooldown: float = 14.8
var tide_telegraph_timer: float = 0.0
var tide_rings: Array[Dictionary] = []

var canisters: Array[Dictionary] = []
var egg_sacs: Array[Dictionary] = []

var _warmup_root: Node3D = null
var eye_active: bool = false
var eye_hp: float = 0.0
var eye_max_hp: float = 420.0
var eye_timer: float = 0.0
var eye_reopen_timer: float = 0.0
var eye_pos2d: Vector2 = Vector2.ZERO
var _eye_boss_ref: WeakRef = null
var _eye_mesh: Node3D = null
var _eye_ring: Node3D = null
var _eye_ring_mat: StandardMaterial3D = null
var _san_drain_accum: float = 0.0
var _time: float = 0.0
var _eye_closing_warned: bool = false
var _eye_reopen_warned: bool = false
var _eye_gaze_locked: bool = false
var _eye_tether_cd: float = 0.0
var _eye_wake_ramp: float = 0.0
var _tide_hint_cd: float = 0.0
## 井潮间隔由幕表驱动：第三幕收容失效时才缩到 4.2s。
var _tide_interval: float = Ch1BossActs.tide_interval_for_ratio(1.0)
## 第三幕关闭沉眠之眼后永久退役，旧的三阶段钩子不得把它重新打开。
var _eye_retired: bool = false


func plugin_id() -> String:
	return "ch1_cthulhu"


func supported_stages() -> PackedStringArray:
	return PackedStringArray(["stage_ch1_cthulhu", "stage_sector09_helipad"])


func reset() -> void:
	tide_cooldown = Ch1BossActs.tide_interval_for_ratio(1.0)
	tide_telegraph_timer = 0.0
	_tide_interval = Ch1BossActs.tide_interval_for_ratio(1.0)
	_eye_retired = false
	for r in tide_rings:
		if is_instance_valid(r.get("mesh")):
			r["mesh"].queue_free()
	tide_rings.clear()
	for c in canisters:
		if is_instance_valid(c.get("node")):
			c["node"].queue_free()
	canisters.clear()
	for s in egg_sacs:
		if is_instance_valid(s.get("node")):
			s["node"].queue_free()
	egg_sacs.clear()
	_clear_eye_visual()
	eye_active = false
	eye_hp = 0.0
	eye_timer = 0.0
	eye_reopen_timer = 0.0
	_eye_boss_ref = null
	_san_drain_accum = 0.0
	_eye_closing_warned = false
	_eye_reopen_warned = false
	_eye_gaze_locked = false
	_eye_tether_cd = 0.0
	_eye_wake_ramp = 0.0
	_tide_hint_cd = 0.0


## 预热三件首次生成才 load 的机关 GLB（罐体/卵囊/沉眠之眼）。
func warmup_assets(_arena: CombatArena) -> void:
	if _warmup_root == null or not is_instance_valid(_warmup_root):
		_warmup_root = Node3D.new()
		_warmup_root.name = "WarmupMechanics"
		add_child(_warmup_root)
	AssetLibrary.add_model(_warmup_root, CANISTER_GLB_PATH, Vector3(-0.8, 0.0, 0.0), CANISTER_GLB_SCALE)
	AssetLibrary.add_model(_warmup_root, EGG_SAC_GLB_PATH, Vector3(0.0, 0.0, 0.0), EGG_SAC_GLB_SCALE)
	AssetLibrary.add_model(_warmup_root, EYE_GLB_PATH, Vector3(0.8, 0.0, 0.0), EYE_GLB_SCALE)


func clear_warmup_assets() -> void:
	if _warmup_root != null and is_instance_valid(_warmup_root):
		_warmup_root.queue_free()
	_warmup_root = null


func on_wave_start(wave_num: int, arena: CombatArena) -> void:
	# Refresh 2 kickable canisters at the start of every wave (keep total capped at 2)
	for c in canisters:
		if is_instance_valid(c.get("node")):
			c["node"].queue_free()
	canisters.clear()
	var spots: Array[Vector2] = [
		Vector2(-320.0 + randf_range(-40.0, 40.0), 150.0 + randf_range(-40.0, 40.0)),
		Vector2(320.0 + randf_range(-40.0, 40.0), -150.0 + randf_range(-40.0, 40.0)),
	]
	for sp in spots:
		var safe_p: Vector2 = arena.stage.resolve_obstacle_push(sp, 28.0) if arena.stage != null else sp
		spawn_canister(safe_p)
	if wave_num == 3:
		tide_cooldown = _tide_interval


func spawn_canister(pos: Vector2) -> Dictionary:
	var root := Node3D.new()
	root.position = Arena3DStage.to_world(pos, 0.0)
	var body: Node3D = AssetLibrary.add_model(root, CANISTER_GLB_PATH, Vector3.ZERO, CANISTER_GLB_SCALE)
	if body == null:
		body = _add_canister_fallback(root)
	add_child(root)

	var entry: Dictionary = {
		"pos2d": pos,
		"radius": 22.0,
		"launched": false,
		"vel": Vector2.ZERO,
		"launch_timer": 0.0,
		"node": root,
		"body": body,
	}
	canisters.append(entry)
	return entry


## GLB 缺失时的几何回退：圆柱罐体 + 青色环；返回罐体节点。
func _add_canister_fallback(root: Node3D) -> Node3D:
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.24
	cyl.height = 0.68
	body.mesh = cyl
	body.position = Vector3(0.0, 0.34, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.65, 0.26, 0.08, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.52, 0.14, 1.0)
	mat.emission_energy_multiplier = 0.3
	mat.metallic = 0.6
	mat.roughness = 0.3
	body.material_override = mat
	root.add_child(body)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.30
	tm.outer_radius = 0.38
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.14, 1.0)
	ring.position = Vector3(0.0, 0.05, 0.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.0, 0.96, 1.0, 0.88) * 2.2
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring.material_override = rmat
	root.add_child(ring)
	return body


func spawn_egg_sac(pos: Vector2) -> Dictionary:
	var root := Node3D.new()
	root.position = Arena3DStage.to_world(pos, 0.0)
	add_child(root)
	var model := AssetLibrary.add_model(root, EGG_SAC_GLB_PATH, Vector3.ZERO, EGG_SAC_GLB_SCALE)
	if model != null:
		return _register_egg_sac(root, model, pos)
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.32
	sp.height = 0.56
	orb.mesh = sp
	orb.position = Vector3(0.0, 0.28, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.12, 0.52, 0.2, 1.0)
	mat.emission_enabled = true
	mat.emission = GameData.COLOR_ABYSS_GREEN
	mat.emission_energy_multiplier = 0.3
	mat.roughness = 0.35
	orb.material_override = mat
	root.add_child(orb)
	return _register_egg_sac(root, orb, pos)


## 卵囊注册：几何回退与 GLB 共用同一份数据与脉冲动画。
func _register_egg_sac(root: Node3D, visual: Node3D, pos: Vector2) -> Dictionary:
	var sac: Dictionary = {
		"pos2d": pos,
		"radius": 22.0,
		"hp": 30.0,
		"max_hp": 30.0,
		"timer": 4.2,
		"node": root,
		"orb": visual,
	}
	egg_sacs.append(sac)
	return sac


func on_boss_phase_changed(phase: int, boss: EnemyActor, arena: CombatArena) -> void:
	if phase != 2:
		return
	_eye_boss_ref = weakref(boss)
	# 转幕无敌进行中时睁眼属于「第二幕演出」的一部分，横幅交给幕表，避免两条横幅互相顶掉。
	var invuln: Variant = boss.get("phase_invuln_timer") if boss != null else null
	var in_act_shift: bool = invuln != null and float(invuln) > 0.0
	_open_slumbering_eye(boss, arena, not in_act_shift)


## 幕推进：横幅、弱点开关与井潮节奏的唯一入口（视觉切相不再各自发横幅）。
func on_boss_act_changed(act: int, def: Dictionary, boss: EnemyActor, arena: CombatArena) -> void:
	var banner: String = str(def.get("banner", ""))
	var accent: Color = def.get("accent", GameData.COLOR_ABYSS_PURPLE)
	if banner != "":
		arena.banner_requested.emit(banner, accent)
	_tide_interval = float(def.get("tide_interval", _tide_interval))
	tide_cooldown = minf(tide_cooldown, _tide_interval)
	if bool(def.get("eye_enabled", false)):
		_eye_boss_ref = weakref(boss)
		_open_slumbering_eye(boss, arena, false)
	elif act >= Ch1BossActs.ACT_COUNT:
		_retire_eye(arena)


## 睁眼：在 boss 的转幕无敌窗口里从眼睑缝里慢慢张开（`eye_open_progress`），
## 所以「无敌演出」和「眼睛醒来」是同一段节拍，不会先凭空出现一颗满状态眼球。
func _open_slumbering_eye(boss: EnemyActor, arena: CombatArena, announce: bool = true) -> void:
	if _eye_retired or eye_active or not is_instance_valid(boss) or boss.hp <= 0.0:
		return
	eye_active = true
	eye_max_hp = 420.0
	eye_hp = eye_max_hp
	eye_timer = 12.0
	eye_reopen_timer = 26.0
	eye_pos2d = boss.pos2d + Vector2(0.0, -44.0)
	_eye_closing_warned = false
	_eye_reopen_warned = false
	_eye_gaze_locked = false
	_eye_tether_cd = 0.0
	_eye_wake_ramp = EYE_WAKE_RAMP
	_san_drain_accum = 0.0
	_build_eye_visual()
	if is_instance_valid(_eye_mesh):
		_eye_mesh.scale = Vector3.ONE * EYE_CLOSED_SCALE
	if arena == null:
		return
	if announce:
		arena.banner_requested.emit("◎ 拉莱耶凝视：背身撤离断侵蚀 · 击破「沉眠之眼」重创首领！", GameData.COLOR_ABYSS_GREEN)
	if arena.vfx != null:
		arena.vfx.spawn_ring(eye_pos2d, 14.0, 140.0, GameData.COLOR_ABYSS_GREEN, 0.38, 4.5)
		arena.vfx.spawn_text(eye_pos2d + Vector2(0.0, -26.0), "眼睑掀开…", GameData.COLOR_ABYSS_GREEN, true)


## 弱点关闭：本场战斗不再重开，避免第三幕又长出眼睛。
## 第三幕是「永久熄灭」，和 12s 到期的自然闭合要给两套不同的收尾表现。
func _retire_eye(arena: CombatArena) -> void:
	var was_open: bool = eye_active
	_eye_retired = true
	eye_active = false
	_clear_eye_visual()
	_eye_gaze_locked = false
	if not was_open:
		return
	AudioSfx.play("stagger_break", 0.05, 0.4)
	if arena != null and arena.vfx != null:
		arena.vfx.spawn_ring(eye_pos2d, 92.0, 12.0, GameData.COLOR_ABYSS_CRIMSON, 0.34, 4.2)
		arena.vfx.spawn_glitch_cubes(eye_pos2d, GameData.COLOR_ABYSS_CRIMSON, 10)
		arena.vfx.spawn_text(eye_pos2d + Vector2(0.0, -24.0), "★ 沉眠之眼被深渊吞没 · 永久熄灭", GameData.COLOR_ABYSS_CRIMSON, true)


func _build_eye_visual() -> void:
	_clear_eye_visual()
	var eye_world: Vector3 = Arena3DStage.to_world(eye_pos2d, EYE_HEIGHT)
	_eye_mesh = Node3D.new()
	_eye_mesh.position = eye_world
	var inst: Node3D = AssetLibrary.add_model(_eye_mesh, EYE_GLB_PATH, Vector3.ZERO, EYE_GLB_SCALE)
	if inst == null:
		_add_eye_fallback(_eye_mesh)
	add_child(_eye_mesh)

	_eye_ring = Node3D.new()
	var ring_mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.62
	tm.outer_radius = 0.72
	ring_mi.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.55, 0.08, 0.65, 0.7)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mi.material_override = rmat
	_eye_ring.add_child(ring_mi)
	_eye_ring.position = eye_world
	_eye_ring_mat = rmat
	add_child(_eye_ring)


## GLB 缺失时的几何回退：球体眼球 + 瞳孔。
func _add_eye_fallback(parent: Node3D) -> void:
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.46
	sp.height = 0.92
	orb.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.3, 0.7, 0.12, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.55, 1.0, 0.18, 1.0)
	mat.emission_energy_multiplier = 0.3
	orb.material_override = mat
	parent.add_child(orb)
	var pupil := MeshInstance3D.new()
	var pupil_shape := SphereMesh.new()
	pupil_shape.radius = 0.19
	pupil_shape.height = 0.65
	pupil.mesh = pupil_shape
	pupil.position = Vector3(0.0, 0.05, 0.34)
	var pupil_mat := StandardMaterial3D.new()
	pupil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pupil_mat.albedo_color = Color(0.02, 0.01, 0.04)
	pupil.material_override = pupil_mat
	parent.add_child(pupil)


func _clear_eye_visual() -> void:
	if is_instance_valid(_eye_mesh):
		_eye_mesh.queue_free()
	_eye_mesh = null
	if is_instance_valid(_eye_ring):
		_eye_ring.queue_free()
	_eye_ring = null
	_eye_ring_mat = null


func trigger_dream_tide(arena: CombatArena) -> Dictionary:
	if arena.coach != null:
		arena.coach.notice_pit_surge()
	var ring_mesh := MeshInstance3D.new()
	var wave_shader := load("res://shaders/dream_tide_wave.gdshader") as Shader
	var shader_mat: ShaderMaterial = null
	if wave_shader != null:
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.0, 2.0)
		ring_mesh.mesh = pm
		ring_mesh.position = Vector3(0.0, 0.14, 0.0)
		shader_mat = ShaderMaterial.new()
		shader_mat.shader = wave_shader
		shader_mat.set_shader_parameter("time_sec", _time)
		shader_mat.set_shader_parameter("fade_alpha", 1.0)
		ring_mesh.material_override = shader_mat
	else:
		var tm := TorusMesh.new()
		tm.inner_radius = 0.94
		tm.outer_radius = 1.0
		tm.rings = 48
		tm.ring_segments = 6
		ring_mesh.mesh = tm
		ring_mesh.position = Vector3(0.0, 0.12, 0.0)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.12, 0.75, 0.42, 0.70)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ring_mesh.material_override = mat
	ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring_mesh)
	var r_entry: Dictionary = {
		"radius": 80.0,
		"max_radius": 660.0,
		"speed": 240.0,
		"thickness": 24.0,
		"hit_player": false,
		"mesh": ring_mesh,
		"shader_mat": shader_mat,
	}
	tide_rings.append(r_entry)
	if arena != null and arena.vfx != null:
		arena.vfx.spawn_ring(Vector2.ZERO, 60.0, 180.0, Color(0.32, 0.98, 0.66, 1.0), 0.35, 4.0)
	AudioSfx.play("boss_alarm", 0.05, -4.0)
	return r_entry


func step(delta: float, arena: CombatArena) -> void:
	_time += delta
	_tide_hint_cd = maxf(0.0, _tide_hint_cd - delta)
	var in_combat: bool = arena.director.state in [RunDirector.StageState.COMBAT, RunDirector.StageState.BOSS_FIGHT]

	# 1. Dream Tide cadence (Wave 3+)
	if in_combat and arena.director.wave_number >= 3:
		if tide_telegraph_timer > 0.0:
			tide_telegraph_timer -= delta
			if tide_telegraph_timer <= 0.0:
				trigger_dream_tide(arena)
				tide_cooldown = _tide_interval
		else:
			tide_cooldown -= delta
			if tide_cooldown <= 0.0:
				tide_telegraph_timer = 1.2
				if arena.vfx != null:
					arena.vfx.spawn_ring(Vector2.ZERO, 20.0, 140.0, GameData.COLOR_ABYSS_PURPLE, 1.15, 5.0)
					# 第三幕井潮 3.6s 一次：完整教学句 12s 才重复一次，其余只留环形预警。
					if _tide_hint_cd <= 0.0:
						_tide_hint_cd = TIDE_HINT_INTERVAL
						arena.vfx.spawn_text(Vector2(0.0, -40.0), "≈ 深海梦境潮汐涌动！([K] 穿环 / 掩体规避)", Color(0.36, 1.0, 0.72), true)

	for i in range(tide_rings.size() - 1, -1, -1):
		var r: Dictionary = tide_rings[i]
		r.radius = float(r.radius) + float(r.speed) * delta
		if is_instance_valid(r.get("mesh")):
			var sm: ShaderMaterial = r.get("shader_mat", null) as ShaderMaterial
			if sm != null:
				var r_world: float = (float(r.radius) + 12.0) * S / 0.955
				r["mesh"].scale = Vector3(r_world, 1.0, r_world)
				var life_ratio: float = clampf(float(r.radius) / maxf(float(r.max_radius), 1.0), 0.0, 1.0)
				var fade: float = 1.0 - smoothstep(0.78, 1.0, life_ratio)
				sm.set_shader_parameter("time_sec", _time)
				sm.set_shader_parameter("fade_alpha", fade)
			else:
				var ring_shape: TorusMesh = r["mesh"].mesh as TorusMesh
				ring_shape.inner_radius = maxf(0.01, (float(r.radius) - 12.0) * S)
				ring_shape.outer_radius = (float(r.radius) + 12.0) * S
				r["mesh"].scale = Vector3(1.0, 0.16, 1.0)
		if not bool(r.hit_player) and arena.player != null and not arena.player.is_dead():
			var p_pos: Vector2 = arena.player.pos2d
			var p_dist: float = p_pos.length()
			if absf(p_dist - float(r.radius)) <= float(r.thickness) * 0.5 + arena.player.radius:
				var shielded: bool = arena.stage != null and bool(arena.stage.raycast_walls(Vector2.ZERO, p_pos, 8.0).get("hit", false))
				if not shielded:
					r.hit_player = true
					if arena.player.is_dashing():
						arena.player.try_perfect_dodge(arena)
					else:
						var push_d: Vector2 = p_pos.normalized() if p_dist > 1.0 else Vector2.DOWN
						var prior_san: float = arena.player.san
						if arena.player.take_damage(16.0, arena, false, null, push_d):
							arena.player.modify_san(prior_san - 8.0 - arena.player.san)
						arena.player.pos2d += push_d * 28.0
						if arena.vfx != null:
							arena.vfx.spawn_text(p_pos + Vector2(0, -32), "梦境潮汐 -8 理智！", Color(0.36, 1.0, 0.72), true)
		if float(r.radius) >= float(r.max_radius):
			if is_instance_valid(r.get("mesh")):
				r["mesh"].queue_free()
			tide_rings.remove_at(i)

	# 2. Launched Canisters
	for i in range(canisters.size() - 1, -1, -1):
		var c: Dictionary = canisters[i]
		if not bool(c.launched):
			if is_instance_valid(c.get("node")):
				c["node"].rotation.y += delta * 1.4
			continue
		c.launch_timer = float(c.launch_timer) - delta
		c.pos2d = (c.pos2d as Vector2) + (c.vel as Vector2) * delta
		if is_instance_valid(c.get("node")):
			c["node"].position = Arena3DStage.to_world(c.pos2d, 0.0)
			c["node"].rotation.y += delta * 16.0
		var hit_something: bool = float(c.launch_timer) <= 0.0
		var cur_half: Vector2 = arena.stage.current_half_size if arena.stage != null else GameData.ARENA_HALF_SIZE
		if absf(c.pos2d.x) >= cur_half.x - 24.0 or absf(c.pos2d.y) >= cur_half.y - 24.0:
			hit_something = true
		elif arena.stage != null and arena.stage.point_in_wall(c.pos2d, 18.0):
			hit_something = true
		else:
			for e in arena._enemies:
				if is_instance_valid(e) and e.hp > 0.0 and e.pos2d.distance_to(c.pos2d) <= e.radius + 26.0:
					hit_something = true
					break
		if hit_something:
			_detonate_canister(i, arena)

	# 3. Star-Spawn Egg Sacs
	for i in range(egg_sacs.size() - 1, -1, -1):
		var sac: Dictionary = egg_sacs[i]
		sac.timer = float(sac.timer) - delta
		if is_instance_valid(sac.get("orb")):
			var pulse: float = 1.0 + 0.18 * sin(_time * (16.0 if float(sac.timer) < 1.5 else 8.0))
			sac["orb"].scale = Vector3(pulse, pulse, pulse)
		if float(sac.timer) <= 0.0:
			var hatch_pos: Vector2 = sac.pos2d
			if is_instance_valid(sac.get("node")):
				sac["node"].queue_free()
			egg_sacs.remove_at(i)
			if arena.vfx != null:
				arena.vfx.spawn_explosion(hatch_pos, 72.0, GameData.COLOR_ABYSS_GREEN, false, 6)
				arena.vfx.spawn_text(hatch_pos + Vector2(0, -28), "卵囊孵化！", GameData.COLOR_ABYSS_GREEN, true)
			for k in range(2):
				var off := Vector2.from_angle(float(k) * PI + randf() * 0.6) * 28.0
				arena._spawn_enemy("spawn_larva", hatch_pos + off, arena.director.get_wave_difficulty())

	# 4. Boss Phase 2 Slumbering Eye
	_eye_tether_cd = maxf(0.0, _eye_tether_cd - delta)
	if _eye_boss_ref != null:
		var boss: EnemyActor = _eye_boss_ref.get_ref() as EnemyActor
		if boss == null or not is_instance_valid(boss) or boss.hp <= 0.0:
			eye_active = false
			_clear_eye_visual()
			_eye_boss_ref = null
			_eye_gaze_locked = false
		elif eye_active:
			# 表现永远跟着 boss：眼睛在无敌窗口里也在睁眼、也在跟着位移。
			_sync_eye_visuals(boss, delta)
			if boss.is_damage_immune():
				return
			eye_reopen_timer -= delta
			eye_timer -= delta
			_step_eye_gaze(delta, boss, arena)
			_step_eye_closing_cue(arena)
			if eye_timer <= 0.0:
				_close_eye(arena)
		else:
			eye_reopen_timer -= delta
			_step_eye_reopen_cue(boss, arena)
			if eye_reopen_timer <= 0.0:
				_open_slumbering_eye(boss, arena)


## 睁眼进度：转幕无敌窗口就是「眼睑掀开」的长度；没有无敌（如开局狂怒）就直接是睁开的。
func eye_open_progress(boss: EnemyActor) -> float:
	if boss == null or not is_instance_valid(boss):
		return 1.0
	var invuln: Variant = boss.get("phase_invuln_timer")
	if invuln == null:
		return 1.0
	return clampf(1.0 - float(invuln) / maxf(Ch1BossActs.PHASE_SHIFT_INVULN_SEC, 0.01), 0.0, 1.0)


## 眼睑/旋转环的每帧表现：睁眼缩放、闭合前颤缩、金→红预警配色。
func _sync_eye_visuals(boss: EnemyActor, delta: float) -> void:
	eye_pos2d = boss.pos2d + Vector2(0.0, -44.0)
	var open: float = eye_open_progress(boss)
	if _eye_wake_ramp > 0.0:
		_eye_wake_ramp = maxf(0.0, _eye_wake_ramp - delta)
		open = minf(open, 1.0 - _eye_wake_ramp / EYE_WAKE_RAMP)
	var closing: float = 1.0 - clampf(eye_timer / maxf(EYE_CLOSING_WARN_SEC, 0.01), 0.0, 1.0)
	var lid: float = lerpf(1.0, 0.40, smoothstep(0.0, 1.0, closing))
	var blink: float = 1.0
	if eye_timer <= EYE_CLOSING_WARN_SEC:
		blink = 0.86 + 0.14 * absf(sin(_time * 14.0))
	if is_instance_valid(_eye_mesh):
		var scale_v: float = lerpf(EYE_CLOSED_SCALE, 1.0, open) * blink
		_eye_mesh.scale = Vector3(scale_v, scale_v * lid, scale_v)
		_eye_mesh.position = Arena3DStage.to_world(eye_pos2d, EYE_HEIGHT - (1.0 - open) * 0.55 + sin(_time * 4.5) * 0.12)
		_eye_mesh.rotation.y = 0.0
	if not is_instance_valid(_eye_ring):
		return
	_eye_ring.position = _eye_mesh.position if is_instance_valid(_eye_mesh) else Arena3DStage.to_world(eye_pos2d, EYE_HEIGHT)
	_eye_ring.rotation.x = _time * 2.8
	_eye_ring.rotation.z = _time * 1.9
	if _eye_ring_mat != null:
		_eye_ring_mat.albedo_color = _eye_ring_color(open)


func _eye_ring_color(open: float) -> Color:
	var col: Color = Color(0.55, 0.08, 0.65, 0.70).lerp(GameData.COLOR_ABYSS_GREEN, 1.0 - open)
	var alpha: float = 0.70 * lerpf(0.35, 1.0, open)
	if eye_timer <= EYE_CLOSING_WARN_SEC:
		var urgent: float = 1.0 - clampf(eye_timer / EYE_CLOSING_WARN_SEC, 0.0, 1.0)
		col = col.lerp(GameData.COLOR_GOLD, urgent)
		alpha *= 0.55 + 0.45 * absf(sin(_time * 14.0))
	return Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0))


## 凝视侵蚀：人员朝向 boss 时每秒 -7 理智。反馈三件套：
## 锁定那一下响一次（含世界环）、眼前持续一条绿色视线、数字每 1.2s 才跳一次。
func _step_eye_gaze(delta: float, boss: EnemyActor, arena: CombatArena) -> void:
	if arena.player == null or arena.player.is_dead():
		_eye_gaze_locked = false
		return
	var to_boss: Vector2 = (boss.pos2d - arena.player.pos2d).normalized()
	var is_retreating: bool = arena.player.move_intent.dot(to_boss) < GAZE_RETREAT_DOT
	var gazing: bool = not is_retreating and arena.player.aim_dir.normalized().dot(to_boss) > GAZE_FACING_DOT
	if not gazing:
		_eye_gaze_locked = false
		if _san_drain_accum >= 0.35 and arena.vfx != null:
			arena.vfx.spawn_text(arena.player.pos2d + Vector2(0.0, -44.0), "背身脱离凝视", GameData.COLOR_CYBER_CYAN, false)
		_san_drain_accum = 0.0
		return
	arena.player.modify_san(-EYE_SAN_DRAIN_PER_SEC * delta)
	if _eye_tether_cd <= 0.0 and arena.vfx != null:
		_eye_tether_cd = GAZE_TETHER_INTERVAL * (2.0 if SaveManager.reduce_flash else 1.0)
		arena.vfx.spawn_arc_lightning(eye_pos2d, arena.player.pos2d, GameData.COLOR_ABYSS_GREEN, 5, 16.0, 0.18)
	if not _eye_gaze_locked:
		_eye_gaze_locked = true
		arena.add_shake(2.4)
		if arena.vfx != null:
			arena.vfx.spawn_ring(arena.player.pos2d, 10.0, 58.0, GameData.COLOR_ABYSS_GREEN, 0.28, 3.0)
			arena.vfx.spawn_text(arena.player.pos2d + Vector2(0.0, -52.0), "◎ 被凝视锁定 · 背身撤离断侵蚀", GameData.COLOR_ABYSS_GREEN, true)
	_san_drain_accum += delta
	if _san_drain_accum >= GAZE_CUE_INTERVAL:
		_san_drain_accum = 0.0
		arena.add_shake(1.8)
		if arena.vfx != null:
			arena.vfx.spawn_text(
				arena.player.pos2d + Vector2(0.0, -42.0),
				"凝视侵蚀 -%d 理智" % int(round(EYE_SAN_DRAIN_PER_SEC * GAZE_CUE_INTERVAL)),
				GameData.COLOR_ABYSS_GREEN,
				false
			)


## 即将闭合：2s 处只提示一次，配一圈收缩环，把「抓紧输出」的时间窗说清楚。
func _step_eye_closing_cue(arena: CombatArena) -> void:
	if _eye_closing_warned or eye_timer > EYE_CLOSING_WARN_SEC:
		return
	_eye_closing_warned = true
	AudioSfx.play("hazard_warn", 0.05, -6.0)
	if arena.vfx != null:
		arena.vfx.spawn_ring(eye_pos2d, 96.0, 34.0, GameData.COLOR_GOLD, 0.30, 3.4)
		arena.vfx.spawn_text(eye_pos2d + Vector2(0.0, -18.0), "◆ 眼睑闭合中 · 抓紧输出", GameData.COLOR_GOLD, true)


func _close_eye(arena: CombatArena) -> void:
	eye_active = false
	_eye_gaze_locked = false
	_san_drain_accum = 0.0
	_clear_eye_visual()
	if arena != null and arena.vfx != null:
		arena.vfx.spawn_ring(eye_pos2d, 70.0, 12.0, GameData.COLOR_ABYSS_GREEN, 0.26, 3.0)


## 再睁预警：眼睑开始颤一下再重开，不让 26s 后突然凭空出现一颗满状态眼球。
func _step_eye_reopen_cue(boss: EnemyActor, arena: CombatArena) -> void:
	if _eye_reopen_warned or eye_reopen_timer > EYE_REOPEN_WARN_SEC:
		return
	_eye_reopen_warned = true
	var at: Vector2 = boss.pos2d + Vector2(0.0, -44.0)
	if arena.vfx != null:
		arena.vfx.spawn_ring(at, 64.0, 16.0, GameData.COLOR_ABYSS_GREEN, 0.32, 3.6)
		arena.vfx.spawn_text(at + Vector2(0.0, -22.0), "◎ 眼睑在颤…沉眠之眼即将再睁", GameData.COLOR_ABYSS_GREEN, false)


func kick_canister(index: int, dir: Vector2, arena: CombatArena) -> bool:
	if index < 0 or index >= canisters.size():
		return false
	var c: Dictionary = canisters[index]
	if bool(c.launched):
		return false
	var launch_d: Vector2 = dir.normalized() if dir.length_squared() > 0.01 else Vector2.RIGHT
	# Subtle aim-assist toward enemy pack within +/-24 deg cone
	var best_d: float = 680.0
	for e in arena._enemies:
		if not is_instance_valid(e) or e.hp <= 0.0:
			continue
		var rel: Vector2 = e.pos2d - (c.pos2d as Vector2)
		var dist: float = rel.length()
		if dist > 16.0 and dist < best_d and launch_d.dot(rel / dist) >= 0.91:
			best_d = dist
			launch_d = rel / dist
	c.launched = true
	c.vel = launch_d * 760.0
	c.launch_timer = 0.65
	AudioSfx.play("shotgun", 0.08, -1.0)
	if arena.vfx != null:
		arena.vfx.spawn_ring(c.pos2d, 8.0, 56.0, GameData.COLOR_GOLD, 0.18, 3.0)
		arena.vfx.spawn_text(c.pos2d + Vector2(0, -30), "※ 压载罐轰飞！", GameData.COLOR_GOLD, true)
	return true


func _detonate_canister(index: int, arena: CombatArena) -> void:
	var c: Dictionary = canisters[index]
	var pos: Vector2 = c.pos2d
	if is_instance_valid(c.get("node")):
		c["node"].queue_free()
	canisters.remove_at(index)
	AudioSfx.play("explosion", 0.05, 1.5)
	arena.add_shake(12.0)
	arena.add_zoom_punch(0.032)
	if arena.vfx != null:
		arena.vfx.spawn_explosion(pos, 155.0, Color(1.0, 0.52, 0.12, 1.0), true, 12)
		arena.vfx.spawn_ring(pos, 14.0, 155.0, GameData.COLOR_GOLD, 0.32, 4.5)
		arena.vfx.spawn_text(pos + Vector2(0, -34), "压载爆破！+75 失衡", GameData.COLOR_GOLD, true)
	for j in range(arena._enemies.size() - 1, -1, -1):
		var e: EnemyActor = arena._enemies[j]
		if not is_instance_valid(e) or e.hp <= 0.0:
			continue
		if e.pos2d.distance_to(pos) <= 155.0 + e.radius:
			var push_d: Vector2 = (e.pos2d - pos).normalized() if e.pos2d.distance_squared_to(pos) > 1.0 else Vector2.RIGHT
			arena._apply_damage_to_enemy(e, 85.0, push_d, true, GameData.COLOR_GOLD, 75.0, 420.0, 0.35, true, false, CombatLedger.SOURCE_CANISTER)


func damage_egg_sac(index: int, dmg: float, arena: CombatArena) -> bool:
	if index < 0 or index >= egg_sacs.size():
		return false
	var sac: Dictionary = egg_sacs[index]
	sac.hp = float(sac.hp) - dmg
	if float(sac.hp) <= 0.0:
		var pos: Vector2 = sac.pos2d
		if is_instance_valid(sac.get("node")):
			sac["node"].queue_free()
		egg_sacs.remove_at(index)
		if arena.player != null:
			arena.player.add_sidearm_ammo(8.0)
			arena.player.add_xp(15)
		AudioSfx.play("kill", 0.1, -1.0)
		if arena.vfx != null:
			arena.vfx.spawn_burst(pos, GameData.COLOR_ABYSS_GREEN, 12, 120.0, 320.0, 4.0)
			arena.vfx.spawn_text(pos + Vector2(0, -26), "斩碎卵囊！爆破 +8 弹药", GameData.COLOR_CYBER_CYAN, false)
		# 场地连锁：破坏卵囊同时炸伤周围敌人，把「清卵囊」从单纯补弹变成清怪手段。
		const EGG_BURST_RADIUS := 125.0
		const EGG_BURST_STAGGER := 35.0
		var egg_burst_dmg: float = 48.0 * arena.player.get_effective_damage_mult()
		for j in range(arena._enemies.size() - 1, -1, -1):
			var nearby: EnemyActor = arena._enemies[j]
			if not is_instance_valid(nearby) or nearby.hp <= 0.0:
				continue
			var rel: Vector2 = nearby.pos2d - pos
			if rel.length() <= EGG_BURST_RADIUS + nearby.radius:
				var push_d: Vector2 = rel.normalized() if rel.length_squared() > 1.0 else Vector2.RIGHT
				arena._apply_damage_to_enemy(
					nearby, egg_burst_dmg, push_d * 1.8, false, GameData.COLOR_ABYSS_GREEN,
					EGG_BURST_STAGGER, -1.0, 0.0, false, false, CombatLedger.SOURCE_EGG_SAC
				)
		return true
	return false


func damage_slumbering_eye(dmg: float, arena: CombatArena) -> bool:
	if not eye_active or eye_hp <= 0.0:
		return false
	var boss: EnemyActor = _eye_boss_ref.get_ref() as EnemyActor if _eye_boss_ref != null else null
	if boss != null and is_instance_valid(boss) and boss.is_damage_immune():
		return false
	eye_hp -= dmg
	if arena.vfx != null:
		arena.vfx.spawn_impact_star(eye_pos2d, GameData.COLOR_GOLD, 1.1, 0.08, 1.55)
		arena.vfx.spawn_text(eye_pos2d, "◎ -%d" % int(round(dmg)), GameData.COLOR_GOLD, false)
	if eye_hp <= 0.0:
		_shatter_eye(arena, boss)
		return true
	return false


## 破眼回报：金白撕裂 → 顿帧 → -10% 生命 + 4.5s 倒地。
## 若这一下同时把首领推入第三幕，幕横幅（arena 刚发）才是主角，只补世界文字，避免两句话互相顶掉。
func _shatter_eye(arena: CombatArena, boss: EnemyActor) -> void:
	var chapter_boss: CthulhuBoss = boss as CthulhuBoss
	var act_index_before: int = chapter_boss.acts.index() if chapter_boss != null else 0
	eye_active = false
	_eye_gaze_locked = false
	_san_drain_accum = 0.0
	_clear_eye_visual()
	AudioSfx.play("stagger_break", 0.04, 2.0)
	arena.trigger_hitstop("execution")
	var impact: float = 0.95 * (1.0 if not SaveManager.reduce_flash else 0.55)
	arena.request_impact_frame(ImpactFrameRequest.new(impact, eye_pos2d, GameData.COLOR_GOLD))
	arena.add_shake(18.0)
	arena.add_zoom_punch(0.05)
	if arena.vfx != null:
		arena.vfx.spawn_burst(eye_pos2d, GameData.COLOR_GOLD, 18, 160.0, 420.0, 5.0)
		arena.vfx.spawn_ring(eye_pos2d, 22.0, 190.0, GameData.COLOR_GOLD, 0.40, 5.0)
		arena.vfx.spawn_ring(eye_pos2d, 10.0, 96.0, GameData.COLOR_ABYSS_GREEN, 0.30, 3.4)
		arena.vfx.spawn_glitch_cubes(eye_pos2d, GameData.COLOR_GOLD, 12)
	if boss == null or not is_instance_valid(boss) or boss.hp <= 0.0:
		return
	var chunk: float = boss.max_hp * 0.10
	var actual_chunk: float = minf(chunk, boss.hp)
	boss.hp = maxf(0.0, boss.hp - actual_chunk)
	arena.combat_ledger.record_damage(CombatLedger.SOURCE_BOSS_EYE, actual_chunk, true)
	boss.set_meta("last_damage_source", CombatLedger.SOURCE_BOSS_EYE)
	arena.boss_hp_updated.emit(boss.hp, boss.max_hp, boss._boss_phase)
	if boss.hp <= 0.0:
		arena._on_enemy_killed(boss)
		return
	boss.force_stagger(4.5)
	boss.on_damage_applied(arena)
	var act_shifted: bool = chapter_boss != null and chapter_boss.acts.index() != act_index_before
	if arena.vfx != null:
		arena.vfx.spawn_explosion(boss.pos2d, 175.0, GameData.COLOR_GOLD, true, 14)
		if act_shifted:
			arena.vfx.spawn_text(boss.pos2d + Vector2(0.0, -72.0), "★ 沉眠之眼击破 · 首领 -10% 生命 ★", GameData.COLOR_GOLD, true)
	if act_shifted:
		return
	arena.banner_requested.emit("★ 沉眠之眼击破！首领 -10% 生命并倒地 4.5 秒 ★", GameData.COLOR_GOLD)


func handle_melee_hit(origin: Vector2, dir: Vector2, radius: float, arc_rad: float, dmg: float, is_heavy_impact: bool, arena: CombatArena) -> int:
	var hits: int = 0
	var base_ang: float = dir.normalized().angle()
	var half_arc: float = arc_rad * 0.5
	if is_heavy_impact:
		for i in range(canisters.size() - 1, -1, -1):
			var c: Dictionary = canisters[i]
			if bool(c.launched):
				continue
			var rel: Vector2 = (c.pos2d as Vector2) - origin
			var d: float = rel.length()
			if d <= radius + float(c.radius):
				var ad: float = absf(wrapf(rel.angle() - base_ang, -PI, PI))
				if ad <= half_arc + 0.25 or d <= 44.0:
					kick_canister(i, dir, arena)
					hits += 1
	for i in range(egg_sacs.size() - 1, -1, -1):
		var sac: Dictionary = egg_sacs[i]
		var rel: Vector2 = (sac.pos2d as Vector2) - origin
		var d: float = rel.length()
		if d <= radius + float(sac.radius):
			var ad: float = absf(wrapf(rel.angle() - base_ang, -PI, PI))
			if ad <= half_arc + 0.25 or d <= 44.0:
				damage_egg_sac(i, dmg, arena)
				hits += 1
	if eye_active:
		var rel_e: Vector2 = eye_pos2d - origin
		if rel_e.length() <= radius + 64.0 and absf(wrapf(rel_e.angle() - base_ang, -PI, PI)) <= half_arc + 0.25:
			if damage_slumbering_eye(dmg, arena):
				hits += 1
	return hits


func handle_point_hit(pos: Vector2, hit_r: float, dmg: float, dir: Vector2, is_heavy_impact: bool, arena: CombatArena) -> bool:
	if is_heavy_impact:
		for i in range(canisters.size() - 1, -1, -1):
			var c: Dictionary = canisters[i]
			if not bool(c.launched) and (c.pos2d as Vector2).distance_to(pos) <= float(c.radius) + hit_r:
				kick_canister(i, dir, arena)
				return true
	for i in range(egg_sacs.size() - 1, -1, -1):
		var sac: Dictionary = egg_sacs[i]
		if (sac.pos2d as Vector2).distance_to(pos) <= float(sac.radius) + hit_r:
			damage_egg_sac(i, dmg, arena)
			return true
	if eye_active and eye_pos2d.distance_to(pos) <= 46.0 + hit_r:
		return damage_slumbering_eye(dmg, arena)
	return false


func handle_beam_hit(origin: Vector2, dir: Vector2, length: float, width: float, dmg: float, is_heavy_impact: bool, arena: CombatArena) -> int:
	var end: Vector2 = origin + dir.normalized() * length
	var hits: int = 0
	var pad: float = width * 0.5
	if is_heavy_impact:
		for i in range(canisters.size() - 1, -1, -1):
			var c: Dictionary = canisters[i]
			if bool(c.launched):
				continue
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(c.pos2d, origin, end)
			if (c.pos2d as Vector2).distance_to(closest) <= float(c.radius) + pad:
				kick_canister(i, dir, arena)
				hits += 1
	for i in range(egg_sacs.size() - 1, -1, -1):
		var sac: Dictionary = egg_sacs[i]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(sac.pos2d, origin, end)
		if (sac.pos2d as Vector2).distance_to(closest) <= float(sac.radius) + pad:
			damage_egg_sac(i, dmg, arena)
			hits += 1
	if eye_active:
		var closest_e: Vector2 = Geometry2D.get_closest_point_to_segment(eye_pos2d, origin, end)
		if eye_pos2d.distance_to(closest_e) <= 48.0 + pad:
			if damage_slumbering_eye(dmg, arena):
				hits += 1

	return hits


func on_enemy_killed(e: EnemyActor, _arena: CombatArena) -> void:
	if e.enemy_id == "star_spawn_brood":
		spawn_egg_sac(e.pos2d)


func is_wave_clear_blocked() -> bool:
	return not egg_sacs.is_empty()
