# XianxiaHD2D 资产制作规范

1. **先定整景，再做单品**。集市整景改造遵循[集市美术方案](../../docs/MARKET_ART_PLAN.md)。先用现有实机机位和原稿制作目标概念图，用户确认后拆解单品。制作新模型前出清晰三视图，已有确认稿的单品沿用原设计。
2. **生图与拆件工具分工（2026-12-15 升级）**：
   - **首选 Google Flow（Nano Banana 3，`https://labs.google/fx/tools/flow`）**：Antigravity / 网页端通过 `ego-browser` 优先调用 Google Flow 生图、执行**图层拆分（Image Extract）**或输出**原生透明底 PNG / 矢量 SVG**，无需强制走 ChatGPT。
   - **GPT 代理**：可继续使用内置生图工具，直出同系列素材时必须附原参考图并保存提示词/会话记录到 `blender_assets/market_review/imagegen_prompts.md`，保持头身比、色板与像素颗粒 100% 连续。
3. **角色从“纯动作帧”升级为“2D 骨骼拆件 + 物理驱动 + HD-2D 像素化”**：
   - 可控主角及后续自定义角色优先按 [美术规范第 2.6 节](../../docs/ART_PIPELINE.md#skeletal-pixel-rig) 制作独立关节拆件（头部、眼睛表情、发冠与独立发带、躯干、衣摆、左/右臂、左/右腿），存放于 `assets/sprites/<character_id>_rig/`，由 Godot 实时 2D 骨骼 + 物理飘带渲染到低分辨率像素 `SubViewport`。
   - 静态环境 NPC 仍兼容轻量化 `assets/sprites/<npc_id>/idle_d0..d7.png`，也可按需升级为骨骼拆件。
4. **单体逐件验收**：每个景物/建筑/道具单独建模、单独渲染展示并由用户确认调整，确认后再拼入主场景地图。
5. **严格禁用腾讯混元 3D API**：混元额度已近用尽，**禁止再调用 `gen_hunyuan3d*.mjs` 或任何腾讯混元 3D 接口**。
6. **纯本地零额度制作分工**：
   - 新场景资产以原创像素设定图为依据，用本地 Blender 5.2.3 LTS Python 脚本制作三维轮廓、厚度和结构。木纹、瓦垄、织纹等细节优先画入共享像素贴图。树木用立体主干与分层叶簇，侧看和俯看都要成立。详见 [美术规范第 1.1 节](../../docs/ART_PIPELINE.md#pixel-environment)。
   - 角色：采用《逸剑风云决》风格 HD-2D 像素小人，优先由 **Google Flow（Nano Banana 3）** 生成定妆图与透明底拆件部件/矢量图层，再接入 Godot 2D 骨骼与物理飘带系统。
