# AGENTS.md — 欧世兰德传奇（XianxiaHD2D）Agent 接手必读指南

> **当前美术重点（2026-12-14 全面对标《逸剑风云决》）**　已完成**阶段一**（下线「原版写实」与 259 MB 扫描 PBR）与**阶段二**（山顶问道亭放射状琉璃翠瓦/朱漆木纹/玉石台面、太极八卦石雕拼花、49.9 KB 像素盘龙石碑、层理崖岩苔藓顶盖与高山野花草坡）。全项目唯一采用 **《逸剑风云决》16-bit HD-2D 像素仙侠风**；下一阶段推进松枫柳轻量化像素重制与古镇镇民 NPC。
>
> [开发与交接指南](docs/DEV_GUIDE.md) · [美术制作规范](docs/ART_PIPELINE.md) · [山脚古镇改造方案](docs/MARKET_ART_PLAN.md) · [资产工作流](.agents/rules/asset-workflow.md) · [专用服部署](docs/SERVER_DEPLOY.md)

---

## 1. 项目定位与环境路径

- **项目名称**：`欧世兰德传奇`（HD-2D 修仙开放地形原型，风格对标《逸剑风云决》/《八方旅人 2》）
- **项目根目录**：`d:\project\XianxiaHD2D\`
- **引擎**：Godot **4.7.2 Stable**（Forward+ / Vulkan），本地路径：`D:\godot\Godot_v4.7.2-stable_win64_console.exe`
- **3D 建模工具**：Blender **5.2.3 LTS**，本地路径：`D:\Blender\blender.exe`
- **目标硬件与性能红线**：RTX 4060 Laptop GPU，窗口 `1600×900`，**在不牺牲画质的前提下尽量跑满 165Hz**（各视角实测与基线见 3.2 性能基线表）。

---

## 2. 不可违背的硬性约束（Hard Constraints）

1. **严禁调用腾讯混元 3D API**（见 [资产规则](.agents/rules/asset-workflow.md)）。禁止调用 `gen_hunyuan3d*.mjs` 或任何混元接口。3D 资产纯本地免费制作，统一按 [美术规范第 1.1 节](docs/ART_PIPELINE.md#pixel-environment) 执行：原创 16-bit 像素设定图、Blender 5.2 Python 轮廓建模、像素贴图/图集与 Godot 实时光影，严禁再引入写实照片扫描 PBR 套图。
2. **严禁使用平面贴图天空盒 / 假远景纸片墙**：用户明确要求 **100% 真实可探索 3D 实景地形**，禁止重新添加全景圆柱贴图（`XianxiaVistaPanoramaCylinder` 已废弃）或低模圆锥远山。
3. **禁止擅自添加多余文字 UI / Debug HUD**：在用户明确要求做游戏 UI 之前，保持纯实景无文字遮挡画面。
4. **AI 生图与拆件工具规范（2026-12-15 升级）**：
   - **Antigravity / 网页端优先使用 Google Flow（Nano Banana 3，`https://labs.google/fx/tools/flow`）**，通过 `ego-browser` 驱动，善用其**原生透明底、图层拆分（Image Extract）与矢量 SVG 输出**制作角色拆件、服饰/发带部件与像素原画，不再强制走 ChatGPT。
   - **GPT 代理可直接生图**，无需经 `ego-browser`。直出同系列素材时须附原参考图并沿用已确认设计。
   - **角色架构升级为 2D 骨骼拆件 + 物理飘带 + `SubViewport` 像素化渲染**（详见 [美术规范第 2.6 节](docs/ART_PIPELINE.md#skeletal-pixel-rig)）：新主角与可定制联机角色不再单纯依赖静态逐帧图，而以独立关节拆件（头/表情/物理发带/躯干/衣摆/双臂/双腿）在低分辨率 `SubViewport` 中以 60–165Hz 连续骨骼驱动，并保留既有 `assets/sprites/<id>/` 序列帧自动回退兼容。
5. **帧率测试和优化的时机由用户决定**。仅在用户明确要求时开展对应工作。日常开发按改动范围实机验证功能和画面，肉眼查图。阶段收尾和发布前也不自动测帧或优化。发现明显卡顿时告知用户，由用户决定何时处理。严禁仅凭推导声称已修好。
6. **临时文件与素材分开**。`assets/` 内不留备份 GLB，WebP 参考图使用 `.webp` 后缀。备份与评审稿放 `blender_assets/`。临时测试照片和拼图查看后清理，聊天优先给小图或文件链接，保留正式交付图、原稿和用户文件。
7. **热更新发布由用户亲手触发**：除非用户明确要求代为发布，否则严禁 Agent 自行运行 `deploy/publish_update.ps1` 或 `发布更新.bat` 推送线上版本。改动在本地实机验证通过后，提醒用户亲自双击根目录的 `发布更新.bat` 发版。

---

## 3. 核心命令速查（PowerShell）

### 3.1 修改 Blender 资产后重新导出 & 导入 Godot
```powershell
# 1. 重建崖顶 / 问道亭 / 山脚空地与石阶（按需执行）
& "D:\Blender\blender.exe" --background --python d:\project\XianxiaHD2D\blender_assets\build_cliff_terrace.py
& "D:\Blender\blender.exe" --background --python d:\project\XianxiaHD2D\blender_assets\build_mountain_clearing.py

# 2. 若改了树/石头源资产，重新加埋地裙边 + 165Hz 无损阴影代理与合批
& "D:\Blender\blender.exe" --background --python d:\project\XianxiaHD2D\blender_assets\ground_foliage_glbs.py
& "D:\Blender\blender.exe" --background --python d:\project\XianxiaHD2D\blender_assets\optimize_lossless_165hz.py

# 3. 强制 Godot 无头重导资产（每次修改 GLB/贴图后必跑！）
& "D:\godot\Godot_v4.7.2-stable_win64_console.exe" --path "d:\project\XianxiaHD2D" --headless --import
```

### 3.2 一键自动化回归验收（物理 + 贴地 + 碰撞 + 帧率 + 10 张多角度截图）

此命令会测帧率，仅在用户要求时执行。日常集市验收用 `--test-market-tour`，其他改动选对应的功能检查。
```powershell
& "D:\godot\Godot_v4.7.2-stable_win64_console.exe" --path "d:\project\XianxiaHD2D" --disable-vsync --always-on-top -- --test-clearing
```
**必须全部通过的验收指标**：
- `GROUND_SNAP_SUMMARY grounded=71/71`（当前 71 次基底采样的中心全部命中，扩建后以实际数量为准，边缘仍须查图）
- `CLIMB_FINAL ... wp_reached=8/8 on_floor=true`（空地 `Y=-6.50m` → 观景台 `Y=-3.55m` → 太极广场 `Y=0.00m` → 问道亭内 `Y=+2.21m` 全程不卡阶）
- `PINE_COLLISION_CHECK ... BLOCKED=true`（松树树干实体碰撞）
- `BOULDER_COLLISION_CHECK ... SOLID=true`（青苔山石精确凸包碰撞）
- `RETAINING_WALL_SOLID_CHECK ... SOLID=true`（观景台挡墙实心防钻底）
- `REAL_FPS`：见下方**性能基线表**（本表是全项目帧率数字的唯一来源，`docs/ART_PIPELINE.md` / `docs/DEV_GUIDE.md` 只引用不重复）

**性能基线表**（RTX 4060 Laptop，`1600×900`；`--test-clearing` 日志中 `REAL_FPS` 字段）：

| 视角（日志标签） | 目标值 | 当前基线 | 12 月 12 日复测低值 | 基线验收 |
|---|---|---|---|---|
| 山阶 `SAVED_MTN_STAIRS` | `≥ 145` | `219.6` | `219.6` | 达标 |
| 空地 `SAVED_CLEARING_WALK` | `≥ 140` | `184.7` | `179.4` | 低于基线 |
| 集市 `SAVED_MARKET_CLOSEUP` | `≥ 135` | `163.2` | `159.3` | 低于基线 |
| 全景 `SAVED_OVERVIEW_EXPANDED` | `≥ 135` | `185.2` | `185.2` | 达标 |

- **性能验收规则**：用户要求进行性能验收时，各视角**不得低于“当前基线”**；已达标视角不得跌破目标值。改动若让某视角提升，跑完回归后把新数字更新到本表。
- 2026-12-12 实测，每个视角预热至少 24 帧，按 180 个已渲染帧计时。窗口保持可见，日志确认 vsync=0。复测取 grower_a.log 和 grower_b.log 各视角较低值，未通过的视角沿用旧基线，正常游戏沿用项目同步设置。
- 日志中每组 `FRAME_MS` 和 `VIEW` 对应紧随其后的机位。除平均帧率外还需看 P95、P99 帧时间，165Hz 每帧预算约 6.06 ms。手动核对上表和 `blender_assets/verification/` 中的截图。

松枫细节对比可在 `--test-clearing` 后追加 `--compare-tree-lod`。每个机位按 1.0、0.30、0.30、1.0 的顺序切换 `lod_bias`，在 `TREE_LOD` 中分别汇总两组，`REAL_FPS` 报告默认组。标准验收不加该参数。

其他单项测试命令：
- `--test-market-tour`（从牌楼沿古樟两侧到南门做角色胶囊扫掠，检查两次 `MARKET_LANE ... clear=true`，验证客栈往返、室内遮挡切换和 5 项碰撞，保存 11 张集市截图）
- `--test-summit-tour`（山顶 5 视角实景巡检：太极广场、问道亭、盘龙石碑、山阶崖壁、御剑全景）
- `--test-stairs-jump`（跳跃/土狼时间/输入缓冲 + 亭阶通行）
- `--test-plan-b`（地面锁视角 / 御剑自由视角切换验证）
- `--hero-closeup=blender_assets/verification/out.png` / `--attack-closeup=blender_assets/verification/out.png` / `--flight-closeup=blender_assets/verification/out.png` / `--shadow-perp=blender_assets/verification/out.png` / `--test-occlusion=blender_assets/verification/out.png`

---

## 4. 关键不变量（踩过的坑，千万别改坏）

1. **坐标系转换与法线绕序**：Blender `(x, y, z)` → Godot `(x, z, -y)`，脚本里用 `g2b(gx, gy, gz) = Vector((gx, -gz, gy))`。用 `bmesh` 在 Blender 手写多边形棱柱/挡墙时**必须校验 XY 面积方向为逆时针并调用 `bmesh.ops.recalc_face_normals`**，否则导出到 Godot 开启 `cull_back` 后墙体会隐形变“中空”。
2. **楼梯碰撞策略**：所有台阶网格（`PavConnectStep_* / Stair_Step_* / MtnStair1_Step_* / MtnStair2_Step_*`）故意跳过 trimesh 碰撞，改由 `world_builder.gd::_build_smooth_stair_ramps()` 的平滑不可见斜坡承载行走；**但 `MtnStair_StoneRetainingWall` 必须保留实体碰撞**，且 `Deck_OctViewingPlatform` 圆柱半径必须严格 `<= 2.56m`（内缩于 `P1_NORTH / P1_SOUTH`），否则边缘会像一堵墙挡住上楼梯！
3. **树木与山石零浮空规则**：严禁在 `world_builder.gd` 里靠手猜 `Y` 放置新树/新石！必须通过 `_spawn_pine_solid / _spawn_maple_solid / _spawn_boulder_solid` 走 `_sample_ground_footprint()` 的真实 3D 网格多点采样（石头自动贴合坡面法线倾角），且新模型底部必须预留 `-0.6m ~ -1.5m` 埋地裙边。
4. **165Hz 性能红线**：
   - `project.godot` 保持 `msaa_3d=0` + `use_taa=true` + `screen_space_roughness_limiter_enabled=true`（禁止同时再开 4x MSAA，会直接腰斩帧率）；
   - 现有松枫高面数叶片保留 `*_CanopyShadowProxy`（内缩 `0.22m`，`SHADOWS_ONLY`）。新树以分层叶簇和三维树干塑造轮廓，保留独立投影代理、实体树干和御剑俯视体积。
   - 新增静态建筑导出前应按材质合批（参考 `optimize_lossless_165hz.py` 将问道亭 348 个网格无损合并为 18 个）。
5. **去噪材质规范**：严禁把 `normal_strength` 拉回 `1.45~1.75` 或复用带白点地衣的 `boulder_lichen_albedo.jpg`，也不要把 `env.ssao_detail` 调高（当前 `0.06`）；保持清透柔和的 HD-2D 块面感，让像素主角清晰跳脱出来。

---

## 5. 活跃核心文件清单（别改错旧文件）

| 模块 | 活跃文件（LIVE） | 职责 |
|---|---|---|
| 启动与环境 | `scenes/boot.tscn`、`scripts/boot.gd`、`scripts/main.gd`、`scenes/main.tscn` | 天空/光照/AgX/SSAO/DoF/雾效 + 自动化回归测试套件 |
| 场景与物理 | `scripts/world_builder.gd` | 加载 GLB、像素材质绑定、3D 网格贴地采样、光滑斜坡、树木/山石实体碰撞、粒子与浑天仪动画 |
| 角色与飞剑 | `scripts/character_appearance.gd`、`scripts/pixel_skeletal_rig.gd`、`scripts/player_controller.gd`、`scripts/remote_player.gd` | 2D 骨骼拆件 + 物理发带/衣摆 + 眨眼表情（`SubViewport` 实时像素化渲染，自动兼容 112 帧回退）、跳跃、御剑飞行(`F`)、飞剑月牙斩(`LMB/J`)、Plan B 镜头、远端同门渲染与平滑插值 |
| 多人联机 | `scripts/network_manager.gd`、`docs/SERVER_DEPLOY.md` | ENet(UDP 7777) 专用服(`--server`) / 预建账号登录 / `Tab` 联机面板 / 目标 25Hz 状态与技能同步 |
| 沿街客栈 | `blender_assets/build_market_inn.py`、`scripts/world_builder.gd::_build_market_inn()` | 游戏版用 `-- --game-export` 导出，保留 `Cut_` 分组与深青錾石台阶。 |
| 集市人物 | `scripts/market_grower.gd`、`assets/sprites/market_grower/` | 果蔬摊本地环境人物，八向待机、朝向访客、胶囊碰撞。 |
| 客户端设置 | `scripts/settings_menu.gd`、`scripts/network_manager.gd` | Esc、登录页或仙籍面板打开，保存至 `user://display_controls.cfg`（窗口/分辨率/垂直同步/景深/灵敏度）。客户端动态加载，专用服不依赖菜单类。 |
| 统一像素画风 | `scripts/pixel_palette.gd`、`shaders/pixel_*.gdshader`、`shaders/inn_pan_tiles.gdshader`、`shaders/market_lantern.gdshader` | 唯一官方画风（对标《逸剑风云决》16-bit HD-2D）。贴图位于 `assets/textures/pixel/`，由 `build_pixel_tiles.mjs` / `build_market_paving.mjs` / `build_town_shop_atlas.mjs` 及已确认手绘稿提供。 |
| 角色与氛围着色器 | `hd2d_pixel_hero`、`hd2d_hero_xray`、`contact_shadow`、`aura_ring`、`cloud_sea` | 旧写实 PBR 与历史实验着色器已彻底移除。 |
| 活跃模型 | `cliff_terrace_base.glb`、`pavilion_hero_v1.glb`、`mountain_foot_clearing.glb`、`huangshan_pine.glb`、`maple_tree.glb`、`mossy_rock_grass.glb`、`dragon_stele.glb`、`flying_spirit_sword.glb`、`willow.glb`、`camphor_tree.glb`、`shop_blacksmith.glb`、`shop_general.glb`、`town_parapet*.glb`、`market_*.glb`、`*_stall.glb` | 所有新增/改造模型均遵循零内嵌贴图 + Godot `pixel_palette.gd` 统一接管原则。 |
