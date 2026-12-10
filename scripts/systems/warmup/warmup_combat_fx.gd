class_name WarmupCombatFx
extends WarmupStep

## 弹幕 / 危害区 / VFX 各自持有私有 ShaderMaterial，第一次绘制时才编译。
## 这里各生成一份并推进一帧，随后整体清空。

var _arena: CombatArena = null


func label() -> String:
	return "预热弹幕与特效"


func prepare(arena: CombatArena) -> void:
	_arena = arena
	var root := _root_under(arena.warmup_root(), "WarmupFx")
	_spawn_projectile(root, Vector2(-120.0, 0.0), Vector2.RIGHT, true, "pulse")
	_spawn_projectile(root, Vector2(120.0, 0.0), Vector2.LEFT, false, "eyeball_bolt")
	_spawn_projectile(root, Vector2(0.0, -120.0), Vector2.DOWN, false, "reaper_crescent")
	_spawn_projectile(root, Vector2(0.0, 120.0), Vector2.UP, false, "eldritch_orb")
	_spawn_hazard(root)

	var vfx: Vfx3DLayer = arena.vfx
	vfx.spawn_ring(Vector2.ZERO, 8.0, 90.0, GameData.COLOR_CYBER_CYAN, 0.30, 3.0)
	vfx.spawn_explosion(Vector2(-60.0, 60.0), 90.0, GameData.COLOR_ABYSS_CRIMSON, false, 6)
	vfx.spawn_beam(Vector2(-150.0, 0.0), Vector2(150.0, 0.0), GameData.COLOR_CYBER_CYAN, 12.0, 0.30)
	vfx.spawn_slash_arc(Vector2(60.0, -60.0), 0.0, 90.0, 1.8, 1.0, GameData.COLOR_CYBER_CYAN)
	vfx.spawn_muzzle_flash_typed(Vector2.ZERO, Vector2.RIGHT, GameData.COLOR_CYBER_CYAN, "shotgun")
	vfx.spawn_vertical_ring(Vector2.ZERO, Vector2.RIGHT, 6.0, 44.0, GameData.COLOR_CYBER_CYAN, 0.16)
	vfx.spawn_arc_lightning(Vector2(-80.0, 0.0), Vector2(80.0, 0.0), GameData.COLOR_CYBER_CYAN, 6, 16.0, 0.22)
	# 斩杀链专属：交叉斩线 / 命中星爆 / 灼烧坑（Decal 首次使用最贵，实测首次斩杀 2.2s）
	vfx.spawn_cross_cut(Vector2(20.0, 20.0), 0.6, GameData.COLOR_GOLD)
	vfx.spawn_cross_cut(Vector2(-20.0, -20.0), -0.6, GameData.COLOR_CYBER_MAGENTA)
	vfx.spawn_impact_star(Vector2(-20.0, 20.0), GameData.COLOR_GOLD, 1.85, 0.12)
	vfx.spawn_glitch_cubes(Vector2.ZERO, GameData.COLOR_CYBER_CYAN, 14)
	vfx.spawn_scorch_crater(Vector2(60.0, 60.0), 108.0 * 1.80)
	vfx.spawn_decal(Vector2(-60.0, 60.0), GameData.COLOR_ABYSS_CRIMSON, 26.0)
	vfx.spawn_text(Vector2(0.0, -70.0), "斩杀！瞬闪连斩", GameData.COLOR_GOLD, true)
	vfx.spawn_text(Vector2(0.0, -90.0), "连锁斩杀 ×3！！", GameData.COLOR_GOLD, true)
	# 掉落物三种材质各自一套（XP 晶体 / 医疗箱 / 理智安瓿），首次击杀才绘制。
	_spawn_pickup(root, Vector2(-150.0, 40.0), PickupItem.KIND_XP)
	_spawn_pickup(root, Vector2(-110.0, 40.0), PickupItem.KIND_HP)
	_spawn_pickup(root, Vector2(-70.0, 40.0), PickupItem.KIND_SAN)
	# 文字/精灵类特效只在 step_vfx 里实例化，推进一小步确保它们也进渲染队列。
	vfx.step_vfx(0.016, Vector2.ZERO)


func release() -> void:
	super.release()
	if _arena != null and is_instance_valid(_arena.vfx):
		_arena.vfx.clear_all()
	_arena = null


func _spawn_projectile(root: Node3D, pos: Vector2, dir: Vector2, is_player: bool, style: String) -> void:
	var color: Color = GameData.COLOR_CYBER_CYAN if is_player else GameData.COLOR_ABYSS_CRIMSON
	var pr := Projectile.new()
	pr.setup(pos, dir, 620.0, 10.0, color, is_player, 6.0, 0, 0.4, false, 0.0, 8.0, false, style)
	pr.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(pr)


func _spawn_pickup(root: Node3D, pos: Vector2, kind: String) -> void:
	var pickup := PickupItem.new()
	pickup.setup(pos, kind, 18.0)
	pickup.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(pickup)


func _spawn_hazard(root: Node3D) -> void:
	var hz := HazardZone.new()
	hz.setup(Vector2(-140.0, 90.0), 70.0, 10.0, 1.0, GameData.COLOR_ABYSS_CRIMSON)
	hz.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(hz)
