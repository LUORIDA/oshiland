extends Node
class_name XianxiaNetworkManager

# =========================================================================
# 《欧世兰德传奇》专用服 + 私人账号系统 + 持久化存档 + 全服聊天管理器
# - 私密预建账号制（关闭公开注册），加盐 SHA-256 校验 + 会话令牌自动续登
# - 每个账号独立绑定 character_id（未定制前为灵体光球 spirit_orb + 专属光色）与完整位置/御剑存档
# - 全服聊天（回车打字、左下角仙侠聊天框自动淡出、3D 头顶聊天气泡、最近 30 条历史持久化）
# - 零 preload()：阿里云无头专用服依然 0 美术资源、<55MB 内存！
# =========================================================================
const DEFAULT_SERVER_HOST := "121.199.2.222"
const DEFAULT_PORT := 7777
const DEFAULT_MAX_PLAYERS := 16
const SEND_INTERVAL := 0.04
const RECONNECT_INTERVAL := 5.0
const SERVER_AUTOSAVE_INTERVAL := 10.0
const CLIENT_AUTOSAVE_INTERVAL := 5.0
const CHAT_HISTORY_LIMIT := 30
const CHAT_COOLDOWN_SEC := 0.35
const DEFAULT_SPAWN_POS := Vector3(-12.20, 5.45, -9.80)
const DEFAULT_SPAWN_YAW := deg_to_rad(28.0)
const CONFIG_PATH := "user://multiplayer.cfg"
const DEFAULT_SERVER_ACCOUNTS_DIR := "/opt/xianxia-server/data/accounts"
const DEFAULT_SERVER_CHAT_FILE := "/opt/xianxia-server/data/chat_history.json"

enum NetRole { OFFLINE, DEDICATED_SERVER, LISTEN_SERVER, CLIENT }

var role: NetRole = NetRole.OFFLINE
var is_headless_bot: bool = false
var persistence_enabled: bool = true
var in_instanced_arena: bool = false
var auto_reconnect: bool = false
var is_authenticated: bool = false

var _reconnect_timer: float = 0.0
var _server_save_accum: float = 0.0
var _client_save_accum: float = 0.0
var _last_local_saved_pos: Vector3 = Vector3(9999.0, 9999.0, 9999.0)
var _last_local_saved_flying: bool = false

var server_accounts_dir: String = ""
var server_chat_file: String = ""
var server_chat_history: Array = []

# Client auth & profile state
var saved_host: String = DEFAULT_SERVER_HOST
var saved_port: int = DEFAULT_PORT
var saved_username: String = ""
var saved_session_token: String = ""
var local_username: String = ""
var local_dao_name: String = "欧世剑客"
var local_character_id: String = "hero_yj"
var local_orb_color: String = "#66e6ff"
var local_role_tag: String = "player"
var local_profile_meta: Dictionary = {}

# Pending credentials for active connection attempt
var _pending_login_user: String = ""
var _pending_login_pass: String = ""
var _pending_login_token: String = ""
var _last_auth_error: String = ""

var local_player: CultivatorPlayer = null
var remote_container: Node3D = null
var _settings: CanvasLayer
var dialogue_ui: Node = null
var _settings_button_login: Button
var _settings_button_tab: Button

# Server-side authenticated peers: peer_id -> Dictionary
var server_peers: Dictionary = {}
# Client-side spawned remote visuals: peer_id -> RemoteCultivator
var remote_players: Dictionary = {}

var _send_accum: float = 0.0
var _bot_pos: Vector3 = Vector3(4.2, 0.02, 0.2)
var _bot_yaw: float = DEFAULT_SPAWN_YAW
var _bot_flying: bool = false
var _bot_on_floor: bool = true
var _bot_wframe: int = -1
var _bot_walking: bool = false
var peer_join_events: int = 0
var received_chat_messages: Array = []

# UI Layers (Login Overlay + Bottom-Left World Chat + Tab Account/Settings Panel)
var _ui_layer: CanvasLayer = null

var _login_root: Control = null
var _login_user_edit: LineEdit = null
var _login_pass_edit: LineEdit = null
var _login_btn: Button = null
var _login_status: Label = null

var _chat_root: PanelContainer = null
var _chat_log: RichTextLabel = null
var _chat_input_row: HBoxContainer = null
var _chat_input: LineEdit = null
var _chat_idle_timer: float = 99.0

var _tab_panel: PanelContainer = null
var _tab_acct_label: Label = null
var _name_edit: LineEdit = null
var _new_pass_edit: LineEdit = null
var _ip_edit: LineEdit = null
var _port_edit: LineEdit = null
var _status_label: Label = null
var _save_profile_btn: Button = null
var _logout_btn: Button = null

signal connection_state_changed(status_text: String)
signal remote_roster_changed(count: int)
signal auth_succeeded(info: Dictionary)
signal auth_failed(reason: String)

func _ready() -> void:
	name = "NetworkManager"
	_load_saved_config()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func attach_scene_context(player_node: CultivatorPlayer, world_parent: Node3D) -> void:
	local_player = player_node
	if remote_container == null:
		remote_container = Node3D.new()
		remote_container.name = "RemoteCultivators"
		world_parent.add_child(remote_container)
	if local_player != null:
		if not local_player.flight_state_changed.is_connected(_on_local_flight_changed):
			local_player.flight_state_changed.connect(_on_local_flight_changed)
		if not local_player.sword_attack_triggered.is_connected(_on_local_sword_attack):
			local_player.sword_attack_triggered.connect(_on_local_sword_attack)
		if not local_player.jump_triggered.is_connected(_on_local_jump):
			local_player.jump_triggered.connect(_on_local_jump)
	_build_all_ui()

# =========================================================================
# SERVER STARTUP & CLIENT LOGIN FLOWS
# =========================================================================
func start_dedicated_server(port: int = DEFAULT_PORT, max_players: int = DEFAULT_MAX_PLAYERS, custom_data_dir: String = "") -> Error:
	shutdown_network(true)
	server_accounts_dir = custom_data_dir.strip_edges()
	if server_accounts_dir == "":
		server_accounts_dir = DEFAULT_SERVER_ACCOUNTS_DIR if OS.get_name() == "Linux" else ProjectSettings.globalize_path("user://server_data/accounts")
	server_chat_file = DEFAULT_SERVER_CHAT_FILE if OS.get_name() == "Linux" else ProjectSettings.globalize_path("user://server_data/chat_history.json")
	DirAccess.make_dir_recursive_absolute(server_accounts_dir)
	_load_server_chat_history()

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_players)
	if err != OK:
		printerr("[SERVER] Failed to bind UDP port %d (err=%d)" % [port, err])
		return err
	multiplayer.multiplayer_peer = peer
	role = NetRole.DEDICATED_SERVER
	server_peers.clear()
	print("[SERVER] 欧世兰德传奇专用服已启动 | UDP:%d | 最大同门:%d | 账号目录:%s | 私密预建账号制" % [port, max_players, server_accounts_dir])
	return OK

func start_client_auth_flow(cli_user: String = "", cli_pass: String = "") -> void:
	# 1. Explicit CLI --login=user:pass (for automated tests or power users)
	if cli_user.strip_edges() != "":
		login_with_password(saved_host, saved_port, cli_user, cli_pass)
		return
	# 2. Returning user with saved session_token -> seamless zero-click auto-login!
	if saved_username != "" and saved_session_token != "":
		_set_login_visible(false)
		_connect_for_auth(saved_host, saved_port, saved_username, "", saved_session_token, true)
		return
	# 3. First launch (or after logout) -> show gorgeous Xianxia Login Panel!
	_set_login_visible(true, "请输入服主分配的账号与密码")

func login_with_password(host: String, port: int, username: String, password: String) -> Error:
	var u := _sanitize_username(username)
	if u == "" or password == "":
		_set_login_status("请输入账号和密码", Color(1.0, 0.58, 0.52))
		return ERR_INVALID_PARAMETER
	_set_login_status("正在连接仙界验证身份...", Color(0.76, 0.94, 0.88))
	return _connect_for_auth(host, port, u, password, "", true)

func _connect_for_auth(host: String, port: int, username: String, password: String, token: String, keep_auto: bool) -> Error:
	shutdown_network(false)
	auto_reconnect = keep_auto
	var clean_host := host.strip_edges()
	if clean_host == "":
		clean_host = DEFAULT_SERVER_HOST
	saved_host = clean_host
	saved_port = port
	_pending_login_user = _sanitize_username(username)
	_pending_login_pass = password
	_pending_login_token = token.strip_edges()
	_last_auth_error = ""

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_host, port)
	if err != OK:
		_set_status("连接失败（地址无效或网络异常）")
		_set_login_status("连接服务器失败，请检查网络", Color(1.0, 0.58, 0.52))
		if auto_reconnect:
			_reconnect_timer = RECONNECT_INTERVAL
		return err
	multiplayer.multiplayer_peer = peer
	role = NetRole.CLIENT
	is_authenticated = false
	_set_status("正在连入 %s:%d ..." % [clean_host, port])
	print("[CLIENT] Connecting to %s:%d as account '%s'..." % [clean_host, port, _pending_login_user])
	return OK

func set_instanced_arena(active: bool) -> void:
	in_instanced_arena = active
	if remote_container != null and is_instance_valid(remote_container):
		remote_container.visible = not active

func logout_to_login_screen() -> void:
	if is_authenticated and local_player != null and not in_instanced_arena:
		save_local_player_state()
		if role == NetRole.CLIENT and multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			var st := _capture_local_state_dict()
			_rpc_cs_save_now.rpc_id(1, st["pos"], st["yaw"], st["flying"])
	saved_session_token = ""
	_pending_login_pass = ""
	_pending_login_token = ""
	_save_config()
	shutdown_network(true)
	_toggle_tab_panel(false)
	_close_chat_input()
	_set_login_visible(true, "已退出登录，可切换其他账号")

func shutdown_network(disable_auto_reconnect: bool = true) -> void:
	if _is_server():
		_save_all_online_profiles()
	elif is_authenticated and persistence_enabled and not is_headless_bot and not in_instanced_arena and local_player != null:
		save_local_player_state()
		if role == NetRole.CLIENT and multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			var st := _capture_local_state_dict()
			_rpc_cs_save_now.rpc_id(1, st["pos"], st["yaw"], st["flying"])
	if disable_auto_reconnect:
		auto_reconnect = false
		_reconnect_timer = 0.0
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	role = NetRole.OFFLINE
	is_authenticated = false
	server_peers.clear()
	for pid in remote_players.keys():
		var rp = remote_players[pid]
		if is_instance_valid(rp):
			rp.queue_free()
	remote_players.clear()
	_set_status("未连入服务器")
	remote_roster_changed.emit(0)

func _exit_tree() -> void:
	if _is_server():
		_save_all_online_profiles()
	elif is_authenticated and persistence_enabled and not is_headless_bot and not in_instanced_arena and local_player != null:
		save_local_player_state()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _is_server():
			_save_all_online_profiles()
		elif is_authenticated and persistence_enabled and not is_headless_bot and not in_instanced_arena and local_player != null:
			save_local_player_state()
			if role == NetRole.CLIENT and multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				var st := _capture_local_state_dict()
				_rpc_cs_save_now.rpc_id(1, st["pos"], st["yaw"], st["flying"])

# =========================================================================
# BOT HELPERS (for automated live E2E verification!)
# =========================================================================
func set_bot_state(pos: Vector3, yaw: float, flying: bool, on_floor: bool, wframe: int, walking: bool) -> void:
	_bot_pos = pos
	_bot_yaw = yaw
	_bot_flying = flying
	_bot_on_floor = on_floor
	_bot_wframe = wframe
	_bot_walking = walking

func send_bot_sword_attack() -> void:
	if is_authenticated and role == NetRole.CLIENT and multiplayer.multiplayer_peer != null:
		_rpc_cs_sword_attack.rpc_id(1, _bot_pos + Vector3(0.0, 1.05, 0.0), _bot_yaw)

func send_bot_flight_toggle(flying: bool) -> void:
	_bot_flying = flying
	if is_authenticated and role == NetRole.CLIENT and multiplayer.multiplayer_peer != null:
		_rpc_cs_flight_toggle.rpc_id(1, flying)

func send_bot_chat(msg: String) -> void:
	if is_authenticated and role == NetRole.CLIENT and multiplayer.multiplayer_peer != null:
		_rpc_cs_chat.rpc_id(1, msg)

# =========================================================================
# TICK: AUTOSAVE, RECONNECT, 25Hz SYNC & CHAT FADE
# =========================================================================
func _process(delta: float) -> void:
	if _chat_root != null and _chat_root.visible:
		if _is_chat_input_open():
			_chat_idle_timer = 0.0
			_chat_root.modulate.a = lerpf(_chat_root.modulate.a, 1.0, delta * 10.0)
		else:
			_chat_idle_timer += delta
			var target_a := 0.96 if _chat_idle_timer < 9.0 else 0.18
			_chat_root.modulate.a = lerpf(_chat_root.modulate.a, target_a, delta * 3.5)

func _physics_process(delta: float) -> void:
	if _is_server():
		_server_save_accum += delta
		if _server_save_accum >= SERVER_AUTOSAVE_INTERVAL:
			_server_save_accum = 0.0
			_save_dirty_online_profiles()
	if role == NetRole.DEDICATED_SERVER:
		return

	if is_authenticated and persistence_enabled and not is_headless_bot and not in_instanced_arena and local_player != null:
		_client_save_accum += delta
		if _client_save_accum >= CLIENT_AUTOSAVE_INTERVAL:
			_client_save_accum = 0.0
			if local_player.global_position.distance_to(_last_local_saved_pos) > 0.15 or local_player.is_flying != _last_local_saved_flying:
				save_local_player_state()

	if role == NetRole.OFFLINE:
		if auto_reconnect and not is_headless_bot and saved_username != "" and saved_session_token != "":
			_reconnect_timer -= delta
			if _reconnect_timer <= 0.0:
				_reconnect_timer = RECONNECT_INTERVAL
				_connect_for_auth(saved_host, saved_port, saved_username, "", saved_session_token, true)
		return

	if not is_authenticated or multiplayer.multiplayer_peer == null or in_instanced_arena:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return

	_send_accum += delta
	if _send_accum < SEND_INTERVAL:
		return
	_send_accum = 0.0

	var st := _capture_local_state_dict()
	if role == NetRole.CLIENT:
		_rpc_cs_state.rpc_id(1, st["pos"], st["yaw"], st["flying"], st["on_floor"], st["wframe"], st["walking"])

func _capture_local_state_dict() -> Dictionary:
	if is_headless_bot or local_player == null:
		return {
			"name": local_dao_name,
			"pos": _bot_pos,
			"yaw": _bot_yaw,
			"flying": _bot_flying,
			"on_floor": _bot_on_floor,
			"wframe": _bot_wframe,
			"walking": _bot_walking,
		}
	var hspeed := Vector2(local_player.velocity.x, local_player.velocity.z).length()
	return {
		"name": local_dao_name,
		"pos": local_player.global_position,
		"yaw": local_player.hero_yaw,
		"flying": local_player.is_flying,
		"on_floor": local_player.is_on_floor(),
		"wframe": local_player.network_walk_frame(),
		"walking": (not local_player.is_flying and local_player.is_on_floor() and hspeed > 0.35),
	}

# =========================================================================
# CONNECTION LIFECYCLE CALLBACKS
# =========================================================================
# 仅为显示选择基础外观，账号存档仍保留原 character_id。
func _visual_id(username: String, cid: String) -> String:
	return "oshi_base_v1" if username == "oshi" else cid

func _on_peer_connected(id: int) -> void:
	if _is_server():
		print("[SERVER] Peer %d socket connected (awaiting login)..." % id)

func _on_peer_disconnected(id: int) -> void:
	if _is_server():
		if server_peers.has(id):
			var entry: Dictionary = server_peers[id]
			var left_name := str(entry.get("name", "道友"))
			var left_user := str(entry.get("username", ""))
			_save_peer_entry(entry)
			server_peers.erase(id)
			for pid in server_peers.keys():
				if pid != 1:
					_rpc_sc_peer_left.rpc_id(pid, id)
			_broadcast_system_chat("· %s 化光离去 ·" % left_name)
			print("[SERVER] Account '%s' (%s | peer=%d) left & saved | online=%d" % [left_user, left_name, id, server_peers.size()])
	else:
		_despawn_remote(id)

func _on_connected_to_server() -> void:
	if _pending_login_pass != "":
		_rpc_cs_auth_password.rpc_id(1, _pending_login_user, _pending_login_pass)
	elif _pending_login_token != "":
		_rpc_cs_auth_token.rpc_id(1, _pending_login_user, _pending_login_token)
	else:
		_set_login_visible(true, "请输入账号和密码登录")

func _on_connection_failed() -> void:
	var had_token := (saved_username != "" and saved_session_token != "")
	var retry := auto_reconnect and had_token
	shutdown_network(false)
	if retry:
		_reconnect_timer = RECONNECT_INTERVAL
		_set_status("暂未连上服务器，后台自动重连中...")
	else:
		_set_login_visible(true, "无法连接到 %s:%d，请确认网络或服务端状态" % [saved_host, saved_port], Color(1.0, 0.58, 0.52))
	print("[CLIENT] Connection failed to %s:%d" % [saved_host, saved_port])

func _on_server_disconnected() -> void:
	var had_token := (saved_username != "" and saved_session_token != "")
	var retry := auto_reconnect and had_token
	shutdown_network(false)
	if retry:
		_reconnect_timer = RECONNECT_INTERVAL
		_set_status("与仙界断开，后台自动重连中...")
		_append_chat_line("", "#8cd6c4", "与服务器断开连接，正在自动重连...", _hhmm_now(), true)
	else:
		_set_login_visible(true, "与服务器断开连接，请重新登录", Color(1.0, 0.78, 0.45))
	print("[CLIENT] Disconnected from server")

# =========================================================================
# LOCAL ACTION FORWARDING
# =========================================================================
func _on_local_flight_changed(flying: bool) -> void:
	if is_authenticated and role == NetRole.CLIENT:
		_rpc_cs_flight_toggle.rpc_id(1, flying)

func _on_local_sword_attack(origin: Vector3, yaw: float) -> void:
	if is_authenticated and role == NetRole.CLIENT:
		_rpc_cs_sword_attack.rpc_id(1, origin, yaw)

func _on_local_jump() -> void:
	if is_authenticated and role == NetRole.CLIENT:
		_rpc_cs_jump.rpc_id(1)

# =========================================================================
# RPC PROTOCOL (Server Authoritative Private Accounts + Sync + Chat)
# =========================================================================
@rpc("any_peer", "call_remote", "reliable")
func _rpc_cs_auth_password(username: String, password: String) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var clean_user := _sanitize_username(username)
	if clean_user == "":
		_rpc_sc_auth_err.rpc_id(sender, "账号格式无效")
		return
	var acct := _load_account(clean_user)
	if acct.is_empty():
		_rpc_sc_auth_err.rpc_id(sender, "账号「%s」未开通，请联系服主创建" % clean_user)
		return
	var salt := str(acct.get("password_salt", ""))
	var expected_hash := str(acct.get("password_hash", "")).to_lower()
	var actual_hash := _sha256_str(salt + ":" + password)
	if expected_hash == "" or actual_hash != expected_hash:
		_rpc_sc_auth_err.rpc_id(sender, "密码错误，请重新输入")
		return
	# Issue fresh persistent session token on password login
	acct["session_token"] = _generate_hex_token(16)
	_complete_server_login(sender, acct)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cs_auth_token(username: String, token: String) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var clean_user := _sanitize_username(username)
	var clean_tok := token.strip_edges().to_lower()
	if clean_user == "" or clean_tok == "":
		_rpc_sc_auth_err.rpc_id(sender, "登录状态已过期，请重新输入密码")
		return
	var acct := _load_account(clean_user)
	if acct.is_empty():
		_rpc_sc_auth_err.rpc_id(sender, "账号不存在，请重新登录")
		return
	if str(acct.get("session_token", "")).to_lower() != clean_tok:
		_rpc_sc_auth_err.rpc_id(sender, "登录状态已失效，请重新输入密码")
		return
	_complete_server_login(sender, acct)

func _complete_server_login(sender: int, acct: Dictionary) -> void:
	var uname := str(acct.get("username", ""))
	# Kick any existing stale session of the same account cleanly (saves its latest position first!)
	for existing_pid in server_peers.keys():
		var ex: Dictionary = server_peers[existing_pid]
		if str(ex.get("username", "")) == uname and existing_pid != sender:
			_save_peer_entry(ex)
			acct = _load_account(uname)
			_rpc_sc_kicked.rpc_id(existing_pid, "你的账号已在别处登录")
			server_peers.erase(existing_pid)
			for other_pid in server_peers.keys():
				if other_pid != 1:
					_rpc_sc_peer_left.rpc_id(other_pid, existing_pid)
			break

	var display_name := _sanitize_name(str(acct.get("display_name", uname)))
	var char_id := str(acct.get("character_id", "spirit_orb")).strip_edges()
	if char_id == "":
		char_id = "spirit_orb"
	var orb_col := str(acct.get("orb_color", "#66e6ff")).strip_edges()
	var role_tag := str(acct.get("role", "player"))

	var pos := DEFAULT_SPAWN_POS
	var restored := false
	var sp = acct.get("pos", [])
	if typeof(sp) == TYPE_ARRAY and sp.size() == 3:
		pos = _clamp_world_pos(Vector3(float(sp[0]), float(sp[1]), float(sp[2])))
		restored = true
	var yaw := float(acct.get("yaw", DEFAULT_SPAWN_YAW))
	var flying := bool(acct.get("flying", false))
	if pos.y < -12.0:
		flying = true
		pos.y = maxf(pos.y, -4.0)

	var now_unix := int(Time.get_unix_time_from_system())
	var now_str := Time.get_datetime_string_from_system(false, true)
	var entry := {
		"username": uname,
		"name": display_name,
		"role": role_tag,
		"character_id": char_id,
		"orb_color": orb_col,
		"password_salt": str(acct.get("password_salt", "")),
		"password_hash": str(acct.get("password_hash", "")),
		"session_token": str(acct.get("session_token", "")),
		"pos": pos,
		"yaw": yaw,
		"flying": flying,
		"on_floor": not flying,
		"wframe": -1,
		"walking": false,
		"realm": str(acct.get("realm", "炼气一层")),
		"xp": int(acct.get("xp", 0)),
		"spirit_stones": int(acct.get("spirit_stones", 0)),
		"play_seconds": int(acct.get("play_seconds", 0)),
		"session_start_unix": now_unix,
		"first_seen": str(acct.get("first_seen", now_str)),
		"last_chat_ms": 0,
		"dirty": true,
	}

	# 1. Send authenticated profile + saved transform + recent chat history back to client!
	var info := {
		"username": uname,
		"display_name": display_name,
		"role": role_tag,
		"character_id": char_id,
		"orb_color": orb_col,
		"session_token": entry["session_token"],
		"pos": [pos.x, pos.y, pos.z],
		"yaw": yaw,
		"flying": flying,
		"restored": restored,
		"realm": entry["realm"],
		"xp": entry["xp"],
		"spirit_stones": entry["spirit_stones"],
		"play_seconds": entry["play_seconds"],
		"chat_history": server_chat_history.slice(maxi(0, server_chat_history.size() - 20)),
	}
	_rpc_sc_auth_ok.rpc_id(sender, info)

	# 2. Send all currently online friends to the new joiner
	for existing_id in server_peers.keys():
		if existing_id == sender:
			continue
		var ex: Dictionary = server_peers[existing_id]
		var visual := _visual_id(ex["username"], ex["character_id"])
		_rpc_sc_peer_joined.rpc_id(sender, existing_id, ex["name"], ex["pos"], ex["yaw"], ex["flying"], visual, ex["orb_color"])

	# 3. Register joiner, persist session token, and announce to everyone else!
	server_peers[sender] = entry
	_save_peer_entry(entry)
	for other_id in server_peers.keys():
		if other_id == sender:
			continue
		if other_id != 1:
			_rpc_sc_peer_joined.rpc_id(other_id, sender, display_name, pos, yaw, flying, _visual_id(uname, char_id), orb_col)

	_broadcast_system_chat("· %s 踏剑而来 ·" % display_name)
	print("[SERVER] Account '%s' (%s | char=%s) logged in peer=%d at %s | online=%d" % [uname, display_name, char_id, sender, str(pos), server_peers.size()])

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_cs_state(pos: Vector3, yaw: float, flying: bool, on_floor: bool, wframe: int, walking: bool) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not server_peers.has(sender):
		return
	var clean_pos := _clamp_world_pos(pos)
	var st: Dictionary = server_peers[sender]
	if (st["pos"] as Vector3).distance_to(clean_pos) > 0.05 or bool(st["flying"]) != flying:
		st["dirty"] = true
	st["pos"] = clean_pos
	st["yaw"] = yaw
	st["flying"] = flying
	st["on_floor"] = on_floor
	# oshi 在原有步态帧之后附带两组跳跃帧，保持 RPC 参数不变。
	st["wframe"] = clampi(wframe, -1, 47 if st["username"] == "oshi" else 5)
	st["walking"] = walking

	for other_id in server_peers.keys():
		if other_id != sender and other_id != 1:
			_rpc_sc_peer_state.rpc_id(other_id, sender, clean_pos, yaw, flying, on_floor, st["wframe"], walking)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cs_sword_attack(origin: Vector3, yaw: float) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not server_peers.has(sender):
		return
	var clean_org := _clamp_world_pos(origin)
	for other_id in server_peers.keys():
		if other_id != sender and other_id != 1:
			_rpc_sc_sword_attack.rpc_id(other_id, sender, clean_org, yaw)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cs_jump() -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not server_peers.has(sender):
		return
	for other_id in server_peers.keys():
		if other_id != sender and other_id != 1:
			_rpc_sc_jump.rpc_id(other_id, sender)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cs_flight_toggle(flying: bool) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not server_peers.has(sender):
		return
	server_peers[sender]["flying"] = flying
	server_peers[sender]["dirty"] = true
	for other_id in server_peers.keys():
		if other_id != sender and other_id != 1:
			_rpc_sc_flight_toggle.rpc_id(other_id, sender, flying)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cs_save_now(pos: Vector3, yaw: float, flying: bool) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not server_peers.has(sender):
		return
	var st: Dictionary = server_peers[sender]
	st["pos"] = _clamp_world_pos(pos)
	st["yaw"] = yaw
	st["flying"] = flying
	st["dirty"] = true
	_save_peer_entry(st)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cs_chat(raw_text: String) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not server_peers.has(sender):
		return
	var st: Dictionary = server_peers[sender]
	var now_ms := Time.get_ticks_msec()
	if now_ms - int(st.get("last_chat_ms", 0)) < int(CHAT_COOLDOWN_SEC * 1000.0):
		return
	var msg := raw_text.strip_edges().replace("\r", " ").replace("\n", " ")
	if msg == "":
		return
	if msg.length() > 120:
		msg = msg.substr(0, 120)
	st["last_chat_ms"] = now_ms

	var sender_name := str(st.get("name", "道友"))
	var color_hex := str(st.get("orb_color", "#9ee8dc"))
	var hhmm := _hhmm_now()
	var rec := {
		"sender": sender_name,
		"color": color_hex,
		"text": msg,
		"time": hhmm,
		"system": false,
	}
	server_chat_history.append(rec)
	if server_chat_history.size() > CHAT_HISTORY_LIMIT:
		server_chat_history.pop_front()
	_save_server_chat_history()

	for pid in server_peers.keys():
		if pid != 1:
			_rpc_sc_chat.rpc_id(pid, sender, sender_name, color_hex, msg, hhmm, false)
	print("[CHAT] [%s] %s(%s): %s" % [hhmm, sender_name, str(st.get("username", "")), msg])

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cs_update_profile(new_dao_name: String, new_password: String) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not server_peers.has(sender):
		return
	var st: Dictionary = server_peers[sender]
	var clean_name := _sanitize_name(new_dao_name)
	var changed_name := (clean_name != str(st.get("name", "")))
	st["name"] = clean_name
	var changed_pass := false
	var pw := new_password.strip_edges()
	if pw.length() >= 4:
		var new_salt := _generate_hex_token(8)
		st["password_salt"] = new_salt
		st["password_hash"] = _sha256_str(new_salt + ":" + pw)
		changed_pass = true
	st["dirty"] = true
	_save_peer_entry(st)

	for pid in server_peers.keys():
		if pid != 1:
			var cid := str(st["character_id"])
			if pid != sender:
				cid = _visual_id(st["username"], cid)
			_rpc_sc_peer_profile_updated.rpc_id(pid, sender, clean_name, cid, str(st["orb_color"]))
	var notice := "资料已保存"
	if changed_name and changed_pass:
		notice = "道号与密码均已更新"
	elif changed_pass:
		notice = "密码已更新（下次登录生效）"
	elif changed_name:
		notice = "道号已更新为「%s」" % clean_name
	_rpc_sc_profile_saved.rpc_id(sender, clean_name, notice)

func _broadcast_system_chat(text: String) -> void:
	var hhmm := _hhmm_now()
	for pid in server_peers.keys():
		if pid != 1:
			_rpc_sc_chat.rpc_id(pid, 0, "", "#8cd6c4", text, hhmm, true)

# =========================================================================
# SERVER -> CLIENT RPCs
# =========================================================================
@rpc("authority", "call_remote", "reliable")
func _rpc_sc_auth_ok(info: Dictionary) -> void:
	is_authenticated = true
	local_username = str(info.get("username", ""))
	local_dao_name = str(info.get("display_name", local_username))
	local_character_id = str(info.get("character_id", "spirit_orb"))
	local_orb_color = str(info.get("orb_color", "#66e6ff"))
	local_role_tag = str(info.get("role", "player"))
	local_profile_meta = info

	saved_username = local_username
	saved_session_token = str(info.get("session_token", ""))
	_pending_login_pass = ""
	_pending_login_token = saved_session_token
	if not is_headless_bot:
		_save_config()

	var sp = info.get("pos", [DEFAULT_SPAWN_POS.x, DEFAULT_SPAWN_POS.y, DEFAULT_SPAWN_POS.z])
	var pos := DEFAULT_SPAWN_POS
	if typeof(sp) == TYPE_ARRAY and sp.size() == 3:
		pos = _clamp_world_pos(Vector3(float(sp[0]), float(sp[1]), float(sp[2])))
	var yaw := float(info.get("yaw", DEFAULT_SPAWN_YAW))
	var flying := bool(info.get("flying", false))

	if is_headless_bot:
		_bot_pos = pos
		_bot_yaw = yaw
		_bot_flying = flying
		print("[BOT] Auth OK account='%s' name='%s' char=%s pos=%s flying=%s" % [local_username, local_dao_name, local_character_id, str(pos), str(flying)])
		auth_succeeded.emit(info)
		return

	_set_login_visible(false)
	if local_player != null:
		local_player.set_character_appearance(_visual_id(local_username, local_character_id), local_orb_color)
		if bool(info.get("restored", false)):
			local_player.apply_saved_transform(pos, yaw, flying)
		save_local_player_state()

	_update_tab_account_info()
	_set_status("已登录 %s · 在线 %d 人" % [local_dao_name, remote_players.size() + 1])

	if _chat_root != null:
		_chat_root.visible = true
	if _chat_log != null:
		_chat_log.clear()
		var hist: Array = info.get("chat_history", [])
		for h in hist:
			if typeof(h) == TYPE_DICTIONARY:
				_append_chat_line(str(h.get("sender", "")), str(h.get("color", "#9ee8dc")), str(h.get("text", "")), str(h.get("time", "")), bool(h.get("system", false)))
		_append_chat_line("", "#e6cc7a", "欢迎归来，%s！按 Enter 聊天 · 按 Tab 改道号/切号/回峰顶" % local_dao_name, _hhmm_now(), true)

	print("[CLIENT] Auth OK! account=%s name=%s char=%s orb=%s pos=%s" % [local_username, local_dao_name, local_character_id, local_orb_color, str(pos)])
	auth_succeeded.emit(info)

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_auth_err(reason: String) -> void:
	_last_auth_error = reason
	is_authenticated = false
	saved_session_token = ""
	_pending_login_pass = ""
	_pending_login_token = ""
	if not is_headless_bot:
		_save_config()
	shutdown_network(true)
	_set_login_visible(true, reason, Color(1.0, 0.56, 0.50))
	print("[CLIENT] Auth failed: %s" % reason)
	auth_failed.emit(reason)

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_kicked(reason: String) -> void:
	is_authenticated = false
	saved_session_token = ""
	if not is_headless_bot:
		_save_config()
	shutdown_network(true)
	_set_login_visible(true, reason, Color(1.0, 0.72, 0.42))
	print("[CLIENT] Kicked: %s" % reason)

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_peer_joined(peer_id: int, dao_name: String, pos: Vector3, yaw: float, flying: bool, char_id: String, orb_col: String) -> void:
	peer_join_events += 1
	_spawn_or_update_remote(peer_id, dao_name, pos, yaw, flying, char_id, orb_col)
	_set_status("已登录 %s · 在线 %d 人" % [local_dao_name, remote_players.size() + 1])
	print("[CLIENT] Remote peer joined: id=%d name='%s' char=%s orb=%s pos=%s" % [peer_id, dao_name, char_id, orb_col, str(pos)])

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_peer_left(peer_id: int) -> void:
	_despawn_remote(peer_id)
	_set_status("已登录 %s · 在线 %d 人" % [local_dao_name, remote_players.size() + 1])
	print("[CLIENT] Remote peer left: id=%d" % peer_id)

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sc_peer_state(peer_id: int, pos: Vector3, yaw: float, flying: bool, on_floor: bool, wframe: int, walking: bool) -> void:
	if is_headless_bot:
		return
	if remote_players.has(peer_id):
		(remote_players[peer_id] as RemoteCultivator).apply_network_state(pos, yaw, flying, on_floor, wframe, walking)

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_sword_attack(peer_id: int, origin: Vector3, yaw: float) -> void:
	if is_headless_bot:
		return
	if remote_players.has(peer_id):
		(remote_players[peer_id] as RemoteCultivator).trigger_remote_sword_attack(origin, yaw)

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_jump(_peer_id: int) -> void:
	# Preserve the RPC signature for existing peers. Movement snapshots carry the jump.
	pass

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_flight_toggle(peer_id: int, flying: bool) -> void:
	if is_headless_bot:
		return
	if remote_players.has(peer_id):
		(remote_players[peer_id] as RemoteCultivator).trigger_remote_flight(flying)

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_chat(sender_peer_id: int, sender_name: String, color_hex: String, text: String, hhmm: String, is_system: bool) -> void:
	received_chat_messages.append({"peer": sender_peer_id, "sender": sender_name, "text": text, "time": hhmm, "system": is_system})
	if is_headless_bot:
		if not is_system:
			print("[BOT_CHAT] [%s] %s: %s" % [hhmm, sender_name, text])
		return
	_append_chat_line(sender_name, color_hex, text, hhmm, is_system)
	if not is_system:
		var my_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else -1
		if sender_peer_id == my_id and local_player != null:
			local_player.show_chat_bubble(text)
		elif remote_players.has(sender_peer_id) and is_instance_valid(remote_players[sender_peer_id]):
			(remote_players[sender_peer_id] as RemoteCultivator).show_chat_bubble(text)

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_peer_profile_updated(peer_id: int, new_name: String, char_id: String, orb_col: String) -> void:
	var my_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else -1
	if peer_id == my_id:
		local_dao_name = new_name
		local_character_id = char_id
		local_orb_color = orb_col
		if local_player != null:
			local_player.set_character_appearance(_visual_id(local_username, char_id), orb_col)
		_update_tab_account_info()
	elif remote_players.has(peer_id) and is_instance_valid(remote_players[peer_id]):
		var rp := remote_players[peer_id] as RemoteCultivator
		rp.set_display_name(new_name)
		rp.set_character_appearance(char_id, orb_col)

@rpc("authority", "call_remote", "reliable")
func _rpc_sc_profile_saved(new_name: String, notice: String) -> void:
	local_dao_name = new_name
	_set_status(notice)
	if _new_pass_edit != null:
		_new_pass_edit.text = ""
	_append_chat_line("", "#e6cc7a", notice, _hhmm_now(), true)

# =========================================================================
# REMOTE VISUAL SPAWN / CLEANUP HELPERS
# =========================================================================
func _spawn_or_update_remote(peer_id: int, dao_name: String, pos: Vector3, yaw: float, flying: bool, char_id: String, orb_col: String) -> void:
	if is_headless_bot or remote_container == null:
		return
	if remote_players.has(peer_id) and is_instance_valid(remote_players[peer_id]):
		var ex := remote_players[peer_id] as RemoteCultivator
		ex.set_display_name(dao_name)
		ex.set_character_appearance(char_id, orb_col)
		ex.apply_network_state(pos, yaw, flying, not flying, -1, false)
		return
	var rp := RemoteCultivator.new()
	rp.name = "RemotePeer_%d" % peer_id
	rp.setup(peer_id, dao_name, pos, yaw, char_id, orb_col)
	rp.is_flying = flying
	remote_container.add_child(rp)
	remote_players[peer_id] = rp
	remote_roster_changed.emit(remote_players.size())

func _despawn_remote(peer_id: int) -> void:
	if remote_players.has(peer_id):
		var rp = remote_players[peer_id]
		if is_instance_valid(rp):
			rp.queue_free()
		remote_players.erase(peer_id)
		remote_roster_changed.emit(remote_players.size())

func _is_server() -> bool:
	return role == NetRole.DEDICATED_SERVER or role == NetRole.LISTEN_SERVER

func _sanitize_name(raw: String) -> String:
	var s := raw.strip_edges().replace("\n", "").replace("\r", "")
	if s.length() > 14:
		s = s.substr(0, 14)
	return s if s != "" else "欧世道友"

func _sanitize_username(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	var out := ""
	for i in range(mini(s.length(), 28)):
		var ch := s.unicode_at(i)
		var ok := (ch >= 97 and ch <= 122) or (ch >= 48 and ch <= 57) or ch == 95 or ch == 45
		if ok:
			out += char(ch)
	return out

func _clamp_world_pos(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -120.0, 120.0), clampf(p.y, -30.0, 120.0), clampf(p.z, -120.0, 140.0))

func _sha256_str(text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return ctx.finish().hex_encode().to_lower()

func _generate_hex_token(n_bytes: int) -> String:
	var cr := Crypto.new()
	return cr.generate_random_bytes(n_bytes).hex_encode().to_lower()

func _hhmm_now() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%02d:%02d" % [int(d["hour"]), int(d["minute"])]

# =========================================================================
# INPUT HANDLING: ENTER (CHAT), TAB (ACCOUNT PANEL), ESC (CLOSE)
# =========================================================================
func _input(event: InputEvent) -> void:
	if role == NetRole.DEDICATED_SERVER or is_headless_bot or _ui_layer == null:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var kc: Key = (event as InputEventKey).keycode

	if _is_dialogue_open():
		return

	if _settings and _settings.visible:
		if kc == KEY_ESCAPE:
			_settings.hide()
			get_viewport().set_input_as_handled()
		return
	if kc == KEY_ESCAPE and _settings and not _is_chat_input_open() and not _is_tab_visible():
		_settings.show()
		get_viewport().set_input_as_handled()
		return

	# When Login Overlay is open, block Tab/Chat hotkeys (Enter handled by LineEdits)
	if _is_login_visible():
		if kc == KEY_TAB:
			get_viewport().set_input_as_handled()
		return

	if kc == KEY_ESCAPE:
		if _is_chat_input_open():
			_close_chat_input()
			get_viewport().set_input_as_handled()
		elif _is_tab_visible():
			_toggle_tab_panel(false)
			get_viewport().set_input_as_handled()
	elif kc == KEY_TAB:
		if _is_chat_input_open():
			_close_chat_input()
		_toggle_tab_panel(not _is_tab_visible())
		get_viewport().set_input_as_handled()
	elif (kc == KEY_ENTER or kc == KEY_KP_ENTER):
		if _is_tab_visible():
			return
		if not _is_chat_input_open() and is_authenticated:
			_open_chat_input()
			get_viewport().set_input_as_handled()

func _is_login_visible() -> bool:
	return _login_root != null and _login_root.visible

func _is_tab_visible() -> bool:
	return _tab_panel != null and _tab_panel.visible

func _is_chat_input_open() -> bool:
	return _chat_input_row != null and _chat_input_row.visible

func _is_dialogue_open() -> bool:
	return dialogue_ui != null and dialogue_ui.has_method("is_dialogue_open") and bool(dialogue_ui.is_dialogue_open())

func _refresh_input_block() -> void:
	if local_player != null:
		local_player.ui_input_blocked = (
			_is_login_visible()
			or _is_tab_visible()
			or _is_chat_input_open()
			or _is_dialogue_open()
			or (_settings != null and _settings.visible)
		)

func _set_login_visible(show_ui: bool, status_msg: String = "", status_col: Color = Color(0.76, 0.90, 0.86)) -> void:
	if _login_root == null:
		return
	_login_root.visible = show_ui
	if show_ui:
		if _login_user_edit != null and _login_user_edit.text == "" and saved_username != "":
			_login_user_edit.text = saved_username
		if status_msg != "":
			_set_login_status(status_msg, status_col)
		if _login_user_edit != null and _login_user_edit.text == "":
			_login_user_edit.grab_focus()
		elif _login_pass_edit != null:
			_login_pass_edit.grab_focus()
	else:
		var f := get_viewport().gui_get_focus_owner()
		if f != null:
			f.release_focus()
	_refresh_input_block()

func _set_login_status(msg: String, col: Color = Color(0.76, 0.90, 0.86)) -> void:
	if _login_status != null:
		_login_status.text = msg
		_login_status.add_theme_color_override("font_color", col)

func _toggle_tab_panel(show_panel: bool) -> void:
	if _tab_panel == null:
		return
	_tab_panel.visible = show_panel
	if show_panel:
		_update_tab_account_info()
		if _name_edit != null:
			_name_edit.text = local_dao_name
	else:
		var f := get_viewport().gui_get_focus_owner()
		if f != null:
			f.release_focus()
	_refresh_input_block()

func _open_chat_input() -> void:
	if _chat_root == null or _chat_input_row == null or _chat_input == null:
		return
	_chat_root.visible = true
	_chat_input_row.visible = true
	_chat_idle_timer = 0.0
	_chat_root.modulate.a = 1.0
	_chat_input.text = ""
	_chat_input.grab_focus()
	_refresh_input_block()

func _close_chat_input() -> void:
	if _chat_input_row == null or _chat_input == null:
		return
	_chat_input_row.visible = false
	_chat_input.text = ""
	var f := get_viewport().gui_get_focus_owner()
	if f != null:
		f.release_focus()
	_refresh_input_block()

func _submit_chat_input(txt: String) -> void:
	var msg := txt.strip_edges()
	_close_chat_input()
	if msg != "" and is_authenticated and role == NetRole.CLIENT:
		_rpc_cs_chat.rpc_id(1, msg)

func _append_chat_line(sender: String, color_hex: String, text: String, hhmm: String, is_system: bool) -> void:
	if _chat_log == null:
		return
	_chat_idle_timer = 0.0
	if _chat_root != null:
		_chat_root.visible = true
		_chat_root.modulate.a = 1.0
	var safe_txt := text.replace("[", "[lb]")
	var safe_sender := sender.replace("[", "[lb]")
	var col := color_hex if Color.html_is_valid(color_hex) else "#8ee8d8"
	if is_system:
		_chat_log.append_text("[color=#99b8b0][i][%s] %s[/i][/color]\n" % [hhmm, safe_txt])
	else:
		_chat_log.append_text("[color=#9ab2aa][%s][/color] [color=%s][b]%s[/b][/color]: [color=#f5f3ea]%s[/color]\n" % [hhmm, col, safe_sender, safe_txt])

# =========================================================================
# BUILD XIANXIA UI: LOGIN OVERLAY + CHAT BOX + TAB ACCOUNT PANEL
# =========================================================================
func install_settings() -> void:
	# Avoid a global menu class dependency in dedicated server builds.
	var menu_script := load("res://scripts/settings_menu.gd") as GDScript
	if menu_script == null or not menu_script.can_instantiate():
		push_error("Client settings menu unavailable")
		return
	_settings = menu_script.new()
	add_child(_settings)
	_settings.setup(local_player)
	_settings.visibility_changed.connect(func():
		_ui_layer.visible = not _settings.visible
		local_player.rotating_cam = false
		local_player.jump_buffer_timer = 0.0
		_refresh_input_block()
	)
	for button in [_settings_button_login, _settings_button_tab]:
		button.pressed.connect(_settings.show)
		button.show()

func _build_all_ui() -> void:
	if _ui_layer != null or is_headless_bot or role == NetRole.DEDICATED_SERVER:
		return
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "OshilandUILayer"
	_ui_layer.layer = 10
	add_child(_ui_layer)

	_build_login_overlay()
	_build_chat_box()
	_build_tab_panel()

func _build_login_overlay() -> void:
	_login_root = Control.new()
	_login_root.name = "LoginOverlay"
	_login_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_login_root.visible = false
	_ui_layer.add_child(_login_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.03, 0.05, 0.06, 0.50)
	_login_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_login_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(390, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.065, 0.095, 0.110, 0.93)
	sb.border_color = Color(0.84, 0.72, 0.42, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "欧世兰德传奇"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "私人仙境 · 账号登录"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.68, 0.86, 0.82))
	vbox.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	var lu := Label.new(); lu.text = "账号"; grid.add_child(lu)
	_login_user_edit = LineEdit.new()
	_login_user_edit.placeholder_text = "输入账号（如 oshimei）"
	_login_user_edit.text = saved_username
	_login_user_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_login_user_edit)

	var lp := Label.new(); lp.text = "密码"; grid.add_child(lp)
	_login_pass_edit = LineEdit.new()
	_login_pass_edit.placeholder_text = "输入密码"
	_login_pass_edit.secret = true
	_login_pass_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_login_pass_edit)

	var do_login := func(_unused = null):
		login_with_password(saved_host, saved_port, _login_user_edit.text, _login_pass_edit.text)

	_login_user_edit.text_submitted.connect(func(_t): _login_pass_edit.grab_focus())
	_login_pass_edit.text_submitted.connect(do_login)

	_login_btn = Button.new()
	_login_btn.text = "踏入仙途"
	_login_btn.custom_minimum_size = Vector2(0, 38)
	_login_btn.pressed.connect(do_login)
	vbox.add_child(_login_btn)
	_settings_button_login = Button.new()
	_settings_button_login.text = "游戏设置  ·  Esc"
	_settings_button_login.hide()
	vbox.add_child(_settings_button_login)

	_login_status = Label.new()
	_login_status.text = "首次登录会自动记住状态，下次直进游戏"
	_login_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_login_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_login_status.add_theme_font_size_override("font_size", 13)
	_login_status.add_theme_color_override("font_color", Color(0.72, 0.86, 0.82))
	vbox.add_child(_login_status)

func _build_chat_box() -> void:
	_chat_root = PanelContainer.new()
	_chat_root.name = "WorldChatPanel"
	_chat_root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_chat_root.offset_left = 18
	_chat_root.offset_bottom = -18
	_chat_root.offset_right = 428
	_chat_root.offset_top = -222
	_chat_root.visible = false
	_chat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.09, 0.62)
	sb.border_color = Color(0.74, 0.64, 0.38, 0.38)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	_chat_root.add_theme_stylebox_override("panel", sb)
	_ui_layer.add_child(_chat_root)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_root.add_child(vbox)

	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.fit_content = false
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_log.add_theme_font_size_override("normal_font_size", 14)
	_chat_log.add_theme_font_size_override("bold_font_size", 14)
	_chat_log.add_theme_font_size_override("italics_font_size", 13)
	vbox.add_child(_chat_log)

	_chat_input_row = HBoxContainer.new()
	_chat_input_row.add_theme_constant_override("separation", 6)
	_chat_input_row.visible = false
	vbox.add_child(_chat_input_row)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "输入聊天内容，回车发送（Esc 取消）"
	_chat_input.max_length = 120
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.text_submitted.connect(_submit_chat_input)
	_chat_input_row.add_child(_chat_input)

	var send_btn := Button.new()
	send_btn.text = "发送"
	send_btn.pressed.connect(func(): _submit_chat_input(_chat_input.text))
	_chat_input_row.add_child(send_btn)

func _build_tab_panel() -> void:
	_tab_panel = PanelContainer.new()
	_tab_panel.name = "TabAccountPanel"
	_tab_panel.position = Vector2(20, 20)
	_tab_panel.custom_minimum_size = Vector2(336, 0)
	_tab_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.10, 0.12, 0.90)
	sb.border_color = Color(0.80, 0.68, 0.38, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(14)
	_tab_panel.add_theme_stylebox_override("panel", sb)
	_ui_layer.add_child(_tab_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_tab_panel.add_child(vbox)

	var title := Label.new()
	title.text = "欧世兰德传奇 · 仙籍面板（Tab 收起）"
	title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	vbox.add_child(title)

	_tab_acct_label = Label.new()
	_tab_acct_label.text = "账号：未登录"
	_tab_acct_label.add_theme_font_size_override("font_size", 13)
	_tab_acct_label.add_theme_color_override("font_color", Color(0.78, 0.92, 0.88))
	vbox.add_child(_tab_acct_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(grid)

	var l_name := Label.new(); l_name.text = "道号"; grid.add_child(l_name)
	_name_edit = LineEdit.new(); _name_edit.text = local_dao_name; _name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; grid.add_child(_name_edit)

	var l_pw := Label.new(); l_pw.text = "新密码"; grid.add_child(l_pw)
	_new_pass_edit = LineEdit.new(); _new_pass_edit.placeholder_text = "留空则不改密码"; _new_pass_edit.secret = true; _new_pass_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; grid.add_child(_new_pass_edit)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	vbox.add_child(hbox)

	_save_profile_btn = Button.new()
	_save_profile_btn.text = "保存资料"
	_save_profile_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_profile_btn.pressed.connect(func():
		if is_authenticated and role == NetRole.CLIENT:
			_rpc_cs_update_profile.rpc_id(1, _name_edit.text, _new_pass_edit.text)
	)
	hbox.add_child(_save_profile_btn)

	var home_btn := Button.new()
	home_btn.text = "回峰顶"
	home_btn.pressed.connect(func():
		var sr := get_tree().current_scene
		if sr != null and sr.has_method("is_in_martial_hall") and bool(sr.is_in_martial_hall()) and sr.has_method("exit_martial_hall"):
			sr.exit_martial_hall()
		if local_player != null:
			local_player.apply_saved_transform(DEFAULT_SPAWN_POS, DEFAULT_SPAWN_YAW, false)
			save_local_player_state()
			_toggle_tab_panel(false)
	)
	hbox.add_child(home_btn)

	_logout_btn = Button.new()
	_logout_btn.text = "切换账号"
	_logout_btn.pressed.connect(func(): logout_to_login_screen())
	hbox.add_child(_logout_btn)
	_settings_button_tab = Button.new()
	_settings_button_tab.text = "游戏设置"
	_settings_button_tab.hide()
	vbox.add_child(_settings_button_tab)

	_status_label = Label.new()
	_status_label.text = "未连接"
	_status_label.add_theme_color_override("font_color", Color(0.75, 0.90, 0.84))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status_label)

func _update_tab_account_info() -> void:
	if _tab_acct_label == null:
		return
	var visual := _visual_id(local_username, local_character_id)
	var form_txt := "灵体光球（待定制）" if visual == "spirit_orb" else ("定制角色:" + visual)
	_tab_acct_label.text = "账号：%s · 形象：%s" % [local_username if local_username != "" else "离线", form_txt]
	if _name_edit != null:
		_name_edit.text = local_dao_name

func _set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg
	connection_state_changed.emit(msg)

# =========================================================================
# CONFIG & PER-ACCOUNT LOCAL / SERVER PERSISTENCE
# =========================================================================
func _load_saved_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		saved_host = str(cfg.get_value("server", "host", DEFAULT_SERVER_HOST)).strip_edges()
		if saved_host == "":
			saved_host = DEFAULT_SERVER_HOST
		saved_port = int(cfg.get_value("server", "port", DEFAULT_PORT))
		saved_username = _sanitize_username(str(cfg.get_value("auth", "username", "")))
		saved_session_token = str(cfg.get_value("auth", "session_token", "")).strip_edges()
		local_dao_name = str(cfg.get_value("player", "dao_name", "欧世剑客"))

func _save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("server", "host", saved_host)
	cfg.set_value("server", "port", saved_port)
	cfg.set_value("auth", "username", saved_username)
	cfg.set_value("auth", "session_token", saved_session_token)
	cfg.set_value("player", "dao_name", local_dao_name)
	cfg.save(CONFIG_PATH)

func _local_save_path_for(uname: String) -> String:
	var u := _sanitize_username(uname)
	return ("user://save_%s.json" % u) if u != "" else "user://player_save.json"

func apply_local_save_to_player(player_node: CultivatorPlayer) -> bool:
	if not persistence_enabled or player_node == null or saved_username == "":
		return false
	var p := _local_save_path_for(saved_username)
	if not FileAccess.file_exists(p):
		return false
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d := parsed as Dictionary
	var sp = d.get("pos", [])
	if typeof(sp) != TYPE_ARRAY or sp.size() != 3:
		return false
	var pos := _clamp_world_pos(Vector3(float(sp[0]), float(sp[1]), float(sp[2])))
	var yaw := float(d.get("yaw", DEFAULT_SPAWN_YAW))
	var flying := bool(d.get("flying", false))
	if pos.y < -12.0:
		flying = true
		pos.y = maxf(pos.y, -4.0)
	var cid := str(d.get("character_id", "hero_yj"))
	var ocol := str(d.get("orb_color", "#66e6ff"))
	player_node.set_character_appearance(_visual_id(saved_username, cid), ocol)
	player_node.apply_saved_transform(pos, yaw, flying)
	_last_local_saved_pos = pos
	_last_local_saved_flying = flying
	return true

func save_local_player_state() -> void:
	if not persistence_enabled or is_headless_bot or in_instanced_arena or local_player == null:
		return
	var u := local_username if local_username != "" else saved_username
	if u == "":
		return
	var dst_user := _local_save_path_for(u)
	var pos := _clamp_world_pos(local_player.global_position)
	var data := {
		"username": u,
		"dao_name": local_dao_name,
		"character_id": local_character_id,
		"orb_color": local_orb_color,
		"pos": [snappedf(pos.x, 0.001), snappedf(pos.y, 0.001), snappedf(pos.z, 0.001)],
		"yaw": snappedf(local_player.hero_yaw, 0.0001),
		"flying": local_player.is_flying,
		"saved_at": Time.get_datetime_string_from_system(false, true),
	}
	var abs_tmp := ProjectSettings.globalize_path(dst_user + ".tmp")
	var abs_dst := ProjectSettings.globalize_path(dst_user)
	var f := FileAccess.open(dst_user + ".tmp", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()
		if FileAccess.file_exists(dst_user):
			DirAccess.remove_absolute(abs_dst)
		DirAccess.rename_absolute(abs_tmp, abs_dst)
		_last_local_saved_pos = pos
		_last_local_saved_flying = local_player.is_flying

func _account_file_path(uname: String) -> String:
	return server_accounts_dir.path_join(uname + ".json")

func _load_account(uname: String) -> Dictionary:
	if server_accounts_dir == "" or uname == "":
		return {}
	var p := _account_file_path(uname)
	if not FileAccess.file_exists(p):
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}

func _save_peer_entry(entry: Dictionary) -> void:
	var uname := _sanitize_username(str(entry.get("username", "")))
	if server_accounts_dir == "" or uname == "":
		return
	DirAccess.make_dir_recursive_absolute(server_accounts_dir)
	var now_unix := int(Time.get_unix_time_from_system())
	var sess_start := int(entry.get("session_start_unix", now_unix))
	var delta_sec := maxi(0, now_unix - sess_start)
	var total_sec := int(entry.get("play_seconds", 0)) + delta_sec
	entry["play_seconds"] = total_sec
	entry["session_start_unix"] = now_unix
	entry["dirty"] = false

	var pos: Vector3 = _clamp_world_pos(entry.get("pos", DEFAULT_SPAWN_POS))
	var payload := {
		"username": uname,
		"password_salt": str(entry.get("password_salt", "")),
		"password_hash": str(entry.get("password_hash", "")),
		"session_token": str(entry.get("session_token", "")),
		"display_name": str(entry.get("name", uname)),
		"role": str(entry.get("role", "player")),
		"character_id": str(entry.get("character_id", "spirit_orb")),
		"orb_color": str(entry.get("orb_color", "#66e6ff")),
		"pos": [snappedf(pos.x, 0.001), snappedf(pos.y, 0.001), snappedf(pos.z, 0.001)],
		"yaw": snappedf(float(entry.get("yaw", DEFAULT_SPAWN_YAW)), 0.0001),
		"flying": bool(entry.get("flying", false)),
		"realm": str(entry.get("realm", "炼气一层")),
		"xp": int(entry.get("xp", 0)),
		"spirit_stones": int(entry.get("spirit_stones", 0)),
		"play_seconds": total_sec,
		"first_seen": str(entry.get("first_seen", Time.get_datetime_string_from_system(false, true))),
		"last_seen": Time.get_datetime_string_from_system(false, true),
	}
	var dst := _account_file_path(uname)
	var tmp := dst + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()
		if FileAccess.file_exists(dst):
			DirAccess.remove_absolute(dst)
		DirAccess.rename_absolute(tmp, dst)

func _save_dirty_online_profiles() -> void:
	for pid in server_peers.keys():
		var entry: Dictionary = server_peers[pid]
		if bool(entry.get("dirty", false)):
			_save_peer_entry(entry)

func _save_all_online_profiles() -> void:
	for pid in server_peers.keys():
		_save_peer_entry(server_peers[pid])

func _load_server_chat_history() -> void:
	server_chat_history.clear()
	if server_chat_file == "" or not FileAccess.file_exists(server_chat_file):
		return
	var f := FileAccess.open(server_chat_file, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_ARRAY:
		server_chat_history = (parsed as Array).slice(maxi(0, (parsed as Array).size() - CHAT_HISTORY_LIMIT))

func _save_server_chat_history() -> void:
	if server_chat_file == "":
		return
	DirAccess.make_dir_recursive_absolute(server_chat_file.get_base_dir())
	var tmp := server_chat_file + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(server_chat_history, "\t"))
		f.close()
		if FileAccess.file_exists(server_chat_file):
			DirAccess.remove_absolute(server_chat_file)
		DirAccess.rename_absolute(tmp, server_chat_file)
