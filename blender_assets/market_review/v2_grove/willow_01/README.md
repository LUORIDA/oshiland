# 青岚溪谷垂柳 01

已按确认的[三视设定](../willow_triview_01.png)和[溪谷构图](../willow_valley_concept_01.png)制作。三维模型待确认，正式地图仍用原资产。

## Godot 实机评审

[同机位拖动对比](compare.html) · [单体三视图](willow_model.png) · [桥头近景](willow_detail.png) · [西岸](willow_cove.png) · [御剑俯视](willow_flight.png) · [溪谷晴天](willow_valley.png) · [溪谷雨天](willow_valley_rain.png)

评审图由 Godot 4.7.2 在项目隔离副本中渲染，分辨率为 1600×900。对比页左侧为打薄前的像素叶簇版，右侧为打薄后的版本，均保留原地形、树位和碰撞。运行 `--headless --import` 及 `--test-v2-world` 后，贴地 38/38，通行 14/14，所有通行点均为 `on_floor=true`，客栈切顶 `inside=true`。

本轮疏去 18 束短而重叠的内枝，保留 297 束。枝束从基部到梢头逐渐收窄 9% 至 20%，不改变保留枝条的中心线。通过 Blender MCP 在内存中核对了树干、主枝和盘根的顶点与 UV，均与前版一致。

树干和盘根共 6,252 个三角面，弧形叶簇 27,324 个，独立投影代理 5,928 个。共三个材质槽。枝梢使用第一套 UV 绘制叶缘并控制摆动，第二套 UV 保存色阶偏移与贴图取样位置。枝簇侧面互相穿插成冠，局部叶缘使用像素裁切。

## 复现

- 用 Blender 5.2.3 在后台运行 `build_willow.py`，在本目录生成 `qinglan_willow.glb`。树干、枝叶、树冠阴影各一个网格，原点位于地面，主根延伸至地下约 1.04 米。模型无内嵌贴图，树皮与叶簇复用 `assets/textures/pixel/` 里的 `bark.png` 和 `ws_sprig_willow.png`。
- 评审副本用新 GLB 替换同名模型，`willow.gdshader` 放入 `shaders/`，`willow_finish.gd` 和单体渲染脚本 `render_willow.gd` 放入 `scripts/`。重导后可用 `--resolution 1600x900 --script res://scripts/render_willow.gd` 重拍三视图。
- 副本的 `world_v2_builder.gd` 用 `willow_finish.gd` 的 `create(true)` 和 `create(false)` 分别设置 `_willow_sprays` 和 `mat_bark_willow`。在 `world_builder.gd` 中让 `Mat_WillowSprays` 关闭逐叶投影，由 `Willow_CanopyShadowProxy` 单独投影。
- 仅 `Willow_SWBridgehead` 和 `Willow_WestCovePier` 引用该模型。正式接入时还需避免旧脚本 `build_qinglan_grove.py` 重建树种时覆盖新柳树。
