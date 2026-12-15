# 欧世兰德传奇（XianxiaHD2D）美术风格与素材制作规范

> **统一画风声明（2026-12-14 修订）**：本项目已正式舍弃早期「原版写实 PBR」画风，全场景唯一采用 **《逸剑风云决》16-bit HD-2D 像素仙侠风**（像素角色 + 真实三维结构 + 原创 16-bit 像素贴图/图集 + Godot 实时光影）。旧扫描 PBR 贴图与双画风切换逻辑已彻底下线（保留于 Git 标签 `v0.19-dual-style-baseline`）。性能测试与优化由用户决定。

> **文档约定（2026-12-13 修订）**
> - 集市整景改造先看[目标图与评审流程](MARKET_ART_PLAN.md)。本文负责可复用的制作规范和当前材质实现。
> - **单一事实来源**：性能基线 / 验收阈值只在 [`AGENTS.md`](../AGENTS.md) 第 3.2 节定义；光照、材质参数以代码（`scripts/main.gd`、`world_builder.gd`、`shaders/*.gdshader`）为准，本文只做引用与解释。两者冲突时**以代码为准并立即回改本文**。
> - 标注 **【现状债】** 的条目表示"规范已定、现有资产尚未达标"，汇总见第八节，新资产必须按规范做，旧资产在下次修改时顺手补齐。

---

## 一、整体美术方向与视觉基准

- **核心风格**：以《逸剑风云决》的像素环境与人物融合为参考。保留仙侠山林、可探索三维地形、真实建筑和御剑自由视角。
- **视觉主次（最重要原则）**：
  1. **背景做“清透大块面”**：山体草坡、青石板、古建石阶用柔和的低频块面与温润过渡，**绝不堆砌密密麻麻的高频噪点/白斑地衣**，避免和像素小人抢眼；
  2. **焦点做“高雅点睛色”**：朱砂红枫、鎏金浑天仪/太极阵、青玉莲花飞剑、暖黄石灯、琉璃翠瓦承担画面视觉锚点；
  3. **主角做“锐利中心”**：像素小人不自发光、吃真实 3D 太阳光和阴影，轮廓清晰无糊边、无紫边。
- **山脚凡人集市的配色降调原则（2026-12-09 新增）**：
  - 集市是"人间烟火"，必须**比仙山更朴素**：粗麻、靛蓝、土陶、竹编、铁器、旧杉木、灰陶瓦；
  - 集市以靛蓝、灰瓦、旧杉木和灰泥为主。局部暖色集中在灯笼、炉火与窗纸，朱砂漆、鎏金和琉璃翠瓦留给山顶。暖色点光源保持 `shadow_enabled = false`。
  - 围栏高度 `≤ 0.86m`、手推车等前景物 `≤ 0.82m`，**绝不遮挡 25° 移轴镜头的视线**。
- **统一光影基准**（`scripts/main.gd::_setup_environment()` / `_setup_lighting()`）：
  - 主太阳光方向 `(-18°, -34°, 0°)`，色值 `#ffe3ae`，能量 `2.24`；
  - 冷色天空补光 `#8bbbe7`，能量 `0.49`，零阴影；
  - 暖灯笼光（石灯/亭内/古镇）：`Color(1.0, 0.70~0.74, 0.28~0.34)`，**必须 `shadow_enabled = false`**；
  - 炉火/灶火（铁匠铺/小吃摊）：`Color(1.0, 0.38~0.42, 0.08~0.10)`，能量 `1.35~2.35`，同样零阴影；
  - 后处理：AgX 曝光 `1.05`，对比度 `1.13`，饱和度 `1.13`，环境光 `0.62`，雾色 `#b4cdd1`（密度 `0.00135`），Bloom `0.085`；
  - 移轴景深（`player_controller.gd::_update_dynamic_tilt_shift_dof()`）：地面锁定视角模糊强度 `0.032`，御剑飞行视角 `0.018`。

---

<a id="pixel-environment"></a>
### 1.1 新场景资产的像素制作方法

[《逸剑风云决》制作人吴迪的开发分享](https://www.taptap.cn/moment/608885334469510383)介绍了三维建筑配点阵贴图、按镜头调整 UV、从二维设计拆分植被层次的做法。本项目借鉴这些方法，沿用自己的角色、配色和场景设计。以下是本项目的制作约定，现有实景与材质继续使用，先在单品上验证。

**先看正常游玩距离。** 在默认地面镜头下把主角放在物件旁，按游戏原始画幅看人物衣摆、柜台边线和木柱的颗粒是否协调。记录机位、物件实际尺寸、贴图尺寸和 UV 占用。用同一把尺子检查相邻物件，避免一根柱子的木纹比整个人物还细密。

| 部位 | 模型负责 | 像素贴图负责 |
|---|---|---|
| 房屋与摊位 | 屋檐起翘、立柱、布篷下垂、门洞和可见厚度 | 木纹、榫缝、瓦垄、麻布织纹和磨损 |
| 壶、碗、桌椅 | 壶嘴、提梁、碗沿、桌腿等能改变轮廓的部分 | 釉色、缺口、编织纹和小块明暗 |
| 地面与山石 | 可走坡面、台阶高差、崖壁轮廓和石块体积 | 石缝、青苔、土色过渡和零星碎屑 |
| 树木 | 根、干、主枝和前后错开的树冠体块 | 簇状叶缘、枝叶疏密、内暗外亮的色阶 |

<a id="pixel-scale"></a>
#### 像素尺度试样

主角沿用现有 `96×96` 帧。环境先按每米 **32～48 个有效像素**做对照，最终由正常地面镜头下的同框效果决定。下表是试样建议，无需据此批量缩放旧图或改动角色。

| 对象 | 建议起点 | 评审重点 |
|---|---|---|
| 木材、石材 | 128×128 或 256×256 | 木纹顺着构件走向，石缝不能盖过人物轮廓 |
| 屋瓦、灰泥 | 屋瓦 128×128 或 256×256，灰泥 256×256 | 瓦口与模型吻合，墙面保留安静的大色块 |
| 叶簇 | 64×64 或 128×128 | 小图能分出树种和明暗，俯视时树冠有体积 |
| 地面 | 按实际道路尺寸分区 | 已接入的集市铺装为每米 48 像素，转角与坡面不拉伸 |

**计算方法**　用物件表面实际分配的像素格数除以对应边长。2 米柜台用 96 格时，0.5 米木板用 24 格即可保持同样密度。AI 原稿的文件宽度可能包含放大的像素格，应先识别绘制网格，再决定重采样和 UV。保留原稿，试样在副本上处理。图集留同色扩边，避免远处串色。

**材质与光影。** 先用共享像素底色图、有限明暗色阶和材质粗糙度常量。主光、人物投影和风动留给引擎。画面需要额外表面起伏时，再决定是否加法线或 ARM。像素底色从最近邻采样起步，倾斜屋顶、地面及远处物件检查移动闪烁，按需使用带 Mipmap 的采样。角色精灵仍按第 2.5 节处理。保留原生画面，不用全屏马赛克模拟素材像素。

**显卡负担。** 评审时记录三角面、材质槽、独立贴图尺寸与数量、投影对象及叶簇重叠。共享贴图只计一次。少用扫描贴图可以减少资源占用，但大面积透明叶簇层层重叠也会增加重复绘制，见 [Godot 3D 渲染建议](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html)。这些记录用于选材，不能证明帧率提升或最低显卡要求降低。

<a id="tea-pilot"></a>
### 1.2 统一《逸剑》16-bit 像素材质体系（`scripts/pixel_palette.gd`）

全项目唯一启用 `pixel_palette.gd` 安装的 16-bit 像素材质体系（无双画风切换），核心遵守 **四层石木地面分离原则**（外街浅青石 ≠ 门口深青錾石台阶 ≠ 铁匠铺烟熏红砖地 ≠ 客栈/布庄老胡桃木地板）：

1. 摊位与沿街商铺（`shop_blacksmith` / `shop_general` / `town_parapet*` / `tea_stall` 等）使用 `pixel_town_atlas.gdshader`（`town_shop_atlas.png` + `smithy_floor_pixel.png` + `step_granite_pixel.png` + `stone_masonry_wall.png`）与 `pixel_craft.gdshader`（`aged_fir.png` / `lime_plaster.png` / `weave.png`）。
2. `pixel_hills.gdshader` 负责连续山地草坡、泥土、岩壁与 `market_paving.png`（覆盖 `X ∈ [-20, 30], Z ∈ [16, 48]`，每米 48 像素）主街铺装；`pixel_canopy.gdshader` 与 `pixel_shrub_sprig.gdshader` 负责树冠与双面镂空雏菊灌木；`pixel_lantern.gdshader` 与 `market_lantern.gdshader` 统一负责全镇暖金竹骨灯笼。
   - 人工石作与台阶使用 `pixel_masonry.gdshader`（墙基/墩台用 `stone_masonry_wall.png` + 接地底部 AO，台阶用深青錾石踏面 + 磨损亮边 + 阴影踢面）。楼梯尺寸或朝向变更时同步 `world_builder.gd::_set_tread_frame()`。
   - 客栈、商铺、民居屋瓦使用 `inn_pan_tiles.gdshader` + `inn_pan_tiles.png`（青灰筒瓦）。
3. 地面常用视角看主角和摊位是否协调，御剑侧后方和俯视看屋顶、背面与灌木立体感。保持光照、镜头和景深一致。
4. 程序生成的底色图与图集脚本：`blender_assets/build_pixel_tiles.mjs`、`build_market_paving.mjs`、`build_town_shop_atlas.mjs`；手绘/生图稿独立存放于 `assets/textures/pixel/`（`inn_pan_tiles.png`、`market_bluestone.png`、`aged_fir.png`、`lime_plaster.png`、`stone_masonry_wall.png`）。

---

## 二、像素角色 / NPC 素材制作规范

### 2.1 画幅、比例与风格标准
| 规范项 | 标准值 | 说明 |
|---|---|---|
| 单帧 / 视口分辨率 | **`96 × 96 px`**（静态帧）或 **`128 × 128 px`**（骨骼像素 `SubViewport`） | 保持统一像素密度与 1px 深梅墨轮廓，避免不同角色颗粒粗细不一 |
| 世界面片尺寸 | `QuadMesh(1.88m, 1.88m)`，`center_offset.y = 0.80m` | 人物实际视觉身高约 **`1.35m`**，靴底严格贴地 `Y = 0.0`（主角、联机队友与全部 NPC 统一） |
| 头身比与画风 | **`1 : 2.2 ~ 1 : 2.5`**（《逸剑》Q 版武侠点阵） | 手绘点阵质感、深棕/深灰细描边（避免厚重纯黑硬框），衣袂配色克制雅致 |
| 方向与帧数（主角） | **8 方向** ×（`1` 待机 + `6` 行走 + `1` 剑诀 + `4` 攻击 + `2` 跳跃）= **112 帧** | 非待机帧有回退链，见 2.2 |
| 御剑飞行姿态 | **复用 `cmd_d*` 剑诀帧**（`player_controller.gd` 飞行时直接取 `cmd_frames`） | 没有独立飞行帧；若要新增 `fly_*` 动作，须先改 `character_appearance.gd` 加载与回退逻辑，再更新本表 |
| 方向与帧数（NPC） | 使用共用加载器的静态 NPC 需备齐 8 方向待机（`idle_d0..d7`）+ 2 帧微呼吸 | 果摊人物使用 8 张待机图，5 个原方向加左右镜像。只放 `idle_*` 也能正常加载，其余动作自动回退 |
| **唯一有效主角素材** | **`assets/sprites/hero_ws/`**（`player_controller.gd` 默认 `character_id = "hero_ws"`） | `assets/sprites/hero/`（16 帧）与 `hero_q/`（48 帧）为**废弃旧版**，默认主角不使用，联机账号可按 character_id 指定，禁止在其基础上续画；对应的 `hero_chatgpt_url.txt` / `hero_q_chatgpt_url.txt` 会话同样作废 |

**动画节奏（以代码为准，新角色画帧时按此设计关键姿势）**：
| 动作 | 播放方式 | 设计要求 |
|---|---|---|
| 行走 6 帧 | 满速约 `10.2` 帧/秒，随移动速度线性缩放（`walk_anim_time += delta * 10.2 * speed_ratio`） | **`f0` 与 `f3` 是左右脚落地帧**，必须画成脚掌完全着地的接触姿势 |
| 攻击 4 帧 | 按施法时间切帧：`0s → f0`、`0.06s → f1`、`0.14s → f2`、`0.24s → f3` | `f0` 蓄势、`f1~f2` 出招、`f3` 收势定格（停留最久，必须是最好看的一帧） |
| 跳跃 2 帧 | `f0` 起跳/上升、`f1` 下落 | 缺失时回退到行走帧，见 2.2 |
| 待机 | 单帧 + 代码层正弦上下浮动 | 不要在待机帧里画呼吸位移，避免和代码浮动叠加 |

### 2.2 文件命名、8 方向编码与缺帧回退链（`scripts/character_appearance.gd`）
严格对齐 `load_sprite_pack(character_id)`，角色目录为 `assets/sprites/<character_id>/`：
- 待机：`idle_d0.png` ~ `idle_d7.png`（**唯一必需项**，缺 d0 时回退为光球，其余方向由加载器直接读取，必须备齐）
- 行走：`walk_d{0..7}_f{0..5}.png`
- 剑诀：`cmd_d0.png` ~ `cmd_d7.png`
- 攻击：`atk_d{0..7}_f{0..3}.png`
- 跳跃：`jump_d{0..7}_f{0..1}.png`

**回退链（待机方向齐全时，其他动作可自动降级）**：
| 动作 | 缺失时回退到 |
|---|---|
| `walk_d*_f*` | 该方向 `idle_d*` |
| `cmd_d*` | 该方向 `idle_d*` |
| `atk_d*_f*` | 该方向 `cmd_d*` |
| `jump_d*_f0` | 该方向 `walk_d*_f2` |
| `jump_d*_f1` | 该方向 `walk_d*_f0` |
| 整个角色目录不存在 / `character_id == "spirit_orb"` | **灵体光球**（`create_spirit_orb()`，套用账号 `orb_color`） |

> 这套机制让"先放一个 NPC 占位、以后再补全动作"成为可能，也是联机账号 `character_id` 的兜底路径。

**8 方向编码（`player_controller.gd::_compute_dir_idx()`，相对镜头计算，每档 45°，带 5° 防抖）**：

| 编号 | 角色朝向（相对镜头） | 参考帧 |
|---|---|---|
| `d0` | **正面**，面朝镜头 | `hero_ws/idle_d0.png` |
| `d1` | 右前（面朝镜头并偏向画面右侧） | |
| `d2` | **右侧**，侧脸朝画面右 | `hero_ws/idle_d2.png` |
| `d3` | 右后（背对镜头并偏向画面右侧）；开场默认朝向 | |
| `d4` | **背面**，背对镜头 | `hero_ws/idle_d4.png` |
| `d5` | 左后 | |
| `d6` | **左侧**，侧脸朝画面左 | |
| `d7` | 左前 | |

> 顺序为 **正面 → 右 → 背面 → 左** 依次递增。新角色出图后，必须把 `idle_d0..d7` 与 `hero_ws` 同编号逐张对照朝向，任何一张错位都会在转身时"瞬移"。

### 2.3 像素网格、调色板与光影（防止 AI 伪像素跑偏）
1. **真像素网格对齐（必做）**：ChatGPT 输出的"像素画"是伪像素——每个色块大小不一、边缘有抗锯齿过渡。切片前必须：
   - 先判定原图的像素块尺寸（数清一个色块边长，例如 `8px`），用 **最近邻（`Image.NEAREST`）缩小到原生网格**，再按整数倍放回 / 或直接以原生分辨率居中贴进 `96×96` 画布；
   - 严禁用双线性 / Lanczos 缩放，严禁非整数倍缩放；
   - 验收：用最近邻放大 `4×` 查看，同一帧内所有色块必须是等大方格，且与 `hero_ws` 同动作帧颗粒大小一致。
2. **统一像素密度**：所有角色共用 `96px 画幅 = 1.58m 面片`（约 `61 px/m`）。体型更大的角色（妖兽、Boss）应**按比例加大画幅**（如 `144×144` 配 `2.37m` 面片），**禁止只放大 `QuadMesh` 而不加像素**，否则颗粒会比主角粗一圈。
3. **调色板约束**：
   - 单个角色 **≤ 32 色**（不含透明）；描边只用 `1~2` 个深棕 / 深灰色，禁止纯黑 `#000000`；
   - 出完 `idle_d0` 后立刻提取该角色色板存为 `assets/refs/<character_id>_palette.png`（每色 1 个像素块），后续所有帧量化到这套色板，杜绝不同批次颜色漂移；
   - 主角色板为全体 NPC 的亮度/饱和度上限参照：路人 NPC 饱和度应低于主角，避免抢主角视觉中心。
4. **贴图内光影**：角色会实时吃 3D 太阳光（暖金；地面锁定视角 `yaw = -16°` 下，光从镜头身后的左上方斜照进画面），因此贴图只允许 **2~3 阶弱明暗**，假定受光方向为**左上**，禁止画强烈高光、投影、环境色反光或脚下阴影（影子由 3D 阴影代理生成）。


### 2.4 Google Flow（Nano Banana 3）与 AI 出图/拆件流程（2026-12-15 升级）
1. **首选工具：Google Flow（Nano Banana 3，`https://labs.google/fx/tools/flow`）**：
   - Antigravity / 网页端通过 `ego-browser` 优先在 Google Flow 内完成角色定妆、**图层拆分（Image Extract）**、透明底部件生成与 **SVG 矢量输出**，无需强制走 ChatGPT；
   - 优势：支持**原生 RGBA 透明底**（免去洋红抠图溢色风险）、自动补全被手臂/衣摆遮挡的躯干像素、并可输出结构化 `<g>` 矢量文件用于清晰换色/换装。
   - 若单次拆层不足以覆盖全部 8–10 个动画关节，按标准流程分两步：① 先生成定妆参考图 → ② 附定妆参考图让 Nano Banana 3 输出**透明底标准角色拆件图谱（Character Parts Sheet）**或分批拆层，再切片落盘到 `assets/sprites/<character_id>_rig/`。
2. **兼容通道：GPT 内置生图**：
   - GPT 代理可直接生图，无需调用浏览器；直出时必须附原定妆参考图并把提示词与来源存档到 `blender_assets/market_review/imagegen_prompts.md`。
   - 若工具不支持原生透明底，则沿用洋红单色底 `#FF00FF`（遇紫/粉配色改用 `#00FF00`）+ De-spill 切片规则，确保零紫边且脚底对齐。

### 2.5 Godot 内像素角色挂接规范
- **贴图导入设置**：`compress/mode = Lossless`、`mipmaps/generate = false`（像素精灵与骨骼拆件禁止 VRAM 压缩与 Mipmap，否则会糊边、出色块）；
- 必须使用 `shaders/hd2d_pixel_hero.gdshader`（`filter_nearest`、抗 TAA 1px 墨边强化 `outline_boost`、发顶/肩头微日照边缘光 `top_rim_strength` 与柔和屋檐暗部提亮 `shadow_lift = 0.16`），确保角色在日光下吃真实 3D 光影、在商铺屋檐阴影里依然清晰锐利；
- 角色主体 `cast_shadow = OFF`，额外挂一个共享材质的 `SHADOWS_ONLY` 影子代理（水平朝向太阳并沿光线移 `+0.36m`），保证 360° 任何镜头角度都有立体完整影子；
- 可控主角额外挂 `shaders/hd2d_hero_xray.gdshader`（`render_priority = 2`），在树叶/亭柱遮挡时透出青玉轮廓；
- **本地主角与远端同门共用 `scripts/character_appearance.gd`**，改外观逻辑只改这一个文件（`player_controller.gd` 与 `remote_player.gd` 都会调它）。

<a id="skeletal-pixel-rig"></a>
### 2.6 2D 骨骼拆件 + 物理驱动 + HD-2D 像素化管线（主角新标准）
为彻底解决纯逐帧动画帧数受限、起停生硬以及后续新增动作/换装成本高的问题，主角与自定义角色采用 **Godot 2D 骨骼拆件 + 实时像素 `SubViewport` 架构**（`scripts/pixel_skeletal_rig.gd`）：
1. **3 朝向模块拆件（+ 自动左右镜像覆盖全部移动方向）**：
   - 拆件目录：`assets/sprites/<character_id>_rig/<view>/`（`view ∈ {front, side, back}`），按骨骼层级拆分为独立透明 PNG（或由 SVG 栅格化）：
     - `head.png`（头部与发髻、玉冠）
     - `eyes_open.png` / `eyes_blink.png`（可选独立五官层，支持自然眨眼与表情）
     - `ribbon.png`（青玉发带，拆分为多段骨骼链，由真实水平速度 + 风力驱动二阶弹簧物理甩动）
     - `torso.png`（上身道袍与腰带核心）
     - `robe_back.png` / `robe_front.png`（独立衣摆片，随步频、跳跃与御剑气流实时摆动）
     - `arm_l.png` / `arm_r.png`（独立左右臂，以肩关节为枢轴连续摆臂、掐剑诀、挥手）
     - `leg_l.png` / `leg_r.png`（独立左右腿与靴，以髋关节为枢轴连续迈步、抬膝、起跳收腿与落地压缩缓冲）
2. **固定分辨率像素 `SubViewport` 输出**：
   - 骨骼树运行于 `SubViewport(96×96, transparent_bg=true, disable_3d=true)`（开启 `canvas_item_default_texture_filter = NEAREST`），以完整 60–165Hz 实时驱动所有骨骼角度、落地挤压拉伸（Squash & Stretch）、眨眼与飘带物理；
   - `SubViewport.get_texture()` 直接绑定到 3D 公告板 `hero_mat`、`hero_xray_mat` 与 `hero_shadow_caster` 的 `sprite_tex` 参数：既获得 **165Hz 丝滑连续动作与实时物理细节**，又严格锁死 96px 像素网格、1px 墨边与真实 3D 太阳投影，与场景和 NPC 100% 风格统一！
3. **自动回退兼容**：
   - 当某角色存在 `assets/sprites/<character_id>_rig/` 拆件包时自动启用 2D 骨骼像素管线；否则无缝回退至 `assets/sprites/<character_id>/` 序列帧或灵体光球，现有全部 NPC 与联机旧角色零破坏。

---

## 三、3D 建筑、石阶与器物制作规范

### 3.1 制作流程（纯本地零额度）
> **铁律**：严禁调用腾讯混元 3D API（见 `.agents/rules/asset-workflow.md`）。

1. **从确认图拆出单品**。集市整景按[美术方案](MARKET_ART_PLAN.md)先确定画面。为需新建模的单品准备正、侧、背三视图，涉及屋顶或俯视轮廓时补顶视细节。用原图格式存至 `assets/refs/`。
2. **单品独立建模验收**：用 `blender_assets/build_<item>.py` 和 Blender 5.2 Python 按设定比例做结构，按 1.1 节分配像素细节。单独渲染并请用户确认，再拼入主场景。
3. **坐标系换算**：始终使用统一函数 `g2b(gx, gy, gz) = Vector((gx, -gz, gy))`（Godot `(X, Y上, Z前)` ↔ Blender `(X, Y前, Z上)`）。
4. **集市类脚本的双模式约定**：不加参数 = 出评审渲染图（多角度 EEVEE 预览，供肉眼验收）；加 `-- --game-export` = 导出**零内嵌贴图**的干净 GLB，材质由 Godot 侧 `_resolve_material()` 接管。
   ```powershell
   & "D:\Blender\blender.exe" --background --python .\blender_assets\build_mortal_market_from_triview.py -- --game-export
   ```
   > 集市 GLB 只保留材质名，在 Godot 侧绑定独立的共享贴图。

### 3.2 与像素主角匹配的建筑尺度标准（单位：米）
| 构件 | 推荐尺寸 | 现有参考值 |
|---|---|---|
| 像素主角视觉身高 / 碰撞胶囊 | 高 `1.35m` / 胶囊 `r=0.32m, h=1.55m` | `player_controller.gd` |
| 室外主山阶净宽 | `2.80m ~ 3.40m` | 山阶 `3.20m`，亭前阶 `2.65m` |
| 单级石阶踏面 / 踢面 | 踏深 `0.38~0.48m` / 级高 `0.18~0.24m` | 综合坡度 `20°~28°`（必须 `< 52°`） |
| 古建石栏杆扶手 / 望柱 | 扶手高 `0.80m` / 望柱高 `0.96~1.05m` + 莲花头 | `build_mountain_clearing.py` |
| 牌坊 / 门洞 / 亭檐通行净高 | `≥ 3.20m`（御剑低空可通过 `≥ 4.0m`） | 问道亭檐下净高 |
| 石灯总高 | `1.95m ~ 2.25m`（灯芯发光高度 `~1.45m`） | 观景台/入口三座石灯 |
| **集市围栏高** | **`≤ 0.86m`**（不得遮挡 25° 移轴镜头视线） | `market_fence.glb` |
| **集市灯笼柱高** | `2.88m`（同时作为头顶彩带锚点） | `market_lantern_post.glb` |
| **集市摊位统一缩放** | `STALL_SCALE = 0.92`，占地约 `2.94m × 2.05m` | `_spawn_market_stall()` |
| **集市前景小物高** | **`≤ 0.82m`**（手推车 `0.82m` / 茶桌 `0.78m`） | `_spawn_market_prop()` |
| 硬边石木倒角（Bevel） | `width = 0.015 ~ 0.04m`，`segments = 1 ~ 2` | 避免锐利 90° CG 塑料边 |

### 3.3 零缝隙、零中空、零浮空三大建模铁律
1. **共享顶点防断缝**：凡是石阶接平台、栏杆接转角、挡墙接挑板，**必须从同一份角点列表生成**（参考 `build_mountain_clearing.py` 的 `PLAT_POSTS = [A_W, A_E, E_1, B_E, B_W, W_2, W_1]`），栏板两端略微嵌入望柱 `5~10cm`，严禁两套代码各自算坐标。
2. **防背面剔除中空**：凡是用 `bmesh` 手动连面建墙体/棱柱/挡墙，必须校验底面多边形绕序为 Blender XY 逆时针，并在 `bm.to_mesh()` 前调用 `bmesh.ops.recalc_face_normals(bm, faces=bm.faces)`；外层砖石后必须有朝外法线的实心内芯，杜绝从石缝看进去黑洞洞。
3. **强制深埋地基（埋地裙边）**：
   - 放置在山坡/地形上的建筑底座、挡墙、石碑、石灯、牌坊柱础，底面必须向下延伸 **`-0.50m ~ -1.50m`** 埋入地底；
   - 阶梯侧壁必须加斜向垂带裙墙（`add_cheek_apron`）深深插入山坡。

### 3.4 导出前合批与命名规范（守住 165Hz）
- **按材质合批静态散件**：一座建筑（亭子、牌坊、房屋）严禁保留几百个零散 `Cube.001` 导出！参考 `blender_assets/optimize_lossless_165hz.py`，导出前按材质名 `join()` 合并，把单座建筑控制在 **6~20 个网格对象**以内；
- **独立保留对象**：需要程序动画的部件（如 `ArmillaryRing_*`）和需要跳过锯齿碰撞的台阶（`*_Step_*`）单独保留对象名；
- **导出参数**：`export_format='GLB', export_apply=True, export_normals=True, export_attributes=True`。

### 3.5 原点、朝向与面数预算
- **原点**：建筑、道具、树木、山石的原点一律放在**底面中心、地平面 `Y = 0` 处**（埋地裙边在原点以下）。`_sample_ground_footprint()` 以原点为贴地基准，原点偏移会直接导致浮空或深埋；
- **朝向**：模型"正面"（门、摊位开口、石碑刻字面）朝 **Godot `-Z`**（Blender 中朝 `+Y`，可直接用 `g2b` 换算校验），旋转摆放统一在 Godot 侧设置 `rotation.y`，不要在 Blender 里把模型预先转好角度；
- **缩放**：Blender 中 `1 单位 = 1 米`，导出前 `Apply Scale`，GLB 内对象缩放必须为 `(1,1,1)`；
- **面数预算**（上限用于审查，保持轮廓即可，无需凑足面数）：

| 类别 | 三角面上限 | 网格对象数 |
|---|---|---|
| 主建筑（亭、牌坊、殿） | `≤ 60,000` | `6~20` |
| 集市摊位 | `≤ 15,000` | `≤ 8` |
| 小型道具（石灯、桌椅、坛罐、手推车） | `≤ 3,000` | `≤ 3` |
| 英雄树（树干 + 叶片） | 树干 `≤ 12k`，叶片 `≤ 32k` | 投影代理另计 |
| 山石 | `≤ 4,000` | `1`（+ 碰撞凸包） |

- **LOD**：GLB 导入已启用 `meshes/generate_lods`，实际可用层级取决于网格。默认沿用引擎的 `lod_bias`，只在对照测试时调整松树和红枫的屏幕误差，保留原网格、贴地、碰撞和树冠阴影代理。若需要手工制作额外层级，使用 `<name>_LOD0/1/2`，禁止纸片替代。

---

## 四、3D 植被与山石制作规范

1. **新树先画树冠，再分层搭建**。按内层暗部、中层主体和外层受光叶缘分组，用三维主枝支撑前后错开的叶簇，保留原树形特征。

   | 树种 | 树干与树皮方向（待试样） | 树冠识别点 |
   |---|---|---|
   | 黄山松 | 深灰褐，鳞片状裂纹 | 横向舒展，墨绿针簇 |
   | 红枫 | 暖灰棕，细纵纹和少量浅斑 | 深酒红内层，朱红与橙黄叶缘 |
   | 垂柳 | 灰绿褐，纵沟与根部薄苔 | 轻盈垂枝，嫩绿外缘，保持枝下通行 |
   | 古樟 | 深红棕，厚树皮与龟裂根部 | 深翠宽冠，保留灯笼、布条与挂绳锚点 |

   目前像素山水仍为四种树共用 `bark.png` 并分别调色。独立树皮先做单品评审，避免把建筑用的 `aged_fir.png` 当树皮。
   - 地面、侧后方和御剑俯视都要看到完整树冠。控制叶簇透明留白与重叠，禁止整棵树用单面或十字纸片代替。现有红枫折叶、松针簇和弯曲草片保留。
   - 在 Blender 中为叶片写入 **`Col` 顶点色 AO 渐变**（树冠内部深酒红/深墨绿 → 外层受光朱砂橙/翡翠青），并用包络球壳通过 `DATA_TRANSFER` 传递平滑云团法线，由 Godot 的 `pixel_canopy.gdshader` 做三阶像素分色与微风摆动。
2. **全向埋地盘根与贴坡规范**：
   - 树干底部与外展根须必须呈弧形向下扎入地下 **`-0.85m ~ -1.52m`**（红枫护石延展至 `-1.38m`，青苔石延展至 `-0.70m`），保证在 `30°` 陡坡上树干笔直竖立且零悬空；
   - 附着在石头周围的草丛与落叶需收紧在石边半径 `≤ 1.3m` 内并入土 `-0.05m`，在 Godot 内由 `_spawn_boulder_solid()` 按 9 点真实地形法线自动贴坡倾角（上限 `36°`）。
3. **165Hz 面数预算与阴影代理规范**：
   - 树干和叶簇按第 3.5 节上限审查。新树根据剪影分配面数，无需逐叶建模。
   - 树冠使用独立的 `*_CanopyShadowProxy`，只负责投影。现有松枫的代理约 `1,200 ~ 2,000` 面，内缩 `0.22m`。新树按轮廓制作并检查 `world_builder.gd` 的投影设置，确保可见叶簇不重复投影，树顶不被压黑。
4. **百年古樟（`camphor_tree.glb`）专项规范**：
   - 主干为有机 S 形分叉、下层树冠抬升至 `z ≥ 3.58m` 以通透展示红绳祈福挂饰与树池；
   - 包含逐块切石的八角树池（`Mat_PixelStoneWall`）、4 条休憩木长凳（`Mat_DarkCedar`）与树根像素雏菊花环（`Mat_ParapetShrub`）；
   - 叶片由 `pixel_canopy.gdshader`（`camphor = true` + `camphor_sprig_albedo.png`）渲染三阶像素叶簇；
   - 导出走 `build_camphor_from_triview.py -- --game-export`（零内嵌贴图 + 自动生成 `CanopyShadowProxy`）。
5. **茶摊旁的垂柳（`willow.glb`）专项规范**：
   - 叶片由 `pixel_canopy.gdshader` 统一渲染三阶像素垂枝；
   - **垂枝必须可穿行**：`world_builder.gd::_spawn_willow_solid()` 只给弯曲树干挂两段重叠圆柱碰撞，不要给垂枝加碰撞。

---

## 五、统一 16-bit 像素贴图与材质绑定规范

### 5.1 贴图存放与命名
所有场景像素底色与图集统一存放在 `assets/textures/pixel/`（旧 `assets/textures/pbr/` 扫描贴图已下线删除）：
- 手绘/生图像素平铺稿：`inn_pan_tiles.png`（灰陶筒瓦）、`market_bluestone.png`（青石板）、`aged_fir.png`（老杉木直纹）、`lime_plaster.png`（灰泥墙）、`stone_masonry_wall.png`（4 层错缝切石）；
- 镇街与材质专用图集：`town_shop_atlas.png`（4×4 铺面道具图集）、`parapet_shrub_sprig.png`（雏菊灌木镂空簇）、`smithy_floor_pixel.png`（铁匠铺烟熏砖地）、`step_granite_pixel.png`（深青錾石台阶）；
- 地形与铺装：`market_paving.png`（`50m × 32m` 主街连续铺装）、`clearing_mask.png`、`meadow.png`、`earth.png`、`granite.png`、`bark.png`、`weave.png`、`wash.png`、`tile.png`。
- 古樟叶簇：`assets/textures/foliage/camphor_sprig_albedo.png`。

> **所有建筑/集市/地形 GLB 一律不内嵌贴图**，仅保留 Blender 材质名，由 Godot `world_builder.gd::_resolve_material()` 与 `scripts/pixel_palette.gd` 统一接管。

### 5.2 GLB 材质名与像素着色器映射（`world_builder.gd` + `pixel_palette.gd`）
保留精确匹配的客栈名称及 `Cut_` 前缀。

| Blender 材质名 | Godot 像素着色器与视觉效果 | 适用场景 |
|---|---|---|
| `Mat_TerrainSplat` | `pixel_hills.gdshader`（草/土/岩 + `market_paving.png` 连续主街铺装） | 山脚空地与山地地形 |
| `Mat_CourtyardPavers` | `pixel_craft.gdshader`（`market_bluestone.png`，`paving` 模式） | 太极广场、观景台面 |
| `Mat_CarvedStone` / `Mat_PavilionStone*` | `pixel_masonry.gdshader`（切石墙基 + 深青錾石台阶） | 山道石阶、莲花栏杆、石灯、牌坊、台基 |
| `Mat_PixelStoneWall` | `pixel_town_atlas.gdshader`（`stone_masonry_wall.png`，`stone_shade`） | 商铺/客栈/民居石基、南栏杆墙、古樟树池 |
| `Mat_StepGranite` | `pixel_town_atlas.gdshader`（`step_granite_pixel.png`） | 铁匠铺、布庄、客栈、民居门口深青錾石台阶 |
| `Mat_SmithyFloor` | `pixel_town_atlas.gdshader`（`smithy_floor_pixel.png`） | 铁匠铺室内烟熏暗砖地面 |
| `Mat_TownAtlas` / `Mat_TownAtlasEmit` | `pixel_town_atlas.gdshader`（`town_shop_atlas.png`） | 商铺布匹/瓷器/伞桶/铁砧/炉火/石灯窗格 |
| `Mat_ParapetShrub` | `pixel_shrub_sprig.gdshader`（`parapet_shrub_sprig.png`，双面镂空微风） | 南栏杆花篱、外侧雏菊灌木、古樟树根花环、院墙盆栽 |
| `Mat_CliffRock` / `Mat_MossyRock` | `pixel_craft.gdshader`（`granite.png`，`rock` 模式） | 崖壁与山石 |
| `Mat_MapleBark` / `PineBark` / `WillowBark` / `CamphorBark` | `pixel_craft.gdshader`（`bark.png`，`bark` 模式） | 各类树木树干 |
| `Mat_VermilionWood` / `Mat_DarkCedar` / `Mat_InnJoinery` | `pixel_craft.gdshader`（`aged_fir.png` / `wash.png`，`timber` 模式） | 问道亭柱梁、客栈商铺民居深胡桃木构与地板 |
| `Mat_InnLime` | `pixel_craft.gdshader`（`lime_plaster.png`，`plaster` 模式） | 客栈、商铺、民居暖米白灰泥墙 |
| `Mat_PixelTileRoof` / `market_inn_RoofRidge` | `inn_pan_tiles.gdshader`（`inn_pan_tiles.png`） | 客栈、商铺、民居、石灯顶青灰筒瓦 |
| `Mat_GlazedRoofTile` / `Mat_RoofRidge` | `pixel_craft.gdshader`（`tile.png`，`roof` 模式） | 问道亭翠绿琉璃瓦（阶段二升级手绘像素瓦） |
| `Mat_AntiqueGold` | `pixel_craft.gdshader`（`gold` 模式） | 宝顶、檐角鎏金、浑天仪 |
| `Mat_LanternPaper` | `pixel_lantern.gdshader`（竹骨条纹 + 暖金杏色自发光） | 全镇 40+ 盏檐下灯笼、灯杆灯笼、宫灯 |
| `Mat_True3D_MapleLeaves` / `PineNeedles` / `WillowLeaves` / `CamphorLeaves` / `Grass` / `FallenMaple` | `pixel_canopy.gdshader`（三阶像素叶簇分色 + 微风摆动） | 全部树冠、草丛与落叶 |

集市高空灯串使用 `market_lantern.gdshader` 绘制暖纸、竹骨和暗边，不增加点光源。布篷使用 `pixel_craft.gdshader` 的 `cloth` 模式织入菱形双边纹。

**集市专属材质（全部为低饱和"人间烟火"色，禁止用仙山点睛色）**：

| Blender 材质名 | 视觉用途 |
|---|---|
| `Mat_InnLime` / `Mat_InnJoinery` / `Mat_InnWindow` / `Mat_InnLane` | 客栈灰泥、木格、暖窗纸（`Mat_InnLane` 已隐藏，由连续地形 `market_paving.png` 接管）。`Cut_` 前缀用于入室隐藏。 |
| `Mat_Stall_Indigo` / `Mat_Stall_Flax` / `Mat_Stall_Binding` / `Mat_Stall_Linen` | 靛蓝 / 亚麻 / 捆扎带 / 粗麻布遮阳棚 |
| `Mat_Stall_Terracotta` / `Mat_Stall_Charcoal` / `Mat_Stall_Ochre` / `Mat_ClothRed` | 土陶 / 炭黑 / 赭石 / 红布 |
| `Mat_Stall_Hemp` / `Mat_Stall_Wicker` / `Mat_BambooSteamer` | 麻绳 / 柳编 / 竹蒸笼 |
| `Mat_Stall_Celadon` / `Mat_Stall_DarkClay` / `Mat_Stall_JarClay` / `Mat_Stall_Iron` | 青瓷茶具 / 深陶 / 坛罐 / 铁器 |
| `Mat_ForgeCoal` / `Mat_ForgeEmbers` | 铁匠炉炭 / 余烬（配合 `forge_fire_light` 动态光源） |
| `Mat_Stall_BokChoyGreen` / `BokChoyDark` / `BokChoyLight` / `Carrot` / `Eggplant` / `Radish` / `PaleStems` | 菜摊蔬果 |

> ⚠️ **集市摊位模型改动后必须同步 `_spawn_market_stall()` 里的 `solids`（AABB 列表）**，否则会出现空气墙或穿模。
> ⚠️ **集市所有点光源必须 `shadow_enabled = false`**；挂绳/灯笼/粒子一律 `cast_shadow = OFF`。

### 5.3 防噪点与清晰度硬性红线
- **采样过滤**：像素贴图在斜视大面/屋瓦/地面使用 `filter_nearest_mipmap` 配合 `-0.25 ~ -0.35` LOD 偏移保持锐利且不闪烁；角色精灵强制 `filter_nearest` + 禁用 Mipmap；
- **压低非金属高光**：石材、土地、木材、草地 `SPECULAR ≤ 0.14`、`ROUGHNESS ≥ 0.84`，杜绝太阳反射白色噪点；
- **线性空间调色提醒**：在 Godot `.gdshader` 的 `fragment()` 中 `ALBEDO` 是**线性空间**（不是 sRGB）；
- **后处理防麻点**：保持 `env.ssao_detail ≤ 0.08`、`env.ssao_intensity ≤ 1.25`、`env.ssao_horizon ≥ 0.12`，配合 `use_taa = true` 与硬件粗糙度抗锯齿。

### 5.4 Godot 贴图导入设置（`.import` 文件）

| 贴图类型 | `compress/mode` | `mipmaps/generate` | 其他 |
|---|---|---|---|
| 场景像素底色与图集（`assets/textures/pixel/`） | `Lossless`（0） | `true`（斜视防闪） | 保留整格边界与图集扩边 |
| 植被镂空叶簇（`camphor_sprig_albedo` / `parapet_shrub_sprig`） | `Lossless`（0） | `true` | 开启 `process/fix_alpha_border` |
| 像素角色精灵（`assets/sprites/`） | `Lossless`（0） | `false` | 见 2.5 |

### 5.5 统一像素色板速查（以 `scripts/pixel_palette.gd` 为准）
全场景统一配色定义在 `scripts/pixel_palette.gd`：**仙山点睛色（朱砂 `#c14a33` / 琉璃翠 `#87e4ce` / 古铜鎏金 `#ffbf56`）的饱和度是全场上限**，山脚古镇保持低饱和人间烟火色。

---

## 六、新美术资产交付前自检清单

按改动范围实机验证并肉眼查图。集市优先用 `--test-market-tour`。只有用户要求测帧时才执行含帧率采样的 `--test-clearing`。

- [ ] **零浮空**：平地与陡坡上所有树根、石底、草根、建筑台基均深深扎入地面，无悬空投影；`GROUND_SNAP_SUMMARY` 两个数字必须相等；
- [ ] **零穿模**：建筑构件、栏杆、石灯、树干、山石之间无互相插入，无石头压在可走台阶上；
- [ ] **零断缝/双柱**：所有护栏转角、石阶衔接处严丝合缝，无多余重叠立柱；
- [ ] **零中空漏黑**：所有台基、挡墙、建筑底层背面法线朝外，从任何角度看都实心不穿帮且具实体碰撞；
- [ ] **零噪点砂纸感**：放大看地面、山石、阴影边缘与景深虚化区均柔和顺滑，无白斑闪点或 SSAO 黑麻点；
- [ ] **光照融合自然**：像素角色无白边/紫边/过曝贴纸感，360° 影子完整；树冠顶层受光通透，不被自身阴影代理压黑；
- [ ] **通行与碰撞完整**　按涉及区域验证通行。检查地形时核对采样中心和边缘，改摊位时同步 `solids`。完整回归获用户指定时再核对爬阶 `8/8` 等指标。
- [ ] **资源检查**：新增点光源 `shadow_enabled = false`，检查共享材质、叶簇重叠和阴影代理。用户要求性能验收时再按 [AGENTS.md 第 3.2 节](../AGENTS.md) 执行。
- [ ] **同机位对照**：有标准图时使用 `docs/golden/`，否则以改前同机位画面为参照。检查预期改动以外的差异，临时拼图用完清理。

### 6.1 集市资产额外自检（新增集市模型时必查）
- [ ] 导出时用了 `-- --game-export`，GLB 内**无内嵌贴图**；
- [ ] 材质名全部命中 5.2 的集市材质表，没有漏成 Godot 默认灰材质；
- [ ] 高度符合 3.2 的集市尺度（围栏 `≤ 0.86m`、前景小物 `≤ 0.82m`），不挡 25° 移轴镜头视线；
- [ ] 所有灯光 `shadow_enabled = false`，挂绳/灯笼/粒子 `cast_shadow = OFF`；
- [ ] 配色为低饱和"人间烟火"色，未混入鎏金/琉璃翠瓦/朱砂漆等仙山点睛色。

### 6.2 新像素角色额外自检
- [ ] `idle_d0..d7` 朝向与第 2.2 节编码表逐张一致；
- [ ] `4×` 最近邻放大后色块等大、无抗锯齿灰边、无紫边/绿边残留，颗粒大小与 `hero_ws` 一致；
- [ ] 颜色数 `≤ 32`，色板已存为 `assets/refs/<character_id>_palette.png`；
- [ ] 行走 `f0/f3` 为脚掌着地帧，所有帧脚底锁定 `y = 88px`；
- [ ] 导入设置为 `Lossless` + 无 Mipmap。

### 6.3 截图与临时文件存放
- 验收截图、对比图、调试渲染图**禁止输出到项目根目录或 `assets/`**（Godot 会把每张图都导入，拖慢导入并混进包体）。统一放 `blender_assets/verification/` 或其他带 `.gdignore` 的目录。
- 固定机位回归统一写入 `blender_assets/verification/`。自定义截图也显式指定该目录。优先查看小尺寸拼图，仅在核对局部时放大。临时测试照片、裁切图、拼图在查看后清理，保留正式交付、项目约定的固定机位图、原稿和用户文件。

---

## 七、特效、云海与远景规范

1. **远景原则**：远处景观必须是**真实 3D 几何**（可飞过去探索的地形），或无几何的体积/大气效果（雾、云海）。**禁止**用贴图画出来的远山纸片、全景圆柱、天空盒山脉。
2. **当前在用**：
   - `cloud_sea.gdshader`：多层水平云海平面（`world_builder.gd` 中按层设置 `cloud_scale / flow_speed / opacity`），`cast_shadow = OFF`。属于大气效果，允许使用；
   - `aura_ring.gdshader`：飞剑 / 角色灵气环；`contact_shadow.gdshader`：角色脚下接触阴影。
3. **已废弃、禁止重新启用**：`distant_mountain.gdshader`、`distant_waterfall.gdshader`、`mountain_ink.gdshader`、`xianxia_vista_dome.gdshader`（代码中已无引用，属于被禁止的"假远景"方案，保留文件仅供参考，后续可移出 `shaders/`）。
4. **特效通用约束**：
   - 粒子、光环、剑气拖尾一律 `cast_shadow = OFF`，附带点光源 `shadow_enabled = false`；
   - 特效主色只用青玉、暖金两个系，亮度靠 `emission` 而不是把 `ALBEDO` 调到 `> 1`；
   - 透明特效的叠加层数控制在 `≤ 3` 层，避免长焦镜头下大面积透明叠加导致掉帧。

---

## 八、已知现状债清单（2026-12-12）

| # | 问题 | 处理方式 |
|---|---|---|
| 2 | 根目录尚有历史截图及其导入记录 | 确认保留范围后另行归档 |
| 3 | `boulder_lichen` 已禁用但仍在 `pbr/` 目录 | 确认无引用后移到 `blender_assets/` |
| 4 | `rough_linen_normal.jpg` 为 JPG 法线 | 下次换布料贴图时改 PNG |
| 5 | `assets/sprites/hero/`、`hero_q/` 为废弃旧主角 | 确认联机账号无人使用这两个 `character_id` 后归档 |
| 6 | 4 个废弃远景着色器仍在 `shaders/` | 移出或加注释标记废弃 |
| 7 | `refs/` 有孤儿 `mountain_stairs_design_ref_*.png.import`（源文件实为 `.webp`） | 删除孤儿 `.import` |
| 8 | `_resolve_material()` 未命中时静默变灰 | 末尾对未命中 `Mat_*` 加 `push_warning()` |
| 9 | 无 `docs/golden/` 标准截图、无 `pbr/SOURCES.md` 来源登记、无角色色板文件 | 下一次完整回归时补建 |
