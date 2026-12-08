class_name RoomLibrary
extends RefCounted

## Single Signature Boutique Arena Catalog (Plan A: Sector-09 Abyssal Containment Helipad)
## - One deeply crafted 3-layer 2.5D diorama rooftop stage (Sunken Abyssal Pit + 3D Modular Deck + Rainy Neon Skyline)
## - 6 scripted escalation waves + Inter-Wave Cyber/Eldritch Choice Terminals + Wave 7 Boss emerging from the central pit
## - Built-in SAN Reactive Floor Shader & reserved SAN Reactive Component Hooks

const DEFAULT_STAGE_ID: String = "stage_sector09_helipad"
const STAGE_ORDER: Array[String] = [
	"stage_sector09_helipad",
]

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
		"tag": "SAN+ 精密义体路线",
		"desc": "三选一精密赛博芯片（弹反/太刀/枪斗），推高 SAN 激活【战术超频】与青蓝战术网格！",
		"color": Color(0.0, 0.94, 1.0, 1.0),
		"pool_mode": "cyber",
	},
	"eldritch_pact": {
		"id": "eldritch_pact",
		"title": "古神深渊契约碑",
		"short": "深渊契约",
		"tag": "SAN- 深渊狂化路线",
		"desc": "三选一高危深渊契约（暴击/斩杀/嗜血），压低 SAN 唤醒【深渊狂化】与收容井血肉侵蚀！",
		"color": Color(0.66, 0.24, 1.0, 1.0),
		"pool_mode": "eldritch",
	},
	"supply_cache": {
		"id": "supply_cache",
		"title": "纳米战地补给舱",
		"short": "回复+强化",
		"tag": "+45 HP · 满弹药护盾",
		"desc": "立即回复 +45 HP、补满弹药与护盾，并获取 1 次混合芯片强化。",
		"color": Color(0.24, 1.0, 0.56, 1.0),
		"pool_mode": "supply",
	},
	"elite_vault": {
		"id": "elite_vault",
		"title": "过载双核金库",
		"short": "双倍芯片+超载",
		"tag": "精英战利品 · 2次三选一",
		"desc": "精英波胜利奖励！连续抽取 2 次芯片三选一，并立即充满超载槽！",
		"color": Color(1.0, 0.80, 0.22, 1.0),
		"pool_mode": "mixed_double",
	},
	"blood_sacrifice": {
		"id": "blood_sacrifice",
		"title": "破封前夜 · 血肉献祭台",
		"short": "献祭双深渊",
		"tag": "-20 HP · SAN-20 · 双深渊芯片",
		"desc": "Boss 破封前终极豪赌：献祭 20 HP 换取 2 次强力深渊契约 + 满超载！",
		"color": Color(1.0, 0.16, 0.42, 1.0),
		"pool_mode": "eldritch_double",
	},
}

## --- 3. Signature Single Arena Blueprint: SECTOR-09 ABYSSAL CONTAINMENT HELIPAD ---
const STAGE_BLUEPRINTS: Dictionary = {
	"stage_sector09_helipad": {
		"id": "stage_sector09_helipad",
		"stage_index": 1,
		"display_name": "SECTOR-09 // 深渊收容井停机坪",
		"subtitle": "雨夜高空平台 · 中央深渊收容井 · 赛博天际线",
		"theme_id": "sector09_helipad",
		"landmark_type": "sector09_pit_helipad",
		"gimmick_id": "pit_surge",
		"gimmick_name": "收容井异变：深渊过载脉冲",
		"gimmick_desc": "随波次推进中央收容井封锁逐层破损；Wave 4 起井口周期涌出高能深渊电弧，Wave 7 Boss 直接破井而出！",
		"half_size": Vector2(1580.0, 1120.0),
		"player_spawn": Vector2(0.0, 560.0),
		"terminal_anchor": Vector2(0.0, 440.0),
		"layout_seed": 207709,
		"difficulty_base": 1.0,
		"difficulty_per_wave": 0.12,
		"boss_id": "boss_cthulhu_os",
		"boss_title_override": "零九收容体 // CTHULHU-OS",
		"boss_hp_mult": 1.05,
		"boss_adds": ["cyber_husk", "neon_bomber", "eyeball_drone"],
		# 4 Heavy 3D Cyber Energy Anchor Pillars with generous wide high-speed combat corridors
		"solid_walls": [
			{"pos": Vector2(-440.0, -300.0), "size": Vector2(148.0, 148.0), "height": 3.35, "kind": "anchor_pillar"},
			{"pos": Vector2(440.0, -300.0),  "size": Vector2(148.0, 148.0), "height": 3.35, "kind": "anchor_pillar"},
			{"pos": Vector2(-440.0, 300.0),  "size": Vector2(148.0, 148.0), "height": 3.35, "kind": "anchor_pillar"},
			{"pos": Vector2(440.0, 300.0),   "size": Vector2(148.0, 148.0), "height": 3.35, "kind": "anchor_pillar"},
		],
		# Destructible 3D tactical cover props clustered in natural helipad service bays
		"props": [
			{"prop": "terminal", "pos": Vector2(-360.0, -820.0),  "rot": 12.0,  "h": 1.72, "r": 46.0, "hp": 115.0},
			{"prop": "terminal", "pos": Vector2(360.0, -820.0),   "rot": -12.0, "h": 1.72, "r": 46.0, "hp": 115.0},
			{"prop": "gurney",   "pos": Vector2(-1180.0, -680.0), "rot": 22.0,  "h": 1.15, "r": 56.0, "hp": 76.0},
			{"prop": "gurney",   "pos": Vector2(1180.0, -680.0),  "rot": -26.0, "h": 1.15, "r": 56.0, "hp": 76.0},
			{"prop": "crate",    "pos": Vector2(-1240.0, -60.0),  "rot": 18.0,  "h": 0.96, "r": 46.0, "hp": 94.0},
			{"prop": "crate",    "pos": Vector2(1240.0, 60.0),    "rot": -28.0, "h": 0.96, "r": 46.0, "hp": 94.0},
			{"prop": "crate",    "pos": Vector2(-1180.0, 720.0),  "rot": 36.0,  "h": 0.96, "r": 46.0, "hp": 94.0},
			{"prop": "terminal", "pos": Vector2(1180.0, 720.0),   "rot": -68.0, "h": 1.68, "r": 46.0, "hp": 115.0},
			{"prop": "crate",    "pos": Vector2(-460.0, 860.0),   "rot": 8.0,   "h": 0.94, "r": 46.0, "hp": 92.0},
			{"prop": "crate",    "pos": Vector2(460.0, 860.0),    "rot": -14.0, "h": 0.94, "r": 46.0, "hp": 92.0},
			{"prop": "gurney",   "pos": Vector2(-1060.0, 220.0),  "rot": 74.0,  "h": 1.15, "r": 56.0, "hp": 76.0},
			{"prop": "crate",    "pos": Vector2(1060.0, -240.0),  "rot": -42.0, "h": 0.96, "r": 46.0, "hp": 94.0},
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
				"title": "WAVE 1 // 零九停机坪 · 封锁警报",
				"is_elite": false,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 1},
						{"id": "eyeball_drone", "count": 2, "sp": 2},
					]},
					{"delay": 0.50, "trigger_remaining": 2, "spawns": [
						{"id": "cyber_husk", "count": 2, "sp": 4},
						{"id": "neon_bomber", "count": 2, "sp": 3},
					]},
				],
			},
			{
				"title": "WAVE 2 // 霓虹爆破空降",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 2},
						{"id": "neon_bomber", "count": 3, "sp": 3},
						{"id": "eyeball_drone", "count": 2, "sp": 1},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "deep_one_raider", "count": 2, "sp": 1},
						{"id": "cyber_husk", "count": 2, "sp": 5},
						{"id": "eyeball_drone", "count": 2, "sp": 6},
					]},
				],
			},
			{
				"title": "WAVE 3 // 封锁松动 · 血肉滋生",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "star_spawn_brood", "count": 2, "sp": 2},
						{"id": "deep_one_raider", "count": 2, "sp": 4},
						{"id": "eyeball_drone", "count": 3, "sp": 3},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "neon_bomber", "count": 4, "sp": 7},
						{"id": "tentacle_host", "count": 1, "sp": 5},
						{"id": "cyber_husk", "count": 3, "sp": 1},
					]},
				],
			},
			{
				"title": "WAVE 4 // 精英猎杀 · 收割者空降 [收容井泄漏]",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 1},
						{"id": "eyeball_drone", "count": 3, "sp": 2},
						{"id": "cyber_husk", "count": 2, "sp": 3},
					]},
					{"delay": 0.60, "trigger_remaining": 2, "spawns": [
						{"id": "deep_one_raider", "count": 2, "sp": 4},
						{"id": "star_spawn_brood", "count": 2, "sp": 5},
					]},
				],
			},
			{
				"title": "WAVE 5 // 收容裂隙 · 交叉火力压制",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 4, "sp": 2},
						{"id": "eyeball_drone", "count": 4, "sp": 3},
						{"id": "tentacle_host", "count": 2, "sp": 1},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 1},
						{"id": "neon_bomber", "count": 4, "sp": 6},
						{"id": "eyeball_drone", "count": 2, "sp": 7},
					]},
				],
			},
			{
				"title": "WAVE 6 // 终末防线 · 双收割者总攻",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 2, "sp": 1},
						{"id": "neon_bomber", "count": 4, "sp": 4},
						{"id": "eyeball_drone", "count": 2, "sp": 5},
					]},
					{"delay": 0.60, "trigger_remaining": 3, "spawns": [
						{"id": "tentacle_host", "count": 2, "sp": 2},
						{"id": "cyber_husk", "count": 3, "sp": 3},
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
	var key: String = stage_id if STAGE_BLUEPRINTS.has(stage_id) else DEFAULT_STAGE_ID
	return RoomData.from_dict(STAGE_BLUEPRINTS[key])


static func get_stage_by_index(idx: int) -> RoomData:
	var safe_i: int = clampi(idx, 0, STAGE_ORDER.size() - 1)
	return get_stage(STAGE_ORDER[safe_i])


static func list_stage_ids() -> Array[String]:
	return STAGE_ORDER.duplicate()
