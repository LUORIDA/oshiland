# 欧世兰德传奇（XianxiaHD2D）美术风格与素材制作规范

> 新场景资产以像素角色为尺度，用真实三维结构、原创点阵贴图和实时光影统一画面。旧资产保留原有绑定和维护说明。性能测试与优化由用户决定。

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
- **两套画风的光影**。`scripts/main.gd` 的 `_setup_environment()` 和 `_setup_lighting()` 提供初始值，`set_pixel_style()` 应用画风差异。对比时固定机位、画风与景深开关。
  - 主太阳光方向为 `(-18°, -34°, 0°)`。像素山水使用 `#ffe3ae`，能量 `2.24`。原版写实使用 `Color(1.0, 0.84, 0.58)`，能量 `2.05`。
  - 冷色补光在像素山水中使用 `#8bbbe7`，能量 `0.49`。原版写实使用 `Color(0.56, 0.74, 0.96)`，能量 `0.36`。
  - 暖灯笼光（石灯/亭内/集市）：`Color(1.0, 0.70~0.74, 0.28~0.34)`，**必须 `shadow_enabled = false`**；
  - 炉火/灶火（集市专属）：`Color(1.0, 0.38~0.42, 0.08~0.10)`，能量 `1.35~2.35`，同样零阴影；
  - 两者都使用 AgX，曝光 `1.05`。像素山水的对比度和饱和度均为 `1.13`，原版写实分别为 `1.07`、`1.08`。
  - 开启景深时，`player_controller.gd::_update_dynamic_tilt_shift_dof()` 按地面和御剑镜头分别调整模糊强度。像素山水的两个目标值为 `0.032 / 0.018`，原版写实为 `0.075 / 0.048`。切换画风时的初始值不代表最终强度。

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
### 1.2 像素山水与蓝布茶摊

当前默认启用「像素山水」。本次改造保留现有 GLB、角色序列帧、碰撞及阴影代理。树冠采用现有几何和顶点色分阶着色，尚未逐棵重建分层模型。按 Esc 选择「原版写实」并保存可对照。

1. 茶摊沿用 [原始设定图](../assets/refs/tea_stall_ref.png) 和 `tea_stall.glb`，保留靛蓝篷布、旧木、陶壶、青瓷与暖灯。`pixel_craft.gdshader` 绘制双边菱纹、釉色与编织细节。
2. `scripts/pixel_palette.gd` 绑定新材质。`pixel_hills.gdshader` 根据地表分区混合草坡、泥土、山岩；`pixel_canopy.gdshader` 结合原树冠体积、叶簇明暗和风动。`main.gd::set_pixel_style()` 负责光照、雾与景深。
   - 人工石材用 `pixel_masonry.gdshader`，保留浅青灰踏面、暗立面和细亮阶沿。天然岩壁继续用 `pixel_craft.gdshader`。楼梯尺寸或朝向变更时同步 `world_builder.gd::_set_tread_frame()` 的局部下坡方向、半深度和宽度，半深度含隐藏的重叠部分。通行仍由独立斜坡碰撞承载。
   - 客栈主屋和门檐使用经确认的生图稿 `assets/textures/pixel/inn_pan_tiles.png`，提示词见 `blender_assets/market_review/inn_roof_pixel_a4ac11c8.txt`。此图独立于生成脚本。保留 `market_inn_RoofRidge` 网格名和独立的 `mat_inn_roof`。修改屋面尺寸或瓦数时同步 `inn_pan_tiles.gdshader` 的主坡 29×9、门檐 27×3 及檐口偏移，并检查屋顶碰撞。
   - `assets/textures/pixel/` 中另有三张确认过的生图稿，独立于程序生成脚本。`market_bluestone.png` 用于观景台和太极广场的大石板，五排一组错缝铺设。太极阵外缘为青灰围边。人工台阶继续使用专用石材。`aged_fir.png` 用于杉木结构和木格，树皮仍独立绑定。`lime_plaster.png` 用于客栈灰泥墙面。原稿与提示词分别见 `blender_assets/market_review/` 的 `slate_pixel_ebaa5c39`、`cedar_pixel_1e5bd6b8`、`plaster_pixel_200c2496`。
3. 地面常用视角看主角和摊位是否协调，近景看壶嘴出汽与杯碗落桌，御剑侧后方和俯视看棚顶、背面与支撑。检查茶桌旁通行和摊位碰撞。保持光照、镜头和景深一致，用小尺寸对照图评审，查看后清理临时拼图。
4. 贴图来自项目内原创生成脚本 `blender_assets/build_pixel_tiles.mjs`。需要重绘或重建山脚地形时，在项目根目录运行 `node blender_assets/build_pixel_tiles.mjs`，随后按 AGENTS.md 3.1 重导。脚本会重写 9 张底色图和 `clearing_mask.png`。现有 `mountain_foot_clearing.glb` 的 `COLOR_0` 为白色，`COLOR_1` 保存地面分区。若重新导出后通道或网格尺寸改变，一并核对生成器和地形着色器的坐标换算。

---

## 二、像素角色 / NPC 素材制作规范

### 2.1 画幅、比例与风格标准
| 规范项 | 标准值 | 说明 |
|---|---|---|
| 单帧分辨率 | **`96 × 96 px`** PNG（RGBA） | 与主角 `assets/sprites/hero_ws/` 保持一致，避免不同角色像素颗粒大小不统一 |
| 世界面片尺寸 | `QuadMesh(1.58m, 1.58m)`，`center_offset.y = 0.76m` | 人物实际视觉身高约 **`1.35m`**，靴底严格贴地 `Y = 0.0` |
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


### 2.4 ChatGPT 出图流程与防跑偏铁律
1. **GPT 可直接生图**，无需调用浏览器。直出时保存参考图和提示词，续作附原图，保持造型、色板、比例和像素密度。主角续画仍遵循下方原会话要求。
   - 主角续画新动作时，**必须回到原会话** `assets/refs/hero_ws_chatgpt_url.txt`（`https://chatgpt.com/c/6b1776e8-f9dc-83ec-a649-ee8841a59598`），严禁新开空白会话；
   - 使用网页版新增 NPC（如长老、弟子、反派）时，先新开一个专属对话并立刻把 URL 存为 `assets/refs/<npc_id>_chatgpt_url.txt`，该角色的所有方向/动作都在同一对话中追问完成。
2. **抠图底色 Prompt 必写条款**：
   - 默认背景强制指定 **纯洋红单色背景 `#FF00FF`（solid flat pure magenta `#FF00FF` background, zero shadows on ground, zero gradients, crisp pixel art edges, no anti-aliasing）**，绝不用白色或透明格背景（白底极易把白道袍/白发丝抠穿）；
   - **底色选择规则**：角色身上若有**紫、粉、玫红、品红**等接近洋红的颜色（包括现主角的紫色长发），洋红去溢色会把这些区域一并压暗或抠穿，必须改用 **纯绿 `#00FF00`**（同时把去溢色规则改为"将边缘像素 `G` 压回不超过 `R/B` 周边均值"）；角色同时有紫和绿时，选用 **纯蓝 `#0000FF`**。同一角色的所有帧必须用同一种底色；
   - 【现状债】`hero_ws` 是在洋红底上制作的，紫发边缘需逐帧 `4×` 放大复查有无缺像素；
   - 从 `https://chatgpt.com/images` 下载成图时，先点“**我的图像**”页签再抓取；若返回 WebP 字节，参考图必须存为 `.webp` 后缀，避免 Godot PNG 导入报错。
3. **零紫边切片与脚底对齐脚本规范（Python PIL）**：
   - 抠图时用洋红色距 + 溢色抑制（De-spill：将边缘像素的 `R/B` 压回不超过 `G` 通道周边均值），并对 Alpha 做硬阈值二值化（`alpha = 255 if a >= 160 else 0`），**杜绝残留半透明粉紫边**；
   - 每一帧按非透明像素包围盒**水平居中、脚底严格锁死在 `y = 88 px`**（离底边留 8px 安全边距），确保 6 帧行走与 8 方向切换时人物零抖动。

### 2.5 Godot 内像素角色挂接规范
- **贴图导入设置**：`compress/mode = Lossless`、`mipmaps/generate = false`（像素精灵禁止 VRAM 压缩与 Mipmap，否则会糊边、出色块）；
- 必须使用 `shaders/hd2d_pixel_hero.gdshader`（`filter_nearest`、`ROUGHNESS = 0.94`、`SPECULAR = 0.02`、`EMISSION = 0.0`），确保角色完全融入 3D 太阳光、阴影与灯笼暖光；
- 角色主体 `cast_shadow = OFF`，额外挂一个共享材质的 `SHADOWS_ONLY` 影子代理（水平朝向太阳并沿光线移 `+0.36m`），保证 360° 任何镜头角度都有立体完整影子；
- 可控主角额外挂 `shaders/hd2d_hero_xray.gdshader`（`render_priority = 2`），在树叶/亭柱遮挡时透出青玉轮廓；
- **本地主角与远端同门共用 `scripts/character_appearance.gd`**，改外观逻辑只改这一个文件（`player_controller.gd` 与 `remote_player.gd` 都会调它）。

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
   - 在 Blender 中为叶片写入 **`Col` 顶点色 AO 渐变**（树冠内部深酒红/深墨绿 → 外层受光朱砂橙/翡翠青），并用包络球壳通过 `DATA_TRANSFER` 传递平滑云团法线，让 Godot 的 `stylized_foliage.gdshader` 呈现蓬松温润的背光体积感。
2. **全向埋地盘根与贴坡规范**：
   - 树干底部与外展根须必须呈弧形向下扎入地下 **`-0.85m ~ -1.52m`**（红枫护石延展至 `-1.38m`，青苔石延展至 `-0.70m`），保证在 `30°` 陡坡上树干笔直竖立且零悬空；
   - 附着在石头周围的草丛与落叶需收紧在石边半径 `≤ 1.3m` 内并入土 `-0.05m`，在 Godot 内由 `_spawn_boulder_solid()` 按 9 点真实地形法线自动贴坡倾角（上限 `36°`）。
3. **165Hz 面数预算与阴影代理规范**：
   - 树干和叶簇按第 3.5 节上限审查。新树根据剪影分配面数，无需逐叶建模。
   - 树冠使用独立的 `*_CanopyShadowProxy`，只负责投影。现有松枫的代理约 `1,200 ~ 2,000` 面，内缩 `0.22m`。新树按轮廓制作并检查 `world_builder.gd` 的投影设置，确保可见叶簇不重复投影，树顶不被压黑。
4. **百年古樟（`camphor_tree.glb`）专项规范**：
   - 当前 GLB 的叶片材质共 **14,304 个三角面**，做成多簇"云垫"体积（`multi-rosette volumetric foliage cushions`），禁止单片大平面；
   - 主干必须是**有机 S 形 Y 形分叉**（`subdiv=5`，零折角），树皮 UV 竖向裂纹朝向正确，根部外展并入暖苔土丘；
   - 必须包含：**闭合编织麻绳环 + 朱红布条 + 蜜白灯笼**（村民祈福挂饰）、**逐块手切的八角风化石灰岩树池**（埋深 `-0.62m`）；
   - 叶片材质走**独立着色器 `camphor_foliage.gdshader`**（贴图叶片 `camphor_sprig_albedo/normal.png`，`alpha_scissor=0.44`、`normal_strength=0.34`、`roughness_base=0.64`、`clearcoat=0.03`），不要套 `stylized_foliage`；
   - 导出走 `build_camphor_from_triview.py -- --game-export`（零内嵌贴图 + 自动生成 `CanopyShadowProxy`）。
5. **茶摊旁的垂柳（`willow.glb`）专项规范**：
   - 叶片材质复用 `stylized_foliage.gdshader`（参数从松针材质 `duplicate()` 后改：`backlight_color=(0.27,0.45,0.19)`、`roughness_val=0.91`、`wind_strength=0.028`）；
   - **垂枝必须可穿行**：`world_builder.gd::_spawn_willow_solid()` 只给弯曲树干挂两段重叠圆柱碰撞，不要给垂枝加碰撞；
   - 树皮材质 `Mat_WillowBark`（`uv_scale=0.72`、`normal_strength=0.74`、`moss_max_height=1.55`）。

---

## 五、像素贴图与现有 PBR 材质绑定、去噪规范

### 5.1 贴图存放与命名
新像素环境贴图建议单独存放在 `assets/textures/pixel/`，按第 1.1 节确定像素密度并记录来源。现有扫描材质和确有需要的新增 PBR 套图选用 Poly Haven / ambientCG 免费 CC0 资源，现有 2K 套图包含以下三张：
- `<prefix>_albedo.jpg`（颜色，sRGB）
- `<prefix>_normal.png`（OpenGL 法线，Non-Color）
- `<prefix>_arm.jpg`（R=AO, G=Roughness, B=Metallic）

当前库内可用前缀：`courtyard_slate`、`carved_stone`、`cliff_granite`、`moss_overlay`、`pine_bark`、`maple_bark`、`pavilion_lacquer`、`pavilion_wood`、`roof_ceramic`、`rough_linen`（集市布料共享套图）。

- **禁用**：`boulder_lichen`（原图带密集小白点地衣噪斑）。【现状债】文件仍留在 `assets/textures/pbr/` 内，确认无引用后移至 `blender_assets/` 归档；在此之前新石头严禁绑定它。
- **法线图格式**：必须是 PNG（JPG 有损压缩会在法线图上产生块状瑕疵，被 25° 长焦放大成噪点）。【现状债】`rough_linen_normal.jpg` 违反此条，下次替换布料贴图时改为 PNG。
- **来源登记**：新增扫描套图在 `assets/textures/pbr/SOURCES.md` 记录前缀、来源网站、原始资产名、URL 与许可证（CC0）。项目生成的像素底色图见第 1.2 节。ChatGPT 参考图与精灵按资产规则保留提示词或会话。

另有非 PBR 套图的独立贴图：
- `assets/textures/foliage/camphor_sprig_albedo.png` / `camphor_sprig_normal.png` —— 古樟叶片专用（配合 `camphor_foliage.gdshader`）；
- `assets/textures/*_albedo/normal/roughness.png` —— 地形与石板快速采样贴图（供 `terrain_splat` / `weathered_pbr` 使用）。

> **集市模型一律不内嵌贴图**。旧材质按 5.2 节绑定，新像素材质按 1.1 节制作并单独核对绑定。

### 5.2 现有 GLB 材质名与原版着色器（`world_builder.gd::_resolve_material()`）
两套画风沿用相同的材质名。下表着色器和参数对应「原版写实」。默认「像素山水」在 `_init_surfaces()` 中改用 `pixel_palette.gd` 提供的材质。保留精确匹配的客栈名称及 `Cut_` 前缀。

| Blender 材质名 | Godot 着色器与视觉效果 | 适用场景 |
|---|---|---|
| `Mat_TerrainSplat` | `terrain_splat.gdshader`（草/路/岩三层顶点色+坡度自动混合） | 大面积可走山地与空地 |
| `Mat_CourtyardPavers` | `weathered_pbr`（青灰老石板，平面单轴快速投影） | 太极广场、观景台面、石板路 |
| `Mat_CarvedStone` / `Mat_PavilionStone*` | `weathered_pbr`（浅暖风化汉白玉/青石） | 石阶、莲花栏杆、石灯、牌坊、台基 |
| `Mat_CliffRock` | `weathered_pbr`（黄山层状花岗岩 + 顶部柔苔） | 崖体、实心青石挡墙（若网格名含 `AnchorRock/Boulder` 自动转青苔山石） |
| `Mat_MossyRock` | `weathered_pbr`（温润深苔山石，已去白点噪斑） | 独立青苔巨石、护树石 |
| `Mat_MapleBark` / `Mat_PineBark` | `mossy_pbr`（真实老树皮 + 根部 1.4m 以下青苔） | 红枫/古松树干 |
| `Mat_WillowBark` | `mossy_pbr`（`uv_scale=0.72`、`moss_max_height=1.55`） | 垂柳树干 |
| `Mat_CamphorBark` | `mossy_pbr`（`uv_scale=0.84`、`moss_max_height=1.35`） | 百年古樟树干 |
| `Mat_VermilionWood` / `Mat_DarkCedar` | `aged_pavilion`（做旧朱漆立柱 / 暗色古杉木梁格） | 亭台楼阁、山门木构 |
| `Mat_GlazedRoofTile` / `Mat_RoofRidge` | `aged_pavilion`（碧玉琉璃瓦清漆 + 檐顶微苔 / 灰陶脊瓦） | 古建重檐屋顶 |
| `Mat_AntiqueGold` | `aged_pavilion`（拉丝古铜金，金属度 `0.90`，非塑料黄） | 宝顶、檐角鎏金、浑天仪 |
| `Mat_LanternPaper` | 自发光暖黄宣纸（`emission_energy = 3.2`） | 宫灯、石灯灯芯和模型自带的灯笼 |
| `Mat_True3D_MapleLeaves` / `PineNeedles` / `WillowLeaves` / `Grass` / `FallenMaple` | `stylized_foliage`（平滑云团法线 + 透光 + 微风摆动） | 真 3D 枫/松/柳/草与落叶 |
| `Mat_True3D_CamphorLeaves` | **`camphor_foliage`**（贴图叶片 + 清漆高光 + 背光透射） | 百年古樟叶片 |

集市灯串使用 `market_lantern.gdshader` 绘制暖纸、竹骨和暗边，不增加点光源。布篷沿本地 X 两侧织入菱形双边纹，使用 `aged_pavilion` 的 `woven_border` 开关。原版写实沿用独立石板。像素山水使用 `pixel_hills.gdshader` 读取 `market_paving.png`，将主街小砖、树池围边、摊前碎石、客栈横铺条石和南门土路绘制在连续地形上。

**集市专属材质（全部为低饱和"人间烟火"色，禁止用仙山点睛色）**：

| Blender 材质名 | 视觉用途 |
|---|---|
| `Mat_InnLime` / `Mat_InnJoinery` / `Mat_InnWindow` / `Mat_InnLane` | 客栈灰泥、木格、暖窗纸和青石巷。`Mat_InnRoofShadow` 合并屋顶薄壳与倒角前的木构、石材、灰泥和窗纸，仅参与投影。游戏版的 `Cut_` 前缀用于入室隐藏，绑定材质前由脚本移除。 |
| `Mat_Stall_Indigo` / `Mat_Stall_Flax` / `Mat_Stall_Binding` / `Mat_Stall_Linen` | 靛蓝 / 亚麻 / 捆扎带 / 粗麻布遮阳棚（共享 `rough_linen` PBR → 0 额外显存） |
| `Mat_Stall_Terracotta` / `Mat_Stall_Charcoal` / `Mat_Stall_Ochre` / `Mat_ClothRed` | 土陶 / 炭黑 / 赭石 / 红布 |
| `Mat_Stall_Hemp` / `Mat_Stall_Wicker` / `Mat_BambooSteamer` | 麻绳（也用于头顶彩带）/ 柳编 / 竹蒸笼 |
| `Mat_Stall_Celadon` / `Mat_Stall_DarkClay` / `Mat_Stall_JarClay` / `Mat_Stall_Iron` | 青瓷茶具 / 深陶 / 坛罐 / 铁器 |
| `Mat_ForgeCoal` / `Mat_ForgeEmbers` | 铁匠炉炭 / 余烬（配合 `forge_fire_light` 动态光源） |
| `Mat_Stall_BokChoyGreen` / `BokChoyDark` / `BokChoyLight` / `Carrot` / `Eggplant` / `Radish` / `PaleStems` | 菜摊蔬果 |

> ⚠️ **集市摊位模型改动后必须同步 `_spawn_market_stall()` 里的 `solids`（AABB 列表）**，否则会出现空气墙或穿模。
> ⚠️ **集市所有点光源必须 `shadow_enabled = false`**；挂绳/灯笼/粒子一律 `cast_shadow = OFF`。

> **未命中材质名的后果**：`_resolve_material()` 匹配不到时会保留 GLB 自带材质（通常是 Godot 默认灰），**不会报错**。新模型导入后，必须把模型内所有材质名与上两张表逐一核对；建议后续在 `_resolve_material()` 末尾对未命中的 `Mat_*` 名字 `push_warning()`，把"静默变灰"改成可见报错。

### 5.3 防噪点硬性参数红线（极其重要！）
以下法线强度和 `tex_mip_bias` 条款针对使用对应参数的 PBR 材质。像素山水按第 1.1 节检查色块和移动闪烁，无需给纯底色图补法线。两套画风都要检查高光、阴影和后处理噪点。
- **法线强度上限**：建筑雕石 `0.45~0.55`，地面石板/山石/崖岩 `0.60~0.78`，树皮 `0.75~0.85`，大地形 `0.20~0.30`（**严禁拉到 `1.2+`**）；
- **强制加 `tex_mip_bias`**：石材/山岩 `0.70~1.25`，大地形 `1.35~1.50` 并随相机距离进一步衰减法线强度，消灭远景闪烁；
- **压低非金属高光**：石头、土地、树皮、草地 `SPECULAR ≤ 0.14`、`ROUGHNESS ≥ 0.85`，杜绝太阳反射白色噪点；
- **线性空间调色提醒**：在 Godot `.gdshader` 的 `fragment()` 中 `ALBEDO` 是**线性空间**（不是 sRGB）！深绿苔藓草地线性值应在 `vec3(0.09~0.18, 0.15~0.24, 0.05~0.09)` 左右，切忌直接把 sRGB 的 `0.35~0.50` 写进去导致地面发灰发白；
- **后处理防麻点**：保持 `env.ssao_detail ≤ 0.08`、`env.ssao_intensity ≤ 1.25`、`env.ssao_horizon ≥ 0.12`，配合 `use_taa = true` 与硬件粗糙度抗锯齿。

### 5.4 Godot 贴图导入设置（`.import` 文件）
上面的 `tex_mip_bias` 等去噪手段**全部依赖 Mipmap**；导入设置错了，参数守得再严也会闪烁。

| 贴图类型 | `compress/mode` | `mipmaps/generate` | 其他 |
|---|---|---|---|
| PBR `*_albedo` | `VRAM Compressed`（2） | `true` | 保持 sRGB |
| PBR `*_normal` | `VRAM Compressed`（2） | `true` | `compress/normal_map = Enable`（1），`roughness/mode` 可配合粗糙度限制器 |
| PBR `*_arm` | `VRAM Compressed`（2） | `true` | 作为线性数据使用，着色器 uniform 必须声明 `hint_default_white` 等非 `source_color` 提示 |
| 植被叶片 / 地形采样贴图 | `VRAM Compressed`（2） | `true` | 带 Alpha 的叶片开启 `process/fix_alpha_border` |
| 新场景像素底色 | 优先 `Lossless` | 视距离及斜视闪烁决定 | 保留整格边界与图集扩边，见 1.1 |
| 像素角色精灵 | `Lossless`（0） | `false` | 见 2.5 |

> 2026-12-12 已为主场景使用的 29 张 PBR 贴图和 2 张樟树贴图启用高质量显存压缩与 Mipmap。地形法线从 RG 重建 Z 后再混合。未使用的 boulder_lichen 和 moss_overlay_arm 保留原设置。新增 3D 贴图时检查 .import 设置，重导后按 AGENTS.md 第 3.2 节复测并对照截图。

### 5.5 原版材质色值速查

默认像素山水的配色见 `scripts/pixel_palette.gd`。下表中的原版材质值取自 `world_builder.gd`，两套画风的环境光见第一节。

| 色彩角色 | 值 | 定义位置 |
|---|---|---|
| 朱砂漆柱（仙山点睛） | 底色 `(0.54, 0.135, 0.088)` / 磨损 `(0.28, 0.11, 0.075)` | `world_builder.gd` → `mat_vermilion` |
| 暗杉木梁 | `(0.24, 0.145, 0.095)` / `(0.14, 0.09, 0.06)` | `mat_cedar` |
| 琉璃翠瓦（仙山点睛） | `(0.15, 0.30, 0.28)` / `(0.11, 0.20, 0.19)` | `mat_roof_tile` |
| 灰陶脊瓦 | `(0.32, 0.36, 0.34)` / `(0.22, 0.26, 0.24)` | `mat_roof_ridge` |
| 古铜鎏金（仙山点睛） | `(0.92, 0.71, 0.28)` / `(0.46, 0.33, 0.14)`，金属度 `0.90` | `mat_gold` |
| 宣纸灯笼 | 底色 `(1.0, 0.78, 0.36)`，自发光 `(1.0, 0.62, 0.18)` × `3.2` | `mat_lantern` |
| 集市靛蓝 / 亚麻 / 土陶 / 炭黑 / 赭石 | `(0.24,0.35,0.48)` / `(0.76,0.68,0.54)` / `(0.56,0.24,0.16)` / `(0.21,0.24,0.27)` / `(0.66,0.44,0.19)` | `_make_aged_linen(...)` 调用处 |

> 新增材质的主色应从本表取色或在其色相附近微调；**仙山点睛色（朱砂 / 琉璃翠 / 鎏金）的饱和度是全场上限**，任何新材质不得比它们更艳。修改代码色值后必须同步本表。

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
