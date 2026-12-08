# M1 实施与验证记录（方案 A：局内黑市商店）

日期：2026-12-08
工程：`NeonAbyss_Godot4`
范围：包 01 + 包 03（方案 A 改造）+ 全量规划文档 `docs/expansion/00`～`08` 同步更新；本次未实施 M2–M5，未重建原有 ZIP / Web 导出。

## 架构变更摘要（方案 A）

- **取消局外数值改造台与局外碎片刷级**：移除 `MetaForgeModal` 与标题/结算改造台入口，消除局外永久数值膨胀。
- **局内深渊币经济（`abyss_credits`）**：开局清零，击杀（普通 +8 / 精英 +24 / Boss +80）、精准弹反（+4）、瞬闪斩杀（+5）、清波（普通 +30 / 精英 +50）即时入账，顶部 HUD 实时展示 `¢深渊币`，受 M5 古神协议热力倍率加成。
- **波次间黑市义体商栈（`black_market_shop`）**：清波后在常规路线终端旁生成独立、非互斥的金橙色商栈 `[F]`，交互打开商店不消耗路线终端；每次随机上架 6 件商品（2 动作模组 + 2 底盘插件 + 2 战地补给，含 1 件 `-25%` 黑市特惠），支持 `[R]` 递增费率刷新（25 → 40 → 55…）；所有购买仅本局生效，新局重置。
- **5 底盘 + 6 动作 + 4 补给**：完整保留并迁入局内商店，购买当场生效；购买 `act_san_preset` 后可在商店底部实时切换 `60 均衡 / 80 精密义体 / 25 深渊狂化`。
- **局外 `SaveManager` 收敛为纯横向解锁与战绩**：仅持久化 `unlocked_weapons`、`unlocked_relics`、`unlocked_stages`、`equipped_melee`、`equipped_relic`、`active_protocols`、`endless_best_wave` 与战绩统计，兼容旧档迁移。
- **包 03 构筑系统**：4 流派 3/3 觉醒、`[R]` 选卡重骰（开局基础 1 次 + 商店增购）、选卡羁绊进度与金框、左上羁绊徽章、ESC 暂停构筑档案与 `[B]` 检查器同步展示深渊币、底盘与动作模组。

## 已同步更新的后续规划文档

- `docs/expansion/00_MASTER_ROADMAP.md`：总纲定位、M1/M5 目标与验收标准、`SaveManager` 持久化契约。
- `docs/expansion/01_META_PROGRESSION_AND_ACTIONS.md`：重写为局内黑市商店经济、货架规格、5 底盘 + 6 动作 + 4 补给与纯横向 `SaveManager` 契约。
- `docs/expansion/02_WEAPONS_AND_RELICS.md`：武器/副手提前解锁由碎片改为章节通关或累计技巧里程碑（弹反/斩杀/击杀）。
- `docs/expansion/03_SYNERGY_AND_INRUN_BUILD.md`：重骰次数来源更新为基础 1 次 + 局内商店增购。
- `docs/expansion/04_CH1_CTHULHU_DEPTHS.md`～`07_CH4_YOG_MATRIX.md`：移除首通碎片与原局外动作解锁项，聚焦章节/武器/遗物解锁。
- `docs/expansion/08_CH5_NYARLATHOTEP_ENDGAME.md`：古神协议热力奖励更新为 `+15%` 局内深渊币产出 + `+25%` 局末得分倍率。

## 验证结果（Godot 4.7.2）

| 验证 | 结果 | 证据 |
|---|---|---|
| 全项目无头编辑器导入 | 退出码 0，0 Error / 0 Warning | `import_clean.log` |
| M1（方案 A）无头自动化场景 | **101 checks / 0 failures**，0 Error / 0 Warning | `headless_suite.log` |
| 主场景启动 120 帧冒烟 | 退出码 0，0 Error / 0 Warning | `startup_smoke.log` |
| Apple M1 / OpenGL 兼容渲染运行 | **101 checks / 0 failures**，0 Error / 0 Warning | `render_suite.log` |
| 1280×720 实际画面核对 | 商店 2×3 货架、特惠标、SAN 校准栏、无改造台标题页、暂停构筑档案布局完整无挤占 | `shop.png`、`title.png`、`pause_build.png`、`cards.png` |
| 补丁空白检查 | `git diff --check` 通过 | 命令行验证 |

测试使用隔离存档 `user://m1_regression_isolated.cfg` 并在退出前清理，不修改真实玩家存档。实际渲染与自动化回归不等同于人工完整单局试玩，手感与商店经济曲线仍建议实机体验确认。
