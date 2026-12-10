extends Node

## Central data-driven configuration for NEON ABYSS (Steam-grade table separation).

const ARENA_HALF_SIZE := Vector2(1150.0, 820.0)
const BOSS_SPAWN_TIME := 180.0 # 3:00 compact MVP pace; also triggerable via F9 or Pause menu
## 全局难度基线：敌人出手冷却走速。抬高威胁密度而不抬高单次伤害，是「更难但不秒死」的总旋钮。
const BASE_ENEMY_CADENCE: float = 1.10

## 近战横扫按命中距离排序后逐个衰减：第 1 个目标满额，越靠后越低，避免一堆敌人等于多份满额 AOE。
const MELEE_CLEAVE_MULT: Array[float] = [1.0, 0.72, 0.52, 0.38]
const MELEE_CLEAVE_MIN_MULT: float = 0.30
## 破防衰减更缓：一刀让一堆人同时破防会让 [U] 连锁直接清场。
const MELEE_STAGGER_CLEAVE_MULT: Array[float] = [1.0, 0.85, 0.70]
const MELEE_STAGGER_CLEAVE_MIN_MULT: float = 0.70

const COLOR_CYBER_CYAN := Color(0.0, 0.94, 1.0, 1.0)
const COLOR_CYBER_MAGENTA := Color(1.0, 0.16, 0.52, 1.0)
const COLOR_CYBER_WHITE := Color(0.88, 0.97, 1.0, 1.0)
const COLOR_ABYSS_GREEN := Color(0.49, 1.0, 0.0, 1.0)
const COLOR_ABYSS_CRIMSON := Color(1.0, 0.12, 0.26, 1.0)
const COLOR_ABYSS_PURPLE := Color(0.58, 0.22, 0.96, 1.0)
const COLOR_GOLD := Color(1.0, 0.82, 0.24, 1.0)

## Protagonist decoupled unarmed animation states (5 full states)
const PLAYER_ANIM_SHEETS: Dictionary = {
	"idle": {
		"path": "res://assets/sprites/player_idle_sheet.png",
		"cols": 4,
		"rows": 2,
		"frames": 8,
		"fps": 8.0,
		"loop": true,
	},
	"run": {
		"path": "res://assets/sprites/player_run_sheet.png",
		"cols": 4,
		"rows": 3,
		"frames": 12,
		"fps": 18.0,
		"loop": true,
	},
	"dash": {
		"path": "res://assets/sprites/player_dash_sheet.png",
		"cols": 3,
		"rows": 2,
		"frames": 6,
		"fps": 26.0,
		"loop": true,
	},
	"hit": {
		"path": "res://assets/sprites/player_hit_sheet.png",
		"cols": 4,
		"rows": 1,
		"frames": 4,
		"fps": 18.0,
		"loop": false,
	},
	"death": {
		"path": "res://assets/sprites/player_death_sheet.png",
		"cols": 4,
		"rows": 2,
		"frames": 8,
		"fps": 10.0,
		"loop": false,
	},
	"brace": {
		"path": "res://assets/sprites/player_brace_sheet.png",
		"cols": 4,
		"rows": 2,
		"frames": 8,
		"fps": 18.0,
		"loop": true,
	},
	"slash": {
		"path": "res://assets/sprites/player_slash_sheet.png",
		"cols": 3,
		"rows": 2,
		"frames": 6,
		"fps": 26.0,
		"loop": false,
	},
}

const CYBER_HAND_TEXTURE := "res://assets/weapons/cyber_grip_hand.png"

## Gun-Blade Integrated Combat Arsenal:
## - Primary Melee (J): Cyber High-Frequency Katana (3-hit combo + 点按连斩（长按不连发） + Bullet-Harvest Wave)
## - Sidearm Firearms (I): Quick-fire using Kinetic Ammo charged by Katana hits / Parries / Executions (1-3 or Q/E switch)
const SIDEARM_ORDER: Array[String] = [
	"pulse_rifle",
	"neon_shotgun",
	"rail_cannon",
]

const PRIMARY_WEAPON_ORDER: Array[String] = [
	"pulse_rifle",
	"neon_shotgun",
	"rail_cannon",
]

const STYLE_RANKS: Array[Dictionary] = [
	{"id": "D", "min_pts": 0.0, "title": "漂移", "color": Color(0.55, 0.65, 0.78, 1.0), "dmg_bonus": 0.0, "crit_bonus": 0.0, "speed_bonus": 0.0, "stagger_bonus": 0.0},
	{"id": "C", "min_pts": 20.0, "title": "赛博", "color": Color(0.28, 0.88, 1.0, 1.0), "dmg_bonus": 0.03, "crit_bonus": 0.02, "speed_bonus": 0.02, "stagger_bonus": 0.04},
	{"id": "B", "min_pts": 46.0, "title": "疾驰", "color": Color(0.32, 1.0, 0.62, 1.0), "dmg_bonus": 0.06, "crit_bonus": 0.04, "speed_bonus": 0.04, "stagger_bonus": 0.08},
	{"id": "A", "min_pts": 78.0, "title": "巅峰", "color": Color(1.0, 0.84, 0.24, 1.0), "dmg_bonus": 0.10, "crit_bonus": 0.07, "speed_bonus": 0.06, "stagger_bonus": 0.12},
	{"id": "S", "min_pts": 118.0, "title": "突触", "color": Color(1.0, 0.42, 0.18, 1.0), "dmg_bonus": 0.15, "crit_bonus": 0.10, "speed_bonus": 0.08, "stagger_bonus": 0.16},
	{"id": "SS", "min_pts": 168.0, "title": "野性", "color": Color(1.0, 0.16, 0.56, 1.0), "dmg_bonus": 0.20, "crit_bonus": 0.13, "speed_bonus": 0.10, "stagger_bonus": 0.20},
	{"id": "ABYSS", "min_pts": 230.0, "title": "深渊", "color": Color(0.76, 0.32, 1.0, 1.0), "dmg_bonus": 0.26, "crit_bonus": 0.16, "speed_bonus": 0.12, "stagger_bonus": 0.25},
]

const PRIMARY_WEAPONS: Dictionary = {
	"pulse_rifle": {
		"id": "pulse_rifle",
		"slot": 1,
		"name": "高频脉冲枪",
		"short_name": "脉冲枪",
		"category": "gun",
		"faction": "cyber",
		"desc": "高速双发点射，远程稳定补刀。",
		"texture_path": "res://assets/weapons/weapon_pulse_rifle.png",
		"sprite_scale": 0.175,
		"pivot_offset": Vector2(14.0, 2.0),
		"muzzle_offset": Vector2(36.0, -3.0),
		"color": Color(0.0, 0.94, 1.0, 1.0),
		"base_damage": 16.0,
		"stagger_damage": 8.0,
		"ammo_cost": 6.0,
		"base_cooldown": 0.18,
		"base_speed": 980.0,
		"base_projectiles": 2,
		"base_pierce": 0,
		"spread_rad": 0.07,
		"proj_radius": 5.5,
		"proj_life": 1.25,
		"recoil_kick": 5.5,
		"recoil_rot": 0.12,
		"muzzle_scale": 1.0,
		"sfx": "shoot",
		"range": 620.0,
	},
	"neon_shotgun": {
		"id": "neon_shotgun",
		"slot": 2,
		"name": "霓虹重型霰弹",
		"short_name": "霰弹枪",
		"category": "gun",
		"faction": "cyber",
		"desc": "5 发重轰破防；两喷失衡接 [U]，并轰飞自爆虫。",
		"texture_path": "res://assets/weapons/weapon_neon_shotgun.png",
		"sprite_scale": 0.195,
		"pivot_offset": Vector2(15.0, 2.0),
		"muzzle_offset": Vector2(42.0, -3.5),
		"color": Color(1.0, 0.30, 0.48, 1.0),
		"base_damage": 15.0,
		"stagger_damage": 8.0,
		"ammo_cost": 14.0,
		"base_cooldown": 0.34,
		"base_speed": 860.0,
		"base_projectiles": 5,
		"base_pierce": 0,
		"spread_rad": 0.082,
		"proj_radius": 5.8,
		"proj_life": 0.50,
		"recoil_kick": 13.5,
		"recoil_rot": 0.32,
		"muzzle_scale": 1.75,
		"sfx": "shotgun",
		"range": 400.0,
		"launches_bomber": true,
	},
	"rail_cannon": {
		"id": "rail_cannon",
		"slot": 3,
		"name": "贯穿轨道炮",
		"short_name": "轨道炮",
		"category": "charge_rail",
		"faction": "cyber",
		"desc": "全屏贯穿清场，撕裂失衡目标与首领；首领无额外处决加成。",
		"texture_path": "res://assets/weapons/weapon_rail_cannon.png",
		"sprite_scale": 0.195,
		"pivot_offset": Vector2(16.0, 1.5),
		"muzzle_offset": Vector2(47.0, -1.5),
		"color": Color(0.68, 0.96, 1.0, 1.0),
		"base_damage": 135.0,
		"stagger_damage": 70.0,
		"staggered_boss_mult": 1.15,
		"ammo_cost": 40.0,
		"base_cooldown": 0.78,
		"charge_time": 0.12,
		"beam_width": 26.0,
		"recoil_kick": 15.0,
		"recoil_rot": 0.26,
		"muzzle_scale": 2.0,
		"sfx": "laser",
		"range": 780.0,
		"launches_bomber": true,
	},
	"cyber_katana": {
		"id": "cyber_katana",
		"slot": 0,
		"name": "赛博高频太刀",
		"short_name": "高频太刀",
		"category": "melee",
		"faction": "eldritch",
		"desc": "[J] 三段连斩削韧攒弹；重斩破防、劈弹攒剑气。",
		"texture_path": "res://assets/weapons/weapon_cyber_katana.png",
		"sprite_scale": 0.215,
		"pivot_offset": Vector2(22.0, 0.0),
		"muzzle_offset": Vector2(54.0, 0.0),
		"color": Color(0.0, 0.96, 1.0, 1.0),
		"accent_color": Color(1.0, 0.18, 0.62, 1.0),
		"base_damage": 22.0,
		"stagger_damage": 30.0,
		"base_cooldown": 0.28,
		"slash_radius": 96.0,
		"slash_arc_deg": 116.0,
		"deflect_bullets": false,
		"recoil_kick": -8.0,
		"sfx": "katana_slash",
		"range": 128.0,
	},
}

const WEAPONS: Dictionary = {
	"pulse_rifle": {
		"id": "pulse_rifle",
		"name": "高频义体脉冲枪",
		"faction": "cyber",
		"desc": "稳定连射，远程点杀。",
		"color": Color(0.0, 0.94, 1.0, 1.0),
		"base_damage": 14.0,
		"base_cooldown": 0.24,
		"base_speed": 880.0,
		"base_pierce": 0,
		"base_projectiles": 1,
		"range": 620.0,
	},
	"arc_drone": {
		"id": "arc_drone",
		"name": "战术拦截无人机",
		"faction": "cyber",
		"desc": "环绕主角，自动点射削韧。",
		"color": Color(1.0, 0.16, 0.52, 1.0),
		"base_damage": 10.0,
		"base_cooldown": 0.68,
		"base_speed": 740.0,
		"base_count": 2,
		"range": 400.0,
	},
	"rail_laser": {
		"id": "rail_laser",
		"name": "贯穿轨道激光",
		"faction": "cyber",
		"desc": "蓄能穿透激光，直线清场。",
		"color": Color(0.75, 0.96, 1.0, 1.0),
		"base_damage": 52.0,
		"base_cooldown": 2.60,
		"width": 22.0,
		"range": 740.0,
	},
	"abyss_tentacle": {
		"id": "abyss_tentacle",
		"name": "深渊触手鞭",
		"faction": "eldritch",
		"desc": "触手抽打周围叠失衡，低理智增伤。",
		"color": Color(0.58, 0.22, 0.96, 1.0),
		"base_damage": 30.0,
		"base_cooldown": 1.75,
		"base_strikes": 2,
		"range": 250.0,
	},
}

## 敌人伤害双通道：只用一个 contact_damage 会让「贴脸走位税」和「可读招式」绑死，
## 想压低连续掉血就必然把预警招式也削废。两条通道分开调：
## - contact_damage：身体接触的走位税，小额、可反复触发，负责逼换位不负责击杀。
## - attack_damage：所有带预警招式的底伤（突进/爆炸/弹幕/地火/首领触手），吃一次约 9%~19% 生命。
## HP 按玩家 1 波无升级 DPS 反推：杂兵 0.5~1.2 秒、精英 6~8 秒、首领 35~40 秒。
const ENEMIES: Dictionary = {
	"cyber_husk": {
		"id": "cyber_husk",
		"name": "异化义体兵",
		"hp": 135.0,
		"stagger_max": 68.0,
		"speed": 158.0,
		"radius": 17.0,
		"contact_damage": 5.0,
		"attack_damage": 18.0,
		"xp": 18,
		"score": 55,
		"color": Color(0.95, 0.25, 0.42, 1.0),
		"accent": Color(0.49, 1.0, 0.0, 1.0),
		"ai": "chaser",
		"sprite_path": "res://assets/sprites/enemy_husk.png",
		"sheet_path": "res://assets/sprites/enemy_husk_sheet.png",
		"sheet_cols": 4,
		"sheet_rows": 3,
		"anim_fps": 18.0,
	},
	"neon_bomber": {
		"id": "neon_bomber",
		"name": "霓虹自爆虫",
		"hp": 82.0,
		"stagger_max": 46.0,
		"speed": 234.0,
		"radius": 15.0,
		"contact_damage": 6.0,
		"attack_damage": 24.0,
		"xp": 24,
		"score": 80,
		"color": Color(1.0, 0.45, 0.08, 1.0),
		"accent": Color(1.0, 0.92, 0.25, 1.0),
		"ai": "bomber",
		"explosion_radius": 116.0,
		"sprite_path": "res://assets/sprites/enemy_bomber.png",
		"sheet_path": "res://assets/sprites/enemy_bomber_sheet.png",
		"sheet_cols": 4,
		"sheet_rows": 3,
		"anim_fps": 18.0,
	},
	"eyeball_drone": {
		"id": "eyeball_drone",
		"name": "邪眼弹幕无人机",
		"hp": 168.0,
		"stagger_max": 80.0,
		"speed": 110.0,
		"radius": 19.0,
		"contact_damage": 4.0,
		"attack_damage": 12.0,
		"xp": 34,
		"score": 115,
		"color": Color(0.49, 1.0, 0.0, 1.0),
		"accent": Color(1.0, 0.12, 0.26, 1.0),
		"ai": "shooter",
		"shoot_cd": 1.65,
		"preferred_dist": 290.0,
		"sprite_path": "res://assets/sprites/enemy_eyeball.png",
		"sheet_path": "res://assets/sprites/enemy_eyeball_sheet.png",
		"sheet_cols": 4,
		"sheet_rows": 3,
		"anim_fps": 12.0,
	},
	"tentacle_host": {
		"id": "tentacle_host",
		"name": "触手聚合体",
		"hp": 310.0,
		"stagger_max": 135.0,
		"speed": 88.0,
		"radius": 25.0,
		"contact_damage": 5.0,
		"attack_damage": 20.0,
		"xp": 55,
		"score": 195,
		"color": Color(0.58, 0.22, 0.96, 1.0),
		"accent": Color(0.49, 1.0, 0.0, 1.0),
		"ai": "hazard_caster",
		"shoot_cd": 2.15,
		"preferred_dist": 245.0,
		"sprite_path": "res://assets/sprites/enemy_tentacle.png",
		"sheet_path": "res://assets/sprites/enemy_tentacle_sheet.png",
		"sheet_cols": 4,
		"sheet_rows": 3,
		"anim_fps": 12.0,
	},
	"abyss_reaper": {
		"id": "abyss_reaper",
		"name": "深渊收割者 [精英]",
		"hp": 780.0,
		"stagger_max": 210.0,
		"speed": 148.0,
		"radius": 29.0,
		"contact_damage": 8.0,
		"attack_damage": 22.0,
		"xp": 135,
		"score": 500,
		"color": Color(1.0, 0.12, 0.26, 1.0),
		"accent": Color(0.58, 0.22, 0.96, 1.0),
		"ai": "elite_reaper",
		"shoot_cd": 1.55,
		"sprite_path": "res://assets/sprites/enemy_reaper.png",
		"sheet_path": "res://assets/sprites/enemy_reaper_sheet.png",
		"sheet_cols": 4,
		"sheet_rows": 3,
		"anim_fps": 14.0,
	},
	"deep_one_raider": {
		"id": "deep_one_raider",
		"name": "深潜者突击兵",
		"hp": 128.0,
		"stagger_max": 64.0,
		"speed": 215.0,
		"radius": 17.0,
		"contact_damage": 5.0,
		"attack_damage": 16.0,
		"xp": 26,
		"score": 105,
		"color": Color(0.14, 0.86, 0.68, 1.0),
		"accent": Color(0.49, 1.0, 0.0, 1.0),
		"ai": "deep_one",
		"sprite_path": "res://assets/sprites/enemy_deep_one.png",
		"sheet_path": "res://assets/sprites/enemy_deep_one_sheet.png",
		"sheet_cols": 4,
		"sheet_rows": 3,
		"anim_fps": 20.0,
	},
	"star_spawn_brood": {
		"id": "star_spawn_brood",
		"name": "星之眷属卵囊体",
		"hp": 232.0,
		"stagger_max": 95.0,
		"speed": 92.0,
		"radius": 23.0,
		"contact_damage": 4.0,
		"attack_damage": 12.0,
		"xp": 44,
		"score": 165,
		"color": Color(0.32, 0.88, 0.36, 1.0),
		"accent": Color(0.62, 0.24, 0.96, 1.0),
		"ai": "brood_caster",
		"shoot_cd": 2.1,
		"preferred_dist": 270.0,
		"sprite_path": "res://assets/sprites/enemy_star_spawn.png",
		"sheet_path": "res://assets/sprites/enemy_star_spawn_sheet.png",
		"sheet_cols": 4,
		"sheet_rows": 3,
		"anim_fps": 12.0,
	},
	"spawn_larva": {
		"id": "spawn_larva",
		"name": "深渊触手幼体",
		"hp": 46.0,
		"stagger_max": 28.0,
		"speed": 250.0,
		"radius": 12.0,
		"contact_damage": 3.0,
		"attack_damage": 10.0,
		"xp": 8,
		"score": 30,
		"color": Color(0.55, 1.0, 0.22, 1.0),
		"accent": Color(1.0, 0.16, 0.42, 1.0),
		"ai": "chaser",
		"sprite_path": "res://assets/sprites/enemy_spawn_larva.png",
		"sheet_path": "res://assets/sprites/enemy_spawn_larva_sheet.png",
		"sheet_cols": 4,
		"sheet_rows": 3,
		"anim_fps": 22.0,
	},
	"boss_cthulhu_os": {
		"id": "boss_cthulhu_os",
		"name": "深渊主机 · 克苏鲁系统",
		# 6200 时整场仅 25~35 秒：第二幕（70%→40%）撑不满两轮激光，幕脚本根本来不及展开。
		# 翻倍后无条件 ≈70~80 秒，三幕各约 22/22/30 秒；幕开关节奏（laser_cd 10.5/8.0）才有意义。
		"hp": 12400.0,
		"stagger_max": 400.0,
		"speed": 88.0,
		"radius": 58.0,
		"contact_damage": 10.0,
		"attack_damage": 26.0,
		"xp": 400,
		"score": 3200,
		"color": Color(0.68, 0.16, 1.0, 1.0),
		"accent": Color(0.49, 1.0, 0.0, 1.0),
		"actor_script": "res://scripts/entities/cthulhu_boss.gd",
		"ai": "boss",
		"is_boss": true,
		"sprite_path": "res://assets/sprites/boss_cthulhu_os.png",
		"sheet_path": "res://assets/sprites/boss_cthulhu_os_sheet.png",
		"sheet_cols": 10,
		"sheet_rows": 6,
		"anim_fps": 52.0,
	},
}

const CHASSIS_UPGRADES: Dictionary = {
	"max_hp": {"name": "纳米骨骼强化", "prices": [35, 50, 70, 95, 125], "desc": "最大生命 +12，并回复 12 点生命"},
	"max_guard": {"name": "神经弧盾电容", "prices": [40, 60, 85, 110], "desc": "护盾上限 +15 / 回复 +8%"},
	"max_ammo": {"name": "压弹矩阵弹匣", "prices": [40, 60, 85, 110], "desc": "弹药上限 +15 / 太刀命中回弹 +0.5"},
	"revive_core": {"name": "紧急备用义心", "prices": [140], "desc": "一次免死：回复 40% 生命 / 1.4 秒无敌"},
}
const ACTION_UNLOCKS: Dictionary = {
	"act_double_dash": {"name": "二段相位冲刺", "cost": 65, "desc": "冲刺后 0.45 秒内可再冲刺，耗 14 护盾"},
	"act_dash_thrust": {"name": "闪避突刺斩", "cost": 75, "desc": "冲刺后 0.35 秒内 [J]：120 像素穿刺 / ×1.35"},
	"act_quick_reload": {"name": "枪刀瞬切装填", "cost": 85, "desc": "[I] 后 0.45 秒内 [J] 命中：+18 弹药 / 清枪械冷却"},
	"act_riposte_wave": {"name": "金光反击大剑气", "cost": 105, "desc": "弹反后 [J] 释放 ×1.2 穿透剑气"},
	"act_chain_exec": {"name": "链式瞬闪三连斩", "cost": 115, "desc": "[U] 后 1.1 秒内 540 像素连锁，至多 3 链"},
	"act_san_preset": {"name": "理智神经校准仪", "cost": 90, "desc": "商店解锁三档随时切换：60 均衡 / 80 精密 / 25 狂化"},
}
const SHOP_SUPPLIES: Dictionary = {
	"supply_medkit": {"name": "纳米急救凝胶", "cost": 35, "desc": "+35 生命"},
	"supply_san_cyber": {"name": "神经稳定剂", "cost": 30, "desc": "+22 理智（偏向精密义体）"},
	"supply_san_abyss": {"name": "古神低语安瓿", "cost": 30, "desc": "-22 理智，+30% 超载（偏向深渊狂化）"},
}
## 古神协议（难度词条）唯一数据源：热力值决定局内深渊币 / 局末得分倍率。
## `ProtocolRules` 消费本表，UI 只读本表，禁止在别处再维护一份热力表。
const PROTOCOL_DEFS: Dictionary = {
	"proto_haste": {
		"name": "疾风深渊",
		"heat": 1,
		"desc": "敌人移速与攻频 +18%",
	},
	"proto_tight_parry": {
		"name": "铁壁严苛",
		"heat": 2,
		"desc": "弹反窗 -0.03 秒，金光反击 +20%",
	},
	"proto_elite_surge": {
		"name": "眷属潮涌",
		"heat": 2,
		"desc": "每波 +1 精英",
	},
	"proto_san_drift": {
		"name": "理智失控",
		"heat": 1,
		"desc": "SAN 波动 ×1.5",
	},
	"proto_glass_hero": {
		"name": "玻璃义体",
		"heat": 2,
		"desc": "受伤 +35%，暴击率 +10%",
	},
	"proto_boss_frenzy": {
		"name": "古神狂怒",
		"heat": 3,
		"desc": "Boss 生命 +30%，开局即二阶段",
	},
}
const PROTOCOL_ORDER: Array[String] = [
	"proto_haste",
	"proto_tight_parry",
	"proto_elite_surge",
	"proto_san_drift",
	"proto_glass_hero",
	"proto_boss_frenzy",
]

const UPGRADES: Array[Dictionary] = [
	# --- Cyber Action Modules (Parry / Katana / Gun-Blade / Dodge Archetypes, boosts 理智 >= 75 Cyber Sync!) ---
	{
		"id": "cyber_parry_arc",
		"name": "神经反制电弧",
		"faction": "cyber",
		"tag": "弹反流派",
		"desc": "弹反窗 +0.03 秒；弹反释放电弧削韧。理智 +10。",
		"icon_path": "res://assets/ui/icon_cyber_overclock_fire.png",
		"san_delta": 10.0,
		"max_stacks": 3,
		"effect": {"parry_window_add": 0.03, "parry_lightning": 1},
	},
	{
		"id": "cyber_parry_prism",
		"name": "相位折射棱镜",
		"faction": "cyber",
		"tag": "弹反流派",
		"desc": "弹反折射 +2 发削韧侧翼弹。理智 +8。",
		"icon_path": "res://assets/ui/icon_cyber_split_barrel.png",
		"san_delta": 8.0,
		"max_stacks": 3,
		"effect": {"parry_split": 2},
	},
	{
		"id": "cyber_gunblade_core",
		"name": "枪斗磁轨核心",
		"faction": "cyber",
		"tag": "枪斗流派",
		"desc": "副手伤害 +28%、穿透 +1；切枪后 1.5 秒暴击 +26%。理智 +8。",
		"icon_path": "res://assets/ui/icon_cyber_pierce_rounds.png",
		"san_delta": 8.0,
		"max_stacks": 3,
		"effect": {"sidearm_dmg_mult": 0.28, "pulse_pierce": 1, "quickdraw_crit": 0.26},
	},
	{
		"id": "cyber_iai_afterimage",
		"name": "终结残影剑气",
		"faction": "cyber",
		"tag": "太刀流派",
		"desc": "太刀攻速 +12%；第 3 段斩出 2 道侧翼剑气。理智 +10。",
		"icon_path": "res://assets/ui/icon_cyber_unlock_laser.png",
		"san_delta": 10.0,
		"max_stacks": 3,
		"effect": {"fire_rate_mult": 0.12, "iai_extra_waves": 2},
	},
	{
		"id": "cyber_resonance_blade",
		"name": "高频共振刃",
		"faction": "cyber",
		"tag": "太刀流派",
		"desc": "攻速 +14%；第 3 段破防 +28%，回复 18 生命。理智 +12。",
		"icon_path": "res://assets/ui/icon_cyber_nano_armor.png",
		"san_delta": 12.0,
		"max_stacks": 4,
		"effect": {"fire_rate_mult": 0.14, "stagger_mult": 0.28, "heal": 18.0},
	},
	{
		"id": "cyber_thruster",
		"name": "相位推进靴",
		"faction": "cyber",
		"tag": "闪避流派",
		"desc": "移速 +12%，闪避冷却 -20%，子弹时间 +0.18 秒。理智 +8。",
		"icon_path": "res://assets/ui/icon_cyber_thruster.png",
		"san_delta": 8.0,
		"max_stacks": 3,
		"effect": {"move_speed_mult": 0.12, "dash_cd_mult": -0.20, "slowmo_add": 0.18},
	},
	{
		"id": "cyber_ammo_capacitor",
		"name": "战术节弹回路",
		"faction": "cyber",
		"tag": "枪斗流派",
		"desc": "副手耗弹 -18%，太刀命中 +8 弹药；回理智 25、生命 15。",
		"icon_path": "res://assets/ui/icon_cyber_san_firewall.png",
		"san_delta": 25.0,
		"max_stacks": 3,
		"effect": {"ammo_cost_reduction": 0.18, "melee_ammo_bonus": 2.0, "heal": 15.0},
	},
	{
		"id": "cyber_unlock_drone",
		"name": "部署：战术拦截无人机",
		"faction": "cyber",
		"tag": "战术辅助",
		"desc": "部署战术拦截无人机，自动点射削韧。理智 +10。",
		"icon_path": "res://assets/ui/icon_cyber_unlock_drone.png",
		"san_delta": 10.0,
		"max_stacks": 3,
		"effect": {"weapon_upgrade": "arc_drone"},
	},
	# --- Eldritch High-Risk Action Blessings (Drains 理智 <= 30 to awaken Abyss Frenzy!) ---
	{
		"id": "eldritch_blood_lens",
		"name": "血瞳处决镜片",
		"faction": "eldritch",
		"tag": "处决流派",
		"desc": "暴击 +12%、暴伤 +25%；对失衡与首领 +22%。理智 -18。",
		"icon_path": "res://assets/ui/icon_eldritch_blood_lens.png",
		"san_delta": -18.0,
		"max_stacks": 3,
		"effect": {"crit_chance": 0.12, "crit_mult": 0.25, "staggered_dmg_mult": 0.22},
	},
	{
		"id": "eldritch_flesh_siphon",
		"name": "血肉吞噬神经",
		"faction": "eldritch",
		"tag": "处决流派",
		"desc": "斩杀回血 +3、冷却 -1.5 秒；全局伤害 +12%。理智 -18。",
		"icon_path": "res://assets/ui/icon_eldritch_flesh_siphon.png",
		"san_delta": -18.0,
		"max_stacks": 3,
		"effect": {"exec_heal_add": 3.0, "exec_heal_cd_sub": 1.5, "damage_mult": 0.12},
	},
	{
		"id": "eldritch_void_echo",
		"name": "虚空爆影闪步",
		"faction": "eldritch",
		"tag": "闪避流派",
		"desc": "冲刺/极限闪避留下高削韧毒刺新星；伤害 +14%。理智 -20。",
		"icon_path": "res://assets/ui/icon_eldritch_void_echo.png",
		"san_delta": -20.0,
		"max_stacks": 3,
		"effect": {"damage_mult": 0.14, "dash_nova": 1},
	},
	{
		"id": "eldritch_whisper_frenzy",
		"name": "深渊超载低语",
		"faction": "eldritch",
		"tag": "狂暴流派",
		"desc": "超载充能 +28%，击杀延时 +0.35 秒，低理智增伤强化。理智 -22。",
		"icon_path": "res://assets/ui/icon_eldritch_whisper_frenzy.png",
		"san_delta": -22.0,
		"max_stacks": 3,
		"effect": {"overdrive_gain_mult": 0.28, "overdrive_ext_add": 0.35, "madness_power": 0.22},
	},
	{
		"id": "eldritch_graze_feast",
		"name": "擦弹虚空反噬",
		"faction": "eldritch",
		"tag": "闪避流派",
		"desc": "擦弹与极限闪避发射追踪虚空弹；额外回弹与超载。理智 -16。",
		"icon_path": "res://assets/ui/icon_eldritch_graze_feast.png",
		"san_delta": -16.0,
		"max_stacks": 3,
		"effect": {"graze_retaliate": 1, "damage_mult": 0.10},
	},
	{
		"id": "eldritch_tentacle",
		"name": "古神契约：深渊触手鞭",
		"faction": "eldritch",
		"tag": "深渊辅助",
		"desc": "激活/强化深渊触手鞭，周期抽打叠失衡。理智 -18。",
		"icon_path": "res://assets/ui/icon_eldritch_tentacle.png",
		"san_delta": -18.0,
		"max_stacks": 3,
		"effect": {"weapon_upgrade": "abyss_tentacle"},
	},
]

# Hardcore Action Pacing: Lean enemy caps (9 -> 20) with aggressive mixed squads & clear red/gold duels!
const WAVES: Array[Dictionary] = [
	{
		"index": 1,
		"title": "第 01 区 // 霓虹暗巷 · 试刃",
		"start_time": 0.0,
		"spawn_interval": 1.65,
		"max_enemies": 9,
		"weights": {"cyber_husk": 56, "eyeball_drone": 30, "neon_bomber": 14},
	},
	{
		"index": 2,
		"title": "第 02 区 // 义体猎杀小队",
		"start_time": 38.0,
		"spawn_interval": 1.35,
		"max_enemies": 13,
		"weights": {"cyber_husk": 34, "neon_bomber": 24, "eyeball_drone": 26, "tentacle_host": 16},
	},
	{
		"index": 3,
		"title": "第 03 区 // 血肉服务器 · 精英压境",
		"start_time": 82.0,
		"spawn_interval": 1.10,
		"max_enemies": 17,
		"weights": {"cyber_husk": 24, "neon_bomber": 22, "eyeball_drone": 24, "tentacle_host": 20, "abyss_reaper": 10},
	},
	{
		"index": 4,
		"title": "第 04 区 // 深渊协议 · 终末高压",
		"start_time": 128.0,
		"spawn_interval": 0.94,
		"max_enemies": 22,
		"weights": {"cyber_husk": 18, "neon_bomber": 20, "eyeball_drone": 22, "tentacle_host": 22, "abyss_reaper": 18},
	},
]

func get_wave_for_time(elapsed: float) -> Dictionary:
	var current: Dictionary = WAVES[0]
	for w in WAVES:
		if elapsed >= float(w["start_time"]):
			current = w
	return current

func pick_weighted_enemy(weights: Dictionary) -> String:
	var total: int = 0
	for k in weights.keys():
		total += int(weights[k])
	if total <= 0:
		return "cyber_husk"
	var roll: int = randi() % total
	var acc: int = 0
	for k in weights.keys():
		acc += int(weights[k])
		if roll < acc:
			return str(k)
	return "cyber_husk"


func get_style_rank(pts: float) -> Dictionary:
	var best: Dictionary = STYLE_RANKS[0]
	for r in STYLE_RANKS:
		if pts >= float(r["min_pts"]):
			best = r
	return best


## 横扫衰减查询：rank 是本刀实际吃伤害的第几个目标（按距离升序，0 = 最近）。
func melee_cleave_mult(rank: int) -> float:
	return _ranked_cleave_mult(MELEE_CLEAVE_MULT, MELEE_CLEAVE_MIN_MULT, rank)


func melee_cleave_stagger_mult(rank: int) -> float:
	return _ranked_cleave_mult(MELEE_STAGGER_CLEAVE_MULT, MELEE_STAGGER_CLEAVE_MIN_MULT, rank)


func _ranked_cleave_mult(table: Array[float], floor_value: float, rank: int) -> float:
	if rank < 0:
		return 0.0
	if rank < table.size():
		return table[rank]
	return floor_value
