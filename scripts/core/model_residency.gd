class_name ModelResidency
extends Node3D

## 这些 GLB 的使用模式是“全部实例释放 → 渡次时再实例化”。在最后一个实例消失后，
## 首次重建要重新生成网格/材质（Web 实测 136–256ms，奖励底座每次波次结束都会中招）。
## 常驻一份不可见实例，保住其运行时资源，使后续实例化稳定在 1–4ms。
##
## 与 `AssetLibrary` 的 PackedScene 强引用缓存互补：前者防场景被回收，
## 这里防网格/材质等实例侧资源被重建。

const KEEP_ALIVE_PATHS: Array[String] = [
	"res://assets/models/prop_reward_pedestal.glb",
	"res://assets/models/prop_black_market.glb",
	"res://assets/models/prop_exit_gate.glb",
	"res://assets/models/prop_ballast_canister.glb",
	"res://assets/models/prop_egg_sac.glb",
	"res://assets/models/boss_sleeping_eye.glb",
	"res://assets/models/pickup_xp.glb",
	"res://assets/models/pickup_hp.glb",
	"res://assets/models/pickup_san.glb",
]


func _ready() -> void:
	visible = false
	for path in KEEP_ALIVE_PATHS:
		if ResourceLoader.exists(path):
			AssetLibrary.add_model(self, path, Vector3.ZERO)
