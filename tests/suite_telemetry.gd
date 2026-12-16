extends RefCounted

## 回归套件统一把整局遥测写到隔离文件，避免污染生产 user://balance_runs.jsonl。
## 只在套件进程内生效，生产代码不引用本类。

const TEST_PATH: String = "user://test_runs.jsonl"


static func isolate() -> void:
	RunTelemetry.path_override = TEST_PATH
