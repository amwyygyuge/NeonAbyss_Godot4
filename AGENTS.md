# 项目协作约定（会话默认加载）

## 美术资产：唯一需求入口

- **所有美术资产需求必须登记在 [`docs/ART_ASSET_REQUESTS.md`](docs/ART_ASSET_REQUESTS.md)，不得分散在聊天、issue、代码注释或其他文档中。** 该文档是美术需求的唯一事实来源（single source of truth）。
- 需要新贴图、图标、精灵表、3D 模型、字体或 UI 素材时：先在该文档追加一条带唯一 ID 的需求（用途、类型、目标路径、规格、风格、优先级），再继续写引用该路径的代码；代码必须容忍资产缺失（`ResourceLoader.exists` 回退），不得阻塞开发。
- **专门的美术 agent 只消费该文档**：按优先级领取 `待生成` 条目、生成资产并落盘到约定路径，然后把状态改为 `已完成` 并回填实际路径与生成说明。其他 agent 不直接调用生图工具、不自行下载或手绘占位美术。
- 需求变更（尺寸、风格、废弃）同样回写该文档，保持条目状态与实际资产一致。

## 代码与验证

- Godot 4.7 项目；提交前跑与改动相关的无头套件：`godot --headless --path . res://tests/m1_suite.tscn`、`m2_suite.tscn`、`combat_feel_suite.tscn`。
- 界面文案全部中文；字体通过 `FontLibrary` 获取，不硬编码字体路径。
- 局域网试玩：`./tools/serve_web.sh`（导出 Web 包并以 HTTPS + 0.0.0.0 提供服务，脚本会打印同事电脑（Chrome/Edge）可访问的局域网地址）；`--no-export` 直接发布现有 `build/web`；`--http` 仅用于调试（局域网 HTTP 下浏览器不给音频）。
