class_name HelipadLayout
extends StageLayout

## 第 1 章：雨夜高空停机坪 + 中央深渊收容井。
## 只做编排：具体几何仍由 `Arena3DStage` 的建造方法实现，行为与拆分前一致。


func build(stage: Arena3DStage, room: RoomData, theme: Dictionary) -> void:
	stage._build_helipad_floor_and_pit(room, theme)
	stage._build_modular_rooftop_parapet(room, theme)
	stage._build_3d_anchor_pillars(room, theme)
	stage._build_corner_beacon_towers_and_searchlights(room, theme)
	stage._build_rainy_cyberpunk_skyline_and_billboards(room, theme)
