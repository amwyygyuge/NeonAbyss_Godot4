# 包 01：局外义体改造台 + 基础动作特性解锁树（Meta Progression & Action Tree）

- **所属里程碑**：M1（首个核心成长包）
- **前置依赖**：无
- **核心目标**：打通「战斗获取深渊碎片 → 局外永久成长/解锁动作特性 → 下局手感与强度实质跃升」的肉鸽核心循环，并一次性规范好 `SaveManager` 全局存档接口，供后续所有包直接调用。

---

## 一、 深渊碎片（`abyss_shards`）产出与结算经济

无论通关还是阵亡，每局结束均根据表现发放 **深渊碎片**，并在结算画面清晰展示明细：
- **基础波次奖励**：每完成 1 波 `+12` 碎片（精英波额外 `+20`）；
- **技巧动作奖励**：每次精准弹反 `+2`、每次瞬闪斩杀 `+2`、击杀数 `×0.4`（向上取整）；
- **古神 Boss 奖励**：首次击败当前章节 Boss 额外 **`+180` 首通奖励**，重复击败 `+90`；
- **最低保底**：只要存活超过 20 秒或击杀 ≥ 3，保底发放 `+15` 碎片，确保新手第 1 局阵亡就能立刻在改造台买到第 1 个升级！

---

## 二、 `SaveManager` 统一持久化契约（一次性预留全扩展字段）

在 `scripts/autoload/save_manager.gd` 中新增以下字段与标准 API（后续包 `02`~`08` 直接调用，不再破坏存档结构）：

```gdscript
# Meta progression dictionaries & loadouts (saved to user://save_profile.cfg)
var chassis_levels: Dictionary = {}       # {"max_hp": 0..5, "max_guard": 0..4, "max_ammo": 0..4, "reroll_charges": 0..2, "revive_core": 0..1}
var unlocked_actions: Dictionary = {}     # {"act_double_dash": bool, ...}
var unlocked_weapons: Dictionary = {      # default unlocked
    "cyber_katana": true, "pulse_rifle": true, "neon_shotgun": true
}
var unlocked_relics: Dictionary = {}      # {"relic_cthulhu_eye": bool, ...}
var unlocked_stages: Dictionary = {"stage_sector09_helipad": true}
var equipped_melee: String = "cyber_katana"
var equipped_relic: String = ""
var start_san_preset: float = 60.0        # 60.0 / 80.0 / 25.0 (requires act_san_preset)
var active_protocols: Array[String] = []  # reserved for M5 endgame heat modifiers
```

需提供公开方法：
- `has_action(action_id: String) -> bool`
- `get_chassis_level(chassis_id: String) -> int`
- `purchase_chassis(chassis_id: String, cost: int, max_lv: int) -> bool`
- `purchase_action(action_id: String, cost: int) -> bool`
- `unlock_weapon(weapon_id: String) -> void` / `is_weapon_unlocked(weapon_id: String) -> bool`
- `unlock_relic(relic_id: String) -> void` / `is_relic_unlocked(relic_id: String) -> bool`
- `unlock_stage(stage_id: String) -> void` / `is_stage_unlocked(stage_id: String) -> bool`
- `award_run_shards(waves_cleared: int, kills: int, parries: int, executions: int, boss_defeated: bool, is_first_clear: bool, mult: float = 1.0) -> Dictionary`（返回明细字典供结算页展示）

---

## 三、 5 项基础义体底盘升级（稳步容错成长）

| ID | 名称 | 上限 | 阶梯价格（碎片） | 每级效果 |
| :--- | :--- | :---: | :--- | :--- |
| `max_hp` | 纳米骨骼强化 | 5 级 | `30 / 55 / 90 / 135 / 190` | 开局最大生命值 `+12 HP`（满级 `+60`） |
| `max_guard` | 神经弧盾电容 | 4 级 | `35 / 65 / 105 / 155` | 护盾能量上限 `+15` 且回复速率 `+8%` |
| `max_ammo` | 压弹矩阵弹匣 | 4 级 | `35 / 65 / 105 / 155` | 副手弹药上限 `+15` 且太刀命中回弹 `+1.5` |
| `reroll_charges` | 黑市芯片刷新权 | 2 级 | `50 / 120` | 每局升级选卡时提供 `1 / 2` 次免费 `[R]` 重骰机会（含每章重置） |
| `revive_core` | 紧急备用义心 | 1 级 | `220` | 每局首次受到致命伤时触发「神经重启」：无敌 `1.4s`、震飞周围敌人并回复 `40% HP`（单局 1 次） |

---

## 四、 6 项基础动作特性解锁树（核心操作手感成长！）

所有动作复用现有 7 个战斗键，**绝不新增额外按键**：

| ID | 动作特性名 | 价格 / 解锁门槛 | 触发方式与精确代码行为 |
| :--- | :--- | :--- | :--- |
| `act_double_dash` | **二段相位冲刺** | `65` 碎片 | 拥有 2 层闪避充能；第 1 段冲刺刚结束后 `0.45s` 内可立即再按 `[K]` 触发第 2 段冲刺（消耗 `14` 护盾能） |
| `act_dash_thrust` | **闪避突刺斩** | `80` 碎片 | 冲刺结束后的 `0.35s` 内按 `[J]`，太刀变为高速前冲 `120px` 的直线穿刺斩（`1.35×` 伤害 + 高削韧 + 强打断） |
| `act_quick_reload` | **枪刀瞬切装填** | `110` 碎片 | 副手开枪 `[I]` 后 `0.45s` 内用太刀 `[J]` 命中敌人，额外回复 `+18` 弹药并立刻清零副手射击冷却，弹出 `⚡ 瞬切装填!` |
| `act_riposte_wave` | **金光反击大剑气** | `140` 碎片 | 在 `[L]` 弹反赋予的 `2.2s`【金光反击态】下按 `[J]` 斩击时，除 `1.65×` 必暴外额外斩出一道宽幅金色穿透新月剑气（`120%` 伤害、穿透 3 敌） |
| `act_chain_exec` | **链式瞬闪三连斩** | `180` 碎片或通第 2 章 | `[U]` 瞬闪斩杀完成后 `1.1s` 内，斩杀索敌半径扩大至 `540px`，连续按 `[U]` 最多可连续弹射处决 3 名破防/残血目标，第 3 链触发大范围金色震荡波 |
| `act_san_preset` | **SAN 初始校准芯片** | `220` 碎片或通第 3 章 | 改造台解锁开局理智三档切换：`60（均衡）` / `80（开局即精密义体）` / `25（开局即深渊狂化）` |

---

## 五、 主界面「神经义体改造台」UI 规格

1. **入口位置**：在标题界面主按钮下方新增次级赛博金属按钮 **`⚙ 神经义体改造台（持有碎片: N）`**，同时在战败/通关结算页增加 **`⚙ 前往改造台强化`** 直达按钮！
2. **弹窗布局（复用现有 `GameHUD` 9-Slice 赛博玻璃风格）**：
   - 顶部：标题 `NEURAL FORGE // 神经义体改造台` + 当前持有深渊碎片高亮显示 + 关闭 `[ESC]` 按钮；
   - 左侧分页或双栏：`【基础底盘强化】`（5 张紧凑进度格卡片，显示 `Lv.X/Max`、效果、费用按钮）与 `【动作特性解锁树】`（6 张动作卡片，区分已解锁亮青框 / 可购买高亮金框 / 碎片不足暗灰框）；
   - 右下角：若已解锁 `act_san_preset`，显示三选一开局 SAN 切换胶囊按钮；
   - 购买反馈：播放 `level_up` 音效 + 卡片闪光 + 立即调用 `SaveManager.save_profile()` 落盘。

---

## 六、 涉及文件边界（供负责本包的 Agent 严格参考）

- **修改**：
  - `scripts/autoload/save_manager.gd`（新增全扩展存档字段与购买/结算 API）
  - `scripts/autoload/game_data.gd`（新增 `CHASSIS_UPGRADES` 与 `ACTION_UNLOCKS` 静态配置表）
  - `scripts/entities/player.gd`（`reset_for_run()` 读取 `SaveManager` 应用底盘与动作特性；实现二段冲刺、闪避突刺、枪刀瞬切、复活甲「神经重启」、链式瞬闪加成）
  - `scripts/weapons/weapon_mount_3d.gd`（接入金光反击大剑气与枪刀瞬切清冷却）
  - `scripts/core/main.gd`（结算时调用 `award_run_shards()` 传给 HUD；处理打开改造台界面）
  - `scripts/ui/hud.gd`（新增改造台弹窗 UI 与结算页碎片明细展示）
- **新增建议**：可将改造台 UI 抽为独立脚本 `scripts/ui/meta_forge_modal.gd`，减少 `hud.gd` 体积冲突！

---

## 七、 Godot 无头验收标准

1. 模拟调用 `SaveManager.award_run_shards(4, 30, 8, 5, false, false)` 后 `abyss_shards` 正确累加；
2. 模拟购买 `max_hp` Lv.2、`revive_core` Lv.1、`act_double_dash`、`act_riposte_wave`，开始新局后：
   - `player.max_hp == 124.0`；
   - 承受致命伤害时触发复活甲保留 `40% HP` 且 `revive_used == true`，第二次致命伤正常死亡；
   - 连续冲刺触发第 2 段并扣除 14 护盾能；
   - 弹反后斩击触发金光大剑气弹体；
3. 全项目 0 Error、0 Warning。
