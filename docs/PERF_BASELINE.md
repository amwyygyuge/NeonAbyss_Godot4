# 战斗性能基线 — 2026-12-10

## 环境与方法

- 机器：Apple M1 / macOS / Godot 4.7.2 / 1280×720 窗口。
- 探针：`tools/perf_probe.tscn`（固定种子 20261210；400ms 预热后采样；32 个 `cyber_husk`；VSync 关闭）。
- macOS 用 `open -W -n -a /Applications/Godot.app --args ...` 启动，避免窗口后台节流；`focused` 记录在每段报告里。
- CPU 成本另用 `tools/vfx_cpu_probe.tscn` 在 headless 下隔离测量（不依赖渲染）。
- 帧时间取自 `_process(delta)`；每段报告 avg / p50 / p95；`draw_calls` 来自 `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME`（GL Compatibility 下该计数器基本恒定，仅作参考）。

## Forward+ / Metal（ms）

| 阶段 | avg / p50 / p95 | draw calls | 说明 |
| --- | --- | --- | --- |
| idle | 10.4 / 6.9 / 25.0 | 150 | p50 已到 144Hz 驱动上限；avg 被首帧尖峰拉高 |
| fx_light | 6.9 / 6.9 / 6.9 | 150 | 环 + 竖环 + 斩线（11 次/s）≈ 0 成本 |
| fx_slash | 7.1 / 6.8 / 8.3 | 146 | 单发刀光每 0.5s ≈ 0 成本 |
| fx_beam | 12.6 / 6.9 / 25.0 | 146 | 每次轨道炮产生 ~18ms 单帧尖峰 |
| fx_explosion | 9.9 / 6.9 / 25.5 | 206 | 每次爆炸产生 ~18ms 单帧尖峰 |
| vfx | 21.3 / 25.0 / 30.0 | 234 | 爆炸 + 光束 + 刀光叠加后转为持续 25ms |
| vfx_heavy | 40.5 / 43.3 / 50.0 | 300 | 高密度组合（2 倍生成率） |
| combat | 25.3 / 26.2 / 30.0 | 417 | 32 敌人 + 组合 VFX |

## GL Compatibility

所有阶段均为 6.9 / 6.9 / ~7.1 ms（144Hz 上限），720p 下仍有充足余量；`draw_calls` 恒为 139，不能用于比较。

## CPU 微基准（headless，单次调用均值）

| 项目 | µs |
| --- | --- |
| `spawn_ring` | 4.6 |
| `spawn_vertical_ring` | 4.5 |
| `spawn_cross_cut` | 4.8 |
| `spawn_beam` | 98.9 |
| `spawn_explosion` | 216.9 |
| `step_vfx`（约 150 个活跃特效） | 417.4 / frame |

## 节点池化 A/B（2026-12-10）

对环 / 竖环 / 斩线 / 光束 / 贴花 / 动态光复用节点，缓存刀光网格；复用节点 `move_child` 到末尾，保持 HEAD 中"新特效最后加入"的叠放顺序（否则 alpha 贴花与光束叠加会改变观感）。同一探针、同一机器，HEAD 与池化后各跑 2~3 次取中位数：

| 项目 | HEAD µs | 池化后 µs | 变化 |
| --- | --- | --- | --- |
| `spawn_ring` | 4.79 | 2.58 | -46% |
| `spawn_vertical_ring` | 4.78 | 2.64 | -45% |
| `spawn_cross_cut` | 4.61 | 2.72 | -41% |
| `spawn_beam` | 107.1 | 91.2 | -15% |
| `spawn_explosion` | 216.2 | 213.7 | 噪声内（201.7~216.9） |
| `step_vfx` | 171.2 / frame | 169.8 / frame | 0% |

**观感验证**：冻结 `step_vfx` 后对 HEAD 与池化后同帧截图，逐像素最大差 4/255，差值 >8 的像素占比 0%，视为渲染噪声内一致。

## 结论

1. **环 / 竖环 / 斩线 / 刀光不是帧时间瓶颈**：单独生成几乎测不到帧时间变化；已做零观感差异的节点池化，主要收益是降低生成期 CPU 分配/释放（环类约 -45%）。
2. **单发爆炸与轨道炮各会产生约 18ms 的单帧尖峰**；两者与刀光叠加后，Forward+ 变为持续 25ms（约 40fps）。
3. **draw call 不是主因**：移除碎块逐块投影后，vfx/combat 的 draw calls 从 415/563 降到 240/417，但帧时间在噪声范围内没有改善。瓶颈更接近填充率/overdraw（烟雾、火焰、光束、刀光的大面积透明叠加）与后处理。
4. **CPU 侧 VFX 成本有限**：`step_vfx` 约 0.42ms/帧，`spawn_explosion` 约 0.22ms/次；不足以解释 18~25ms 的帧时间。
5. **GL Compatibility / Web 路径**：720p 下全程贴 144Hz 上限，60fps 目标有 ≥2× 余量；仍需真实浏览器验证（WebGL2 实例化 uniform、冲击帧 shader）。
6. macOS 窗口失焦会整体降频（同一探针 idle 可从 6.9ms 变成 20~24ms），性能结论必须以 `focused` 为真的段为准。

## 下一步

按证据调整优先级：先降低**爆炸/烟雾与光束的 overdraw**（烟雾改 unshaded 或减量、光束竖环/光晕数量、爆炸火焰/烟雾数量），再复测本探针。之后重新导出 `build/web` 并在浏览器验证。
