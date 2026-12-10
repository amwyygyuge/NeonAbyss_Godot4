class_name ImpactFrameRequest
extends RefCounted

## 一次强冲击帧请求：强度、命中点（世界 2D 坐标）与通道色。
## 不可变值对象：触发方构造，屏幕反馈层只读取，避免把三个字段到处透传。

var strength: float = 0.0
var world_pos: Vector2 = Vector2.ZERO
var color: Color = Color.WHITE


func _init(p_strength: float, p_world_pos: Vector2, p_color: Color) -> void:
	strength = clampf(p_strength, 0.0, 1.0)
	world_pos = p_world_pos
	color = p_color
