# NEON ABYSS // 霓虹深渊 — 2.5D 微缩实景美术风格圣经

> **一句话视觉锚点**：**Dark Cyberpunk × Lovecraftian 2.5D Isometric Miniature Diorama**  
> 在 **Godot 4 Forward+ 真实 PBR 潮湿微缩建筑舞台** 中，承载 **高反差手绘黑墨线赛博×克苏鲁 2D 角色/怪物纸片立绘（配 2D 法线贴图与选择性自发光贴图）**，通过 **31° 窄焦移轴镜头 + 潮湿清漆镜面反射 + 霓虹体积雾** 将 2D 角色与 3D 场景无缝熔铸为统一的微缩战棋质感。

---

## 1. 核心视觉支柱（Visual Pillars）

1. **手绘粗墨线 2D × 写实潮湿 PBR 3D 的受控反差**
   - 场景（地板、围墙、立柱、医疗床/终端/补给箱）采用真实 PBR 材质（BaseColor / Normal / Roughness / Metallic + 地板 Clearcoat 潮湿反光 + SSAO/SSIL/SSR）。
   - 角色、武器、怪物采用**纯手绘清晰黑墨线 + 赛博平涂明暗**的 2D `Sprite3D`（倾角 `-32°` 迎向镜头），并**严禁在 Shader 里叠加廉价 2D 彩色描边**；取而代之用 **2D 切线空间法线图（`_normal.png`）** 承接场景真实灯光，用 **选择性 HDR 自发光图（`_emission.png`）** 让眼睛/霓虹刀刃/能量囊在 ACES ToneMap 下自然泛光。
2. **微缩移轴箱庭镜头（Miniature Diorama Rig）**
   - 透视镜头：`Camera3D` 固定窄焦 **`FOV = 31.0°`**，基偏移 `Vector3(0.0, 12.2, 8.6)`（约 `54.8°` 俯仰角），彻底压平广角畸变。
   - 克制的移轴景深（Tilt-Shift DOF）：`dof_blur_amount = 0.052`，确保战斗核心平面绝对锐利、屏幕最边缘微虚化，强化微缩模型质感。
3. **高辨识度战斗语义配色（Combat Readability First）**
   - **地面永远保持低明度冷暗色**（`albedo_tint ≈ 0.38~0.48` 暗蓝灰/暗紫灰），把高饱和高亮度留给主角、弹幕、招式前摇和技能特效。

---

## 2. 色彩系统规范（Color Palette）

### 2.1 阵营与机制语义色（严格锁定，不可混用）

| 语义用途 | 代码常量 | RGB / HEX | 视觉职责 |
| :--- | :--- | :--- | :--- |
| **赛博电光青** | `COLOR_CYBER_CYAN` | `(0.00, 0.94, 1.00)` `#00F0FF` | 主角义体、赛博芯片房/门、普通护盾、擦弹电弧、战术超频 |
| **赛博霓虹洋红** | `COLOR_CYBER_MAGENTA` | `(1.00, 0.16, 0.52)` `#FF2985` | 副武器重火、连锁处决高亮、赛博环境辅光、无人机弹幕 |
| **深渊古神紫** | `COLOR_ABYSS_PURPLE` | `(0.58, 0.22, 0.96)` `#9438F5` | 低 SAN 狂化、深渊契约房/门、触手/紫爆圈、CTHULHU-OS 主题色 |
| **克苏鲁荧光酸绿** | `COLOR_ABYSS_GREEN` | `(0.49, 1.00, 0.00)` `#7DFF00` | 古神眼瞳/毒液/腐化能量点缀、胜利结算高光 |
| **弹反/破防荣耀金** | `COLOR_GOLD` | `(1.00, 0.82, 0.24)` `#FFD13D` | **唯一代表：可弹反黄光、完美闪避子弹时间、失衡破防、暴击、精英金库门** |
| **危险/不可格挡猩红** | `COLOR_ABYSS_CRIMSON` | `(1.00, 0.12, 0.26)` `#FF1F42` | **唯一代表：不可格挡红光、敌方致命弹幕、可斩杀锁环、Boss 大门、受击暗角** |
| **安全/生命修复绿** | — | `(0.24, 1.00, 0.56)` `#3DFF8F` | 血包、战地补给门、安全屋医疗舱、回复飘字 |

### 2.2 场景主题色板（`RoomLibrary.THEMES`）
- `cyber_ward`（霓虹雨夜隔离区）：暗钢蓝湿砖 + 青/洋红霓虹管 + 冷蓝雨雾（默认第一章基准调性）
- `flesh_server`（血肉服务器机房）：暗紫灰地板 + 猩红/深紫/酸绿灯管 + 暗紫微雾
- `safe_depot`（战术整备安全舱）：无雨、明亮青绿医疗照明，制造战前喘息反差
- `void_sanctum`（深渊主机圣殿）：深黑紫低环境光 + 紫红双色高压霓虹，突出 Boss 体积光源

---

## 3. 灯光、后处理与 Shader 技术规范

### 3.1 Forward+ 世界环境（`Arena3DStage`）
- **ToneMap**：`ACES`，`exposure = 1.04`，`white = 5.4`
- **全局光**：主顶斜方向光 `rotation = (-52°, 28°, 0°)`，`energy = 1.05`，开启 4-Split 软阴影（`shadow_blur = 1.40, opacity = 0.86`）；背向蓝紫补光 `(-34°, -144°, 0°), energy = 0.28`（不投阴影）勾勒 3D 家具湿润金属倒角。
- **地面 PBR**：`roughness = 0.76`，开启 **`clearcoat = 0.56 / clearcoat_roughness = 0.24`** + SSR（64 步），实现雨夜瓷砖水洼真实倒映霓虹与爆炸火光。
- **SSAO / SSIL / Glow**：`ssao_intensity = 2.45`（压实墙角/道具接地影），`ssil_intensity = 0.85`（霓虹管自然漫反射染色周边地面），`glow_hdr_threshold = 1.10 / SOFTLIGHT`（仅 HDR > 1.1 的自发光与特效辉光，画面绝不泛白发灰）。

### 3.2 2.5D 角色与怪物统一材质（`shaders/paper_diorama.gdshader`）
- **墨线保护**：通过像素亮度 `ink_keep = smoothstep(0.008, 0.055, luma)` 锁死纯黑手绘描边，受击白闪和前摇染色绝不把黑线洗白。
- **接地暗角（Foot AO）**：单格底部 18% 自动叠加 `foot_ao_strength (0.18~0.24)` 暗化，配合脚底 `contact_shadow.png` + 柔和叠加光池 `ground_glow.png`，消除“纸片飘浮感”。
- **双态贴图管线**：每个精灵序列帧图集配套 `*_normal.png`（2D 浮雕法线，`flip_x` 自动翻转 R 通道）与 `*_emission.png`（局部自发光蒙版）。
- **赛博方块溶解**：死亡时生成短暂幽灵切片，驱动 `dissolve_amount (0→1)` 以高亮电子碎片向上消散。

### 3.3 全屏后处理（`shaders/sanity_glitch.gdshader`）
- **打击感微闪 (`impact_flash`)**：重击/弹反/斩杀瞬间 `0.04~0.06s` 对比度上提 + 边缘色散，营造漫画冲击帧质感。
- **SAN 疯狂畸变 (`madness`)**：仅在低 SAN 时逐步增强水平故障条纹、紫红呼吸暗角与边缘色散。
- **低血量护眼警示 (`injury`)**：HP < 65% 起仅在屏幕最外圈 8%~14% 缓慢呼吸红晕（0.42Hz~0.82Hz），严禁高频爆闪或遮挡中央 85% 视野。

---

## 4. 美术资产生产规格与命名规范（AI 资产流水线）

### 4.1 角色与怪物 2D 序列帧规范（`assets/sprites/`）
- **视角要求**：**斜 45°~55° 俯视微缩三视图（Isometric 3/4 Top-Down）**，与镜头 `-32°` 倾角匹配；**正面朝右**（引擎自动 `flip_h` 朝左）。
- **画风 Prompt 关键约束**：`dark cyberpunk x lovecraftian grotesque biomechanical, bold crisp black hand-drawn comic ink outlines, cel-shaded grit with selective glowing neon accents, transparent pure alpha background, isometric 3/4 top-down game sprite, no floor shadow baked in`。
- **主角动作拆解（解耦素体，武器由 `WeaponMount3D` 独立挂载）**：
  - `player_idle_sheet.png` (`4×2`, 8 帧, 8 FPS)
  - `player_run_sheet.png` (`4×3`, 12 帧, 18 FPS)
  - `player_dash_sheet.png` (`3×2`, 6 帧, 26 FPS)
  - `player_slash_sheet.png` (`3×2`, 6 帧, 26 FPS)
  - `player_brace_sheet.png` (`4×2`, 8 帧, 18 FPS)
  - `player_hit_sheet.png` (`4×1`, 4 帧, 18 FPS) / `player_death_sheet.png` (`4×2`, 8 帧, 10 FPS)
- **小怪与 Boss 序列帧规范**：
  - 标准小怪：`enemy_<id>_sheet.png`，统一 **`4×3`（12 帧，12~18 FPS）**，配同名 `_normal.png`、`_emission.png`；世界高度 `1.12m ~ 2.05m`。
  - 关底 Boss：`boss_<id>_sheet.png`，推荐 **`10×6`（60 帧高流畅循环，52 FPS）** 或多动作拆分图集，配同名 `_normal.png`、`_emission.png`；世界高度 `3.8m ~ 4.5m`。

### 4.2 独立手持武器规范（`assets/weapons/`）
- 水平朝右摆放，透明背景，握把偏左中轴，像素清晰粗黑墨线 + 发光霓虹组件；
- 命名：`weapon_<id>.png`，挂入 `GameData.PRIMARY_WEAPONS` 并校准 `pixel_size (0.0025~0.0034)`、`pivot_offset` 与 `muzzle_offset`。

### 4.3 3D 场景微缩道具规范（`assets/models/`）
- 格式：**低模 PBR `.glb`**（含 `Color / NormalGL / ORM` 贴图，单道具建议 `< 5000` 三角面），命名 `prop_<id>.glb`。
- `Arena3DStage` 会自动按 `target_height` 计算 AABB 统一缩放并把底部精确贴齐 `Y = 0`，无需在 3D 软件中手动对齐缩放比例。

### 4.4 弹幕、特效与 UI 规范
- **弹幕 (`shaders/ink_bullet.gdshader`)**：三层结构——**纯白热核 → 高饱和霓虹中环 → 厚黑水墨外描边** + 地面投影，保证在最杂乱的爆炸与雨夜反光中 0.1 秒可辨认。
- **VFX (`assets/textures/vfx/`)**：爆炸采用「动态 `OmniLight3D` 照亮湿地板 + 受光浓烟 `smoke_dark_puff` + 火舌 + 物理弹跳碎块 + 熔岩冷却弹坑贴花 `decal_scorch`」五层叠加。
- **UI (`assets/ui/`)**：9-Slice 重甲冷金属面板（`ui_panel_frame.png`）+ 赛博青/深渊紫双阵营差异化升级卡框（`ui_card_cyber.png` / `ui_card_eldritch.png`）+ 1:1 技能芯片方图标（`icon_<faction>_<id>.png`）+ `NotoSansSC-Bold.otf` 粗黑描边中文排版。

---

## 5. 方案 A 单图场景资产规范（「SECTOR-09 // 深渊收容井停机坪」）

### 5.1 定制 3D 建筑低模与贴图资产清单（WebGL2 轻量级标准）
所有建筑件均通过画布 AI 概念图 → `rodin-poly` 四边面低模（`4,000 ~ 5,000` 面内嵌 2K PBR 贴图）产出，并由 `Arena3DStage` 纯代码自动归一化拼装：

| 资产路径 | 用途 | 空间层级 |
| :--- | :--- | :--- |
| `assets/models/arch_pit_ring.glb` | 中央深渊收容井八角液压机械封锁环 | 底层/中层 Hero 核心 |
| `assets/models/arch_pillar.glb` | 4 座重型赛博能源锚桩战术柱（替代方块柱） | 中层固墙掩体 |
| `assets/models/arch_barrier.glb` | 四周模块化工业防坠护栏段（替代死墙） | 中层外沿护栏 |
| `assets/models/arch_beacon_tower.glb` | 四角高空航标探照灯塔 | 中层四角地标 |
| `assets/textures/helipad/deck_pbr/` | 停机坪暗夜防滑钢板 PBR 套件（basecolor/normal/metallic/smoothness） | 中层地板 Shader |
| `assets/textures/helipad/abyss_pit_vortex.png` | 深渊井底发光紫红触手漩涡贴图（`Y = -1.45m` 自转视差） | 底层收容井 |
| `assets/textures/helipad/sign_sector09.png` / `sign_cybermed.png` | 纯黑底 Additive 叠加发光全息霓虹大牌 | 远景赛博天际线 |

---

## 6. 地板材质随 SAN 变化接口规范（已落地可调）

地板统一由 `shaders/arena_floor_abyss.gdshader` 渲染（1 个 Draw Call，桌面 Forward+ 与 WebGL2 完全通用），并由 `Arena3DStage.set_san_visual_state(madness_ratio, hyperclock_ratio)` 实时平滑驱动：

### 6.1 Shader 公开 Uniform 口子
| Uniform | 类型 / 范围 | 驱动来源 | 视觉作用 |
| :--- | :--- | :--- | :--- |
| `san_cyber_overclock` | `float (0.0 ~ 1.0)` | `clampf((san - 65.0) / 35.0, 0, 1)` | 高 SAN 态：钢板缝隙泛起流动青蓝精密战术网格，停机坪标线切换赛博青高亮 |
| `san_madness` | `float (0.0 ~ 1.0)` | `player.get_madness_ratio()` | 低 SAN 态：以中央收容井为圆心向外辐射蔓延暗紫有机脉络与潮湿暗蚀（克制亮度，绝不压过敌人红圈与弹幕！） |
| `abyss_breach` | `float (0.0 ~ 1.0)` | `stage_intensity (0 / 0.52 / 1.0)` | 波次演进与 Boss 破封时加速井口紫红脉冲与外扩范围 |
| `abyss_flesh_albedo` / `has_abyss_flesh_tex` | `sampler2D` / `bool` | **预留自定义血肉贴图槽** | 默认程序化暗紫脉络；后续放入自定义血肉 PBR 漫反射图并设 `true` 即可无缝切换贴图级侵蚀 |
| `compat_boost` | `float (0.0 / 1.0)` | WebGL2 自动检测或 `[F1]` 预览 | 补偿 WebGL2 无 SSR/SSIL 时的水洼镜面霓虹反光与亮度 |

### 6.2 低 SAN 屏幕后处理克制原则（`shaders/sanity_glitch.gdshader`）
为保证高速动作弹反读招 100% 清晰，低 SAN 后处理严禁遮挡视野中心：
- **中央 80%+ 战斗区保持绝对锐利无撕裂**（切片抖动与色差经 `perimeter_only = smoothstep(0.44, 0.78, dist)` 严格限制在屏幕最外沿）；
- 暗角紧贴屏幕四边（`smoothstep(0.56, 0.96, dist)`），最大混合强度收敛在 `<= 0.31` 且采用沉稳慢呼吸（`1.4 ~ 2.5 rad/s`），彻底杜绝高频频闪晕眼。

---

## 7. 场景组件随 SAN 变化预留架构（本期仅留口子，暂不启用）

为方便后续将**外景霓虹广告牌、能源锚桩、护栏、摩天楼窗灯、可破坏家具**也接入 SAN 双向异变，`Arena3DStage` 已在底层预留完整零开销协议：

1. **总控开关**：`Arena3DStage.enable_prop_san_morph: bool = false`（默认为 `false`，运行期直接早退，零性能开销）。
2. **统一组件注册表**：所有 3D 场景组件在创建时均已调用：
   ```gdscript
   register_san_reactive_component(node: Node3D, role: String, cyber_meta: Dictionary = {}, abyss_meta: Dictionary = {})
   ```
   支持 5 类角色标签：`"billboard"`（霓虹大牌）、`"landmark"`（井环/灯塔）、`"pillar"`（锚桩）、`"prop"`（护栏/可破坏家具）、`"skyline"`（远景大楼）。
3. **每帧驱动钩子**：`Arena3DStage._update_san_reactive_components(delta, madness, hyperclock)` 已接入主循环。未来实装时只需：
   - 为 `billboard` 准备一张低 SAN 异变图（如古神邪眼/乱码招牌），填入 `abyss_meta["tex"]` 并在 `madness > 0.65` 时按脉冲切换；
   - 为 `pillar` / `landmark` 挂载可选血肉藤蔓子网格或切换自发光色带；
   - 将 `enable_prop_san_morph = true` 即可全图生效，无需改动任何业务流程代码。

---

## 8. WebGL2 (`gl_compatibility`) 自动画面补偿规范

检测到 `OS.has_feature("web")` 或 `gl_compatibility` 渲染器时（亦可在桌面按 `[F1]` 点击「Web光照」预览），`Arena3DStage` 自动启用补偿档位：

| 渲染项 | 桌面 Forward+ | WebGL2 Compatibility 自动补偿 | 设计目的 |
| :--- | :--- | :--- | :--- |
| `SSAO / SSIL / SSR / 体积雾 / DOF` | 开启 | 自动关闭 | 零 WebGL2 兼容报错，保底 60 FPS |
| `ambient_light_energy` | `1.00×` | **`1.42×`** | 弥补失去 SSIL 间接反弹光导致的暗部死黑 |
| `key_energy`（主光） | `1.00×` | **`1.22×`** | 保持强轮廓高光与鲜明阴影 |
| `tonemap_exposure` | `1.06` | **`1.15`** | 保持整体亮度通透感与桌面版一致 |
| 霓虹 `OmniLight3D` 能量 / 半径 | `1.00× / 1.00×` | **`1.28× / 1.15×`** | 强化地表霓虹反射色斑，弥补缺失的 SSR |
| 地板 Shader `compat_boost` | `0.0` | **`1.0`** | 提高水洼模拟霓虹倒影与镜面高光锐度 |
| 雨丝 `MultiMesh` 实例数 | `96` | `64` | 降低集显/浏览器顶点开销 |
