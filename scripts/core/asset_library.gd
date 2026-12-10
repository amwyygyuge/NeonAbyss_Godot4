class_name AssetLibrary
extends RefCounted

## 资产缺失兜底的统一入口。
##
## 美术资产由 `docs/ART_ASSET_REQUESTS.md` 的流水线落盘，代码必须先跑起来：
## 这里对缺失资产一律返回 null，调用方保留几何/贴图回退。禁止在此生成或下载美术。

static func texture_or_null(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## `load()` 只提供弱缓存：最后一个实例释放后场景会被回收，下次重新解析 GLB
## （Web 实测 136-236ms/次，渡次奖励底座/机关每次重建都会中招）。
## 这里持有 PackedScene 强引用，让重建稳定落在 1-4ms。
static var _scene_cache: Dictionary = {}


static func model_or_null(path: String, uniform_scale: float = 1.0) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = _scene_cache.get(path, null) as PackedScene
	if scene == null:
		scene = load(path) as PackedScene
		if scene == null:
			return null
		_scene_cache[path] = scene
	var inst := scene.instantiate() as Node3D
	if inst != null:
		inst.scale = Vector3.ONE * uniform_scale
	return inst


## 实例化到父节点；资产缺失返回 null，调用方自行决定几何回退。
static func add_model(parent: Node3D, path: String, pos: Vector3, uniform_scale: float = 1.0) -> Node3D:
	var inst := model_or_null(path, uniform_scale)
	if inst == null:
		return null
	inst.position = pos
	parent.add_child(inst)
	return inst


static func emissive_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.25
	mat.metallic = 0.4
	return mat


## GLB 根节点是 Node3D，投影开关要逐层下发给真正的 MeshInstance3D。
static func enable_mesh_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child in node.get_children():
		enable_mesh_shadows(child)
