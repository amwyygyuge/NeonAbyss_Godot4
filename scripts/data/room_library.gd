class_name RoomLibrary
extends RefCounted

## Single Signature Boutique Arena Catalog (Plan A: Sector-09 Abyssal Containment Helipad)
## - One deeply crafted 3-layer 2.5D diorama rooftop stage (Sunken Abyssal Pit + 3D Modular Deck + Rainy Neon Skyline)
## - 6 scripted escalation waves + Inter-Wave Cyber/Eldritch Choice Terminals + Wave 7 Boss emerging from the central pit
## - Built-in SAN Reactive Floor Shader & reserved SAN Reactive Component Hooks

const DEFAULT_STAGE_ID: String = "stage_sector09_helipad"
const STAGE_ORDER: Array[String] = [
	"stage_sector09_helipad",
	"stage_ch2_hastur",
]

## 无尽深渊：没有自己的战场，轮回按 `STAGE_ORDER` 轮换已建成的场地与 Boss。
const ENDLESS_STAGE_ID: String = "stage_endless"
const ENDLESS_ENTRY: Dictionary = {
	"id": ENDLESS_STAGE_ID,
	"blueprint": DEFAULT_STAGE_ID,
	"chapter": "∞",
	"name": "无尽深渊 // ENDLESS PROTOCOL",
	"color": Color(1.0, 0.86, 0.30, 1.0),
}

## Title-selector catalog. `blueprint` empty = battlefield not built yet: the
## chapter stays visible as a roadmap slot but can never be launched.
const CHAPTERS: Array[Dictionary] = [
	{
		"id": "stage_ch1_cthulhu",
		"blueprint": "stage_sector09_helipad",
		"chapter": "第 1 章",
		"name": "拉莱耶 · 深渊收容停机坪",
		"color": Color(0.0, 0.94, 1.0, 1.0),
	},
	{
		"id": "stage_ch2_hastur",
		"blueprint": "stage_ch2_hastur",
		"chapter": "第 2 章",
		"name": "卡尔克萨 · 黄衣剧场",
		"color": Color(1.0, 0.72, 0.02, 1.0),
	},
	{
		"id": "stage_ch3_shub",
		"blueprint": "",
		"chapter": "第 3 章",
		"name": "生化母巢 · 万千血肉培养库",
		"color": Color(0.85, 0.12, 0.28, 1.0),
	},
	{
		"id": "stage_ch4_yog",
		"blueprint": "",
		"chapter": "第 4 章",
		"name": "门扉矩阵 · 全知时空",
		"color": Color(0.55, 0.36, 0.98, 1.0),
	},
	{
		"id": "stage_ch5_nyarlathotep",
		"blueprint": "",
		"chapter": "第 5 章",
		"name": "伏行之混沌 · 宿命终局",
		"color": Color(1.0, 0.16, 0.42, 1.0),
	},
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
	"carcosa_theater": {
		"name": "卡尔克萨黄衣剧场",
		"floor_tint": Color(0.72, 0.62, 0.42, 1.0),
		"wall_tint": Color(0.34, 0.24, 0.22, 1.0),
		"ambient_color": Color(0.20, 0.14, 0.10, 1.0),
		"ambient_energy": 0.58,
		"key_color": Color(1.0, 0.72, 0.02, 1.0),
		"key_energy": 1.62,
		"fog_albedo": Color(0.36, 0.31, 0.26, 1.0),
		"neon_primary": Color(1.0, 0.72, 0.02, 1.0),
		"neon_secondary": Color(0.86, 0.86, 0.82, 1.0),
		"neon_accent": Color(0.61, 0.11, 0.35, 1.0),
		"border_color": Color(0.98, 0.90, 0.72, 1.0),
		"rain_enabled": false,
	},
}

## --- 2. Inter-Wave Holographic Choice Terminals (SAN Dual-Route Strategy inside the Single Arena) ---
const TERMINAL_DEFS: Dictionary = {
	"cyber_chip": {
		"id": "cyber_chip",
		"title": "赛博义体芯片终端",
		"short": "赛博芯片",
		"tag": "理智+ 精密义体路线",
		"desc": "三选一精密赛博芯片（弹反/太刀/枪斗），推高理智激活【战术超频】与青蓝战术网格！",
		"color": Color(0.0, 0.94, 1.0, 1.0),
		"pool_mode": "cyber",
	},
	"eldritch_pact": {
		"id": "eldritch_pact",
		"title": "古神深渊契约碑",
		"short": "深渊契约",
		"tag": "理智- 深渊狂化路线",
		"desc": "三选一高危深渊契约（暴击/斩杀/嗜血），压低理智唤醒【深渊狂化】与收容井血肉侵蚀！",
		"color": Color(0.66, 0.24, 1.0, 1.0),
		"pool_mode": "eldritch",
	},
	"supply_cache": {
		"id": "supply_cache",
		"title": "纳米战地补给舱",
		"short": "回复+强化",
		"tag": "+45 生命 · 满弹药护盾",
		"desc": "立即回复 +45 生命、补满弹药与护盾，并获取 1 次混合芯片强化。",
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
		"tag": "-20 生命 · 理智-20 · 双深渊芯片",
		"desc": "首领破封前终极豪赌：献祭 20 生命换取 2 次强力深渊契约 + 满超载！",
		"color": Color(1.0, 0.16, 0.42, 1.0),
		"pool_mode": "eldritch_double",
	},
}

## --- 3. Signature Single Arena Blueprint: SECTOR-09 ABYSSAL CONTAINMENT HELIPAD ---
const STAGE_BLUEPRINTS: Dictionary = {
	"stage_sector09_helipad": {
		"id": "stage_sector09_helipad",
		"stage_index": 1,
		"display_name": "零九区 // 深渊收容井停机坪",
		"subtitle": "雨夜高空平台 · 中央深渊收容井 · 赛博天际线",
		"theme_id": "sector09_helipad",
		"landmark_type": "sector09_pit_helipad",
		"gimmick_id": "pit_surge",
		"gimmick_name": "收容井异变：深渊过载脉冲",
		"gimmick_desc": "随波次推进中央收容井封锁逐层破损；第 4 波起井口周期涌出高能深渊电弧，第 7 波首领直接破井而出！",
		"half_size": Vector2(1580.0, 1120.0),
		"player_spawn": Vector2(0.0, 560.0),
		"terminal_anchor": Vector2(0.0, 440.0),
		"layout_seed": 207709,
		"difficulty_base": 1.0,
		"difficulty_per_wave": 0.12,
		"boss_id": "boss_cthulhu_os",
		"boss_title_override": "零九收容体 · 克苏鲁系统",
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
				"title": "第 1 波 // 零九停机坪 · 封锁警报",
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
				"title": "第 2 波 // 霓虹爆破空降",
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
				"title": "第 3 波 // 封锁松动 · 血肉滋生",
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
				"title": "第 4 波 // 精英猎杀 · 收割者空降 [收容井泄漏]",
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
				"title": "第 5 波 // 收容裂隙 · 交叉火力压制",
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
				"title": "第 6 波 // 终末防线 · 双收割者总攻",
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
	"stage_ch2_hastur": {
		"id": "stage_ch2_hastur",
		"stage_index": 2,
		"display_name": "CARCOSA-02 // 卡尔克萨黄衣剧场",
		"subtitle": "焦金舞台地砖 · 移动聚光灯 · 破损黄绸全息幕布",
		"theme_id": "carcosa_theater",
		"landmark_type": "carcosa_theater_stage",
		"gimmick_id": "none",
		"gimmick_name": "黄印舞台聚光灯",
		"gimmick_desc": "金色聚光灯沿 8 字轨道缓慢巡场（第 4 波起双灯）：灯下敌人更快更凶，但你在灯下的弹反失衡 ×1.8、风格 ×2.0，击杀额外回 12% 超载！",
		"half_size": Vector2(1500.0, 1060.0),
		"player_spawn": Vector2(0.0, 520.0),
		"terminal_anchor": Vector2(0.0, 400.0),
		"layout_seed": 302026,
		"difficulty_base": 1.03,
		"difficulty_per_wave": 0.13,
		"boss_id": "boss_hastur",
		"boss_title_override": "黄衣之王 · 哈斯塔",
		"boss_hp_mult": 1.0,
		"boss_adds": ["byakhee_dancer", "carcosa_puppeteer"],
		# 舞台两侧的破损全息剧场柱：给聚光灯下拼刀留出可绕背的立柱
		"solid_walls": [
			{"pos": Vector2(-620.0, -260.0), "size": Vector2(132.0, 132.0), "height": 3.6, "kind": "theater_pillar"},
			{"pos": Vector2(620.0, -260.0), "size": Vector2(132.0, 132.0), "height": 3.6, "kind": "theater_pillar"},
			{"pos": Vector2(-620.0, 300.0), "size": Vector2(132.0, 132.0), "height": 3.6, "kind": "theater_pillar"},
			{"pos": Vector2(620.0, 300.0), "size": Vector2(132.0, 132.0), "height": 3.6, "kind": "theater_pillar"},
		],
		"props": [
			{"prop": "crate", "pos": Vector2(-360.0, -760.0), "rot": 8.0, "h": 0.92, "r": 46.0, "hp": 90.0},
			{"prop": "crate", "pos": Vector2(360.0, -760.0), "rot": -14.0, "h": 0.92, "r": 46.0, "hp": 90.0},
			{"prop": "gurney", "pos": Vector2(-1080.0, 620.0), "rot": 26.0, "h": 1.12, "r": 54.0, "hp": 74.0},
			{"prop": "gurney", "pos": Vector2(1080.0, 620.0), "rot": -26.0, "h": 1.12, "r": 54.0, "hp": 74.0},
			{"prop": "terminal", "pos": Vector2(-1120.0, -120.0), "rot": 16.0, "h": 1.70, "r": 46.0, "hp": 110.0},
			{"prop": "terminal", "pos": Vector2(1120.0, -120.0), "rot": -16.0, "h": 1.70, "r": 46.0, "hp": 110.0},
		],
		"spawn_points": [
			Vector2(0.0, 0.0),
			Vector2(0.0, -820.0),
			Vector2(-1240.0, -780.0),
			Vector2(1240.0, -780.0),
			Vector2(-1300.0, 60.0),
			Vector2(1300.0, 60.0),
			Vector2(-1100.0, 860.0),
			Vector2(1100.0, 860.0),
		],
		"waves": [
			{
				"title": "第 1 波 // 第一幕 · 黄衣登场",
				"is_elite": false,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 1},
						{"id": "byakhee_dancer", "count": 2, "sp": 2},
					]},
					{"delay": 0.50, "trigger_remaining": 2, "spawns": [
						{"id": "byakhee_dancer", "count": 2, "sp": 4},
						{"id": "neon_bomber", "count": 2, "sp": 3},
					]},
				],
			},
			{
				"title": "第 2 波 // 丝线提线 · 傀儡入席",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "byakhee_dancer", "count": 3, "sp": 2},
						{"id": "carcosa_puppeteer", "count": 1, "sp": 6},
					]},
					{"delay": 0.55, "trigger_remaining": 2, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 1},
						{"id": "neon_bomber", "count": 3, "sp": 5},
					]},
				],
			},
			{
				"title": "第 3 波 // 双傀儡 · 黄印不死锁血",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "carcosa_puppeteer", "count": 2, "sp": 2},
						{"id": "cyber_husk", "count": 3, "sp": 4},
						{"id": "byakhee_dancer", "count": 2, "sp": 3},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "byakhee_dancer", "count": 3, "sp": 7},
						{"id": "eyeball_drone", "count": 2, "sp": 1},
					]},
				],
			},
			{
				"title": "第 4 波 // 精英登台 · 第二束聚光灯亮起",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 1, "sp": 1},
						{"id": "carcosa_puppeteer", "count": 2, "sp": 5},
						{"id": "byakhee_dancer", "count": 3, "sp": 2},
					]},
					{"delay": 0.60, "trigger_remaining": 2, "spawns": [
						{"id": "cyber_husk", "count": 3, "sp": 3},
						{"id": "neon_bomber", "count": 3, "sp": 6},
					]},
				],
			},
			{
				"title": "第 5 波 // 空中折返斩 · 三连弹反考核",
				"is_elite": false,
				"batches": [
					{"delay": 0.40, "trigger_remaining": 0, "spawns": [
						{"id": "byakhee_dancer", "count": 4, "sp": 1},
						{"id": "carcosa_puppeteer", "count": 1, "sp": 7},
						{"id": "tentacle_host", "count": 2, "sp": 3},
					]},
					{"delay": 0.55, "trigger_remaining": 3, "spawns": [
						{"id": "byakhee_dancer", "count": 3, "sp": 5},
						{"id": "neon_bomber", "count": 3, "sp": 2},
					]},
				],
			},
			{
				"title": "第 6 波 // 终幕前夜 · 双收割者与首席傀儡师",
				"is_elite": true,
				"batches": [
					{"delay": 0.45, "trigger_remaining": 0, "spawns": [
						{"id": "abyss_reaper", "count": 2, "sp": 1},
						{"id": "carcosa_puppeteer", "count": 2, "sp": 4},
						{"id": "byakhee_dancer", "count": 4, "sp": 2},
					]},
					{"delay": 0.60, "trigger_remaining": 3, "spawns": [
						{"id": "cyber_husk", "count": 4, "sp": 6},
						{"id": "byakhee_dancer", "count": 3, "sp": 7},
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


static func chapter_ids() -> Array[String]:
	var ids: Array[String] = []
	for chapter in CHAPTERS:
		ids.append(str(chapter["id"]))
	return ids

## Everything the title selector may page through: story chapters, then the
## endless mode slot, which has no battlefield of its own.
static func selector_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = CHAPTERS.duplicate()
	entries.append(ENDLESS_ENTRY)
	return entries


static func selector_index(stage_id: String) -> int:
	var canonical: String = SaveManager.canonical_stage_id(stage_id)
	var entries: Array[Dictionary] = selector_entries()
	for i in range(entries.size()):
		if str(entries[i]["id"]) == canonical:
			return i
	return 0



## 章节目录（标题选择器数据源）：`CHAPTERS` 为剧情章，`ENDLESS_ENTRY` 为无尽槽位；
## `selector_entries()` 是 UI 唯一遍历入口，`is_chapter_launchable()` 是唯一放行闸门。

static func get_chapter(stage_id: String) -> Dictionary:
	var canonical: String = SaveManager.canonical_stage_id(stage_id)
	if canonical == ENDLESS_STAGE_ID:
		return ENDLESS_ENTRY
	for chapter in CHAPTERS:
		if str(chapter["id"]) == canonical:
			return chapter
	return CHAPTERS[0]


static func chapter_index(stage_id: String) -> int:
	var canonical: String = SaveManager.canonical_stage_id(stage_id)
	if canonical == ENDLESS_STAGE_ID:
		return CHAPTERS.size()
	for i in range(CHAPTERS.size()):
		if str(CHAPTERS[i]["id"]) == canonical:
			return i
	return 0


## False for roadmap slots whose battlefield has not been built yet.
static func has_stage_content(stage_id: String) -> bool:
	var blueprint: String = str(get_chapter(stage_id).get("blueprint", ""))
	return STAGE_BLUEPRINTS.has(blueprint)


## Launch gating for the title selector: the battlefield must exist AND the profile
## must own the chapter. Roadmap slots and locked chapters are never launchable, so
## selecting them can never fall back to chapter 1 behind the player's back.
static func is_chapter_launchable(stage_id: String) -> bool:
	var canonical: String = SaveManager.canonical_stage_id(stage_id)
	if canonical == ENDLESS_STAGE_ID:
		return SaveManager.is_endless_unlocked()
	return has_stage_content(canonical) and SaveManager.is_stage_unlocked(canonical)


static func resolve_blueprint_id(stage_id: String) -> String:
	if STAGE_BLUEPRINTS.has(stage_id):
		return stage_id
	var blueprint: String = str(get_chapter(stage_id).get("blueprint", ""))
	return blueprint if STAGE_BLUEPRINTS.has(blueprint) else DEFAULT_STAGE_ID


static func get_stage(stage_id: String = "") -> RoomData:
	var wanted: String = stage_id if stage_id != "" else DEFAULT_STAGE_ID
	if not has_stage_content(wanted):
		push_warning("RoomLibrary: chapter '%s' has no battlefield yet; loading %s" % [wanted, resolve_blueprint_id(wanted)])
	return RoomData.from_dict(STAGE_BLUEPRINTS[resolve_blueprint_id(wanted)])


static func get_stage_by_index(idx: int) -> RoomData:
	var safe_i: int = clampi(idx, 0, STAGE_ORDER.size() - 1)
	return get_stage(STAGE_ORDER[safe_i])


static func list_stage_ids() -> Array[String]:
	return STAGE_ORDER.duplicate()
