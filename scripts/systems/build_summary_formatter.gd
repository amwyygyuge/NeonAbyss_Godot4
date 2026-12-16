class_name BuildSummaryFormatter
extends RefCounted

static func _weapon_name(weapon_id: String) -> String:
	var cfg: Dictionary = GameData.PRIMARY_WEAPONS.get(weapon_id, {})
	return str(cfg.get("name", weapon_id))


static func _relic_name(relic_id: String) -> String:
	if relic_id == "":
		return "未装备"
	return str(RelicCatalog.get_relic_cfg(relic_id).get("name", relic_id))


static func format_summary(summary: Dictionary) -> String:
	var text: String = "本局构筑档案\n深渊币：¢%d\n主武：%s\n遗物：%s\n\n" % [
		int(summary.get("abyss_credits", 0)),
		_weapon_name(str(summary.get("equipped_melee", "cyber_katana"))),
		_relic_name(str(summary.get("equipped_relic", ""))),
	]
	text += "\n本局黑市底盘插件\n"
	var chassis: Dictionary = summary.get("chassis_levels", {})
	var any_chassis: bool = false
	for cid in GameData.CHASSIS_UPGRADES:
		var lv: int = int(chassis.get(cid, 0))
		if lv > 0:
			any_chassis = true
			text += "%s 等级 %d/%d\n" % [GameData.CHASSIS_UPGRADES[cid].name, lv, GameData.CHASSIS_UPGRADES[cid].prices.size()]
	if not any_chassis:
		text += "尚未购买底盘插件\n"
	if bool(summary.get("revive_used", false)):
		text += "紧急备用义心：已消耗\n"
	elif bool(summary.get("revive_available", false)):
		text += "紧急备用义心：就绪（1 次免死）\n"
	text += "\n本局动作战术模组\n"
	var actions: Dictionary = summary.get("actions", {})
	var any_action: bool = false
	for aid in GameData.ACTION_UNLOCKS:
		if bool(actions.get(aid, false)):
			any_action = true
			text += str(GameData.ACTION_UNLOCKS[aid].name) + "\n"
	if not any_action:
		text += "尚未购买动作模组\n"
	var archetypes: Array = summary.get("archetypes", [])
	if not archetypes.is_empty():
		text += "\n质变流派\n"
		for line in archetypes:
			text += str(line) + "\n"
	text += "\n已选芯片与层数\n"
	var stacks: Dictionary = summary.get("upgrade_stacks", {})
	if stacks.is_empty():
		text += "尚未装载芯片，清波后前往终端。\n"
	for upgrade in GameData.UPGRADES:
		var count: int = int(stacks.get(upgrade.id, 0))
		if count > 0:
			var is_cyber: bool = str(upgrade.get("faction", "cyber")) == "cyber"
			var st: String = str(summary.get("cyber_chip_status" if is_cyber else "eldritch_chip_status", "激活"))
			text += "%s ×%d [%s]\n" % [upgrade.name, count, st]
	return text
