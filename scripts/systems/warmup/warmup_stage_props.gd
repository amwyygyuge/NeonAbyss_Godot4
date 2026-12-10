class_name WarmupStageProps
extends WarmupStep

## 章节机关 GLB（投掷罐 / 卵囊 / 沉眠之眼）在战役中首次生成时才 load+实例化，
## 实测 ~230ms。预热在章节插件自己的临时根下建一次，之后正式生成只走实例化。

var _arena: CombatArena = null


func label() -> String:
	return "预热章节机关"


func prepare(arena: CombatArena) -> void:
	_arena = arena
	arena.mechanics.warmup_assets(arena)


func release() -> void:
	if _arena != null:
		_arena.mechanics.clear_warmup_assets()
	_arena = null
