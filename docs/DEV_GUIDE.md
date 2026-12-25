# 开发指南

[项目首页](../README.md) · [美术规范](ART_PIPELINE.md) · [发布与专用服](SERVER_DEPLOY.md)

## 先分清场景和运行时

[启动场景](../scenes/boot.tscn)由 [boot.gd](../scripts/boot.gd) 处理更新并进入 [main.tscn](../scenes/main.tscn)。[main.gd](../scripts/main.gd) 在普通客户端加载 [world_v2.tscn](../scenes/world_v2.tscn)，调用 `build_world()`，再创建角色、镜头、天气和网络等内容。专用服从主脚本提前分流。

**改地图先打开 `world_v2.tscn`。** 编辑器显示已保存节点和材质预览。游戏还会按脚本补充碰撞、河岸草石、灯光和动画。编辑器里暂时看不到的物件，先查运行时创建逻辑，避免重复摆放。

| 要改的内容 | 从哪里入手 |
| --- | --- |
| 山势、河道、路面 | `Terrain3D` 节点和 [青岚地形分区](../assets/terrain_v2/qinglan/)。高度和涂层保存在分区资源中 |
| 岩壁、台面、石阶 | `SteppedCliffTerraces`、`StoneTerracesAndStairs` 和 [曲线石阶](../scripts/curved_stone_stairs.gd) |
| 山顶、镇内、河谷 | `PeakLandmarks`、`QinglanTown`、`ValleyLandmarks`。位置看场景，行为与碰撞看 [V2 世界脚本](../scripts/world_v2_builder.gd) 的 `_bind_v2_*` |
| 树木、灌木、岸边草石 | `HeroTrees`、`VolumetricShrubs`。运行时地被在 `_dress_qinglan_banks()`，移动道路或建筑时留意其避让区域 |
| 天气、镜头、动作 | [天气系统](../scripts/weather_system.gd)、[玩家控制器](../scripts/player_controller.gd)、[角色外观](../scripts/character_appearance.gd) |
| 联机与客户端界面 | [网络与存档](../scripts/network_manager.gd)、[远端角色](../scripts/remote_player.gd)、[设置](../scripts/settings_menu.gd)、[对话](../scripts/wuxia_dialogue_ui.gd) |

`--legacy-world` 进入旧地图，`--v2-greybox` 进入灰盒。[world_builder.gd](../scripts/world_builder.gd) 仍是 V2 的父类，修改共享的材质、贴地或碰撞方法会影响当前地图。

<a id="account-visual"></a>

## 账号外观

[网络管理器](../scripts/network_manager.gd)的 `_visual_id` 按规范化登录名精确匹配 `oshi`，使用 [oshi 基础造型](ART_PIPELINE.md#oshi-base-v1)。改道号不影响匹配，显示映射不改写账号的 `character_id`。未载入账号时也用该造型作为离线预览。其他账号沿用各自角色配置，旧主角 ID 在本机使用第九版原装。

本机登录和读取本地存档时会选择外观。联机时服务端用已有的角色 ID 字段向其他玩家发送外观标识，不公开登录名。远端显示需要服务端和观看方客户端都支持此版本。专用服不加载角色贴图。

## 保护手工编辑

1. **摆放**　优先改场景里的目标节点。保留名称、父组和资源引用，改名时同步查找脚本绑定。未保存的编辑器内容先与磁盘版本区分，不自动重载或覆盖。
2. **地形**　[地形资源](../assets/terrain_v2/terrain_assets.tres)的槽位依次为草地、石铺地、崖岩、土路。涂层引用槽位编号，别随意重排。地形材质看 [terrain_material.tres](../assets/terrain_v2/terrain_material.tres)。
3. **贴地**　树石根据地形与石台实际表面取高，复用 `_sample_ground_point()` 和 `_sample_ground_footprint()`。坡上用多点采样、法线和埋地余量处理边缘，不靠猜高度。
4. **通行**　台阶由平滑斜坡承载，挡墙保持实体碰撞。V2 的 `_build_v2_smooth_stair_ramps()` 识别`StoneTerracesAndStairs` 分组下的两种直梯资源和曲线石阶。新增梯型时同步处理坡道，桥头衔接依靠真实岸坡。

**整图生成会覆盖已有工作。** [场景生成器](../scripts/generate_world_v2_scene.gd) 会写回正式场景，`mcp_build_terrain3d_and_preview()` 会保存地形分区。日常编辑不调用它们。确需重建时，先确认范围并保留场景和分区的可恢复副本。只更新材质预览可用根节点的“刷新编辑器像素材质预览”。

## 本机工具

| 工具 | 位置或用法 |
| --- | --- |
| Godot 4.7.2 · Forward+ | `D:\godot\Godot_v4.7.2-stable_win64_console.exe` |
| Blender 5.2.3 LTS | `D:\Blender\blender.exe`，模型源脚本放在 [blender_assets](../blender_assets/) |
| Godot MCP | [项目配置](../.codex/config.toml)启动 `D:/tools/godot-mcp/server/build/index.js`。Codex 与 Antigravity 轮流使用本机 `6505`，切换时先让原客户端释放端口 |

保留 TAA 和屏幕空间粗糙度限制，3D MSAA 保持关闭。目标硬件为 RTX 4060 Laptop，窗口 1600×900，目标为尽量接近 165 Hz。历史旧地图成绩不能代表 V2。
