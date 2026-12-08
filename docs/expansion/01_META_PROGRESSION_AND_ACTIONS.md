# 包 01：局内黑市商店经济 + 动作模组售卖体系（In-Run Black Market Shop & Actions）

- **所属里程碑**：M1（首个核心成长包）
- **前置依赖**：无
- **设计变更说明（方案 A）**：已取消局外「神经义体改造台」与永久数值养成，将 5 项底盘插件与 6 项基础动作特性全部迁入**局内波次间黑市商店**，配合战地补给、随机折扣与货架刷新，形成高纯度肉鸽单局滚雪球体验；`SaveManager` 专注纯横向解锁（章节/武器/遗物/协议）与战绩统计。

---

## 一、 局内深渊币（`abyss_credits`）产出经济（单局清零）

每局开局 `abyss_credits = 0`，仅在本局内使用，新开局自动重置：
- **击杀掉落**：普通敌人 `+8` 币、精英敌人 `+24` 币、Boss `+80` 币（击杀即入账，受 M5 古神协议热力倍率加成）；
- **技巧动作奖励**：每次精准弹反 `+4` 币、每次瞬闪斩杀 `+5` 币；
- **清波奖励**：普通波清场 `+30` 币、精英波清场 `+50` 币。

> 节奏校验：第 1 波约 8~12 怪 + 清波 + 弹反/处决 ≈ **`105~145` 币**，玩家打完第 1 波即可立刻在黑市商店买下 1~2 件底盘/动作模组或补给，零等待进入构筑节奏。

---

## 二、 `SaveManager` 统一持久化契约（纯横向解锁与战绩，不持久化数值成长）

在 `scripts/autoload/save_manager.gd` 中规范以下持久化字段与公开 API（供后续包 `02`~`08` 直接调用，不再破坏存档结构）：

```gdscript
# Horizontal unlocks, loadout selection & records (saved to user://save_profile.cfg)
var unlocked_weapons: Dictionary = {      # default unlocked
    "cyber_katana": true, "pulse_rifle": true, "neon_shotgun": true
}
var unlocked_relics: Dictionary = {}      # {"relic_cthulhu_eye": bool, ...}
var unlocked_stages: Dictionary = {"stage_sector09_helipad": true, "stage_ch1_cthulhu": true}
var equipped_melee: String = "cyber_katana"
var equipped_relic: String = ""
var active_protocols: Array[String] = []  # reserved for M5 endgame heat modifiers
var endless_best_wave: int = 0            # reserved for M5 endless leaderboard
```

公开 API：
- `unlock_weapon(weapon_id: String) -> void` / `is_weapon_unlocked(weapon_id: String) -> bool`
- `unlock_relic(relic_id: String) -> void` / `is_relic_unlocked(relic_id: String) -> bool`
- `unlock_stage(stage_id: String) -> void` / `is_stage_unlocked(stage_id: String) -> bool`
- `set_equipped_melee(weapon_id: String) -> bool` / `set_equipped_relic(relic_id: String) -> bool`
- `get_protocol_heat() -> int` / `get_credit_multiplier() -> float` / `get_score_multiplier() -> float`（供 M5 协议直接扩展，M1 默认热力 0、倍率 1.0）
- `record_run_start(stage_id: String)` / `record_run_end(stage_id: String, victory: bool, wave_reached: int, run_score: int, kills: int, parries: int, executions: int) -> Dictionary`（记录战绩、首通状态与得分倍率，不再发放局外数值货币）

---

## 三、 黑市商店货架与商品规格（全部仅本局生效）

每波清场进入 `TERMINAL_CHOICE` 时，在常规路线终端（赛博芯片 / 深渊契约 / 补给舱等）旁**额外刷新 1 座独立、非互斥的金橙色「黑市义体商栈 `[F]`」**：
- 与商栈交互打开商店弹窗**不会消耗**路线终端，买完关闭 `[ESC]` 后可继续选择路线终端领卡并进入下一波；
- 同一波次内可反复打开商栈查看/继续购买；进入下一波后货架自动轮换新一批商品；
- 每次货架随机上架 **6 件不重复商品**（2 件动作战术模组 + 2 件底盘强化插件 + 2 件战地即时补给；若某类买空则由其余未满级类补位），且每轮随机挑选 **1 件商品享受 7.5 折「黑市特惠 -25%」**；
- 支持 **`↻ 刷新货架 [R]`**：本波首次刷新 `25` 币，同波每多刷新 1 次 `+15` 币，换波重置刷新费。

### 1. 5 项底盘强化插件（本局内可叠加至上限，购买立即生效）

| ID | 名称 | 单局上限 | 阶梯价格（深渊币） | 每层效果 |
| :--- | :--- | :---: | :--- | :--- |
| `max_hp` | 纳米骨骼强化 | 5 层 | `35 / 50 / 70 / 95 / 125` | 最大生命值 `+12 HP` 并立即回复 `+12 HP` |
| `max_guard` | 神经弧盾电容 | 4 层 | `40 / 60 / 85 / 110` | 护盾上限 `+15` 且回复速率 `+8%`（并补 `+15` 当前护盾） |
| `max_ammo` | 压弹矩阵弹匣 | 4 层 | `40 / 60 / 85 / 110` | 副手弹药上限 `+15` 且太刀命中回弹 `+1.5`（并补 `+15` 当前弹药） |
| `reroll_charges` | 黑市芯片刷新权 | 3 层 | `35 / 55 / 80` | 立即获得 `+1` 次升级选卡 `[R]` 重骰机会（含每章重置保底） |
| `revive_core` | 紧急备用义心 | 1 层 | `140` | 本局首次受到致命伤触发「神经重启」：无敌 `1.4s`、震飞周围敌人并回复 `40% HP` |

### 2. 6 项基础动作战术模组（本局买断，复用现有 7 键，绝不新增按键）

| ID | 动作模组名 | 价格（深渊币） | 触发方式与精确代码行为 |
| :--- | :--- | :---: | :--- |
| `act_double_dash` | **二段相位冲刺** | `65` 币 | 拥有 2 层闪避充能；第 1 段冲刺刚结束后 `0.45s` 内可立即再按 `[K]` 触发第 2 段冲刺（消耗 `14` 护盾能） |
| `act_dash_thrust` | **闪避突刺斩** | `75` 币 | 冲刺结束后的 `0.35s` 内按 `[J]`，太刀变为高速前冲 `120px` 的直线穿刺斩（`1.35×` 伤害 + 高削韧 + 强打断） |
| `act_quick_reload` | **枪刀瞬切装填** | `85` 币 | 副手开枪 `[I]` 后 `0.45s` 内用太刀 `[J]` 命中敌人，额外回复 `+18` 弹药并立刻清零副手射击冷却，弹出 `⚡ 瞬切装填!` |
| `act_riposte_wave` | **金光反击大剑气** | `105` 币 | 在 `[L]` 弹反赋予的【金光反击态】下按 `[J]` 斩击时，除 `1.65×` 必暴外额外斩出一道宽幅金色穿透新月剑气（`120%` 伤害、穿透 3 敌） |
| `act_chain_exec` | **链式瞬闪三连斩** | `115` 币 | `[U]` 瞬闪斩杀完成后 `1.1s` 内，斩杀索敌半径扩大至 `540px`，连续按 `[U]` 最多可连续弹射处决 3 名破防/残血目标，第 3 链触发大范围金色震荡波 |
| `act_san_preset` | **SAN 神经校准仪** | `90` 币 | 买断后本局在黑市商店底部解锁即时三档 SAN 校准开关：`60（均衡）` / `80（切换至精密义体）` / `25（切换至深渊狂化）`，随时按本局构筑一键转线 |

### 3. 4 项战地即时补给（每次上架 2 件，单波限购，次波刷新）

| ID | 补给名称 | 价格（深渊币） | 即时效果 |
| :--- | :--- | :---: | :--- |
| `supply_medkit` | **纳米急救凝胶** | `35` 币 | 立即回复 `+35 HP` |
| `supply_san_cyber` | **神经稳定剂** | `30` 币 | 立即 `SAN +22`（快速冲向精密义体） |
| `supply_san_abyss` | **古神低语安瓿** | `30` 币 | 立即 `SAN -22` 并充能 `+30%` 超载槽（快速冲向深渊狂化） |
| `supply_reroll_ticket` | **黑市单次重骰券** | `25` 币 | 立即 `+1` 次本局选卡 `[R]` 重骰次数 |

---

## 四、 局内「黑市义体商栈」UI 规格

1. **战斗 HUD**：顶部状态条同步展示实时 **`¢ 深渊币: N`**，击杀/弹反/处决/清波即时跳增；
2. **波次间交互**：清波后场地内升起独立金橙色商栈全息体（`[F] 黑市义体商栈 · 持有 ¢N`），与路线选择终端互不互斥；
3. **弹窗布局（独立脚本 `scripts/ui/inrun_shop_modal.gd`，复用 `GameHUD` 9-Slice 赛博玻璃风格）**：
   - 顶部：标题 `BLACK MARKET // 局内黑市义体商栈` + 当前深渊币余额高亮 + **`↻ 刷新货架 [R] (¢费用)`** + 关闭 `[ESC]` 按钮；
   - 主体：双栏/网格卡片展示当期 6 件商品，清晰标示分类标签（动作模组 / 底盘强化 / 战地补给）、当前层数、特惠 `-25%` 霓虹金角标、效果说明与购买按钮（已售罄亮青框 / 可买高亮金框 / 余额不足暗灰框）；
   - 底部：若本局已购入 `act_san_preset`，显示即时三档 SAN 校准胶囊按钮（`60 均衡` / `80 精密` / `25 狂化`）；
   - 购买反馈：播放 `level_up` 音效 + 卡片闪光 + 即时扣币并应用到 `PlayerActor` / `main.reroll_charges`。

---

## 五、 涉及文件边界

- **新增**：
  - `scripts/systems/inrun_shop_manager.gd`（局内黑市货架抽取、随机折扣、刷新费递增、购买结算与库存校验）
  - `scripts/ui/inrun_shop_modal.gd`（独立局内黑市商店弹窗 UI）
- **移除 / 替代**：移除原 `scripts/ui/meta_forge_modal.gd`（不再提供局外数值改造台）。
- **修改**：
  - `scripts/autoload/save_manager.gd`（收敛为纯横向解锁 + 战绩存档，保留旧档兼容读取）
  - `scripts/autoload/game_data.gd`（定义 `CHASSIS_UPGRADES`、`ACTION_UNLOCKS`、`SHOP_SUPPLIES` 的局内售价与配置）
  - `scripts/entities/player.gd`（改为本局动态购入底盘与动作模组，新局全部重置，保留 5 底盘 + 6 动作完整战斗机制）
  - `scripts/weapons/weapon_mount_3d.gd`（保持金光反击大剑气、闪避突刺斩与枪刀瞬切冷却清零）
  - `scripts/core/arena.gd`（管理 `abyss_credits` 产出、波次间生成独立 `black_market_shop` 交互体、触发商店打开信号）
  - `scripts/core/main.gd`（管理商店弹窗打开/暂停状态、`reroll_charges` 增购、移除局外改造台逻辑）
  - `scripts/ui/hud.gd`（顶部栏展示 `¢ 深渊币`、移除标题/结算改造台入口、结算页展示本局深渊币产出与战绩）

---

## 六、 Godot 无头验收标准

1. 新开局 `arena.abyss_credits == 0`、`player.max_hp == 100.0`、`player.unlocked_run_actions` 为空、`main.reroll_charges == 1`；
2. 战斗击杀/弹反/处决/清波正确发放 `abyss_credits`；波次清场后场内同时存在常规路线终端与 `black_market_shop` 终端，交互商店**不消耗**路线终端；
3. 在商店购买 `max_hp` Lv.2、`revive_core`、`act_double_dash`、`act_riposte_wave`、`supply_reroll_ticket` 与 `act_san_preset` 后当场生效：
   - `player.max_hp == 124.0`；
   - 致命伤触发一次复活保留 `40% HP`，第二次致命伤死亡；
   - 连续冲刺触发二段并扣 14 护盾；弹反后斩击生成金色新月剑气；
   - 商店刷新消耗递增费用并换出新货架；
4. 重新开局后，局内深渊币、底盘层数、动作模组全部重置清零，不写入局外数值存档；
5. 全项目 0 Error、0 Warning。
