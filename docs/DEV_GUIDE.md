# 欧世兰德传奇（XianxiaHD2D）完整开发与交接文档

> **文档版本**　2026-12-13
> **当前里程碑**　[集市整景设计](MARKET_ART_PLAN.md)。下一项交付是同机位目标效果图。目前已接入两套画风和分区铺装，待确认的是街区构图、像素尺度和建筑调整。
> **快速规则入口**：[`../AGENTS.md`](../AGENTS.md) ｜ **美术风格与素材制作全规范**：[`./ART_PIPELINE.md`](./ART_PIPELINE.md)

---

## 一、项目概览与当前成品状态

《欧世兰德传奇》使用 Godot 4.7.2（Forward+ / Vulkan）与 Blender 5.2.3 LTS 制作 HD-2D 仙侠开放地形。新场景借鉴《逸剑风云决》的像素贴图和分层植被方法，保留可探索三维实景、可进入建筑和御剑自由视角。下文的 PBR 说明记录现有实现，新资产按 [美术规范第 1.1 节](ART_PIPELINE.md#pixel-environment) 制作。

### 当前功能清单
1. **《逸剑风云决》风 8 方向像素侠客 + 1:1 护体青玉莲花飞剑**：
   - `assets/sprites/hero_ws/`：112 张 `96×96` 像素帧（8 方向，每方向 1 待机 + 6 行走 + 1 剑诀 + 4 攻击 + 2 跳跃）；
   - `flying_spirit_sword.glb`：按 `assets/refs/spirit_sword_multiview_ref.png` 1:1 建模的青玉莲花仙剑，平时悬停肩后，按 `LMB / J` 放出 $C^\infty$ 连续平滑月牙剑气斩（带青金流光拖尾），按 `F` 飞落脚底承载**御剑飞行**；
   - **360° 永不消失的立体日照投影**：主体像素片关闭投影，由独立 `hero_shadow_caster`（`SHADOWS_ONLY`）水平朝向太阳并沿光线微偏 `+0.36m`，彻底解决 90° 侧逆光时纸片影子变一条线的通病；
   - **Reverse-Z 遮挡青玉轮廓显影**（`shaders/hd2d_hero_xray.gdshader`）：人物躲到红枫、问道亭或挡墙后自动透显青玉剪影，不丢视野。
2. **操作与 Plan B 镜头系统（`scripts/player_controller.gd`）**：
   - `WASD` / 方向键移动，`Space` 仙侠轻功跳跃（含土狼时间 Coyote Time + 跳跃输入缓冲 + 地面射线接触阴影）；
   - `F` 切换**御剑飞行**（飞行中 `E / Space` 上升，`Q / Ctrl` 下降）；
   - `LMB / J` 释放护体飞剑剑气斩；
   - **Plan B 镜头**：地面探索锁定《逸剑》经典微缩视角（`Yaw = -16°`、`Pitch = 23°`、`FOV = 25°`，按住右键可 `±12°` 弹性微窥视差并自动回弹）；进入御剑飞行平滑展开 `FOV = 32.5°` 并解锁 360° 自由环绕。
3. **100% 真实可步行 3D 山体与建筑群（零贴图背景墙）**：
   - **崖顶问道亭**：双层琉璃瓦八角重檐亭（含 5 环独立进动旋转的鎏金浑天仪）、太极八卦广场、青苔盘龙石碑、东南/东北雕花汉白玉栏杆、崖畔红枫与黄山迎客松、飘落五裂红枫叶粒子与上升灵气浮光粒子；
   - **贯通式古建山阶与八角观景台**：从太极广场南缘垂直拉直到底段观景台的 **18 级一体直跑石阶**（无缝接入广场东南栏杆） → **7 顶点共享角柱观景平台**（莲花地雕 + 左侧栏杆转角一体化石灯墩 + 7 层实心密缝错砌青石挡墙） → **12 级转角下段石阶** + 双石灯入口；
   - **山脚开阔空地（`Y = -6.50m`，约 `48m × 36m`）**：自然错缝青石板路、三层世界空间 PBR 融合草坡/土路/山岩、四周为开阔草坡与山石。山阶旁留一棵松树，茶摊旁保留垂柳，集市中央留挂灯古樟。
4. **全场景物理体积与零浮空贴地**：
   - 山脚集市与山顶植被、山石等在启动时通过真实 3D 地形/崖体三角网格做 **中心 + 8 点周圈采样**（统计中心命中次数，边缘仍需查图），山石按坡面法线自动贴坡倾角，所有模型自带 `-0.70m ~ -1.52m` 深埋地基；
   - 2 棵松树（树干圆柱碰撞，树冠下可走）、1 棵红枫（可跳上的根部护石 + 树干双层碰撞）、22 处青苔山石（仅石体凸包碰撞，不卡草叶）、盘龙石碑、全部栏杆石灯、观景台实心挡墙（网格碰撞 + 内部圆柱石芯双保险）均具实体碰撞。
5. **客户端设置（`scripts/settings_menu.gd`）**
   - 游戏内按 Esc 或在登录页、Tab 仙籍面板选择「游戏设置」。聊天输入框和仙籍面板优先响应 Esc。设置打开时屏蔽角色操作，联机继续运行。
   - 「场景画风」默认选择「像素山水」，可切回「原版写实」。保存设置后立即切换材质和光照，不重建碰撞、不重置角色。窗口、垂直同步、景深和镜头选项独立保存至 `user://display_controls.cfg`。恢复默认也需要保存。游戏已移除环境和动作音效。
   - 仅交互式客户端动态加载菜单。主场景和网络脚本不能声明依赖菜单全局类的类型，专用服启动不需要菜单文件。
6. **画质降噪与 165Hz 优化管线**：
   - 去除白点地衣与过度法线噪点，柔化 SSAO（`detail=0.06`），启用 TAA + 粗糙度抗锯齿，移除冗余 4x MSAA；
   - 问道亭 348 个静态散件无损合批为 18 网格，松枫引入内嵌式轻量化树冠阴影代理，着色器实现零损失分支跳过；
   - **RTX 4060 Laptop 实测**：以 [`AGENTS.md`](../AGENTS.md) 3.2 **性能基线表**为准（本文不再重复维护数字）。

---

## 二、目录结构与核心代码地图

```text
d:\project\XianxiaHD2D\
├── AGENTS.md                         # 跨 Agent 强制规范与速查入口
├── docs\DEV_GUIDE.md                 # 本文档（完整架构与扩展手册）
├── project.godot                     # Godot 4.7.2 渲染/输入配置（1600x900, TAA, 2048 CSM）
├── scenes\boot.tscn                  # 启动入口，挂载 scripts/boot.gd
├── scenes\main.tscn                  # 主场景（挂载 scripts/main.gd）
├── scripts\
│   ├── network_manager.gd           # 专用服、登录、同步与聊天
│   ├── character_appearance.gd      # 本地与远端角色外观
│   ├── remote_player.gd             # 远端同门插值与渲染
│   ├── main.gd                       # 环境光照/后处理/镜头参数 + 所有 --test-* 自动化测试
│   ├── world_builder.gd              # 场景装配/PBR材质覆写/3D贴地索引/光滑斜坡/实体碰撞/粒子
│   ├── player_controller.gd          # 主角移动/跳跃/御剑/飞剑斩/Plan B 镜头/阴影代理/X-Ray
│   ├── pixel_palette.gd              # 像素山水材质、叶簇分色、场景配色
│   └── settings_menu.gd              # 客户端画面和镜头设置
├── shaders\                          # 下方为活跃着色器
│   ├── terrain_splat.gdshader        # 三层世界空间地形混合（草/路/岩，带分支跳过与距离mip）
│   ├── weathered_pbr.gdshader        # 建筑石阶/崖岩/青苔石 PBR（主轴单次采样优化 + 苔藓潮湿）
│   ├── mossy_pbr.gdshader            # 树皮 PBR + 根部青苔（快速 2D 噪声 + 零值跳过）
│   ├── aged_pavilion.gdshader        # 问道亭做旧朱漆/暗杉木/琉璃瓦/古铜金 PBR
│   ├── market_lantern.gdshader       # 集市灯串纸罩、竹骨与暖光渐变
│   ├── camphor_foliage.gdshader     # 樟树叶簇裁剪及法线
│   ├── stylized_foliage.gdshader     # 真 3D 枫叶/松针/草丛背光透射与微风摆动
│   ├── hd2d_pixel_hero.gdshader      # 像素主角锐利渲染（邻近采样 + 微边光）
│   ├── hd2d_hero_xray.gdshader       # Reverse-Z 遮挡青玉轮廓透视
│   ├── contact_shadow.gdshader       # 跳跃动态贴地软阴影圆斑
│   ├── aura_ring.gdshader            # 太极阵法与御剑脚下灵气阵发光圈
│   └── cloud_sea.gdshader            # 东侧低谷流动云海（Y=-16.5m / -23.5m）
├── assets\
│   ├── models\                       # 22 个活跃 GLB（见 AGENTS.md 清单）
│   ├── textures\pbr\                 # Poly Haven CC0 2K Albedo/Normal/ARM 贴图
│   ├── sprites\hero_ws\              # 112 张《逸剑》风像素主角序列帧（活跃）
│   └── refs\                         # ChatGPT 三视图/建筑参考图与对话 URL 存档
└── blender_assets\                   # Blender 源工程、生成脚本与原版备份（含 .gdignore）
    ├── build_cliff_terrace.py        # 生成 cliff_terrace_base.glb（崖体/太极台/亭基/广场栏杆）
    ├── build_mountain_clearing.py    # 生成 mountain_foot_clearing.glb（地形/一体双段石阶/观景台/实心挡墙/石灯/石板路）
    ├── build_pavilion.py             # 生成问道亭源工程
    ├── build_pine_from_triview.py    # 按三视图生成黄山松
    ├── build_maple_from_triview.py   # 按三视图生成崖畔红枫
    ├── build_spirit_sword.py         # 按三视图生成 1:1 青玉莲花飞剑
    ├── ground_foliage_glbs.py        # 为松/枫/石批量生成 -0.7m~-1.52m 埋地裙边（幂等）
    ├── optimize_lossless_165hz.py    # 树干减面 + 树冠阴影代理 + 问道亭 348→18 合批（幂等）
    ├── backup_orig_glbs\             # 原始未加裙边树/石 GLB 备份
    └── backup_pre_165hz\             # 165Hz 合批前 GLB 备份
```

> **注意**：`shaders/` 中的 `distant_mountain.gdshader`、`distant_waterfall.gdshader`、`mountain_ink.gdshader`、`xianxia_vista_dome.gdshader` 以及 `assets/models/cultivator.glb`、`distant_peaks.glb`、`assets/sprites/hero/`、`hero_q/` 均为早期废弃原型，主流程未加载，清理前需检查联机账号的 character_id 和其他引用，切勿误改它们以为在改线上效果。

---

## 三、关键 3D 空间坐标与共享顶点建筑拓扑（Godot 世界坐标）

后续扩展建筑、NPC、任务点或续接道路时，直接按以下实测精确坐标对齐（单位：米，Godot 右手系 `+Y` 向上）：

| 区域 / 关键节点 | Godot `(X, Y, Z)` | 说明 |
|---|---|---|
| 问道亭中心底座 | `(-6.80, 1.285, -5.60)` | 亭内可走地面 `Y = +2.205m`，绕 `Y` 轴旋转 `+42°` |
| 盘龙石碑 | `(-1.52, -0.02, -3.02)` | 亭阶右侧，实体 `BoxShape3D(1.45, 2.80, 0.88)` |
| 太极八卦阵中心 | `(0.30, 0.025, 0.90)` | 广场水平面 `Y = 0.00m`，玩家默认出生点 `(4.2, 0.02, 0.2)` |
| 上段石阶顶部接驳口 `P0` | `(-2.87, 0.00, 4.17)` | 严格垂直于太极台盘南缘 `(-5.2,3.8)→(1.2,5.2)`；`S1_TOP_E=(-1.17, 0.0, 4.54)` 与 `Rail_SouthEast` 零缝对接 |
| 上段石阶底口 `P1_NORTH` | `(-4.60, -3.55, 12.08)` | 共 18 级一体直跑石阶，坡度 `23.9°`，方向 `u1=(-0.2137, 0, 0.9769)` |
| 中段八角观景台中心 `Center` | `(-4.90, -3.55, 14.64)` | 7 顶点共享角柱：`[A_W, A_E, E_1, B_E, B_W, W_2, W_1]`；转角一体石灯柱 `W_1=(-7.92, -3.55, 13.70)` |
| 下段石阶顶口 `P1_SOUTH` | `(-3.66, -3.55, 17.00)` | 转向南偏东 `+34°`，方向 `u2=(0.5592, 0, 0.8290)` |
| 下段石阶底口 `P2` | `(-0.39, -6.50, 21.84)` | 12 级石阶落地；西石灯 `(-2.07, -6.50, 23.76)`，东石灯 `(2.01, -6.50, 21.01)` |
| 山脚开阔空地中心区域 | `X ∈ [-16, +26], Z ∈ [22, 44], Y = -6.50m` | 约 `48m × 36m` 平坦开阔区，已布置牌楼、古樟、五个摊位、茶桌、围栏和灯柱，新增内容先核对 _build_entrance_market() |
| 沿街客栈 | `(15.44, -6.50, 20.82)` | 绕 Y 轴旋转 -52°，入口朝局部 +Z，门前青石路连接茶摊、果摊之间的小巷。 |
| 集市古樟树池 | `(3.28, -6.50, 31.85)` | 落地前参考位置，缩放 0.78，保留两侧绕行通路。东侧茶果食摊，西侧铁匠与布摊。 |
| 东侧低谷云海层 | `Y = -16.5m` / `-23.5m` | 位于空地下方 10m+，专供崖顶东望与御剑俯瞰 |

---

## 四、架构机制详解（接手开发必懂）

### 4.1 场景启动与自动贴地流水线（`scripts/world_builder.gd`）
`build_world()` 执行顺序非常严格，**新增地形必须先于树木/道具调用 `_index_ground_meshes()`**：
1. `_build_unified_cliff_and_pavilion()` → 加载 `cliff_terrace_base.glb` 并调用 `_index_ground_meshes(cliff_root)`；加载问道亭与光滑斜坡 `_build_smooth_stair_ramps()`；
2. `_build_mountain_foot_clearing()` → 加载 `mountain_foot_clearing.glb` 并调用 `_index_ground_meshes(clearing_root)`，随后生成山阶松树、山石和茶摊旁的垂柳并调用 `_build_entrance_market()` 装配山脚集市；
3. `_build_true3d_trees_and_grounded_foliage()` → 生成崖顶松树、红枫、盘龙碑与山石；
4. `_ground_tri_buckets.clear()` → 启动瞬间释放临时 2.5m 空间网格哈希索引，运行期零内存残留。

#### 集市道路铺装

像素山水模式下，`world_builder.gd` 隐藏 `ClearingFlagstone_Path` 和 `market_inn_InnLane`，原版写实时恢复。碰撞和采样始终沿用实际地形。道路底色图覆盖 X = -10 至 22、Z = 16 至 48，每米 48 像素。移动牌楼、古樟、店铺或出入口后，更新 `blender_assets/build_market_paving.mjs` 的道路和摊位坐标，在项目根目录执行 `node blender_assets/build_market_paving.mjs`，随后执行 Godot 无头重导。切换两种画风时核对路面与门槛衔接。

#### 集市实机验收

日常使用 `-- --test-market-tour` 检查古樟两侧通路、客栈往返和五项碰撞，查看 11 张集市截图。移动古樟或灯柱时检查挂绳锚点，移动摊位时检查桌椅与通行空间。涉及山阶时按需使用 `--test-stairs-jump`。

果蔬摊的摊主使用 `scripts/market_grower.gd`。站位相对摊位定义，由地面采样校准，使用 `CharacterAppearance` 的八向贴图。角色只在本地响应接近的玩家，不加入账号和联机同步。原稿见 `assets/refs/market_grower_ref.png`，切片工具为 `tools/slice_market_grower.gd`。

沿街客栈已接入主场景。参考图为 `assets/refs/market_inn_ref.png`。运行 Blender 的 `blender_assets/build_market_inn.py` 默认生成单体评审版，加 `-- --game-export` 导出无内嵌贴图的 `assets/models/market_inn.glb`，再用 Godot 无头重导。游戏版另含青石巷和按遮挡分组的网格，不要用评审文件替换。

- `_build_market_inn()` 从门槛采样高度并校验四角。地板、临街门框、柜台、茶桌和长凳使用独立碰撞，门前两级台阶通过 `InnThreshold` 斜坡通行。二层为外观层，无上楼入口。
- 本地角色进入一层时，`_update_inn_cutaway()` 隐藏临街遮挡物，保留实体碰撞与内侧窗格，出门恢复。门槛附近有 15 厘米切换缓冲。`InnRoofShadow` 负责整栋建筑的投影，入室后保持启用。瓦片保留显示与碰撞，室内补光只在入室时启用。
- `--test-market-tour` 另检查主街到茶堂往返、茶桌、茶架、窗台、后墙和屋顶碰撞，并保存客栈正面、门内、茶堂和背面截图。

### 4.2 光滑斜坡 + 实心挡墙防穿模机制
- `CharacterBody3D`（`player_controller.gd`）设 `floor_max_angle = 52°`、`floor_snap_length = 0.35`、`floor_constant_speed = true`；
- 台阶网格不挂物理碰撞，改由 `Ramp_MtnStair2 → Bridge_OctSouth → Deck_OctViewingPlatform (r=2.56m, h=0.08m) → Bridge_OctNorth → Ramp_UpperUnified → Bridge_TaijiEntry → Ramp_CourtyardToTerrace → Ramp_TerraceToPavilion → Ramp_PavilionEntryBridge` 组成无缝贴合斜坡链；
- 观景台底面由 **`MtnStair_StoneRetainingWall` 精确 trimesh + `Core_OctRetainingWall` 实体圆柱（顶面位于 `Y=-3.88m`，低于平台面 33cm）**双重封死，既彻底杜绝玩家钻入台底，又绝不干涉上楼梯。

### 4.3 渲染管线与 165Hz 性能预算
- **抗锯齿**：`msaa_3d=0` + `use_taa=true` + `screen_space_roughness_limiter_enabled=true`；
- **太阳级联阴影**：`DirectionalLight3D` 2-Split CSM，`size=2048`，`max_distance=40.0`，`soft_shadow_filter_quality=2`，`shadow_blur=0.85`；
- **点光源零阴影规范**：所有灯笼与问道亭暖光均强制 `shadow_enabled = false`（避免 6 面全向阴影立方体贴图拖垮帧率）；
- **树冠阴影代理**：`huangshan_pine.glb` 与 `maple_tree.glb` 内的 `*_CanopyShadowProxy` 在 `world_builder.gd` 自动设为 `SHADOWS_ONLY`，而真 3D 树叶设为 `SHADOW_CASTING_SETTING_OFF`。

---

#### 植被细节与山脚地形分块

- 正常游戏使用 Godot 自动 LOD 和默认偏好。 `_apply_pbr_overrides()` 将松树和红枫的树皮与叶片加入 `pine_maple_lod` 对照组。只有测试附加 `--compare-tree-lod` 时才切换偏好，古樟、垂柳、草丛、投影代理与碰撞不参与。全景图元有所减少，但未观察到稳定的帧率提升。
- 山脚当前整块渲染。试验过 2×2、3×3、4×4，均增加近景绘制调用，集市表现低于基线。当前仅保留可选导入脚本，未启用运行时流式加载。
- 扩图时可将山脚 GLB 的 `import_script/path` 指向 `res://tools/import_clearing.gd` 并重新导入。脚本按三角形中心分区，保留地形着色器使用的位置、法线和顶点色。若着色器开始读取 UV 或切线，须同时扩展脚本。原始网格仍驻留，分块会增加内存占用。
- 导入日志检查 `CLEARING_IMPORT` 的索引数是否一致。启动时 `_install_terrain_tiles()` 在碰撞和贴地索引建立后挂载显示网格。对照 `TERRAIN_TILES`、四机位帧时间、图元数和绘制调用，另用御剑镜头检查边界。清空导入脚本路径并重导即可恢复。
- 地面采样索引目前仅覆盖 X 从 -28 到 36、Z 从 -16 到 52 附近的三角形。新增区域时同时检查 `_index_ground_meshes()` 的范围和命名过滤，避免物件落在未索引的区域。
- 机位回归使用 `RenderingServer.frame_post_draw` 之间的实际时间。截图读取在计时区间外，默认写入 `blender_assets/verification/`。笔记本功耗和时钟影响较大，应优先同批对照，并以 AGENTS.md 第 3.2 节验收。

### 4.4 启动与专用服

入口为 `scenes/boot.tscn`。`scripts/boot.gd` 在挂载补丁后进入主场景，启动阶段避免提前加载业务类。测试、专用服和机器人跳过在线更新。`main.gd` 的专用服分支直接创建联机管理器并返回，保持 3D 资产在客户端按需加载。详见 [部署指南](SERVER_DEPLOY.md)。

### 4.5 热更新与发布

发布入口为 `deploy/publish_update.ps1`，配合 `pack_pck.gd` 和 `release_state.json`。默认发布涉及上传、服务器同步和重启。`-SkipServerSync` 仅跳过服务端同步，仍会发布客户端补丁。引导器未包含在日常代码补丁里，改动引导器需核对基础包。`-InitBase` 会重置远端补丁，不能用作本地测试。

## 五、标准资产新增流程（给后续 Agent 的 SOP）

涉及集市整景改造时，先按[集市美术方案](MARKET_ART_PLAN.md)确认整景和要修改的单品。以下步骤用于单品制作，已确认的造型和已有素材优先复用。

1. **准备参考图**。新建模单品准备三视图，NPC 准备多方向像素序列帧。保存参考来源和提示词。整景确认稿放在 `blender_assets/market_review/`，单品原稿沿用 `assets/refs/`。
2. **按轮廓建模，按主角尺度绘制像素贴图**。场景资产在 `blender_assets/build_<name>.py` 中使用 `g2b(gx, gy, gz)`。先做独立评审版，对照地面和御剑机位检查体积、像素密度与色彩，用户确认后再接入。角色按美术规范第二节制作。
   - 地面资产按[美术规范第 3、4 节](ART_PIPELINE.md)中对应类别预留埋地基础，接入后核对边缘悬空和地面穿插。
   - 静态结构件按材质和遮挡分组合并，保留客栈 `Cut_` 等运行时分组。现有材质名见美术规范 5.2。新像素贴图接入前，检查 `world_builder.gd::_resolve_material()` 与着色器实际读取的 UV，避免被旧的世界空间投射覆盖。
   - 凡是手写 `bmesh` 闭合壳体，务必调用 `bmesh.ops.recalc_face_normals(bm, faces=bm.faces)`。
3. **导出与导入**：导出 GLB 到 `assets/models/`，执行 `godot --headless --import`；
4. **装配与验证**。在 `world_builder.gd` 中通过 `_sample_ground_footprint()` 贴地并配置实体碰撞。按改动范围实机检查画面、遮挡和通行。`--test-clearing` 包含帧率采样，仅在用户要求时运行。

---

## 性能优化预定方案（待验证，未启用）

以下性能试验仅在用户明确要求时进行。保持同一分辨率、景深、光照和机位，保留树荫遮挡与御剑视野，按 AGENTS.md 第 3.2 节验收。

1. 静态材质烘焙。先选一组布篷、木梁和石材，把不随视角变化的风化细节烘焙，核对纹理接缝和显存。
2. 植被渲染。检查古樟叶簇重叠与深度预绘制成本，优先减少不可见区域的重复绘制，保持树冠轮廓与背光。
3. 静态和动态照明分离。试验建筑间接光烘焙，保留人物、风动枝叶和炉火的光影变化。
4. 扩图后复测区域流式加载。按御剑速度预载相邻区域，验证跨区碰撞、地形接缝与加载卡顿。当前地形分块工具只用于显示网格试验。

## 六、当前任务与后续候选

**当前任务**　按[山脚集市美术方案](MARKET_ART_PLAN.md)准备目标图，确认后从茶摊到客栈门前做样板。详细顺序只在该方案中维护。

**后续候选**　下面是备选工作，尚未排期。涉及新增 UI、扩图或性能优化时以用户指示为准。

1. **南门外扩建**
   - 从已建集市南出口向外规划实景建筑：**青云宗山门石牌坊 / 外门演武石台 / 宗门迎客长老与石桌茶亭**，用真实 3D 场景填活山脚空地；
2. **飞剑战斗与可交互物件**
   - 为 `player_controller.gd` 的飞剑月牙斩（`LMB / J`）接入 3D 命中判定和击中火花粒子。
   - 在山脚空地摆设可斩击的**练剑木桩 / 灵石傀儡**（含受击闪烁、血条或浮字反馈、木桩摇晃动画）；
3. **NPC 交互与对话**
   - 复用或重绘《逸剑》风格像素 NPC（如问道峰守山长老、练剑弟子），在玩家靠近时展示简洁古风按键提示与对话气泡/选项；
4. **地图延展与区域衔接**
   - 沿着山脚空地向南/向东拓展下一块实景地形（如竹林溪谷、瀑布水潭、吊桥与次级山峰），保持 165Hz 预算（按区块做流式/视距管理与 `MultiMeshInstance3D` 植被批处理）；
5. **昼夜光影与天气**
   - 增加清晨朝霞 / 午后晴空 / 黄昏晚霞 / 月夜灯火平滑切换（动态联动太阳角度、天空色、石灯与问道亭暖光亮度、灵气萤火粒子）。
