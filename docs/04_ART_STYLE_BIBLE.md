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

## 5. 形态 C+ 三张精品竞技场专属地标与波次氛围规范

### 5.1 专属 3D 微缩地标（`Arena3DStage._build_landmark`）
| 章节地图 | `landmark_type` | 辨识度核心地标 |
| :--- | :--- | :--- |
| **Stage 01 霓虹隔离病房** | `ward_bay` | 地面扇区编号印记 + 北墙重型医疗防爆门廊 + 左右双色全息警示牌 |
| **Stage 02 血肉服务器环廊** | `flesh_core_tower` | 中央巨型服务器塔顶**悬浮旋转自发光数据魔方 + 紫红双环冷却光圈** + 向上投射核心主光 |
| **Stage 03 深渊高架暴雨天台** | `helipad_spire` | 低矮防坠护栏（敞开夜空）+ 中央**琥珀金巨型停机坪 `H` 与光环** + 四角高耸**红闪航空障碍信标灯柱** |

### 5.2 单图三段波次照明演进（`set_stage_intensity`）
- **Lv.0（Wave 1 ~ 3 常规）**：保持章节主题原色，霓虹呼吸 `2.6 Hz`；
- **Lv.1（Wave 4 ~ 6 警报）**：霓虹脉动翻倍至 `5.2 Hz` 并周期染入绯红警报，地标旋转加速；
- **Lv.2（Wave 7 BOSS 过载）**：全场霓虹切至高饱和绯红 + 古神紫（`7.8 Hz`），环境压暗以凸显 Boss 轮廓与弹幕发光对比度。

---

## 6. WebGL2 (`gl_compatibility`) 自动画面补偿规范

为兼顾桌面 Forward+ 极致画面与 Web 端（WebGL2）稳定 60 FPS 与明快湿润质感，`Arena3DStage` 在检测到 `OS.has_feature("web")` 或 `gl_compatibility` 渲染器时（亦可在桌面按 `[F1]` 点击「Web光照」实时切换预览），自动执行以下补偿档位：

| 渲染项 | 桌面 Forward+ | WebGL2 Compatibility 自动补偿 | 设计目的 |
| :--- | :--- | :--- | :--- |
| `SSAO / SSIL / SSR / 体积雾 / DOF` | 开启 | 自动关闭 | 零 WebGL2 兼容报错，保底 60 FPS |
| `ambient_light_energy` | `1.00×` | **`1.42×`** | 弥补失去 SSIL 间接反弹光导致的暗部死黑 |
| `key_energy`（主光） | `1.00×` | **`1.22×`** | 保持强轮廓高光与鲜明阴影 |
| `tonemap_exposure` | `1.04` | **`1.14`** | 保持整体亮度通透感与桌面版一致 |
| 霓虹 `OmniLight3D` 能量 / 半径 | `1.00× / 1.00×` | **`1.28× / 1.16×`** | 强化地表霓虹反射色斑，弥补缺失的 SSR |
| 地板 `roughness / specular` | `0.76 / 0.60` | **`0.62 / 0.72`** | 提高镜面高光锐度，无 SSR 仍有雨夜潮湿反光 |
| 地面 `Decal` 贴花 | 开启 | 自动回退为轻量发光几何地标 | 避免 WebGL2 下 Decal 异常或开销 |
| 雨丝 `MultiMesh` 实例数 | `95` | `64` | 降低集显/浏览器顶点开销 |
