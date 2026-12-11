class_name WarmupStageProps
extends WarmupStep

## 章节机关 GLB（投掷罐 / 卵囊 / 沉眠之眼）在战役中首次生成时才 load+实例化，
## 实测 ~230ms。预热在章节插件自己的临时根下建一次，之后正式生成只走实例化。

var _arena: CombatArena = null


func label() -> String:
	return "预热章节机关"


func prepare(arena: CombatArena) -> void:
	_arena = arena
	# 奖励底座 / 出口门 GLB 在渡次开始时首次实例化会冷解析（实测 256ms）；
	# 连同章节机关一起在加载阶段建一次，靠 AssetLibrary 的强引用缓存留住场景。
	var root := _root_under(arena.warmup_root(), "WarmupInteractables")
	AssetLibrary.add_model(root, RoomInteractable.PEDESTAL_MODEL_PATH, Vector3(-0.6, 0.0, 0.0))
	AssetLibrary.add_model(root, RoomInteractable.BLACK_MARKET_MODEL_PATH, Vector3(0.0, 0.68, 0.0), 0.78)
	AssetLibrary.add_model(root, RoomInteractable.GATE_MODEL_PATH, Vector3(0.6, 0.0, 0.0))
	arena.mechanics.warmup_assets(arena)


func release() -> void:
	super.release()
	if _arena != null:
		_arena.mechanics.clear_warmup_assets()
	_arena = null
