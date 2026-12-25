# 欧世兰德传奇

一款以青岚镇和山顶问道亭一带为舞台的 HD-2D 仙侠探索原型。玩家可以沿山阶下到镇里，过桥到河岸，也可以御剑俯瞰走过的路。场景采用真实三维地形，人物使用八向像素序列帧。美术参考《逸剑风云决》。

## 我想看什么

| 想看的内容 | 打开这里 |
| --- | --- |
| 在 Godot 里摆建筑、雕地形 | 用 Godot 4.7.2 打开 [project.godot](project.godot)，再打开 [world_v2.tscn](scenes/world_v2.tscn) |
| 看角色、光照、天气和实际游玩镜头 | 在编辑器按 F5 运行整个项目。只运行地图场景会缺少主场景创建的内容 |
| 找改动入口，了解哪些操作会覆盖手工编辑 | [开发指南](docs/DEV_GUIDE.md) |
| 看画面标准、制作模型或像素角色 | [美术规范](docs/ART_PIPELINE.md) |
| 查看 oshi 的基础造型和穿戴组合 | [角色基线](docs/ART_PIPELINE.md#oshi-base-v1) · [本地试衣间](blender_assets/hero_review/mortal_12/preview.html) |
| 管理账号、更新客户端或专用服 | [发布与专用服](docs/SERVER_DEPLOY.md) |
| 让 Codex 或 Antigravity 接手 | [协作规则](AGENTS.md) |

只想离线逛地图时，可在项目根目录用 PowerShell 启动。默认主角用 WASD 跑步，按住 Ctrl 慢走，空格跳跃，F 切换御剑。

```powershell
& "D:\godot\Godot_v4.7.2-stable_win64_console.exe" --path . -- --offline --no-update
```

## 地图看点

- **桥头与河岸**　柳树、乌篷船、石桥和水车串起两岸。桥头要能看出进镇的路，也要能分辨沿河的小径。
- **青岚镇**　以古樟和灯串为中心，摊位沿通道两侧布置，客栈入口和上山的石阶都应容易找到。
- **山顶**　问道亭与石碑是主要地标。站在广场上能看清角色，御剑升空后仍能辨认山势和行走路线。

以上是设计方向。具体做哪一处，以当次需求为准。
