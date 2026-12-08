class_name SynergyManager
extends RefCounted

signal awakened(synergy_id: String)
signal changed(counts: Dictionary)
var counts: Dictionary = {}
var awakenings: Dictionary = {}

func reset() -> void:
	counts.clear()
	awakenings.clear()
	changed.emit(counts.duplicate())

func add_upgrade(upgrade: Dictionary) -> void:
	var sid: String = str(upgrade.get("synergy", ""))
	if not GameData.SYNERGY_DEFS.has(sid):
		return
	counts[sid] = int(counts.get(sid, 0)) + 1
	if get_count(sid) >= 3 and not is_awakened(sid):
		awakenings[sid] = true
		awakened.emit(sid)
	changed.emit(counts.duplicate())

func get_count(synergy_id: String) -> int:
	return int(counts.get(synergy_id, 0))

func is_awakened(synergy_id: String) -> bool:
	return bool(awakenings.get(synergy_id, false))
