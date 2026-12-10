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
	vfx.spawn_text(Vector2(0.0, -40.0), "预热", GameData.COLOR_CYBER_CYAN, true)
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


func _spawn_hazard(root: Node3D) -> void:
	var hz := HazardZone.new()
	hz.setup(Vector2(-140.0, 90.0), 70.0, 10.0, 1.0, GameData.COLOR_ABYSS_CRIMSON)
	hz.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(hz)
