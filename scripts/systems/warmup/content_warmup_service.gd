class_name ContentWarmupService
extends RefCounted

## 把"内容首次出现才付的成本"从战斗/切场搬到加载阶段：
## 每步 prepare → 渲染一帧 → release，跨帧执行，避免单个长任务。

var _steps: Array[WarmupStep] = []


func _init(steps: Array[WarmupStep] = []) -> void:
	if steps.is_empty():
		_steps = default_steps()
	else:
		_steps = steps


static func default_steps() -> Array[WarmupStep]:
	var steps: Array[WarmupStep] = []
	steps.append(WarmupEnemyTypes.new())
	steps.append(WarmupStageProps.new())
	steps.append(WarmupCombatFx.new())
	return steps


func run(arena: CombatArena, on_progress: Callable = Callable()) -> void:
	var total: int = maxi(_steps.size(), 1)
	for idx in range(_steps.size()):
		var step: WarmupStep = _steps[idx]
		if on_progress.is_valid():
			on_progress.call(step.label(), float(idx) / float(total))
		step.prepare(arena)
		await arena.get_tree().process_frame
		step.release()
		await arena.get_tree().process_frame
	if on_progress.is_valid():
		on_progress.call("预热完成", 1.0)
