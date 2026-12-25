# 青岚镇建筑装配

[Blender 合集](qinglan_street.blend) · [制作脚本](build_street.py) · [游戏模型](../../../../assets/models/qinglan/) · [共享模块](../cottage_01/README.md)

合集以客栈为默认显示项。其他建筑共用原点，在大纲视图中先隐藏当前集合，再显示目标集合。进入 Godot 后由 [V2 地图](../../../../scenes/world_v2.tscn) 控制摆放。

| 建筑 | 复用与保留 |
| --- | --- |
| 西坡民居、客栈附楼 | 同一套门墙与窗墙，两栋入口分居左右。台阶碰撞跟随 EntryAnchor 的横向位置 |
| 客栈 | 上下坡面按原建筑曲线适配。外墙和屋顶保留 Cut_ 分组，室内、灯具和独立投影体沿用原结构 |
| 杂货铺、铁匠铺 | 共用瓦面、滴水、屋脊、木料、窗纸与入口铺石，保留货品、炉火和原招牌安装位置 |
| 柴棚、院墙、镇门 | 柴棚采用单坡，院墙使用窄双坡。镇门保留原有曲檐与门洞 |

在项目根目录用本机 Blender 的独立后台进程执行 `blender_assets/market_review/v2_grove/street_01/build_street.py`。脚本读取定色原稿和原有单体 GLB，更新本目录的集合原稿与 `assets/models/qinglan/` 下的八份模型，不修改地图和地形。切勿在有未保存工作的 Blender 窗口内执行，脚本会打开母版文件。
