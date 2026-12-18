# 霓虹深渊 // NEON ABYSS

黑暗赛博 × 克苏鲁风格的 2.5D 微缩景弹幕肉鸽 Demo。单张精品竞技场（SECTOR-09 深渊收容停机坪）、6 个普通波次 + 1 场 Boss、局内黑市构筑、SAN 双路线与古神协议。

## 在线试玩

<https://amwyygyuge.github.io/NeonAbyss_Godot4/>

GitHub Pages 托管桌面 Web 版（Chrome/Edge，键盘/手柄）。推送到 `main` 后由 `.github/workflows/deploy-pages.yml` 自动导出并发布；每次部署会把版本号提升为 `0.1.<Actions run number>`（标题页右下角显示）。本地预览用下方的 `tools/serve_web.sh`。

## 运行

- 需要 Godot **4.7.2**（项目按 Forward+ 开发；Web 导出使用 GL Compatibility）。
- 首次克隆后先导入资产、生成全局类缓存（`.godot/` 不入库）：

```bash
godot --headless --path . --import
```

- 之后用编辑器打开本目录，或命令行启动：

```bash
godot --path .
```

## 验证

```bash
./tools/run_suites.sh
```

脚本依次跑 `m1`、`m2`、`combat_feel`、`boss_acts`、`protocols`、`san_tempo`、`coach`、`tutorial`、`balance` 九套无头回归，任意失败即退出非零。可用 `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot` 指定引擎。

自动对局 bot（产出平衡遥测，写入 `user://balance_runs.jsonl`）：

```bash
godot --headless --fixed-fps 60 --path . res://tools/autoplay_bot.tscn -- --runs=1 --strategy=auto
```

参数：`--strategy=auto|cyber|abyss`、`--runs=N`、`--seed=N`、`--max-sim-sec=S`；`--dev` 改写隔离文件 `user://autoplay_dev_runs.jsonl`。bot 使用临时存档 `user://autoplay_bot_profile_<pid>.cfg`，不触碰真实玩家存档；`--fixed-fps 60` 关闭实时同步，一局约 10~15 秒打完。

## 本地 Web 发布

```bash
./tools/serve_web.sh              # 导出 build/web 并起本地 HTTPS 服务
./tools/serve_web.sh --no-export  # 直接发布现有 build/web
```

服务会打印本机与局域网地址，给同事电脑用 Chrome/Edge 打开即可。**手机端未适配**：没有触摸摇杆，只支持键盘/手柄。

## 操作

| 操作 | 键鼠 | 手柄 |
| :--- | :--- | :--- |
| 移动 | WASD | 左摇杆 |
| 太刀三段斩 | J | X |
| 闪避 / 完美闪避后追击 | K / 接 J | A / 接 X |
| 格挡 / 精准弹反 | 按住 L / 黄光闪白时按下 L | LB |
| 瞬闪斩杀 / 连按追击（最多三连） | U | Y |
| 副手开火 | I | RB |
| 切换副手 | 1-3 / Q·E | 十字键 ←→ |
| 超载 | O | B |
| 交互 | F | A |
| 切朝向模式 | Tab / 右键 | 右摇杆按下 |
| 暂停 / 操作说明 | ESC / H | Start |

标题页另有：`G` 遗物、`P` 协议、`T` 今日挑战、`Y` Boss 挑战、`M` 静音。选卡界面可按 `R` 免费重选本组一次。

## Demo 功能

- **画质档位（低/中/高）**：默认高档；暂停页切换并持久化。低档关闭 SSAO/SSIL/SSR/体积雾、MSAA，并以 0.85 渲染 3D，用于 720p 60fps。
- **战斗训练舱**：首次游玩可跟随无伤机偶练习连斩、弹反、闪避和处决，也可按 `R` / 手柄 `Back` 跳过，之后在标题页按 `V` 重练。首次从训练进入标准局时，首波会引导处决和满槽超载。
- **路线连招**：精密义体精准弹反后可接一次免弹副手反击。深渊狂化闪避结束后 0.35 秒内近战命中，剩余闪避冷却减半。
- **第五波幼体狂潮**：四批轻型敌人快速补位，适合用成型构筑清场和追击。
- **辅助模式**：受击 -30%、弹反窗 +0.03 秒，只降低难度，不改变敌人行为。
- **今日挑战**：按日期取固定种子，本地记录当日最高分，无后端。
- **Boss 挑战**：标题页直接带一套固定构筑进入 Boss 战；不计入最高分与首通解锁。
- **首张芯片**：第一次三选一和本组重选均包含至少一张能改变出招或召唤支援的芯片。
- **首领终结**：第三幕剩余 5% 生命时按 `U` / 手柄 `Y` 直接斩杀，错过 2.5 秒窗口后仍可正常击杀。
- **波间断点续跑**：每波开始存快照（构筑/经济/统计/血量），标题页可继续；死亡、通关或开新标准局会清除。
- **结算评价**：S/A/B/C 档位、新纪录差值；每日挑战另记今日纪录。
- **平衡遥测**：每局写入 `user://balance_runs.jsonl`。`TelemetryAnalyzer` 默认汇总从头开始的真人对局，自动对局可用 `TelemetryAnalyzer.summarize_file("user://balance_runs.jsonl", "bot")` 单独统计。胜利局记录 Boss 击杀用时，战败局记录存活时间；`summary.combat_analysis` 含伤害来源、首领各幕用时、处决次数与场地连锁。静态基准见 `docs/BALANCE_REPORT.md`。

## 目录

```
scripts/core/       主循环、竞技场、3D 舞台、波次导演、画质档位
scripts/entities/   玩家、敌人、Boss、弹幕、VFX、拾取物
scripts/ui/         HUD、黑市、遗物、协议、操作说明弹窗
scripts/stages/     场地机关与章节 Boss 行为（注册表挂接）
scripts/systems/    黑市经济、协议规则、评价、教练提示、预热
scripts/autoload/   GameData / 音频 / 存档
tests/              九套无头回归套件
tools/              Web 服务、性能探针、套件门禁、字体子集脚本
docs/               关卡/敌人/Boss/美术/性能与扩展文档
```

## 资产与字体

- 美术需求唯一入口：`docs/ART_ASSET_REQUESTS.md`。代码引用资产必须容忍缺失。
- 内置中文字体已按项目实际字符集子集化（原始字体在 `assets/fonts/source/`，不参与导出）。新增大量中文文案后重新生成：

```bash
./tools/subset_fonts.sh
```

Web 自动部署会先重跑这一步，避免线上出现缺字方块；本地导出前若改过文案也应手动执行。

- Web 包体控制：3D 贴图与 2D 法线按 `512px` 导入（`process/size_limit=512`），首次加载资源约 43MB；需要更高精度的资产可单独调回。

- 导出排除项见 `export_presets.cfg` 的 `exclude_filter`（文档截图、根目录预览图、无引用贴图、字体源文件）。

## 性能

基线见 `docs/PERF_BASELINE.md`。桌面 Forward+ 在 720p 的瓶颈是后处理而非 VFX；用暂停页画质档位或 `tools/perf_probe.tscn` 复测。
