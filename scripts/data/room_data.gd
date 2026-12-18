class_name RoomData
extends RefCounted

## Pure-Code AI-Driven Arena Chapter Blueprint (Mode C+: Multi-Map Boutique Arena Chapters).
## Each RoomData represents a complete handcrafted-feel 2.5D diorama arena stage with:
## - Distinct visual theme, signature 3D landmark & battlefield gimmick
## - Solid indestructible cover walls + destructible 3D tactical props
## - 6 scripted escalation waves + inter-wave Cyber/Eldritch choice terminals + 7th Boss Wave

var id: String = "stage_sector09_helipad"
var stage_index: int = 1
var display_name: String = "零九区 // 深渊收容井停机坪"
var subtitle: String = "雨夜高空平台 · 中央深渊收容井"
var theme_id: String = "sector09_helipad"
var landmark_type: String = "sector09_pit_helipad"
var gimmick_id: String = "pit_surge"
var gimmick_name: String = "无特殊机关"
var gimmick_desc: String = "高压格斗场 · 弹反、斩杀，留意冲过来的自爆虫。"

var half_size: Vector2 = Vector2(1100.0, 780.0)
var player_spawn: Vector2 = Vector2(0.0, 220.0)
var terminal_anchor: Vector2 = Vector2(0.0, -40.0)

## Indestructible tactical cover walls/pillars:
## [{"pos": Vector2, "size": Vector2, "height": float, "kind": "pillar"|"barrier"|"server_rack"}]
var solid_walls: Array[Dictionary] = []

## Destructible 3D cover props (uses assets/models/prop_*.glb):
## [{"prop": "gurney"|"terminal"|"crate", "pos": Vector2, "rot": float, "h": float, "r": float, "hp": float}]
var props: Array[Dictionary] = []

## Named spawn coordinates around the arena perimeter/alcoves
var spawn_points: Array[Vector2] = []

## Scripted waves (Waves 1..6; Wave 7 is the Stage Boss):
## [{"title": String, "is_elite": bool, "batches": [{"delay": float, "trigger_remaining": int, "spawns": [{"id": String, "count": int, "sp": int}]}]}]
## Optional hp_scale replaces the scripted wave's HP curve. mob_credits sets the base reward per ordinary kill.
var waves: Array[Dictionary] = []

var boss_id: String = "boss_cthulhu_os"
var boss_title_override: String = ""
var boss_hp_mult: float = 1.0
var boss_adds: Array[String] = []
var difficulty_base: float = 1.0
var difficulty_per_wave: float = 0.11
var layout_seed: int = 207709


static func from_dict(d: Dictionary) -> RoomData:
	var r := RoomData.new()
	r.id = str(d.get("id", "stage_cyber_ward"))
	r.stage_index = int(d.get("stage_index", 1))
	r.display_name = str(d.get("display_name", "第 01 关 // 霓虹隔离病房"))
	r.subtitle = str(d.get("subtitle", ""))
	r.theme_id = str(d.get("theme_id", "cyber_ward"))
	r.landmark_type = str(d.get("landmark_type", "ward_bay"))
	r.gimmick_id = str(d.get("gimmick_id", "none"))
	r.gimmick_name = str(d.get("gimmick_name", "标准战术竞技场"))
	r.gimmick_desc = str(d.get("gimmick_desc", ""))
	r.half_size = d.get("half_size", Vector2(1100.0, 780.0))
	r.player_spawn = d.get("player_spawn", Vector2(0.0, 220.0))
	r.terminal_anchor = d.get("terminal_anchor", Vector2(0.0, -40.0))
	r.boss_id = str(d.get("boss_id", "boss_cthulhu_os"))
	r.boss_title_override = str(d.get("boss_title_override", ""))
	r.boss_hp_mult = float(d.get("boss_hp_mult", 1.0))
	r.difficulty_base = float(d.get("difficulty_base", 1.0))
	r.difficulty_per_wave = float(d.get("difficulty_per_wave", 0.11))
	r.layout_seed = int(d.get("layout_seed", 207709))

	for w in d.get("solid_walls", []):
		if w is Dictionary:
			r.solid_walls.append((w as Dictionary).duplicate(true))
	for p in d.get("props", []):
		if p is Dictionary:
			r.props.append((p as Dictionary).duplicate(true))
	for sp in d.get("spawn_points", []):
		if sp is Vector2:
			r.spawn_points.append(sp)
	for wv in d.get("waves", []):
		if wv is Dictionary:
			r.waves.append((wv as Dictionary).duplicate(true))
	for add_id in d.get("boss_adds", []):
		r.boss_adds.append(str(add_id))

	return r


func get_solid_wall_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for w in solid_walls:
		var c: Vector2 = w.get("pos", Vector2.ZERO)
		var sz: Vector2 = w.get("size", Vector2(120.0, 120.0))
		rects.append(Rect2(c - sz * 0.5, sz))
	return rects


func get_clear_bonus(wave: int) -> Dictionary:
	return waves[clampi(wave - 1, 0, waves.size() - 1)].get("clear_bonus", {})


func get_total_waves() -> int:
	return waves.size() + 1 # Scripted waves + Final Boss wave


func get_terminal_positions(count: int) -> Array[Vector2]:
	var n: int = clampi(count, 1, 3)
	var a: Vector2 = terminal_anchor
	if n == 1:
		return [a]
	elif n == 2:
		return [a + Vector2(-200.0, 0.0), a + Vector2(200.0, 0.0)]
	else:
		return [a + Vector2(-270.0, 20.0), a + Vector2(0.0, -35.0), a + Vector2(270.0, 20.0)]
