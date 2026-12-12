class_name UpgradeStatMeta
extends RefCounted

## 奖励芯片卡数值行元数据（唯一排版规则表）。
## 数值只来自 GameData.UPGRADES[i].effect；本表只描述「怎么读这个 key」，
## 严禁在此写死数值 —— 窗口等参数一律引用 GameData 常量。
## 语气不由正负号推断：better 声明「越高越好 / 越低越好」，于是同一 key
## （如 move_speed_mult、dash_cd_mult、fire_rate_mult）在不同卡上会自动判成收益或代价。

enum Tone { BUFF, COST, MECHANIC }
enum Better { HIGHER, LOWER }
enum Unit { PERCENT, FLAT, SECONDS, SHOTS, LAYERS, MECHANIC }

const GROUP_QUICKDRAW := "quickdraw"
const GROUP_POST_DASH := "post_dash"

## display_sign 把「以削减量存储」的 key 翻转成带号显示（耗弹 -20%、冷却 -1.5 秒）。
const STATS: Dictionary = {
	# --- 弹反 / 神经标记 ---
	"parry_window_add": {"label": "弹反窗口", "unit": Unit.SECONDS, "better": Better.HIGHER},
	"parry_lightning": {"label": "弹反电弧削韧", "unit": Unit.MECHANIC, "better": Better.HIGHER},
	"parry_slowmo_add": {"label": "时缓延长", "unit": Unit.SECONDS, "better": Better.HIGHER},
	"parry_split": {"label": "弹反折射弹", "unit": Unit.SHOTS, "better": Better.HIGHER},
	"neural_mark_cap_add": {"label": "神经标记上限", "unit": Unit.FLAT, "better": Better.HIGHER},
	"parry_mark_bonus": {"label": "弹反标记", "unit": Unit.LAYERS, "better": Better.HIGHER},
	# --- 枪斗 / 太刀 ---
	"sidearm_dmg_mult": {"label": "副手伤害", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"pulse_pierce": {"label": "穿透", "unit": Unit.FLAT, "better": Better.HIGHER},
	"quickdraw_crit": {"label": "暴击率", "unit": Unit.PERCENT, "better": Better.HIGHER, "group": GROUP_QUICKDRAW},
	"quickdraw_crit_mult": {"label": "暴击伤害", "unit": Unit.PERCENT, "better": Better.HIGHER, "group": GROUP_QUICKDRAW},
	"finisher_dmg_mult": {"label": "重斩伤害", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"iai_extra_waves": {"label": "侧翼剑气", "unit": Unit.SHOTS, "better": Better.HIGHER},
	"ammo_cost_reduction": {"label": "副手耗弹", "unit": Unit.PERCENT, "better": Better.LOWER, "display_sign": -1.0},
	"melee_ammo_bonus": {"label": "太刀命中回弹", "unit": Unit.FLAT, "better": Better.HIGHER},
	# --- 通用战斗手感 ---
	"move_speed_mult": {"label": "移速", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"dash_cd_mult": {"label": "闪避冷却", "unit": Unit.PERCENT, "better": Better.LOWER},
	"dash_haste_bonus": {"label": "攻速", "unit": Unit.PERCENT, "better": Better.HIGHER, "group": GROUP_POST_DASH},
	"stagger_mult": {"label": "削韧", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"staggered_dmg_mult": {"label": "对失衡伤害", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"heal": {"label": "回复生命", "unit": Unit.FLAT, "better": Better.HIGHER},
	"fire_rate_mult": {"label": "攻速", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"max_guard_add": {"label": "护盾上限", "unit": Unit.FLAT, "better": Better.HIGHER},
	"max_ammo_add": {"label": "弹药上限", "unit": Unit.FLAT, "better": Better.HIGHER},
	"crit_chance": {"label": "暴击率", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"crit_mult": {"label": "暴击伤害", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"frenzy_combo_dmg": {"label": "连击伤害", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"damage_mult": {"label": "全局伤害", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"dmg_taken_add": {"label": "承伤", "unit": Unit.PERCENT, "better": Better.LOWER},
	"exec_heal_add": {"label": "斩杀回血", "unit": Unit.FLAT, "better": Better.HIGHER},
	"exec_heal_cd_sub": {"label": "斩杀回血冷却", "unit": Unit.SECONDS, "better": Better.LOWER, "display_sign": -1.0},
	"frenzy_lifesteal_cd_sub": {"label": "嗜血冷却", "unit": Unit.SECONDS, "better": Better.LOWER, "display_sign": -1.0},
	"overdrive_gain_mult": {"label": "超载充能", "unit": Unit.PERCENT, "better": Better.HIGHER},
	"overdrive_ext_add": {"label": "击杀延长超载", "unit": Unit.SECONDS, "better": Better.HIGHER},
	"madness_power": {"label": "低理智增伤", "unit": Unit.PERCENT, "better": Better.HIGHER},
	# --- 召唤/召唤强化：具体武器名与说明来自 WEAPONS，不在此重复 ---
	"weapon_upgrade": {"label": "部署", "unit": Unit.MECHANIC, "better": Better.HIGHER},
	"dash_nova": {"label": "冲刺 · 毒刺新星", "unit": Unit.MECHANIC, "better": Better.HIGHER},
}

## 每层 +1 的召唤类芯片：动词与量词按武器区分，名称/说明从 GameData.WEAPONS 取。
const WEAPON_SUMMONS: Dictionary = {
	"arc_drone": {"verb": "部署", "unit": "架"},
	"abyss_tentacle": {"verb": "强化", "unit": "级"},
}
