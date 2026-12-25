# 青岚镇西坡民居 · 第一版

## 西坡民居定色

[浅灰褐木原稿](qinglan_cottage_light.blend) · [同机位换色对比](wood.html) · [西坡实装模型](../../../../assets/models/qinglan/hill_cottage.glb) · [街区装配](../street_01/README.md)

西坡民居与东侧附楼共用浅灰褐色木料。使用独立 Blender 进程打开原版并执行 `wood_options.py -- ash_light` 可生成定色副本。用定色副本运行 [export_west.py](export_west.py) 更新样板和 Godot 色阶表。地图使用街区装配脚本导出的模型。

[模块化资产规范](../../../../docs/MODULAR_ASSETS.md) · [现有模型造型底图](cottage_input.png) · [现有模型](../../../../assets/models/market_cottage.glb)

## Blender 模块样板

[可编辑原稿](qinglan_cottage.blend) · [正面](cottage_front.png) · [背面](cottage_rear.png) · [拆件选图](cottage_parts.png) · [整屋 GLB](cottage_kit.glb) · [独立零件](kit/) · [制作脚本](build_cottage.py)

![整屋实际渲染](cottage_front.png)

原稿含共享贴图，打开后按 F12 查看正面材质与灯光。23 个独立网格包含 16 种建筑及陈设件、6 种铺地砖和一组缝隙草。两坡屋面、前后檐口、梁柱和地砖使用共享网格。编辑一个实例的网格会同步修改同款实例。要单独改造某一件，先使其网格成为单用户数据。

组合模型保留入口标记 `EntryAnchor`，Godot 局部坐标为 `(-1.16, 0.04, 2.75)`。门扇 `09_Door` 的原点在左铰链。样板只含外景，未绑定交互、碰撞或室内场景。GLB 供装配使用，未嵌入纹理，Blender 色阶和发光节点需在 Godot 中另行匹配。

## 已确认的造型方向

![西坡民居整屋与可复用部件设计稿](cottage_01.png)

本图用于确认画风与拆分方式。右侧按辨识度排版，各件在图中比例不同。组装时门墙和窗墙共用中柱，图中的边柱、石脚只装一次。

## 现有建筑接口

尺寸来自[民居制作脚本](../../../build_market_enclosure_assets.py)的 `build_cottage()`，单位为米，按 Godot 局部坐标记录。保留 `QinglanTown/TownWestHillCottage` 的原点和场景变换。

| 组件 | 现有尺寸与位置 | 复用方式 |
| --- | --- | --- |
| 正面骨架 | 柱心 X 为 −2.48、−0.18、2.48，前后柱距 3.40 | 共用柱梁，左开间宽 2.30，右开间宽 2.66 |
| 门墙 | 门中心 X 为 −1.16，门扇共宽 1.14 | 门与两级台阶同轴，换墙时保留入口偏移 |
| 右窗墙 | 窗下横梁中心 X 为 1.18，高 1.06 | 复用格窗和窗台，按开间调整两侧灰墙 |
| 坡屋面 | 半宽 3.14，水平半进深 2.38，屋脊面高 4.00 | 正脊、檐口、两端翘角单列，瓦面随坡铺纹理 |
| 灯具与铺地 | 两盏挂灯、门前两级石阶 | 灯具按吊点复用，石阶和散铺青石分开 |

## 图像来源

[参考图脚本](reference.py) 在独立 Blender 进程中读取项目现用 GLB，生成单体造型底图。内置 ImageGen 结合用户提供的青岚镇实机画面参考用色。图中新增铺石与材质细节为设计意向，尚未替换游戏资产。

<details>
<summary>第一版提示词</summary>

Create one polished original 16:10 landscape modular game art sheet, for a Chinese wuxia HD-2D RPG. Image 1 (the pale clay render) is the exact building geometry and camera to repaint. Image 2 (in-game town screenshot) is only the palette, pixel scale, and mood reference. No text or letters anywhere. Do not draw its tree, character, UI or buildings.
Left 65%: one very large fully assembled cottage on a tiny flush patch of irregular hand-laid individual blue-grey paving slabs with chipped edges, tufts only at edges. Match image 1 closely: same 3/4 view from front right, same simple one-storey cottage proportions and gently curved gable roof with one horizontal ridge. Exactly ONE dark single plank front door with iron ring on LEFT and two stone steps, ONE broad square wood lattice window with softly warm paper on RIGHT, plain lime white side gable, two very small amber hanging lanterns at outer posts, existing pottery. Keep all parts visible. No fantasy ornaments. Old village everyday materials. 
Right 35%: beautifully organized spaced apart modular inventory of the SAME cottage parts at a smaller consistent scale. Show the detached whole curved blue-black tile roof on top, then isolated ivory wall bay with lattice window, wood door bay, then separate timber post and beam, small amber lantern, then two chunky chipped stone steps and a few different single irregular paving stones. Leave air between parts. No second full house. All assets cast subtle grounded short shadows on a uniform light warm parchment grey background. No boxes, dividers, labels, arrows, diagrams, writing or watermark.
Exceptional handcrafted 16-bit PIXEL ART, crisp visibly square pixels, restrained tiny stepped outlines, each pixel cluster like a brush mark. Think Wandering Sword's richly hand-pixelled Chinese village assets. Pixel art at a logical ~630x395 nearest-neighbor enlarged, with intricate deliberate 2-3 screen pixel stair steps, no smooth gradients, no blur. Clear blue slate tile rows in deep indigo charcoal, staggered scalloped eaves with highlighted half-round ends, controlled thin dusty blue pixel highlights, dark troughs with subtle occasional olive lichen. Creamy sun-bleached cracked plaster, warm grey shadow blocks and sparse peeling rust near mossy stone base. Deep auburn aged timber with amber chipped edges, rusty iron, warm lantern cores with visibly dark collars and bamboo ribs. Sun from upper left. Strong unified masses of light and cool shade under eaves. No photographic noise, no vector illustration, no smooth CGI or low poly look.

</details>
