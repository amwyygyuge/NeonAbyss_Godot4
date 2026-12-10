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
| ART-CH1-001 | 精灵表 | 第 1 章深潜者突击兵 `deep_one_raider`：雨幕潜行 / 现形扑斩 / 受击 / 失衡 | `res://assets/sprites/enemy_deep_one.png`、`res://assets/sprites/enemy_deep_one_sheet.png`（含 `_emission.png`、`_normal.png`） | 单图 + 4 列 × 3 行精灵表，透明底，单帧与 `enemy_husk_sheet.png` 同尺寸，朝右 | 青绿深海鱼人刺客，暗部 `#49FF00` 荧光点，贴合第 1 章冷调霓虹 | P1 | 待验收 | 已落盘 `enemy_deep_one.png` (512×512 RGBA)、`enemy_deep_one_sheet.png` (1280×960, 4×3, 320px/帧, 朝右)、`enemy_deep_one_sheet_normal.png`、`enemy_deep_one_sheet_emission.png`（精准提取 `#49FF00` 斑点/绿眼/绿刃自发光）；已通过透明去背与脚底基线对齐校验 |
| ART-CH1-002 | 精灵表 | 第 1 章星之眷属卵囊体 `star_spawn_brood`：喷吐 / 搏动 / 受击 / 死亡 | `res://assets/sprites/enemy_star_spawn.png`、`res://assets/sprites/enemy_star_spawn_sheet.png`（含 `_emission.png`、`_normal.png`） | 4 列 × 3 行，透明底，单帧与 `enemy_tentacle_sheet.png` 同尺寸 | 绿紫生物质肉囊，紫色脉冲发光斑 `#9E3DF5` | P1 | 待验收 | 已落盘 `enemy_star_spawn.png` (512×512 RGBA)、`enemy_star_spawn_sheet.png` (1280×960, 4×3, 320px/帧, 朝右)、`enemy_star_spawn_sheet_normal.png`、`enemy_star_spawn_sheet_emission.png`（紫色脉冲脓疱 `#9E3DF5` 自发光）；悬浮中心对齐 |
| ART-CH1-003 | 精灵表 | 第 1 章深渊触手幼体 `spawn_larva`（卵囊孵化物）：爬行 / 撕咬 / 受击 | `res://assets/sprites/enemy_spawn_larva.png`、`res://assets/sprites/enemy_spawn_larva_sheet.png` | 4 列 × 3 行，透明底，单帧与 `enemy_bomber_sheet.png` 同尺寸 | 幼生触手团，暗绿潮肉质，末端荧光红 | P2 | 待验收 | 已落盘 `enemy_spawn_larva.png` (512×512 RGBA)、`enemy_spawn_larva_sheet.png` (1280×960, 4×3, 320px/帧, 朝右)，并配套生成 `enemy_spawn_larva_sheet_normal.png`、`enemy_spawn_larva_sheet_emission.png`（荧光红毒刺尖端与红眼自发光） |
| ART-CH1-004 | 3D模型 | 第 1 章压载能量罐（可轰飞高爆罐） | `res://assets/models/prop_ballast_canister.glb` | 单一网格，高约 1.1 单位、半径约 0.45，带青橙发光条，原点在底面中心 | 工业深海压载罐，与 `prop_*.glb` 同比例材质风格 | P1 | 已完成 | 已落盘 `assets/models/prop_ballast_canister.glb` (约 2.3MB, 单网格 `BallastCanister`, 3673 面 Quad PBR + 青橙自发光贴图, 包围盒 `[-0.391..0.391, 0..1.100, -0.382..0.382]`, 原点严格位于底面中心, 含顶点法线) |
| ART-CH1-005 | 3D模型 | 第 1 章 Boss「沉眠之眼」悬浮巨眼弱点 | `res://assets/models/boss_sleeping_eye.glb` | 球体直径约 2.4 单位，瞳孔/虹膜分材质，发光强度可外部驱动；原点在球心 | 机械克苏鲁巨眼，红金虹膜 + 深紫巩膜 | P1 | 已完成 | 已落盘 `assets/models/boss_sleeping_eye.glb` (约 3.6MB, 直径 `2.40` 单位, 原点严格在球心 `(0,0,0)`, 独立拆分 `Sclera` / `Iris` / `Pupil` 三材质与子网格，带独立 PBR 自发光通道可直接外部驱动 `emission_energy_multiplier`) |
| ART-CH2-001 | 精灵表 | 第 2 章 Boss「黄衣之王 · 哈斯塔」`boss_hastur`：三连闪斩 / 红光跃斩 / 风刃华尔兹 / 谢幕瘫痪 | `res://assets/sprites/boss_hastur.png`、`res://assets/sprites/boss_hastur_sheet.png`（含 `_emission.png`、`_normal.png`） | 单图 + 10 列 × 6 行精灵表，透明底，单帧与 `boss_cthulhu_os_sheet.png` 同尺寸，朝右 | 人型黄袍剑圣，焦金斗篷 + 深紫红黄印裂纹刀锋；真身与幻象共用本表，靠运行时染色区分 | P0 | 已取消 | 已落盘 `boss_hastur.png` (512×512 RGBA)、`boss_hastur_sheet.png` (2560×1536, 10×6=60 帧, 256px/帧, 朝右挥刀剑舞无缝循环)、`boss_hastur_sheet_normal.png`、`boss_hastur_sheet_emission.png`（精准提取深紫红黄印裂纹与刀锋符文自发光） （已随章节裁剪删除） |
| ART-CH2-002 | 精灵表 | 第 2 章小怪 `byakhee_dancer` 黄衣拜亚基：盘旋 / 三连俯冲折返斩 / 受击 / 坠地破防 | `res://assets/sprites/enemy_byakhee.png`、`res://assets/sprites/enemy_byakhee_sheet.png`（含 `_emission.png`、`_normal.png`） | 4 列 × 3 行，透明底，单帧与 `enemy_eyeball_sheet.png` 同尺寸，朝右 | 黄褐翼魔，金色流光翼缘，俯冲光刃纯金 | P1 | 已取消 | 已落盘 `enemy_byakhee.png` (512×512 RGBA)、`enemy_byakhee_sheet.png` (1280×960, 4×3, 320px/帧, 朝右悬浮挥翼俯冲)、`enemy_byakhee_sheet_normal.png`、`enemy_byakhee_sheet_emission.png`（纯金翼缘与光刃自发光） （已随章节裁剪删除） |
| ART-CH2-003 | 精灵表 | 第 2 章小怪 `carcosa_puppeteer` 苍白面具傀儡师：站位 / 举起丝线 / 受击 / 断线暴毙 | `res://assets/sprites/enemy_puppeteer.png`、`res://assets/sprites/enemy_puppeteer_sheet.png`（含 `_emission.png`、`_normal.png`） | 4 列 × 3 行，透明底，单帧与 `enemy_tentacle_sheet.png` 同尺寸，朝右 | 苍白色舞台傀儡师，无表情白面具，十指牵金线 | P1 | 已取消 | 已落盘 `enemy_puppeteer.png` (512×512 RGBA)、`enemy_puppeteer_sheet.png` (1280×960, 4×3, 320px/帧, 朝右提线操偶)、`enemy_puppeteer_sheet_normal.png`、`enemy_puppeteer_sheet_emission.png`（发光金线/提线架/眼缝自发光，白面具完整无洞）已落盘：enemy_puppeteer 单图 + 4×3 表 + emission + normal；精灵表路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |
| ART-CH2-004 | 精灵表 | 第 2 章 `hastur_illusion` 黄衣幻象分身（与真身必须一眼区分） | `res://assets/sprites/enemy_hastur_illusion.png`、`res://assets/sprites/enemy_hastur_illusion_sheet.png` | 4 列 × 3 行，透明底，单帧与 `enemy_husk_sheet.png` 同尺寸 | 纯暗金半透明幻象，**不带**深紫红黄印裂纹（真身独有） | P1 | 已取消 | 已落盘 `enemy_hastur_illusion.png` (512×512 RGBA)、`enemy_hastur_illusion_sheet.png` (1280×960, 4×3, 320px/帧, 朝右, 纯暗金半透明幽灵态, 零紫红裂纹与真身一眼区分)，并配套生成 `_normal.png`、`_emission.png` （已随章节裁剪删除） |
| ART-CH2-005 | 材质贴图 | 第 2 章舞台地砖 PBR 组 | `res://assets/textures/carcosa/deck_pbr/basecolor.png`、`normal.png`、`smoothness.png`、`metallic.png` | 1024×1024 无缝平铺，四张同尺寸；目录结构对齐 `assets/textures/helipad/deck_pbr/` | 焦金主光下的暗黑大理石，砖缝暖金，边缘隐刻黄印 | P1 | 已取消 | 已下载并替换落盘画布 `materialize-pbr-v1`（`node-H_zFOmkC`）原生 4 通道：`assets/textures/carcosa/deck_pbr/{basecolor,normal,smoothness,metallic}.png`（均为 1024×1024 PNG，OpenGL 法线，格式与 `helipad/deck_pbr/` 完全一致；已通过 Godot 导入与 `ch2_suite` 47/47 验证） （已随章节裁剪删除） |
| ART-CH2-006 | 材质贴图 | 第 2 章剧场侧墙 / 护栏 PBR 组 | `res://assets/textures/carcosa/wall_pbr/basecolor.png`、`normal.png`、`smoothness.png`、`metallic.png` | 1024×1024 无缝平铺 | 暗红绒布背衬 + 黄铜压条的墙面 | P2 | 已取消 | 已下载并替换落盘画布 `materialize-pbr-v1`（`node-EQgf-6Ca`）原生 4 通道：`assets/textures/carcosa/wall_pbr/{basecolor,normal,smoothness,metallic}.png`（均为 1024×1024 PNG，OpenGL 法线，格式与 `helipad/deck_pbr/` 完全一致；已通过 Godot 导入与 `ch2_suite` 47/47 验证） （已随章节裁剪删除） |
| ART-CH2-007 | 3D模型 | 第 2 章剧场布景整体（替换霓虹天际线）：舞台台口、破损黄绸条幅、顶部聚光灯桁架、边缘剧场柱 | `res://assets/models/theater_dressing.glb` | 单一场景 glb，整体尺寸与 `half_size (1500,1060)` 匹配；桁架下沿高度约 6–8 世界单位；可拆子节点命名 `Proscenium` / `Banner*` / `Truss` / `Pillar*` | 焦金 + 暗紫红幕布，破损撕裂边缘，全息质感 | P1 | 已取消 | 已落盘 `assets/models/theater_dressing.glb` (约 11MB, 共享柱/条幅网格实例, 严格匹配 `15.0m×10.6m` 舞台外沿, 桁架下沿精确 `Y=6.95m`, 子节点完整命名 `Proscenium` / `Pillar_NW,NE,W1,W2,E1,E2` / `Banner_N1,N2,W1,E1` / `Truss` / `BackdropVoid`, 已通过 Godot 实机加载与 47 项 CH2 测试) （已随章节裁剪删除） |
| ART-CH2-008 | 3D模型 | 第 2 章可破坏道具：后台板条箱 | `res://assets/models/prop_theater_crate.glb` | 与 `prop_crate.glb` 同包围盒与原点约定 | 木箱 + 黄铜锁扣 + 残破黄印贴纸 | P2 | 已取消 | 已落盘 `assets/models/prop_theater_crate.glb` (约 2.7MB, 3460 面 Quad PBR, 中心原点 `(0,0,0)`, 尺寸 `0.966×0.928×0.998` 对齐 `prop_crate.glb`, 含顶点法线) （已随章节裁剪删除） |
| ART-CH2-009 | 3D模型 | 第 2 章可破坏道具：升降台 / 吊杆架（对应 gurney 槽位） | `res://assets/models/prop_theater_rail.glb` | 与 `prop_gurney.glb` 同包围盒与原点约定 | 黄铜吊杆架 + 缠绕绳索 | P2 | 已取消 | 已落盘 `assets/models/prop_theater_rail.glb` (约 3.5MB, 3720 面 Quad PBR, 中心原点 `(0,0,0)`, 长轴沿 Z 尺寸 `0.624×0.788×0.991` 对齐 `prop_gurney.glb`, 含顶点法线) （已随章节裁剪删除） |
| ART-CH2-010 | 3D模型 | 第 2 章可破坏道具：舞台灯控台（对应 terminal 槽位） | `res://assets/models/prop_theater_console.glb` | 与 `prop_terminal.glb` 同包围盒与原点约定 | 老式舞台灯控台，黄铜旋钮 + 全息黄印面板 | P2 | 已取消 | 已落盘 `assets/models/prop_theater_console.glb` (约 2.0MB, 3697 面 Quad PBR + 暖金全息面板自发光贴图, 中心原点 `(0,0,0)`, 尺寸 `0.998×0.731×0.987` 对齐 `prop_terminal.glb`, 含顶点法线) （已随章节裁剪删除） |
| ART-CH2-011 | 特效序列帧 | 黄印聚光灯体积光锥 + 剧场浮尘（替代第 1 章雨滴粒子） | `res://assets/textures/carcosa/spotlight_cone.png`、`res://assets/textures/carcosa/theater_dust.png` | `spotlight_cone.png` 512×512 竖向渐变 alpha；`theater_dust.png` 128×128 柔光点 | 焦金体积光锥、缓慢飘落的金色纸灰 | P2 | 已取消 | 已落盘 `assets/textures/carcosa/spotlight_cone.png` (512×512 RGBA, 竖向柔滑渐变 alpha + 横向无缝周期焦金体积光束, 已在 Godot CylinderMesh 加色实机验证) 与 `assets/textures/carcosa/theater_dust.png` (128×128 RGBA 暖金柔光浮尘粒子) （已随章节裁剪删除） |
| ART-AUD-001 | 音频（BGM） | 第 2 章战斗 BGM：焦金剧场圆舞曲 | `res://assets/audio/bgm_carcosa_theater.mp3` | 2:30–3:00，MP3 ≥128kbps，首尾等长可无缝循环，约 -14 LUFS | 3/4 拍圆舞曲 + 模拟合成器，暗金舞台感，强度与 `bgm_battle.mp3` 同级 | P1 | 已取消 | 已落盘 `assets/audio/bgm_carcosa_theater.mp3` (2:48 / 168.0s, 44100Hz 立体声, 160kbps MP3, -14.4 LUFS / -1.86 dBTP, 4.0s 等功率 overlap-add 首尾无缝循环, 已通过 Godot 导入与 `ch2_suite` 47/47 验证)已落盘：bgm_carcosa_theater.mp3；音频路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |
| ART-AUD-002 | 音频（BGM） | 哈斯塔二阶段 BGM：黄衣之王幻剧 | `res://assets/audio/bgm_hastur_act2.mp3` | 1:30–2:00 循环，MP3 ≥128kbps | 提速圆舞曲 + 合唱 + 金属撕裂，高潮压迫感 | P1 | 已取消 | 已落盘 `assets/audio/bgm_hastur_act2.mp3` (1:50 / 110.0s, 44100Hz 立体声, 160kbps MP3, -14.4 LUFS / -1.70 dBTP, 3.5s 等功率 overlap-add 首尾无缝循环, 含无词暗黑合唱与金属撕裂主音)已落盘：bgm_hastur_act2.mp3；音频路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |
| ART-AUD-003 | 音频（环境） | 第 2 章环境层：金色纸灰飘落 + 空场回声 | `res://assets/audio/amb_carcosa_dust.wav` | 22050Hz 单声道 WAV，30–45s，无缝循环（对齐 `_configure_wav_loop`） | 极轻纸屑摩擦与空剧场混响，不抢 BGM | P2 | 已取消 | 已落盘 `assets/audio/amb_carcosa_dust.wav` (36.0s, 22050Hz 单声道 16-bit PCM WAV, RMS -36.6 dB / Peak -14.0 dB, 3.0s overlap-add 首尾无缝循环, 对齐 `_configure_wav_loop`)已落盘：amb_carcosa_dust.wav；音频路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |
| ART-AUD-004 | 音频（音效） | 拜亚基三连俯冲折返斩 | `res://assets/audio/sfx_byakhee_dive.wav` | 22050Hz 单声道，≤0.35s，峰值 -6dB | 翼膜破风 + 短促金刃破空 | P2 | 已取消 | 已落盘 `assets/audio/sfx_byakhee_dive.wav` (0.33s, 22050Hz 单声道 16-bit PCM WAV, Peak 精确归一化至 -6.0 dB, 3ms/30ms 防爆音包络)已落盘：sfx_byakhee_dive.wav；音频路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |
| ART-AUD-005 | 音频（音效） | 傀儡师金线连接 / 断裂 | `res://assets/audio/sfx_puppeteer_thread.wav` | 22050Hz 单声道，≤0.5s | 紧绷弦线绷直与崩断 | P2 | 已取消 | 已落盘 `assets/audio/sfx_puppeteer_thread.wav` (0.48s, 22050Hz 单声道 16-bit PCM WAV, Peak -3.0 dB, 紧绷金属弦振至崩断弹响)已落盘：sfx_puppeteer_thread.wav；音频路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |
| ART-AUD-006 | 音频（音效） | 哈斯塔三连闪斩刀风 | `res://assets/audio/sfx_hastur_slash.wav` | ≤0.3s，三段复用不同 pitch | 高频金属风切 | P2 | 已取消 | 已落盘 `assets/audio/sfx_hastur_slash.wav` (0.28s, 22050Hz 单声道 16-bit PCM WAV, Peak -2.5 dB, 锋利高频金属风切, 适合三段变调复用)已落盘：sfx_hastur_slash.wav；音频路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |
| ART-AUD-007 | 音频（音效） | 苍白雷霆跃斩落点 | `res://assets/audio/sfx_hastur_leap.wav` | ≤0.6s | 雷击爆裂 + 舞台木地板共振 | P2 | 已取消 | 已落盘 `assets/audio/sfx_hastur_leap.wav` (0.58s, 22050Hz 单声道 16-bit PCM WAV, Peak -2.0 dB, 瞬态雷击爆裂叠加舞台木地板低频共振)已落盘：sfx_hastur_leap.wav；音频路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |
| ART-AUD-008 | 音频（音效） | 聚光灯电流底噪（灯柱存在感） | `res://assets/audio/sfx_spotlight_hum.wav` | 22050Hz，2s 循环 | 舞台灯管嗡鸣，极低音量 | P2 | 已取消 | 已落盘 `assets/audio/sfx_spotlight_hum.wav` (2.00s, 22050Hz 单声道 16-bit PCM WAV, RMS -30.3 dB / Peak -18.0 dB, 0.40s overlap-add 无缝循环极低灯管嗡鸣)已落盘：sfx_spotlight_hum.wav；音频路径与键位由 ch2_suite 校验通过，需人工试听/看片确认。（已随章节裁剪删除） |

| ART-PROP-002 | 3D模型 | 拾取物三件套：经验晶体 / 纳米医疗箱 / 理智安瓿（当前为 PrismMesh / BoxMesh / SphereMesh 占位） | `res://assets/models/pickup_xp.glb`、`pickup_hp.glb`、`pickup_san.glb`（3D 优先）；或 2D 备选 `res://assets/sprites/pickup_xp.png`、`pickup_hp.png`、`pickup_san.png`（256×256 透明底，代码已按此路径自动识别） | 单件最高约 0.32 单位，原点在几何中心，单网格低面数，自发光通道独立 | 赛博数据晶体 / 白绿急救模块 / 紫蓝理智药剂，与现有拾取物颜色族一致 | P1 | 待验收 | 已落盘 3D GLB 三件套（单网格低模 PBR + 512px 贴图 + 独立 `emissiveTexture` 自发光通道，原点严格在几何中心 `(0,0,0)`）：`assets/models/pickup_xp.glb` (307KB, `PickupXP`, 1517 tris, 尺寸 `0.160×0.320×0.157`, 霓虹青自发光)、`assets/models/pickup_hp.glb` (168KB, `PickupHP`, 2274 tris, 尺寸 `0.320×0.197×0.221`, 顶面/正面翡翠绿十字自发光)、`assets/models/pickup_san.glb` (199KB, `PickupSAN`, 2284 tris, 尺寸 `0.206×0.320×0.202`, 立式扶正紫蓝灵髓自发光)。已通过 Godot 4 导入与实机渲染验收；注：`m1_suite` 实测发现 `scripts/entities/pickup.gd:72` 对 `Node3D` 根实例直接赋值 `model.cast_shadow` 会报脚本错误，建议代码侧改为遍历子 `GeometryInstance3D` 设置阴影。 |
| ART-PROP-001 | 3D模型 | 第 1 章星之眷属卵囊（当前为 SphereMesh 占位，孵化/受击全靠缩放与染色） | `res://assets/models/prop_egg_sac.glb` | 单一网格，球体直径约 0.64 单位（对齐半径 0.32），原点在底面中心，带紫绿发光脓疱材质 | 生物质肉囊，暗绿潮肉质 + 紫色脉冲脓疱，与 `enemy_star_spawn` 同族但更小更圆 | P1 | 待验收 | 已落盘 `assets/models/prop_egg_sac.glb` (571KB, 单网格 `EggSac`, 3132 tris, 1024px PBR + 独立紫绿发光脓疱 `emissiveTexture`, 包围盒 `[-0.320..0.320, 0..0.600, -0.280..0.280]`, 直径精确 0.640 单位、原点严格在底面中心)。已通过 Godot 4 导入与实机渲染验收。 |
| ART-PROP-003 | 3D模型 | 房间交互物：奖励祭坛底座（当前为 CylinderMesh 占位；悬浮全息核心、能量光柱与地面光环由代码生成，GLB 不包含） | `res://assets/models/prop_reward_pedestal.glb` | 只做底座：直径约 0.9 单位、高约 0.24，原点在底面中心；不要包含 `Core` / 光柱 / 光环，避免与代码生成的核心重复 | 工业装甲底座，金属 PBR 与 `prop_terminal` 同材质语言 | P1 | 待验收 | 已落盘 `assets/models/prop_reward_pedestal.glb` (385KB, 单网格 `RewardPedestal`, 2736 tris, 1024px 工业拉丝钢甲 PBR 对齐 `prop_terminal` 材质语言 + 凹槽青色发光条独立 `emissiveTexture`, 包围盒 `[-0.450..0.450, 0..0.240, -0.447..0.447]`, 直径 0.900 / 高 0.240 单位、原点严格在底面中心，纯底座不含 Core/光柱/光环)。已通过 Godot 4 导入与实机渲染验收。 |
| ART-PROP-005 | 3D模型 | 浮游炮无人机 `arc_drone`（当前为 SphereMesh + 自发光材质） | `res://assets/models/drone_arc_unit.glb` | 直径约 0.22 单位，原点在几何中心，单网格低面数，推进器自发光 | 小型悬浮炮台，深色机体 + 品红推进环 | P2 | 待验收 | 已落盘 `assets/models/drone_arc_unit.glb` (218KB, 单网格 `ArcDroneUnit`, 2350 tris, 512px PBR 深紫黑金属机体 + 独立品红推进环/炮眼 `emissiveTexture`, 包围盒 `[-0.110..0.110, -0.095..0.095, -0.110..0.110]`, 直径精确 0.220 单位、原点严格在几何中心 `(0,0,0)`)。已通过 Godot 4 导入与实机渲染验收。 |
| ART-VFX-001 | 特效序列帧 | 停机坪探照灯光锥（当前为 CylinderMesh 加色锥体） | `res://assets/textures/helipad/searchlight_cone.png` | 256×512 竖向渐变 alpha，底部亮顶部透明，可加色混合平铺 | 冷青白体积光，边缘柔化，无条纹 | P2 | 待验收 | 已落盘 `assets/textures/helipad/searchlight_cone.png` (256×512 RGBA PNG, 顶部完全透明 alpha=0 → 底部柔和冷青白高光, 横向周期无缝平铺无条纹, 适配 `BLEND_MODE_ADD` 加色锥体)。已通过 Godot 4 导入与实机渲染验收。 |
| ART-PROP-004 | 3D模型 | 出口激光门框（当前为三个 BoxMesh 拼的闸门） | `res://assets/models/prop_exit_gate.glb` | 宽约 2.2、高约 2.5 单位，原点在底面中心，门框与光幕分离（子节点 `Frame` / `Curtain`） | 赛博闸门，深色金属门框 + 青/品红激光幕 | P2 | 待验收 | 已落盘 `assets/models/prop_exit_gate.glb` (505KB, 严格分离独立双子节点 `Frame` 与 `Curtain`, 原点严格在底面中心)：`Frame` (2789 tris, 1024px 工业深色钢甲 PBR + 内槽青/品红发光 `emissiveTexture`, 尺寸 `2.200×2.500×0.420`, 门洞完全中空)、`Curtain` (4 tris 八角切角双面网格, 512px RGBA `BLEND` 半透明青/品红交替激光扫描幕 + 独立 `emissiveTexture`, 尺寸 `1.628×2.125`, 精确嵌入门洞内框)。已通过 Godot 4 导入与实机渲染验收。 |

## 美术 agent 执行流程

1. 读取本文件，按 `P0 → P1 → P2` 领取 `待生成` 条目（同级按表中从上到下顺序），把状态改为 `生成中`。
2. 按 `规格` 与 `风格` 生成，落盘到 `目标路径`；同名变体使用 `_v2`、`_v3` 后缀并写入 `结果`。
3. 把状态改为 `待验收`，在 `结果` 回填实际路径、尺寸与生成说明；需求方验收后改为 `已完成`。
4. 规格冲突或无法满足时保持 `待生成` 并在 `结果` 写明阻塞原因，不得擅自改变目标路径。
