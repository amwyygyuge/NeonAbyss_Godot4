# 美术资产需求登记表

> **唯一事实来源**：所有美术资产需求只在本文件登记；专门的美术 agent 读取本文件后按优先级生成本地资产并回填结果。
> 代码任务不得绕过本表直接生成、下载或手绘美术资产；引用尚未就绪的资产时必须做缺失回退。

## 状态约定

| 状态 | 含义 |
| :--- | :--- |
| `待生成` | 需求已登记，等待美术 agent 领取 |
| `生成中` | 美术 agent 正在制作 |
| `待验收` | 资产已落盘，等待需求方确认 |
| `已完成` | 已验收并合入 |
| `已取消` | 需求废弃，保留记录便于追溯 |

## 需求格式

每条需求一行，字段含义：

| 字段 | 说明 |
| :--- | :--- |
| `ID` | 唯一编号，建议 `ART-<模块>-<序号>`，如 `ART-UI-003` |
| `资产` | 资产类型：`UI贴图` / `图标` / `精灵表` / `3D模型` / `材质贴图` / `字体` / `特效序列帧` / `音频（BGM / 环境 / 音效）` |
| `用途` | 出现位置与玩法/界面语义 |
| `目标路径` | `res://` 下的最终落盘路径（代码按此引用） |
| `规格` | 尺寸、格式、透明通道、帧数/朝向等硬约束 |
| `风格` | 与现有美术风格圣经一致的描述或参考文件名 |
| `优先级` | `P0` 阻塞当前版本 / `P1` 当前迭代 / `P2` 可延后 |
| `状态` | 见上方状态约定 |
| `结果` | 美术 agent 回填：实际路径、变体、备注 |

## 需求清单

| ID | 资产 | 用途 | 目标路径 | 规格 | 风格 | 优先级 | 状态 | 结果 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| ART-CH1-001 | 精灵表 | 第 1 章深潜者突击兵 `deep_one_raider`：雨幕潜行 / 现形扑斩 / 受击 / 失衡 | `res://assets/sprites/enemy_deep_one.png`、`res://assets/sprites/enemy_deep_one_sheet.png`（含 `_emission.png`、`_normal.png`） | 单图 + 4 列 × 3 行精灵表，透明底，单帧与 `enemy_husk_sheet.png` 同尺寸，朝右 | 青绿深海鱼人刺客，暗部 `#49FF00` 荧光点，贴合第 1 章冷调霓虹 | P1 | 待验收 | 代码已指向本表路径；缺资产时用主题色体块替身，不再套用 `enemy_husk` 图美术已落盘：11 个文件（单图+4×3 表+emission+normal）；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH1-002 | 精灵表 | 第 1 章星之眷属卵囊体 `star_spawn_brood`：喷吐 / 搏动 / 受击 / 死亡 | `res://assets/sprites/enemy_star_spawn.png`、`res://assets/sprites/enemy_star_spawn_sheet.png`（含 `_emission.png`、`_normal.png`） | 4 列 × 3 行，透明底，单帧与 `enemy_tentacle_sheet.png` 同尺寸 | 绿紫生物质肉囊，紫色脉冲发光斑 `#9E3DF5` | P1 | 待验收 | 代码已指向本表路径；缺资产时体块替身美术已落盘：11 个文件；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH1-003 | 精灵表 | 第 1 章深渊触手幼体 `spawn_larva`（卵囊孵化物）：爬行 / 撕咬 / 受击 | `res://assets/sprites/enemy_spawn_larva.png`、`res://assets/sprites/enemy_spawn_larva_sheet.png` | 4 列 × 3 行，透明底，单帧与 `enemy_bomber_sheet.png` 同尺寸 | 幼生触手团，暗绿潮肉质，末端荧光红 | P2 | 待验收 | 代码已指向本表路径；缺资产时体块替身美术已落盘：11 个文件；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH1-004 | 3D模型 | 第 1 章压载能量罐（可轰飞高爆罐） | `res://assets/models/prop_ballast_canister.glb` | 单一网格，高约 1.1 单位、半径约 0.45，带青橙发光条，原点在底面中心 | 工业深海压载罐，与 `prop_*.glb` 同比例材质风格 | P1 | 待验收 | 当前为程序化圆柱占位美术已落盘：prop_ballast_canister.glb（含 3 张烘焙贴图）；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH1-005 | 3D模型 | 第 1 章 Boss「沉眠之眼」悬浮巨眼弱点 | `res://assets/models/boss_sleeping_eye.glb` | 球体直径约 2.4 单位，瞳孔/虹膜分材质，发光强度可外部驱动；原点在球心 | 机械克苏鲁巨眼，红金虹膜 + 深紫巩膜 | P1 | 待验收 | 当前为程序化发光球体占位美术已落盘：boss_sleeping_eye.glb（含 11 张烘焙贴图）；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-001 | 精灵表 | 第 2 章 Boss「黄衣之王 · 哈斯塔」`boss_hastur`：三连闪斩 / 红光跃斩 / 风刃华尔兹 / 谢幕瘫痪 | `res://assets/sprites/boss_hastur.png`、`res://assets/sprites/boss_hastur_sheet.png`（含 `_emission.png`、`_normal.png`） | 单图 + 10 列 × 6 行精灵表，透明底，单帧与 `boss_cthulhu_os_sheet.png` 同尺寸，朝右 | 人型黄袍剑圣，焦金斗篷 + 深紫红黄印裂纹刀锋；真身与幻象共用本表，靠运行时染色区分 | P0 | 待验收 | 代码已指向本表路径；缺资产时 4.35m 高体块替身（可打可读，但不可交付）美术已落盘：11 个文件（10×6 表 2560×1536）；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-002 | 精灵表 | 第 2 章小怪 `byakhee_dancer` 黄衣拜亚基：盘旋 / 三连俯冲折返斩 / 受击 / 坠地破防 | `res://assets/sprites/enemy_byakhee.png`、`res://assets/sprites/enemy_byakhee_sheet.png`（含 `_emission.png`、`_normal.png`） | 4 列 × 3 行，透明底，单帧与 `enemy_eyeball_sheet.png` 同尺寸，朝右 | 黄褐翼魔，金色流光翼缘，俯冲光刃纯金 | P1 | 待验收 | 代码已指向本表路径；缺资产时体块替身美术已落盘：11 个文件（4×3 表 1280×960）；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-003 | 精灵表 | 第 2 章小怪 `carcosa_puppeteer` 苍白面具傀儡师：站位 / 举起丝线 / 受击 / 断线暴毙 | `res://assets/sprites/enemy_puppeteer.png`、`res://assets/sprites/enemy_puppeteer_sheet.png`（含 `_emission.png`、`_normal.png`） | 4 列 × 3 行，透明底，单帧与 `enemy_tentacle_sheet.png` 同尺寸，朝右 | 苍白色舞台傀儡师，无表情白面具，十指牵金线 | P1 | 生成中 | 代码已指向本表路径；缺资产时体块替身 |
| ART-CH2-004 | 精灵表 | 第 2 章 `hastur_illusion` 黄衣幻象分身（与真身必须一眼区分） | `res://assets/sprites/enemy_hastur_illusion.png`、`res://assets/sprites/enemy_hastur_illusion_sheet.png` | 4 列 × 3 行，透明底，单帧与 `enemy_husk_sheet.png` 同尺寸 | 纯暗金半透明幻象，**不带**深紫红黄印裂纹（真身独有） | P1 | 待验收 | 代码已指向本表路径；缺资产时体块替身美术已落盘：11 个文件；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-005 | 材质贴图 | 第 2 章舞台地砖 PBR 组 | `res://assets/textures/carcosa/deck_pbr/basecolor.png`、`normal.png`、`smoothness.png`、`metallic.png` | 1024×1024 无缝平铺，四张同尺寸；目录结构对齐 `assets/textures/helipad/deck_pbr/` | 焦金主光下的暗黑大理石，砖缝暖金，边缘隐刻黄印 | P1 | 待验收 | 代码已按主题目录优先加载，缺资产回退现有地板贴图美术已落盘：deck_pbr 四张 1024²（basecolor/normal/smoothness/metallic）；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-006 | 材质贴图 | 第 2 章剧场侧墙 / 护栏 PBR 组 | `res://assets/textures/carcosa/wall_pbr/basecolor.png`、`normal.png`、`smoothness.png`、`metallic.png` | 1024×1024 无缝平铺 | 暗红绒布背衬 + 黄铜压条的墙面 | P2 | 待验收 | 缺资产时沿用主题色着色美术已落盘：wall_pbr 四张（basecolor/normal/smoothness/metallic）；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-007 | 3D模型 | 第 2 章剧场布景整体（替换霓虹天际线）：舞台台口、破损黄绸条幅、顶部聚光灯桁架、边缘剧场柱 | `res://assets/models/theater_dressing.glb` | 单一场景 glb，整体尺寸与 `half_size (1500,1060)` 匹配；桁架下沿高度约 6–8 世界单位；可拆子节点命名 `Proscenium` / `Banner*` / `Truss` / `Pillar*` | 焦金 + 暗紫红幕布，破损撕裂边缘，全息质感 | P1 | 待验收 | 代码已按 `THEATER_DRESSING_PATHS` 检测加载；缺资产时保留程序化景深（当前状态）美术已落盘：theater_dressing.glb（13 张烘焙贴图）；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-008 | 3D模型 | 第 2 章可破坏道具：后台板条箱 | `res://assets/models/prop_theater_crate.glb` | 与 `prop_crate.glb` 同包围盒与原点约定 | 木箱 + 黄铜锁扣 + 残破黄印贴纸 | P2 | 待验收 | 代码已按 `THEME_PROP_OVERRIDES` 优先加载；缺资产时回落到 `prop_crate.glb`美术已落盘：prop_theater_crate.glb；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-009 | 3D模型 | 第 2 章可破坏道具：升降台 / 吊杆架（对应 gurney 槽位） | `res://assets/models/prop_theater_rail.glb` | 与 `prop_gurney.glb` 同包围盒与原点约定 | 黄铜吊杆架 + 缠绕绳索 | P2 | 待验收 | 代码已按 `THEME_PROP_OVERRIDES` 优先加载；缺资产时回落到 `prop_gurney.glb`美术已落盘：prop_theater_rail.glb；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-010 | 3D模型 | 第 2 章可破坏道具：舞台灯控台（对应 terminal 槽位） | `res://assets/models/prop_theater_console.glb` | 与 `prop_terminal.glb` 同包围盒与原点约定 | 老式舞台灯控台，黄铜旋钮 + 全息黄印面板 | P2 | 待验收 | 代码已按 `THEME_PROP_OVERRIDES` 优先加载；缺资产时回落到 `prop_terminal.glb`美术已落盘：prop_theater_console.glb；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-CH2-011 | 特效序列帧 | 黄印聚光灯体积光锥 + 剧场浮尘（替代第 1 章雨滴粒子） | `res://assets/textures/carcosa/spotlight_cone.png`、`res://assets/textures/carcosa/theater_dust.png` | `spotlight_cone.png` 512×512 竖向渐变 alpha；`theater_dust.png` 128×128 柔光点 | 焦金体积光锥、缓慢飘落的金色纸灰 | P2 | 待验收 | 当前聚光灯用程序化圆柱加色网格，无浮尘美术已落盘：spotlight_cone.png + theater_dust.png；套件已按目标路径加载通过，待人工验收视觉质量。|
| ART-AUD-001 | 音频（BGM） | 第 2 章战斗 BGM：焦金剧场圆舞曲 | `res://assets/audio/bgm_carcosa_theater.mp3` | 2:30–3:00，MP3 ≥128kbps，首尾等长可无缝循环，约 -14 LUFS | 3/4 拍圆舞曲 + 模拟合成器，暗金舞台感，强度与 `bgm_battle.mp3` 同级 | P1 | 待生成 | 缺文件时 `start_bgm("carcosa")` 回落 `battle` |
| ART-AUD-002 | 音频（BGM） | 哈斯塔二阶段 BGM：黄衣之王幻剧 | `res://assets/audio/bgm_hastur_act2.mp3` | 1:30–2:00 循环，MP3 ≥128kbps | 提速圆舞曲 + 合唱 + 金属撕裂，高潮压迫感 | P1 | 待生成 | 缺文件时 `switch_to_boss_bgm("boss_hastur")` 回落 `boss` |
| ART-AUD-003 | 音频（环境） | 第 2 章环境层：金色纸灰飘落 + 空场回声 | `res://assets/audio/amb_carcosa_dust.wav` | 22050Hz 单声道 WAV，30–45s，无缝循环（对齐 `_configure_wav_loop`） | 极轻纸屑摩擦与空剧场混响，不抢 BGM | P2 | 待生成 | 缺文件时该层静音，不回落雨声 |
| ART-AUD-004 | 音频（音效） | 拜亚基三连俯冲折返斩 | `res://assets/audio/sfx_byakhee_dive.wav` | 22050Hz 单声道，≤0.35s，峰值 -6dB | 翼膜破风 + 短促金刃破空 | P2 | 待生成 | 缺文件时静音 |
| ART-AUD-005 | 音频（音效） | 傀儡师金线连接 / 断裂 | `res://assets/audio/sfx_puppeteer_thread.wav` | 22050Hz 单声道，≤0.5s | 紧绷弦线绷直与崩断 | P2 | 待生成 | 缺文件时静音 |
| ART-AUD-006 | 音频（音效） | 哈斯塔三连闪斩刀风 | `res://assets/audio/sfx_hastur_slash.wav` | ≤0.3s，三段复用不同 pitch | 高频金属风切 | P2 | 待生成 | 缺文件时静音 |
| ART-AUD-007 | 音频（音效） | 苍白雷霆跃斩落点 | `res://assets/audio/sfx_hastur_leap.wav` | ≤0.6s | 雷击爆裂 + 舞台木地板共振 | P2 | 待生成 | 缺文件时静音 |
| ART-AUD-008 | 音频（音效） | 聚光灯电流底噪（灯柱存在感） | `res://assets/audio/sfx_spotlight_hum.wav` | 22050Hz，2s 循环 | 舞台灯管嗡鸣，极低音量 | P2 | 待生成 | 缺文件时静音 |

## 美术 agent 执行流程

1. 读取本文件，按 `P0 → P1 → P2` 领取 `待生成` 条目，把状态改为 `生成中`。
2. 按 `规格` 与 `风格` 生成，落盘到 `目标路径`；同名变体使用 `_v2`、`_v3` 后缀并写入 `结果`。
3. 把状态改为 `待验收`，在 `结果` 回填实际路径、尺寸与生成说明；需求方验收后改为 `已完成`。
4. 规格冲突或无法满足时保持 `待生成` 并在 `结果` 写明阻塞原因，不得擅自改变目标路径。
