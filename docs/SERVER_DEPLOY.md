# 欧世兰德传奇专用服 · 阿里云 Ubuntu 24.04 一键部署指南

> 本指南适用于你的 **阿里云 ECS（Ubuntu 24.04 LTS x86_64）**，公网 IP **`121.199.2.222`**。  
> 专用服走 Godot 4.7.2 原生 `--headless -- --server` 模式，**不加载任何 3D 贴图/模型/着色器/音频**，实测内存仅约 **40~80 MB**、空闲 CPU 接近 **0%**，支持 **2~16 人（可调高）**随时上线同屏逛图、跳跃、御剑飞行、飞剑月牙斩与全服聊天同步。
>
> ⚠️ **重要变更（2026-12-09）**：联机已升级为 **私人预建账号制（关闭公开注册）** + 持久化存档 + 全服聊天。  
> 玩家**不再能用 `Tab` 面板随便填个道号就进服**，必须先由你在服务器上用 `manage_accounts.py` 创建账号（见第四步）。  
> 同一台 ECS 还兼任 **热更新源**（`https://121.199.2.222/oshiland/`），日常发布见 [`DEV_GUIDE.md` 4.5](./DEV_GUIDE.md)。

---

## 第一步：阿里云控制台放行 UDP 7777 端口（必做！）

ENet 联机协议走 **UDP**（不是 TCP）：
1. 登录 **阿里云控制台 → ECS → 安全组 → 配置规则 → 入方向 → 手动添加**；
2. 协议类型：**自定义 UDP**；
3. 端口范围：**`7777/7777`**；
4. 授权对象：**`0.0.0.0/0`**（允许你和朋友从任意公网连入）；
5. 保存生效。（如果服务器内开启了 `ufw`，再执行 `ufw allow 7777/udp`。）

> 热更新走 HTTPS（443），若你要发布更新，还需放行 **TCP 443**。

---

## 第二步：在阿里云 Ubuntu 24.04 安装 Godot 4.7.2 无头程序

SSH 登录你的阿里云服务器后，直接复制执行：

```bash
apt update && apt install -y unzip curl ca-certificates
mkdir -p /opt/xianxia-server
cd /opt/xianxia-server

# 下载 Godot 4.7.2 Linux x86_64 官方二进制
curl -L -o godot.zip "https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip"
unzip -o godot.zip && rm -f godot.zip
chmod +x Godot_v4.7.2-stable_linux.x86_64
```
> 若阿里云直连 GitHub 较慢，可在本地电脑下载 `Godot_v4.7.2-stable_linux.x86_64.zip` 后用 `scp` 传到 `/opt/xianxia-server/`。

---

## 第三步：上传轻量化服务端文件（不含美术资产）

专用服启动时从 `boot.tscn` 进入 `main.tscn`，需要两个场景及全部业务脚本，**完全不需要上传几百 MB 的 `.glb` 和 2K 贴图**！  
在你的 Windows PowerShell 里把精简服务端包传上去（把 `<ECS公网IP>` 换成你的服务器 IP）：

```powershell
# 1. 在本机打一个仅包含项目配置、脚本与两个场景的超轻服务端压缩包
$tmp = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
New-Item -ItemType Directory -Force "$tmp\scenes","$tmp\scripts" | Out-Null
Copy-Item "d:\project\XianxiaHD2D\project.godot" "$tmp\"
Copy-Item "d:\project\XianxiaHD2D\scenes\*.tscn" "$tmp\scenes\"
Copy-Item "d:\project\XianxiaHD2D\scripts\*.gd" "$tmp\scripts\"
Compress-Archive -Path "$tmp\*" -DestinationPath "$env:TEMP\xianxia_srv.zip" -Force

# 2. 上传到阿里云 ECS
scp "$env:TEMP\xianxia_srv.zip" root@<ECS公网IP>:/opt/xianxia-server/
```

回到阿里云 Ubuntu 终端解压并做一次无头类名注册：
```bash
mkdir -p /opt/xianxia-server/app
unzip -o /opt/xianxia-server/xianxia_srv.zip -d /opt/xianxia-server/app
/opt/xianxia-server/Godot_v4.7.2-stable_linux.x86_64 --headless --path /opt/xianxia-server/app --import
```

> 💡 **日常不用手动做这一步**：`deploy/publish_update.ps1` 的第 ⑤ 步会自动同步脚本并重启服务（`-SkipServerSync` 可跳过）。

---

## 第四步：创建玩家账号（必做！关闭公开注册）

服务端**没有注册接口**，账号必须手工预建。把 `deploy/manage_accounts.py` 传到服务器后使用：

```bash
# 上传（在本机 PowerShell 执行一次）
scp d:\project\XianxiaHD2D\deploy\manage_accounts.py root@<ECS公网IP>:/opt/xianxia-server/

# 在服务器上创建账号
python3 /opt/xianxia-server/manage_accounts.py add <username> <password> <道号> [character_id] [orb_color] [role]

# 例：给朋友建号，绑定主角像素包
python3 /opt/xianxia-server/manage_accounts.py add laowang 123456 青云剑子 hero_ws "#66e6ff" player

# 例：还没画专属像素角色，先用灵体光球
python3 /opt/xianxia-server/manage_accounts.py add xiaoli 123456 小李 spirit_orb "#ff9966" player
```

其他账号运维命令：

| 命令 | 作用 |
|---|---|
| `python3 manage_accounts.py list` | 列出全部账号（道号 / character_id / 光球色 / 角色） |
| `python3 manage_accounts.py set-char <username> <character_id> [orb_color]` | 改绑像素角色包或光球色 |
| `python3 manage_accounts.py set-pass <username> <new_password>` | 重置密码 |

- 账号文件：`/opt/xianxia-server/data/accounts/<username>.json`（加盐 SHA-256，**明文密码不落盘**）；
- `character_id` 对应 `assets/sprites/<character_id>/`；设为 `spirit_orb` 或目录不存在 → 渲染为**灵体光球**并套用 `orb_color`；
- 环境变量 `OSHILAND_ACCOUNTS_DIR` 可改账号目录。

---

## 第五步：前台试跑 + 配成 24 小时后台常驻服务

### 先前台试跑验证：
```bash
/opt/xianxia-server/Godot_v4.7.2-stable_linux.x86_64 --headless --path /opt/xianxia-server/app -- --server --port=7777 --max-players=16
```
看到这一行即启动成功：
```text
[SERVER] 欧世兰德传奇专用服已启动 | UDP:7777 | 最大同门:16 | 等待道友连入...
```
按 `Ctrl+C` 停止试跑，改用 `systemd` 后台 24 小时常驻（本仓库已带一份现成的 `deploy/xianxia-server.service`）：

```bash
cat <<'EOF' > /etc/systemd/system/xianxia-server.service
[Unit]
Description=Oshiland Legend (欧世兰德传奇) Dedicated Server (Godot 4.7.2 ENet UDP)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=/opt/xianxia-server
ExecStart=/opt/xianxia-server/Godot_v4.7.2-stable_linux.x86_64 --headless --path /opt/xianxia-server/app -- --server --port=7777 --max-players=16
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now xianxia-server
systemctl status xianxia-server
```

常用运维命令：
- 查看实时玩家进出日志：`journalctl -u xianxia-server -f`
- 重启服务端：`systemctl restart xianxia-server`
- 停止服务端：`systemctl stop xianxia-server`

> 服务端数据目录：账号在 `/opt/xianxia-server/data/accounts/`，聊天历史在 `/opt/xianxia-server/data/chat_history.json`（保留最近 30 条）。`--data-dir=` 只覆盖账号目录，聊天文件路径保持不变。服务端每 10s 自动存一次玩家位置/御剑存档。

---

## 第六步：你和朋友怎么连进去玩？

- **方式 1（游戏内登录，最方便）**：正常打开游戏（`欧世兰德传奇.exe` 会先自动热更），在登录面板填 **账号 / 密码 / 服务器 IP**（默认 `121.199.2.222`，端口 `7777`）。登录后会话令牌自动保存，下次启动免输密码。
- **方式 2（命令行一键直连）**：
  ```powershell
  & "D:\godot\Godot_v4.7.2-stable_win64_console.exe" --path "d:\project\XianxiaHD2D" -- --connect=121.199.2.222:7777 --login=<user>:<pass>
  ```
- **方式 3（无头机器人 E2E 自测）**：起一个 `--bot` 客户端打真实 UDP 链路：
  ```powershell
  & "D:\godot\Godot_v4.7.2-stable_win64_console.exe" --path "d:\project\XianxiaHD2D" --headless -- --bot --connect=121.199.2.222:7777 --login=<user>:<pass>
  ```
- **方式 4（本机双开自测）**：一个窗口起 `--server`，另一个窗口连 `127.0.0.1:7777`（仍需先建账号）。
- **游戏内聊天**：按 **回车** 打字，左下角聊天框自动淡出，同时对方头顶出现 3D 气泡。

### 常见问题
| 现象 | 原因 / 处理 |
|---|---|
| 连不上、超时 | 阿里云安全组没放行 **UDP 7777**；或服务器 `ufw` 未放行 |
| 提示认证失败 | 账号不存在或密码错 —— 用 `manage_accounts.py list` 核对，或 `set-pass` 重置 |
| 朋友看到的你是光球 | 该账号 `character_id` 为 `spirit_orb` 或对应精灵目录不存在 —— `set-char` 改绑即可 |
| 朋友没看到新内容 | 让他完整退出重开 `欧世兰德传奇.exe`，启动时会自动拉增量补丁 |
