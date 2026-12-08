class_name RoomLibrary
extends RefCounted

## Central Pure-Code Catalog of Boutique Arena Chapters (Mode C+):
## - 3 Visually & Mechanically Distinct Web-Friendly Diorama Arenas
## - Inter-Wave Cyber vs Eldritch Choice Terminals (zero room-loading stutter!)
## - Battlefield Gimmicks (Overclocked Server Pulse / Orbital Storm Lightning)
## Add a single Dictionary to STAGE_BLUEPRINTS + STAGE_ORDER to ship an entire new chapter!

const STAGE_ORDER: Array[String] = [
	"stage_cyber_ward",
	"stage_flesh_server",
	"stage_orbital_roof",
]

## --- 1. Visual Biome Themes (Desktop Forward+ & WebGL2 Compatibility-safe palettes) ---
const THEMES: Dictionary = {
	"cyber_ward": {
		"name": "霓虹雨夜隔离病房",
		"floor_tint": Color(0.46, 0.55, 0.66, 1.0),
		"wall_tint": Color(0.38, 0.46, 0.56, 1.0),
		"ambient_color": Color(0.15, 0.22, 0.34, 1.0),
		"ambient_energy": 0.56,
		"key_color": Color(0.68, 0.82, 1.0, 1.0),
		"key_energy": 1.05,
		"fog_albedo": Color(0.16, 0.26, 0.42, 1.0),
		"neon_primary": Color(0.0, 0.94, 1.0, 1.0),
		"neon_secondary": Color(1.0, 0.16, 0.52, 1.0),
		"neon_accent": Color(0.58, 0.22, 0.96, 1.0),
		"border_color": Color(0.0, 0.85, 1.0, 1.0),
		"rain_enabled": true,
	},
	"flesh_server": {
		"name": "血肉服务器机房",
		"floor_tint": Color(0.48, 0.38, 0.52, 1.0),
		"wall_tint": Color(0.42, 0.30, 0.46, 1.0),
		"ambient_color": Color(0.24, 0.13, 0.28, 1.0),
		"ambient_energy": 0.60,
		"key_color": Color(0.88, 0.62, 0.98, 1.0),
		"key_energy": 1.04,
		"fog_albedo": Color(0.30, 0.14, 0.34, 1.0),
		"neon_primary": Color(1.0, 0.16, 0.46, 1.0),
		"neon_secondary": Color(0.64, 0.20, 1.0, 1.0),
		"neon_accent": Color(0.49, 1.0, 0.0, 1.0),
		"border_color": Color(0.92, 0.18, 0.56, 1.0),
		"rain_enabled": false,
	},
	"orbital_roof": {
		"name": "深渊高架暴雨天台",
		"floor_tint": Color(0.40, 0.46, 0.58, 1.0),
		"wall_tint": Color(0.32, 0.38, 0.48, 1.0),
		"ambient_color": Color(0.13, 0.18, 0.32, 1.0),
		"ambient_energy": 0.58,
		"key_color": Color(0.74, 0.86, 1.0, 1.0),
		"key_energy": 1.12,
		"fog_albedo": Color(0.14, 0.20, 0.38, 1.0),
		"neon_primary": Color(1.0, 0.78, 0.20, 1.0),
		"neon_secondary": Color(0.0, 0.94, 1.0, 1.0),
		"neon_accent": Color(1.0, 0.14, 0.34, 1.0),
		"border_color": Color(1.0, 0.74, 0.18, 1.0),
		"rain_enabled": true,
	},
}

## --- 2. Inter-Wave Holographic Choice Terminals (SAN Dual-Route Strategy inside Single Arena!) ---
const TERMINAL_DEFS: Dictionary = {
	"cyber_chip": {
		"id": "cyber_chip",
		"title": "赛博义体芯片终端",
		"short": "赛博芯片",
		"tag": "SAN+ 精密义体路线",
		"desc": "三选一精密赛博芯片（弹反/居合/枪斗），推高 SAN 向【战术超频】进化！",
		"color": Color(0.0, 0.94, 1.0, 1.0),
		"pool_mode": "cyber",
	},
	"eldritch_pact": {
		"id": "eldritch_pact",
		"title": "古神深渊契约碑",
		"short": "深渊契约",
		"tag": "SAN- 深渊狂化路线",
		"desc": "三选一高危深渊契约（暴击/斩杀/嗜血），压低 SAN 觉醒【深渊狂化】！",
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
		"tag": "高额战利品 · 2次三选一",
		"desc": "精英波胜利奖励！连续抽取 2 次芯片三选一，并立即充满超载槽！",
		"color": Color(1.0, 0.80, 0.22, 1.0),
		"pool_mode": "mixed_double",
	},
	"blood_sacrifice": {
		"id": "blood_sacrifice",
		"title": "决战前夜 · 血肉献祭台",
		"short": "献祭双深渊",
		"tag": "-20 HP · SAN-20 · 双深渊芯片",
		"desc": "Boss 战前终极豪赌：献祭 20 HP 换取 2 次强力深渊契约 + 满超载！",
		"color": Color(1.0, 0.16, 0.42, 1.0),
		"pool_mode": "eldritch_double",
	},
}

## --- 3. Boutique Arena Chapter Blueprints (3 Complete Stages) ---
const STAGE_BLUEPRINTS: Dictionary = {
	# =========================================================================
	# STAGE 01: NEON ISOLATION WARD — Signature Rain-Slicked Cyber Ward
	# =========================================================================
	"stage_cyber_ward": {
		"id": "stage_cyber_ward",
		"stage_index": 1,
		"display_name": "STAGE 01 // 霓虹暗巷 · 隔离病房",
		"subtitle": "雨夜冷钢 · 经典微缩杀戮场",
		"theme_id": "cyber_ward",
		"landmark_type": "ward_bay",
		"gimmick_id": "none",
		"gimmick_name": "纯净战术竞技场",
		"gimmick_desc": "四角承重柱 + 10 件可破坏医疗家具；专注磨炼弹反、斩杀与自爆虫保龄球。",
		"half_size": Vector2(1100.0, 780.0),
		"player_spawn": Vector2(0.0, 240.0),
		"terminal_anchor": Vector2(0.0, -40.0),
		"layout_seed": 207701,
		"difficulty_base": 1.0,
		"difficulty_per_wave": 0.11,
		"boss_id": "boss_cthulhu_os",
		"boss_title_override": "深渊主机 // CTHULHU-OS",
		"boss_hp_mult": 1.0,
		"boss_adds": ["cyber_husk", "neon_bomber"],
		"solid_walls": [
			{"pos": Vector2(-500.0, -300.0), "size": Vector2(128.0, 128.0), "height": 3.2, "kind": "pillar"},
			{"pos": Vector2(500.0, -300.0),  "size": Vector2(128.0, 128.0), "height": 3.2, "kind": "pillar"},
			{"pos": Vector2(-500.0, 290.0),  "size": Vector2(128.0, 128.0), "height": 3.2, "kind": "pillar"},
			{"pos": Vector2(500.0, 290.0),   "size": Vector2(128.0, 128.0), "height": 3.2, "kind": "pillar"},
		],
		"props": [
			{"prop": "gurney",   "pos": Vector2(-780.0, -480.0), "rot": 14.0,  "h": 1.15, "r": 56.0, "hp": 72.0},
			{"prop": "terminal", "pos": Vector2(-330.0, -640.0), "rot": 6.0,   "h": 1.72, "r": 46.0, "hp": 115.0},
			{"prop": "terminal", "pos": Vector2(330.0, -640.0),  "rot": -10.0, "h": 1.72, "r": 46.0, "hp": 115.0},
			{"prop": "gurney",   "pos": Vector2(780.0, -480.0),  "rot": -22.0, "h": 1.15, "r": 56.0, "hp": 72.0},
			{"prop": "crate",    "pos": Vector2(-840.0, -40.0),  "rot": 28.0,  "h": 0.94, "r": 46.0, "hp": 90.0},
			{"prop": "crate",    "pos": Vector2(840.0, 40.0),    "rot": -34.0, "h": 0.94, "r": 46.0, "hp": 90.0},
			{"prop": "gurney",   "pos": Vector2(-820.0, 480.0),  "rot": 78.0,  "h": 1.15, "r": 56.0, "hp": 72.0},
			{"prop": "terminal", "pos": Vector2(820.0, 480.0),   "rot": -82.0, "h": 1.65, "r": 46.0, "hp": 115.0},
			{"prop": "crate",    "pos": Vector2(-260.0, 580.0),  "rot": 12.0,  "h": 0.94, "r": 46.0, "hp": 90.0},
			{"prop": "crate",    "pos": Vector2(260.0, 580.0),   "rot": -18.0, "h": 0.94, "r": 46.0, "hp": 90.0},
		],
		"spawn_points": [
			Vector2(0.0, -560.0),
			Vector2(-820.0, -540.0),
			Vector2(820.0, -540.0),
			Vector2(-920.0, 0.0),
			Vector2(920.0, 0.0),
			Vector2(-760.0, 540.0),
			Vector2(760.0, 540.0),
		],
		"waves": [
			{
				"title": "WAVE 1 // 隔离警报 · 试刃",
				"is_elite": false,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 0},
						{"id": "eyeball_drone", "count": 2, "sp": 1},
					]},
					{"delay": 0.50, "trigger_remaining": 2, "spawns": [
						{"id": "cyber_husk", "count": 2, "sp": 3},
						{"id": "neon_bomber", "count": 2, "sp": 2},
					]},
				],
			},
			{
				"title": "WAVE 2 // 霓虹爆破突袭",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 1},
						{"id": "neon_bomber", "count": 3, "sp": 2},
						{"id": "eyeball_drone", "count": 2, "sp": 0},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "tentacle_host", "count": 1, "sp": 0},
						{"id": "cyber_husk", "count": 3, "sp": 4},
						{"id": "eyeball_drone", "count": 2, "sp": 5},
					]},
				],
			},
			{
				"title": "WAVE 3 // 血肉感染蔓延",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "tentacle_host", "count": 2, "sp": 1},
						{"id": "cyber_husk", "count": 3, "sp": 3},
						{"id": "eyeball_drone", "count": 3, "sp": 2},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "neon_bomber", "count": 3, "sp": 6},
						{"id": "tentacle_host", "count": 1, "sp": 4},
						{"id": "cyber_husk", "count": 3, "sp": 0},
					]},
				],
			},
			{
				"title": "WAVE 4 // 精英猎杀 · 收割者降临",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 0},
						{"id": "eyeball_drone", "count": 3, "sp": 1},
						{"id": "cyber_husk", "count": 2, "sp": 2},
					]},
					{"delay": 0.60, "trigger_remaining": 2, "spawns": [
						{"id": "neon_bomber", "count": 3, "sp": 3},
						{"id": "tentacle_host", "count": 2, "sp": 4},
					]},
				],
			},
			{
				"title": "WAVE 5 // 深渊协议 · 全面围剿",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 4, "sp": 1},
						{"id": "eyeball_drone", "count": 3, "sp": 2},
						{"id": "tentacle_host", "count": 2, "sp": 0},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 0},
						{"id": "neon_bomber", "count": 4, "sp": 5},
						{"id": "eyeball_drone", "count": 2, "sp": 6},
					]},
				],
			},
			{
				"title": "WAVE 6 // 终末前哨 · 双收割者",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 2, "sp": 0},
						{"id": "neon_bomber", "count": 3, "sp": 3},
						{"id": "eyeball_drone", "count": 2, "sp": 4},
					]},
					{"delay": 0.60, "trigger_remaining": 3, "spawns": [
						{"id": "tentacle_host", "count": 2, "sp": 1},
						{"id": "cyber_husk", "count": 3, "sp": 2},
					]},
				],
			},
		],
	},

	# =========================================================================
	# STAGE 02: FLESH SERVER CORE — Donut Kiting Ring + Overclocked EMP Pulses!
	# =========================================================================
	"stage_flesh_server": {
		"id": "stage_flesh_server",
		"stage_index": 2,
		"display_name": "STAGE 02 // 血肉服务器 · 核心环廊",
		"subtitle": "过载紫红机房 · 中央核心环绕战",
		"theme_id": "flesh_server",
		"landmark_type": "flesh_core_tower",
		"gimmick_id": "server_pulse",
		"gimmick_name": "机关：核心过载脉冲",
		"gimmick_desc": "中央巨型血肉服务器隔断视线；每隔数秒向周边节点泄放高压电磁预警爆圈（不可格挡，需闪避）！",
		"half_size": Vector2(1140.0, 800.0),
		"player_spawn": Vector2(0.0, 420.0),
		"terminal_anchor": Vector2(0.0, 320.0),
		"layout_seed": 207702,
		"difficulty_base": 1.18,
		"difficulty_per_wave": 0.13,
		"boss_id": "boss_cthulhu_os",
		"boss_title_override": "核心主脑 // CTHULHU-OS [OVERCLOCKED]",
		"boss_hp_mult": 1.25,
		"boss_adds": ["eyeball_drone", "tentacle_host"],
		"solid_walls": [
			# Massive central server tower landmark
			{"pos": Vector2(0.0, -40.0),     "size": Vector2(280.0, 220.0), "height": 2.9, "kind": "server_rack"},
			# Flanking symmetric server racks creating crisp kiting alleys
			{"pos": Vector2(-620.0, -340.0), "size": Vector2(180.0, 96.0),  "height": 2.4, "kind": "server_rack"},
			{"pos": Vector2(620.0, -340.0),  "size": Vector2(180.0, 96.0),  "height": 2.4, "kind": "server_rack"},
			{"pos": Vector2(-620.0, 280.0),  "size": Vector2(180.0, 96.0),  "height": 2.4, "kind": "barrier"},
			{"pos": Vector2(620.0, 280.0),   "size": Vector2(180.0, 96.0),  "height": 2.4, "kind": "barrier"},
		],
		"props": [
			{"prop": "terminal", "pos": Vector2(-340.0, -560.0), "rot": 8.0,   "h": 1.72, "r": 46.0, "hp": 115.0},
			{"prop": "terminal", "pos": Vector2(340.0, -560.0),  "rot": -8.0,  "h": 1.72, "r": 46.0, "hp": 115.0},
			{"prop": "terminal", "pos": Vector2(-920.0, -40.0),  "rot": 88.0,  "h": 1.70, "r": 46.0, "hp": 115.0},
			{"prop": "terminal", "pos": Vector2(920.0, -40.0),   "rot": -88.0, "h": 1.70, "r": 46.0, "hp": 115.0},
			{"prop": "crate",    "pos": Vector2(-380.0, 560.0),  "rot": 18.0,  "h": 0.94, "r": 46.0, "hp": 92.0},
			{"prop": "crate",    "pos": Vector2(380.0, 560.0),   "rot": -18.0, "h": 0.94, "r": 46.0, "hp": 92.0},
			{"prop": "gurney",   "pos": Vector2(-860.0, 520.0),  "rot": 42.0,  "h": 1.15, "r": 56.0, "hp": 72.0},
			{"prop": "gurney",   "pos": Vector2(860.0, 520.0),   "rot": -42.0, "h": 1.15, "r": 56.0, "hp": 72.0},
		],
		"spawn_points": [
			Vector2(0.0, -560.0),
			Vector2(-860.0, -560.0),
			Vector2(860.0, -560.0),
			Vector2(-880.0, 40.0),
			Vector2(880.0, 40.0),
			Vector2(-480.0, 580.0),
			Vector2(480.0, 580.0),
		],
		"waves": [
			{
				"title": "WAVE 1 // 机房防火墙触发",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "eyeball_drone", "count": 3, "sp": 1},
						{"id": "cyber_husk", "count": 3, "sp": 2},
					]},
					{"delay": 0.50, "trigger_remaining": 2, "spawns": [
						{"id": "tentacle_host", "count": 2, "sp": 0},
						{"id": "neon_bomber", "count": 3, "sp": 3},
					]},
				],
			},
			{
				"title": "WAVE 2 // 神经束缚走廊",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "tentacle_host", "count": 2, "sp": 3},
						{"id": "tentacle_host", "count": 2, "sp": 4},
						{"id": "cyber_husk", "count": 3, "sp": 0},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "eyeball_drone", "count": 4, "sp": 1},
						{"id": "neon_bomber", "count": 3, "sp": 2},
					]},
				],
			},
			{
				"title": "WAVE 3 // 精英协议 · 机房清道夫",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 0},
						{"id": "tentacle_host", "count": 2, "sp": 1},
						{"id": "eyeball_drone", "count": 3, "sp": 2},
					]},
					{"delay": 0.60, "trigger_remaining": 2, "spawns": [
						{"id": "neon_bomber", "count": 4, "sp": 5},
						{"id": "cyber_husk", "count": 3, "sp": 6},
					]},
				],
			},
			{
				"title": "WAVE 4 // 过载弹幕风暴",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "eyeball_drone", "count": 5, "sp": 0},
						{"id": "cyber_husk", "count": 4, "sp": 3},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "tentacle_host", "count": 3, "sp": 4},
						{"id": "neon_bomber", "count": 4, "sp": 1},
					]},
				],
			},
			{
				"title": "WAVE 5 // 双翼血肉压迫",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 3},
						{"id": "tentacle_host", "count": 2, "sp": 4},
						{"id": "eyeball_drone", "count": 3, "sp": 0},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "cyber_husk", "count": 4, "sp": 5},
						{"id": "neon_bomber", "count": 4, "sp": 6},
					]},
				],
			},
			{
				"title": "WAVE 6 // 终末防火墙 · 猎杀矩阵",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 2, "sp": 1},
						{"id": "tentacle_host", "count": 2, "sp": 2},
						{"id": "eyeball_drone", "count": 3, "sp": 0},
					]},
					{"delay": 0.60, "trigger_remaining": 3, "spawns": [
						{"id": "neon_bomber", "count": 4, "sp": 3},
						{"id": "cyber_husk", "count": 3, "sp": 4},
					]},
				],
			},
		],
	},

	# =========================================================================
	# STAGE 03: ORBITAL RAIN HELIPAD — Diagonal Killbox + Storm Lightning Strikes!
	# =========================================================================
	"stage_orbital_roof": {
		"id": "stage_orbital_roof",
		"stage_index": 3,
		"display_name": "STAGE 03 // 深渊高架 · 暴雨天台",
		"subtitle": "雷暴停机坪 · 交错火力与天雷阵",
		"theme_id": "orbital_roof",
		"landmark_type": "helipad_spire",
		"gimmick_id": "storm_lightning",
		"gimmick_name": "机关：深渊雷暴落雷",
		"gimmick_desc": "高空周期劈下金色高压雷击阵——玩家需闪避，但被卷入雷击圈的敌人同样会遭受巨额伤害与破防！",
		"half_size": Vector2(1180.0, 820.0),
		"player_spawn": Vector2(0.0, 320.0),
		"terminal_anchor": Vector2(0.0, 0.0),
		"layout_seed": 207703,
		"difficulty_base": 1.32,
		"difficulty_per_wave": 0.14,
		"boss_id": "boss_cthulhu_os",
		"boss_title_override": "终末深渊 // CTHULHU-OS [ABYSSAL CORE]",
		"boss_hp_mult": 1.48,
		"boss_adds": ["neon_bomber", "abyss_reaper"],
		"solid_walls": [
			# Diagonal offset blast shields for high-speed slash-through flanking
			{"pos": Vector2(-430.0, -240.0), "size": Vector2(310.0, 88.0), "height": 2.3, "kind": "barrier"},
			{"pos": Vector2(430.0, 240.0),   "size": Vector2(310.0, 88.0), "height": 2.3, "kind": "barrier"},
			{"pos": Vector2(560.0, -340.0),  "size": Vector2(126.0, 126.0),"height": 3.4, "kind": "pillar"},
			{"pos": Vector2(-560.0, 340.0),  "size": Vector2(126.0, 126.0),"height": 3.4, "kind": "pillar"},
		],
		"props": [
			{"prop": "crate",    "pos": Vector2(-180.0, -560.0), "rot": 10.0,  "h": 0.96, "r": 46.0, "hp": 95.0},
			{"prop": "crate",    "pos": Vector2(180.0, -560.0),  "rot": -12.0, "h": 0.96, "r": 46.0, "hp": 95.0},
			{"prop": "crate",    "pos": Vector2(-880.0, -220.0), "rot": 32.0,  "h": 0.96, "r": 46.0, "hp": 95.0},
			{"prop": "crate",    "pos": Vector2(880.0, 220.0),   "rot": -32.0, "h": 0.96, "r": 46.0, "hp": 95.0},
			{"prop": "terminal", "pos": Vector2(-900.0, 480.0),  "rot": 48.0,  "h": 1.70, "r": 46.0, "hp": 115.0},
			{"prop": "terminal", "pos": Vector2(900.0, -480.0),  "rot": -132.0,"h": 1.70, "r": 46.0, "hp": 115.0},
		],
		"spawn_points": [
			Vector2(0.0, -600.0),
			Vector2(-880.0, -580.0),
			Vector2(880.0, -580.0),
			Vector2(-940.0, 0.0),
			Vector2(940.0, 0.0),
			Vector2(-820.0, 600.0),
			Vector2(820.0, 600.0),
		],
		"waves": [
			{
				"title": "WAVE 1 // 暴雨高架空降",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "neon_bomber", "count": 4, "sp": 0},
						{"id": "cyber_husk", "count": 3, "sp": 1},
						{"id": "eyeball_drone", "count": 3, "sp": 2},
					]},
					{"delay": 0.50, "trigger_remaining": 3, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 3},
						{"id": "tentacle_host", "count": 2, "sp": 4},
					]},
				],
			},
			{
				"title": "WAVE 2 // 雷云交叉火力",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "eyeball_drone", "count": 4, "sp": 1},
						{"id": "tentacle_host", "count": 2, "sp": 2},
						{"id": "neon_bomber", "count": 3, "sp": 5},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 0},
						{"id": "cyber_husk", "count": 3, "sp": 6},
					]},
				],
			},
			{
				"title": "WAVE 3 // 精英空降 · 雷霆收割",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 2, "sp": 0},
						{"id": "eyeball_drone", "count": 3, "sp": 3},
					]},
					{"delay": 0.60, "trigger_remaining": 2, "spawns": [
						{"id": "neon_bomber", "count": 4, "sp": 4},
						{"id": "tentacle_host", "count": 2, "sp": 1},
					]},
				],
			},
			{
				"title": "WAVE 4 // 狂暴爆破潮",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "neon_bomber", "count": 6, "sp": 3},
						{"id": "cyber_husk", "count": 4, "sp": 4},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "eyeball_drone", "count": 4, "sp": 0},
						{"id": "tentacle_host", "count": 3, "sp": 2},
					]},
				],
			},
			{
				"title": "WAVE 5 // 天台死斗协议",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 1},
						{"id": "abyss_reaper", "count": 1, "sp": 2},
						{"id": "eyeball_drone", "count": 4, "sp": 0},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "tentacle_host", "count": 2, "sp": 5},
						{"id": "neon_bomber", "count": 4, "sp": 6},
					]},
				],
			},
			{
				"title": "WAVE 6 // 终末雷劫 · 全军总攻",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 2, "sp": 0},
						{"id": "tentacle_host", "count": 3, "sp": 1},
						{"id": "neon_bomber", "count": 4, "sp": 2},
					]},
					{"delay": 0.60, "trigger_remaining": 3, "spawns": [
						{"id": "eyeball_drone", "count": 4, "sp": 3},
						{"id": "cyber_husk", "count": 4, "sp": 4},
					]},
				],
			},
		],
	},
}


static func get_theme(theme_id: String) -> Dictionary:
	return THEMES.get(theme_id, THEMES["cyber_ward"])


static func get_terminal_def(term_id: String) -> Dictionary:
	return TERMINAL_DEFS.get(term_id, TERMINAL_DEFS["cyber_chip"])


static func get_stage(stage_id: String) -> RoomData:
	var raw: Dictionary = STAGE_BLUEPRINTS.get(stage_id, STAGE_BLUEPRINTS["stage_cyber_ward"])
	return RoomData.from_dict(raw)


static func get_stage_by_index(idx: int) -> RoomData:
	var safe_i: int = clampi(idx, 0, STAGE_ORDER.size() - 1)
	return get_stage(STAGE_ORDER[safe_i])


static func list_stage_ids() -> Array[String]:
	return STAGE_ORDER.duplicate()
