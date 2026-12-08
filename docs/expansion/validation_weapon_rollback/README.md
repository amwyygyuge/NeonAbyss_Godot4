# 撤回武器扩展：原太刀与三副手恢复验证

日期：2026-12-08。工程：`NeonAbyss_Godot4`。Godot 4.7.2 / macOS arm64。

## 当前范围

- `[J]` 固定原赛博高频太刀，三段斩、原伤害与攻速，不含 Mk 等级或分支。继续保留现行延迟近战命中、金光反击与 1 秒共享反击截止时间；未恢复蓄力斩。
- `[I]` 固定原脉冲枪、霰弹枪、磁轨炮，开局三把全部可用，`1-3 / Q·E` 切枪。磁轨炮不再被首通门槛锁定。
- 删除新增近战、液氮射线、追踪蜂群、军械库主武/副手配装、Mk 升阶界面、武器核心交互及里程碑解锁路径。
- 删除 `weapon_catalog.gd`、`armory_modal.gd`、`overclock_modal.gd`；遗物迁移到独立 `relic_catalog.gd` 与 `relic_modal.gd`。标题页 `[G]` 只选择或卸下古神遗物。
- 旧存档武器配置归一为原太刀；旧副手配置忽略且不再保存，扩展武器解锁记录从有效武器列表移除；保留战绩、章节和遗物记录。
- 保留方案 A 局内黑市、底盘、动作模组、羁绊、SAN 双路线、四遗物效果与 CH1 潮汐/罐/卵囊/专属新怪/独立 Boss 沉眠之眼。
- 文档包 02 与总纲已修订；后续章节不再规划扩展武器或核心奖励。本轮没有启动 M3。

## 实际验证

| 验证 | 结果 | 记录 |
| --- | --- | --- |
| Godot 无头编辑器导入 | 0 Error / 0 Warning | `import_clean.log`、去控制码版本 `import_clean.txt` |
| M1 黑市与羁绊回归 | 101 checks / 0 failures | `m1_regression.log` |
| 原武器撤回 + CH1 无头回归 | 105 checks / 0 failures | `headless_suite.log` |
| OpenGL 实际渲染回归 | 105 checks / 0 failures，0 Error / 0 Warning | `render_suite.log` |
| 主场景启动 120 帧 | 0 Error / 0 Warning | `startup_smoke.log` |
| 差异格式检查 | `git diff --check` 通过 | 执行终端 |

回归包括：旧扩展存档迁移、原三枪切换与射击、太刀 22 点基础伤害和延迟命中、第三段劈弹、无武器升阶 API 与无核心终端、四遗物、罐爆炸/卵囊/潮汐/柱后免伤/Boss 眼、六波加 Boss 结算、黑市保留及 240 帧实际战斗循环。

测试使用独立 `user://m1_regression_isolated.cfg` / `user://m2_regression_isolated.cfg`，结束删除测试文件，不修改真实玩家存档。六波加 Boss 流程使用真实刷怪/伤害/死亡/终端 API，通过测试大额伤害清怪验证流程，**不是人工完整试玩，也不是自然战斗 AI 通关证据**。

## 截图目检（1280×720）

- `title.png`：保留原开始与音频按钮，额外入口仅为「古神遗物 [G]」，不再显示军械库。
- `relics.png`：独立遗物列表，仅四枚遗物的装备/卸下功能，无武器栏目或升阶控件；卡片与文字无重叠。截图是测试全部解锁的 fixture，不表示新玩家免费解锁后续章节遗物。
- `chapter1.png`：HUD 仅原三副手；场地仍有 Boss、悬浮眼、潮汐环、罐体、卵囊与四锚桩。为机制展示 fixture，不作通关证明。

旧 `../validation_m2/` 报告及军械库/升阶截图已标为历史内容，不代表当前功能。罐、卵与眼仍为程序化占位美术。

## 复跑

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path /Users/gih-l-6299/Desktop/monet/NeonAbyss_Godot4 --editor --quit
/Applications/Godot.app/Contents/MacOS/Godot --headless --path /Users/gih-l-6299/Desktop/monet/NeonAbyss_Godot4 res://tests/m1_suite.tscn
/Applications/Godot.app/Contents/MacOS/Godot --headless --path /Users/gih-l-6299/Desktop/monet/NeonAbyss_Godot4 res://tests/m2_suite.tscn
/Applications/Godot.app/Contents/MacOS/Godot --path /Users/gih-l-6299/Desktop/monet/NeonAbyss_Godot4 --rendering-method gl_compatibility res://tests/m2_suite.tscn -- --capture-m2
```

测试场景使用同名隔离存档，复跑上述命令时按顺序执行。未提交 Git，未重新导出 ZIP 或 Web 构建。
