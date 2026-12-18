class_name RoomLibrary
extends RefCounted

## Single Signature Boutique Arena Catalog (Plan A: Sector-09 Abyssal Containment Helipad)
## - One deeply crafted 3-layer 2.5D diorama rooftop stage (Sunken Abyssal Pit + 3D Modular Deck + Rainy Neon Skyline)
## - 6 scripted escalation waves + Inter-Wave Cyber/Eldritch Choice Terminals + Wave 7 Boss emerging from the central pit
## - Built-in SAN Reactive Floor Shader & reserved SAN Reactive Component Hooks

const DEFAULT_STAGE_ID: String = "stage_sector09_helipad"
const TRAINING_STAGE_ID: String = "stage_training_sim"
static var _training_stage: RoomData = null

## 训练关复用停机坪的灯光/地台/机位，只清空波次与机关；
## 这样教程和首局之间不出现场景重建，也不会把教学怪混进正式波次。
static func get_training_stage() -> RoomData:
	if _training_stage != null:
		return _training_stage
	var blueprint: Dictionary = (STAGE_BLUEPRINTS[DEFAULT_STAGE_ID] as Dictionary).duplicate(true)
	blueprint["id"] = TRAINING_STAGE_ID
	blueprint["display_name"] = "零九训练舱 · 基础战斗模拟"
	blueprint["subtitle"] = "收容井停机坪模拟沙盘 · 无实弹训练机偶"
	blueprint["gimmick_id"] = "none"
	blueprint["gimmick_name"] = "无战场机关"
	blueprint["gimmick_desc"] = "安全训练场：只出现训练机偶，完成连斩、弹反、闪避与处决后通过。"
	blueprint["difficulty_base"] = 1.0
	blueprint["difficulty_per_wave"] = 0.0
	blueprint["waves"] = []
	blueprint["boss_adds"] = []
	blueprint["boss_title_override"] = ""
	_training_stage = RoomData.from_dict(blueprint)
	return _training_stage

## --- 1. Visual Biome Theme (Desktop Forward+ & WebGL2 Compatibility-safe palette) ---
const THEMES: Dictionary = {
	"sector09_helipad": {
		"name": "09号深渊收容停机坪",
		"floor_tint": Color(0.56, 0.66, 0.78, 1.0),
		"wall_tint": Color(0.38, 0.46, 0.56, 1.0),
		"ambient_color": Color(0.14, 0.21, 0.34, 1.0),
		"ambient_energy": 0.58,
		"key_color": Color(0.72, 0.85, 1.0, 1.0),
		"key_energy": 1.12,
		"fog_albedo": Color(0.15, 0.23, 0.40, 1.0),
		"neon_primary": Color(0.0, 0.94, 1.0, 1.0),
		"neon_secondary": Color(1.0, 0.16, 0.54, 1.0),
		"neon_accent": Color(0.60, 0.20, 0.98, 1.0),
		"border_color": Color(1.0, 0.74, 0.18, 1.0),
		"rain_enabled": true,
	},
}

## --- 2. Inter-Wave Holographic Choice Terminals (SAN Dual-Route Strategy inside the Single Arena) ---
const TERMINAL_DEFS: Dictionary = {
	"cyber_chip": {
		"id": "cyber_chip",
		"title": "赛博义体芯片终端",
		"short": "赛博芯片",
		"tag": "理智+ 精密义体",
		"desc": "赛博芯片三选一（精英/终战前 2 次） · 推高理智开启【战术超频】",
		"color": Color(0.0, 0.94, 1.0, 1.0),
		"pool_mode": "cyber",
	},
	"eldritch_pact": {
		"id": "eldritch_pact",
		"title": "古神深渊契约碑",
		"short": "深渊契约",
		"tag": "理智- 深渊狂化",
		"desc": "深渊契约三选一（精英/终战前 2 次） · 压低理智唤醒【深渊狂化】",
		"color": Color(0.66, 0.24, 1.0, 1.0),
		"pool_mode": "eldritch",
	},
	"supply_cache": {
		"id": "supply_cache",
		"title": "纳米战地补给舱",
		"short": "回复+强化",
		"tag": "+45 生命 · 满弹药护盾",
		"desc": "回复 +45 生命，补满弹药与护盾，附 1~2 次芯片三选一。",
		"color": Color(0.24, 1.0, 0.56, 1.0),
		"pool_mode": "mixed",
	},
	"elite_vault": {
		"id": "elite_vault",
		"title": "过载双核金库",
		"short": "双倍芯片+超载",
		"tag": "精英奖励 · 2 次三选一",
		"desc": "连续 2 次芯片三选一，并充满超载。",
		"color": Color(1.0, 0.80, 0.22, 1.0),
		"pool_mode": "mixed",
	},
	"cyber_overclock_vault": {
		"id": "cyber_overclock_vault",
		"title": "破封前夜 · 精密过载核",
		"short": "过载双赛博",
		"tag": "-20 生命 · 双赛博芯片",
		"desc": "首领破封前超载神经 20 生命：2 次赛博芯片 + 理智拉升 + 满超载。",
		"color": Color(0.0, 0.94, 1.0, 1.0),
		"pool_mode": "cyber",
	},
	"blood_sacrifice": {
		"id": "blood_sacrifice",
		"title": "破封前夜 · 血肉献祭台",
		"short": "献祭双深渊",
		"tag": "-20 生命 · 双深渊契约",
		"desc": "首领破封前献祭 20 生命：2 次深渊契约 + 满超载。",
		"color": Color(1.0, 0.16, 0.42, 1.0),
		"pool_mode": "eldritch",
	},
}

## --- 3. Signature Single Arena Blueprint: SECTOR-09 ABYSSAL CONTAINMENT HELIPAD ---
const STAGE_BLUEPRINTS: Dictionary = {
	"stage_sector09_helipad": {
		"id": "stage_sector09_helipad",
		"stage_index": 1,
		"display_name": "零九区 · 收容井停机坪",
		"subtitle": "雨夜高空平台 · 中央深渊收容井 · 赛博天际线",
		"theme_id": "sector09_helipad",
		"landmark_type": "sector09_pit_helipad",
		"gimmick_id": "pit_surge",
		"gimmick_name": "收容井异变：深渊过载脉冲",
		"gimmick_desc": "收容井随波次逐层破损；第 4 波起涌出深渊电弧，第 7 波首领破井而出！",
		"half_size": Vector2(1580.0, 1120.0),
		"player_spawn": Vector2(0.0, 560.0),
		"terminal_anchor": Vector2(0.0, 440.0),
		"layout_seed": 207709,
		"difficulty_base": 1.0,
		"difficulty_per_wave": 0.15,
		"boss_id": "boss_cthulhu_os",
		"boss_title_override": "零九收容体 · 克苏鲁系统",
		"boss_hp_mult": 1.0,
		"boss_adds": ["cyber_husk", "neon_bomber", "eyeball_drone"],
		# 4 Heavy 3D Cyber Energy Anchor Pillars with generous wide high-speed combat corridors
		"solid_walls": [
			{"pos": Vector2(-440.0, -300.0), "size": Vector2(148.0, 148.0), "height": 3.35, "kind": "anchor_pillar"},
			{"pos": Vector2(440.0, -300.0),  "size": Vector2(148.0, 148.0), "height": 3.35, "kind": "anchor_pillar"},
			{"pos": Vector2(-440.0, 300.0),  "size": Vector2(148.0, 148.0), "height": 3.35, "kind": "anchor_pillar"},
			{"pos": Vector2(440.0, 300.0),   "size": Vector2(148.0, 148.0), "height": 3.35, "kind": "anchor_pillar"},
		],
		# Destructible 3D tactical cover props clustered in asymmetric narrative zones:
		# North = Flight-Control Terminals, West = Heavy Cargo Bay, East = Triage Med-Station, South = Staging Crates
		"props": [
			{"prop": "terminal", "pos": Vector2(-390.0, -830.0),  "rot": 18.0,  "h": 1.72, "r": 46.0, "hp": 115.0},
			{"prop": "terminal", "pos": Vector2(320.0, -805.0),   "rot": -24.0, "h": 1.72, "r": 46.0, "hp": 115.0},
			{"prop": "crate",    "pos": Vector2(-1210.0, -640.0), "rot": 14.0,  "h": 0.98, "r": 46.0, "hp": 94.0},
			{"prop": "crate",    "pos": Vector2(-1080.0, -560.0), "rot": -28.0, "h": 0.92, "r": 46.0, "hp": 94.0},
			{"prop": "crate",    "pos": Vector2(-1240.0, -40.0),  "rot": 22.0,  "h": 0.96, "r": 46.0, "hp": 94.0},
			{"prop": "crate",    "pos": Vector2(-1150.0, 690.0),  "rot": 38.0,  "h": 0.96, "r": 46.0, "hp": 94.0},
			{"prop": "gurney",   "pos": Vector2(1170.0, -670.0),  "rot": -32.0, "h": 1.15, "r": 56.0, "hp": 76.0},
			{"prop": "gurney",   "pos": Vector2(1070.0, -220.0),  "rot": -78.0, "h": 1.15, "r": 56.0, "hp": 76.0},
			{"prop": "terminal", "pos": Vector2(1220.0, 120.0),   "rot": -96.0, "h": 1.68, "r": 46.0, "hp": 115.0},
			{"prop": "gurney",   "pos": Vector2(1130.0, 690.0),   "rot": 19.0,  "h": 1.15, "r": 56.0, "hp": 76.0},
			{"prop": "crate",    "pos": Vector2(-510.0, 855.0),   "rot": 11.0,  "h": 0.94, "r": 46.0, "hp": 92.0},
			{"prop": "terminal", "pos": Vector2(490.0, 845.0),    "rot": -162.0,"h": 1.66, "r": 46.0, "hp": 115.0},
		],
		"spawn_points": [
			Vector2(0.0, 0.0),         # Index 0: Directly over the Central Abyssal Containment Pit! (Boss emerges here!)
			Vector2(0.0, -860.0),      # North airlift deck
			Vector2(-1260.0, -820.0),  # NW corner
			Vector2(1260.0, -820.0),   # NE corner
			Vector2(-1340.0, 0.0),     # West bay
			Vector2(1340.0, 0.0),      # East bay
			Vector2(-1160.0, 840.0),   # SW corner
			Vector2(1160.0, 840.0),    # SE corner
		],
		"waves": [
			{
				"title": "第 1 波 · 封锁警报",
				"is_elite": false,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 1},
					]},
					{"delay": 0.50, "trigger_remaining": 2, "spawns": [
						{"id": "cyber_husk", "count": 2, "sp": 4},
					]},
				],
			},
			{
				"title": "第 2 波 · 武装镇压",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 4, "sp": 2},
						{"id": "eyeball_drone", "count": 2, "sp": 1},
					]},
					{"delay": 0.55, "trigger_remaining": 4, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 5},
						{"id": "neon_bomber", "count": 2, "sp": 3},
					]},
				],
			},
			{
				# P2 平衡：第 3 波同时引入梦境潮汐与卵囊，人类样本清波 P50 约 51s（其余普通波 29–40s）。
				# 减少 1 只卵囊母体与 1 只邪眼无人机，保留机制教学但压低清波峰值。
				"title": "第 3 波 · 卵囊梦潮",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "star_spawn_brood", "count": 1, "sp": 2},
						{"id": "cyber_husk", "count": 3, "sp": 1},
					]},
					{"delay": 0.85, "trigger_remaining": 2, "spawns": [
						{"id": "deep_one_raider", "count": 2, "sp": 4},
						{"id": "eyeball_drone", "count": 3, "sp": 3},
					]},
					{"delay": 0.75, "trigger_remaining": 2, "spawns": [
						{"id": "neon_bomber", "count": 4, "sp": 7},
						{"id": "tentacle_host", "count": 1, "sp": 5},
						{"id": "cyber_husk", "count": 1, "sp": 1},
					]},
				],
			},
			{
				"title": "第 4 波 · 收割者空降 [井漏]",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 1},
						{"id": "eyeball_drone", "count": 3, "sp": 2},
						{"id": "cyber_husk", "count": 2, "sp": 3},
					]},
					{"delay": 0.60, "trigger_remaining": 3, "spawns": [
						{"id": "deep_one_raider", "count": 2, "sp": 4},
						{"id": "star_spawn_brood", "count": 2, "sp": 5},
						{"id": "eyeball_drone", "count": 1, "sp": 7},
					]},
				],
			},
			{
				# 两路成群进场，最多 6 只残兵接 7 只援军。28 × 6¢ 保留原波次 168¢ 击杀收入。
				"title": "第 5 波 · 幼体狂潮",
				"is_elite": false,
				"hp_scale": 1.0,
				"mob_credits": 6,
				# 幼体击杀收益低，清场时补齐原有波次的成长预算。
				"clear_bonus": {"xp": 333, "score": 1140},
				"batches": [
					{"delay": 0.20, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 1},
						{"id": "spawn_larva", "count": 5, "sp": 2},
					]},
					{"delay": 0.20, "trigger_remaining": 6, "spawns": [
						{"id": "neon_bomber", "count": 2, "sp": 5},
						{"id": "spawn_larva", "count": 5, "sp": 3},
					]},
					{"delay": 0.20, "trigger_remaining": 6, "spawns": [
						{"id": "cyber_husk", "count": 2, "sp": 7},
						{"id": "spawn_larva", "count": 5, "sp": 6},
					]},
					{"delay": 0.20, "trigger_remaining": 6, "spawns": [
						{"id": "cyber_husk", "count": 2, "sp": 4},
						{"id": "spawn_larva", "count": 4, "sp": 1},
					]},
				],
			},
			{
				"title": "第 6 波 · 双收割者",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 2, "sp": 1},
						{"id": "neon_bomber", "count": 4, "sp": 4},
						{"id": "eyeball_drone", "count": 3, "sp": 5},
					]},
					{"delay": 0.60, "trigger_remaining": 4, "spawns": [
						{"id": "tentacle_host", "count": 2, "sp": 2},
						{"id": "cyber_husk", "count": 4, "sp": 3},
					]},
				],
			},
		],
	},
}


static func get_theme(theme_id: String) -> Dictionary:
	return THEMES.get(theme_id, THEMES["sector09_helipad"])


static func get_terminal_def(term_id: String) -> Dictionary:
	return TERMINAL_DEFS.get(term_id, TERMINAL_DEFS["cyber_chip"])


static func get_stage(stage_id: String = "") -> RoomData:
	return RoomData.from_dict(STAGE_BLUEPRINTS[resolve_blueprint_id(stage_id)])


## 旧存档仍可能写入旧章节 ID（`stage_ch1_cthulhu`）；单章节版本只有
## 一块战场，任何未知 ID 都回到停机坪，避免加载到不存在的蓝图。
static func resolve_blueprint_id(stage_id: String) -> String:
	if STAGE_BLUEPRINTS.has(stage_id):
		return stage_id
	return DEFAULT_STAGE_ID
