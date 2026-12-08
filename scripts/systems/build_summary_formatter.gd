class_name BuildSummaryFormatter
extends RefCounted

static func format_summary(summary: Dictionary) -> String:
	var text: String = "本局构筑档案\n深渊币：¢%d\n主武：%s\n遗物：%s\n\n" % [
		int(summary.get("abyss_credits", 0)),
		str(summary.get("equipped_melee", "cyber_katana")),
		str(summary.get("equipped_relic", "")) if str(summary.get("equipped_relic", "")) != "" else "未装备",
	]
	var counts: Dictionary = summary.get("synergies", {})
	for sid in GameData.SYNERGY_DEFS:
		var count: int = int(counts.get(sid, 0))
		text += "%s · %d/3 %s\n" % [GameData.SYNERGY_DEFS[sid].name, mini(count, 3), "★ 已觉醒" if count >= 3 else "未觉醒"]
	text += "\n本局黑市底盘插件\n"
	var chassis: Dictionary = summary.get("chassis_levels", {})
	var any_chassis: bool = false
	for cid in GameData.CHASSIS_UPGRADES:
		var lv: int = int(chassis.get(cid, 0))
		if lv > 0:
			any_chassis = true
			text += "%s Lv.%d/%d\n" % [GameData.CHASSIS_UPGRADES[cid].name, lv, GameData.CHASSIS_UPGRADES[cid].prices.size()]
	if not any_chassis:
		text += "尚未购买底盘插件\n"
	text += "\n本局动作战术模组\n"
	var actions: Dictionary = summary.get("actions", {})
	var any_action: bool = false
	for aid in GameData.ACTION_UNLOCKS:
		if bool(actions.get(aid, false)):
			any_action = true
			text += str(GameData.ACTION_UNLOCKS[aid].name) + "\n"
	if not any_action:
		text += "尚未购买动作模组\n"
	text += "\n已选芯片与层数\n"
	var stacks: Dictionary = summary.get("upgrade_stacks", {})
	if stacks.is_empty():
		text += "尚未装载芯片，清波后前往终端。\n"
	for upgrade in GameData.UPGRADES:
		var count: int = int(stacks.get(upgrade.id, 0))
		if count > 0:
			text += "%s ×%d\n" % [upgrade.name, count]
	return text
