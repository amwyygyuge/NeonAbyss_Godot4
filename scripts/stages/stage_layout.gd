class_name StageLayout
extends RefCounted

## 场地布局策略契约。
##
## `Arena3DStage.load_room()` 只负责环境光照、导航与道具，几何形态交给这里按
## `RoomData.landmark_type` 选出的布局实现搭建。新增章节 = 加一个子类 + 一行注册，
## 而不是在主舞台代码里堆 if 分支或换个主题色假装是新场景。

const LAYOUT_PATHS: Dictionary = {
	"sector09_pit_helipad": "res://scripts/stages/helipad_layout.gd",
	"carcosa_theater_stage": "res://scripts/stages/carcosa_theater_layout.gd",
}


static func for_landmark(landmark_type: String) -> StageLayout:
	var path: String = str(LAYOUT_PATHS.get(landmark_type, LAYOUT_PATHS["sector09_pit_helipad"]))
	var script_res: Script = load(path)
	if script_res == null:
		push_error("StageLayout: layout script missing for '%s'" % landmark_type)
		return StageLayout.new()
	return script_res.new() as StageLayout


func build(_stage: Arena3DStage, _room: RoomData, _theme: Dictionary) -> void:
	pass
