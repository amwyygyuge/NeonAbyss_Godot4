# M2 验证报告：武器与遗物 + 第1章克苏鲁深化

> **历史报告（已过时）**：此版本的新增武器、军械库与 Mk 升阶已按用户要求撤除。原截图仅供历史参考，当前验证见 `../validation_weapon_rollback/README.md`。下文是撤除前记录，不是当前功能说明。

日期：2026-12-08。工程：`NeonAbyss_Godot4`。Godot：4.7.2，macOS arm64。

## 已接入的功能

- 标题页「军械库与古神遗物」按钮 / `[G]`：4种近战主武、最多3副手槽、4遗物或空装备；偏好写入纯横向SaveManager，开局实际装配。
- 太刀3段、双刃5段、重刃3段、长枪3段；各自攻速/范围/刀光、双刃末段必暴、重刃霸体与末段正面穿甲、长枪窄线贯穿。
- 5种副手：既有脉冲/霰弹/磁轨 + 4秒冰缓脆化液氮射线 + 5弹追踪爆炸蜂群。
- 第2/4/6波清波后出现免费独立武器超频核心；MkII伤害+22%/削韧+20%，MkIII二选一改造；核心取消不消耗、确认单波仅一次，与黑市/路线独立。
- 克苏鲁梦核群体失衡水波、面具S级反击增伤与移动灯、母巢溢出治疗护盾/处决冷却、时空碎片3.5秒敌弹慢速泡。
- 独立CH1场地模块：潮汐预兆/穿环闪避/柱后免伤，每波2高爆罐、卵囊提前破坏或孵化2幼体、Boss独立420HP弱点/朝向SAN侵蚀/击破10%最大HP与4.5秒失衡。
- 深潜者潜行二连金光扑击、星之眷属三泡弹与死亡产卵；Boss扩展脚本保留既有两阶段弹幕并新增触手横扫。
- 6个普通波次 + 第7波Boss，首通解锁CH2记录、磁轨炮与克苏鲁梦核。CH2场景属于后续M3，当前不宣称已可进入。
- 新档磁轨炮按门槛锁定；旧档缺少M2副手整备字段时自动保留既有磁轨炮访问权。
- 数值成长仍严格局内：货币、底盘、动作、Mk等级/分支、临时护盾随新局重置；未恢复局外数值改造台。

## 实际验证结果

| 项目 | 结果 | 文件 |
| --- | --- | --- |
| Godot headless editor导入 | 0 Error / 0 Warning | `import_clean.log` |
| M1回归 | 101 checks / 0 failures | `m1_regression.log` |
| M2无头回归 | 152 checks / 0 failures | `headless_suite.log` |
| 主场景启动120帧 | 0 Error / 0 Warning | `startup_smoke.log` |
| OpenGL兼容真实渲染回归 | 152 checks / 0 failures，0 Error / 0 Warning | `render_suite.log` |
| Git diff格式检查 | `git diff --check`通过 | 本轮命令结果 |

M2测试使用独立`user://m2_regression_isolated.cfg`，结束删除测试存档，不写用户实际存档。包括实际武器命中、全部终阶分支发射、护甲/霸体、遗物、罐爆炸/孵化/眼/潮汐、核心一次性、横向存档迁移，以及240帧真实玩家/敌人/弹体更新与攻击/插枪输入。

整章流程回归使用真实RunDirector、刷怪批次、伤害/死亡和终端推进API，测试通过大额伤害自动清怪来验证6波+Boss结算与奖励；**它不是自然战斗AI通关或人工完整试玩，也不证明最终难度/手感已人工验收**。

## 截图目检（1280×720）

- `armory.png`：三栏4主武/5副手/4遗物，3槽装配与解锁状态可读，控件未重叠。截图为测试解锁fixture，不表示新用户全部武器免费解锁。
- `overclock.png`：太刀MkII的A/B分支及副手升阶，列表末项通过滚动访问。
- `chapter1.png`：中心Boss、悬浮绿色黑瞳弱点、橙色罐体、绿色卵囊、潮汐实体环和4能源锚桩。截图是机制展示fixture，不是通关证据。

## 已知交付边界

- 新近战及两种新眷属复用现有贴图/精灵并配合色调、尺寸和专属VFX；罐、卵、眼为程序化Mesh，尚非最终独立美术资产。
- 4锚桩位置调整为`(±440, ±300)`，确保柱后屏蔽在660px潮汐半径内真正有效，已加入对应回归断言。
- 原文未定义的长枪/液氮/蜂群MkIII扩展选项已在包02「M2实装说明」列明。
- 保留工程中当前延迟近战命中与反击计时实现，M1测试按实际命中时点推进，不改回即时攻击模型。
- 本次修改源码与文档，未提交Git、未重新导出旧ZIP或Web构建。

## 复跑

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path /Users/gih-l-6299/Desktop/monet/NeonAbyss_Godot4 --editor --quit
/Applications/Godot.app/Contents/MacOS/Godot --headless --path /Users/gih-l-6299/Desktop/monet/NeonAbyss_Godot4 res://tests/m1_suite.tscn
/Applications/Godot.app/Contents/MacOS/Godot --headless --path /Users/gih-l-6299/Desktop/monet/NeonAbyss_Godot4 res://tests/m2_suite.tscn
/Applications/Godot.app/Contents/MacOS/Godot --path /Users/gih-l-6299/Desktop/monet/NeonAbyss_Godot4 --rendering-method gl_compatibility res://tests/m2_suite.tscn -- --capture-m2
```
