class_name WarmupStep
extends RefCounted

## 启动预热的一步：`prepare()` 在相机可视区内建出内容，调用方渲染一帧，
## 让 shader pipeline / 贴图上传 / 整曲解码在主线程上完成，然后 `release()` 释放。
## 预热发生在加载遮罩之后，用户看不到这些临时实体。

var _root: Node3D = null


func label() -> String:
	return ""


func prepare(_arena: CombatArena) -> void:
	pass


func release() -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = null


func _root_under(parent: Node3D, node_name: String) -> Node3D:
	if _root == null or not is_instance_valid(_root):
		_root = Node3D.new()
		_root.name = node_name
		parent.add_child(_root)
	return _root
