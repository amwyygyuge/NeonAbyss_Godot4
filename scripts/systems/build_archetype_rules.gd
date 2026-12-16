class_name BuildArchetypeRules
extends RefCounted

## P2 质变流派规则：只用现有芯片 tag，不复制 GameData 的卡表。
## 有效层数 = Σ(该 tag 芯片层数 × 当前阵营芯片效率)，向下取整；休眠卡不算进度。

const THRESHOLD: int = 3
const TAG_KATANA: String = "太刀流派"
const TAG_EXECUTION: String = "处决流派"
const TAG_DODGE: String = "闪避流派"
const TRACKED_TAGS: Array[String] = [TAG_KATANA, TAG_EXECUTION, TAG_DODGE]
const ARCHETYPES: Dictionary = {
	TAG_KATANA: {
		"id": "katana",
		"name": "太刀·终结剑势",
		"short": "太刀",
		"desc": "终结重斩必定暴击，并追加 2 道残影剑气",
		"color": Color(0.98, 0.82, 0.32, 1.0),
	},
	TAG_EXECUTION: {
		"id": "execution",
		"name": "处决·猎首连锁",
		"short": "处决",
		"desc": "处决血线 20%→25%，处决后下一刀太刀必暴",
		"color": Color(1.0, 0.32, 0.46, 1.0),
	},
	TAG_DODGE: {
		"id": "dodge",
		"name": "闪避·相位回流",
		"short": "闪避",
		"desc": "完美闪避立刻刷新冲刺冷却，追击窗口 +0.4 秒",
		"color": Color(0.52, 0.88, 1.0, 1.0),
	},
}


static func is_tracked_tag(tag: String) -> bool:
	return ARCHETYPES.has(tag)


static func calculate_effective_stacks(upgrade_stacks: Dictionary, efficiency_by_faction: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for tag in TRACKED_TAGS:
		result[tag] = 0
	for upgrade in GameData.UPGRADES:
		var tag: String = str(upgrade.get("tag", ""))
		if not ARCHETYPES.has(tag):
			continue
		var count: int = int(upgrade_stacks.get(str(upgrade["id"]), 0))
		if count <= 0:
			continue
		var faction: String = str(upgrade.get("faction", "cyber"))
		var eff: float = float(efficiency_by_faction.get(faction, 1.0))
		result[tag] = float(result.get(tag, 0.0)) + float(count) * eff
	for tag in TRACKED_TAGS:
		result[tag] = int(floor(float(result[tag]) + 0.001))
	return result


static func efficiency_map(cyber_eff: float, eldritch_eff: float) -> Dictionary:
	return {"cyber": cyber_eff, "eldritch": eldritch_eff}


static func active_tags(effective_stacks: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for tag in TRACKED_TAGS:
		if int(effective_stacks.get(tag, 0)) >= THRESHOLD:
			out.append(tag)
	return out


## 卡面预览：返回这张卡装载后对流派进度/激活状态的影响（只读）。
static func preview_lines(upgrade_stacks: Dictionary, current_eff: Dictionary, predicted_eff: Dictionary, upgrade: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var tag: String = str(upgrade.get("tag", ""))
	if not ARCHETYPES.has(tag):
		return lines
	var merged: Dictionary = upgrade_stacks.duplicate()
	var uid: String = str(upgrade.get("id", ""))
	var max_stacks: int = int(upgrade.get("max_stacks", 1))
	var current_count: int = int(merged.get(uid, 0))
	if current_count < max_stacks:
		merged[uid] = current_count + 1
	var before: int = int(calculate_effective_stacks(upgrade_stacks, current_eff).get(tag, 0))
	var after: int = int(calculate_effective_stacks(merged, predicted_eff).get(tag, 0))
	var cfg: Dictionary = ARCHETYPES[tag]
	if after >= THRESHOLD and before < THRESHOLD:
		lines.append("★ %s 激活：%s" % [str(cfg["name"]), str(cfg["desc"])])
	elif after >= THRESHOLD:
		lines.append("%s 已激活 · %d/%d" % [str(cfg["name"]), after, THRESHOLD])
	elif after > before:
		lines.append("%s %d/%d → %d/%d" % [str(cfg["short"]), before, THRESHOLD, after, THRESHOLD])
	return lines


static func summary_lines(upgrade_stacks: Dictionary, efficiency_by_faction: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var stacks: Dictionary = calculate_effective_stacks(upgrade_stacks, efficiency_by_faction)
	for tag in TRACKED_TAGS:
		var count: int = int(stacks.get(tag, 0))
		if count <= 0:
			continue
		var cfg: Dictionary = ARCHETYPES[tag]
		if count >= THRESHOLD:
			out.append("★ %s：%s" % [str(cfg["name"]), str(cfg["desc"])])
		else:
			out.append("%s %d/%d" % [str(cfg["short"]), count, THRESHOLD])
	return out
