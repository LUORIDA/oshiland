extends Control

# =========================================================================
# 《欧世兰德传奇》内置零操作热更新引导器 (Bootloader)
# - 严禁在本脚本引用任何游戏业务 class_name，确保先挂载全部 .pck 补丁后再加载 main.tscn！
# - 编辑器内开发 / 专用服 (--server) / 自动化测试 (--test-*) 均 0ms 直接跳过进入游戏。
# - 导出客户端 (欧世兰德传奇.exe) 启动时自动从 https://121.199.2.222/oshiland/ 拉取增量补丁。
# =========================================================================
const UPDATE_BASE_URL := "https://121.199.2.222/oshiland/"
const PATCH_DIR := "user://patches"
const LOCAL_MANIFEST_PATH := "user://patches/local_manifest.json"
const BASE_ENGINE_VERSION := 1
const MANIFEST_TIMEOUT := 6.0
const PATCH_TIMEOUT := 120.0

var _http: HTTPRequest
var _status_label: Label
var _detail_label: Label
var _progress_bar: ProgressBar
var _downloading := false
var _dl_queue: Array = []
var _dl_index := 0
var _dl_total_bytes := 0
var _dl_done_bytes := 0
var _remote_manifest: Dictionary = {}

func _ready() -> void:
	var user_args := OS.get_cmdline_user_args()
	if _should_skip_updater(user_args):
		call_deferred("_enter_game")
		return

	_build_ui()
	DirAccess.make_dir_recursive_absolute(PATCH_DIR)

	_http = HTTPRequest.new()
	_http.use_threads = true
	add_child(_http)

	_start_manifest_check()

func _should_skip_updater(args: PackedStringArray) -> bool:
	var force_update := false
	for a in args:
		if a == "--force-update":
			force_update = true
		elif (
			a == "--server" or
			a == "--bot" or
			a == "--no-update" or
			a.begins_with("--test-") or
			a.begins_with("--screenshot=") or
			a.begins_with("--hero-closeup=") or
			a.begins_with("--attack-closeup=") or
			a.begins_with("--flight-closeup=") or
			a.begins_with("--cliff-side=") or
			a.begins_with("--shadow-perp=")
		):
			return true
	if not OS.has_feature("template") and not force_update:
		return true
	return false

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.055, 0.085, 0.095, 1.0)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 196)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.115, 0.125, 0.96)
	style.border_color = Color(0.84, 0.72, 0.42, 0.72)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "欧世兰德传奇"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	vbox.add_child(title)

	_status_label = Label.new()
	_status_label.text = "正在连接仙界更新源..."
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.add_theme_color_override("font_color", Color(0.82, 0.94, 0.90))
	vbox.add_child(_status_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 14)
	var bg_bar := StyleBoxFlat.new()
	bg_bar.bg_color = Color(0.03, 0.05, 0.06, 0.9)
	bg_bar.set_corner_radius_all(6)
	var fill_bar := StyleBoxFlat.new()
	fill_bar.bg_color = Color(0.30, 0.86, 0.74, 1.0)
	fill_bar.set_corner_radius_all(6)
	_progress_bar.add_theme_stylebox_override("background", bg_bar)
	_progress_bar.add_theme_stylebox_override("fill", fill_bar)
	vbox.add_child(_progress_bar)

	_detail_label = Label.new()
	_detail_label.text = ""
	_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_label.add_theme_font_size_override("font_size", 13)
	_detail_label.add_theme_color_override("font_color", Color(0.64, 0.76, 0.74))
	vbox.add_child(_detail_label)

func _process(_delta: float) -> void:
	if not _downloading or _http == null or _dl_index >= _dl_queue.size():
		return
	var cur_got := _http.get_downloaded_bytes()
	var total_got := _dl_done_bytes + cur_got
	var pct := 100.0 * clampf(float(total_got) / float(maxi(1, _dl_total_bytes)), 0.0, 1.0)
	_progress_bar.value = pct
	_detail_label.text = "补丁 %d / %d · %s / %s" % [
		_dl_index + 1,
		_dl_queue.size(),
		_fmt_bytes(total_got),
		_fmt_bytes(_dl_total_bytes),
	]

func _start_manifest_check() -> void:
	_http.timeout = MANIFEST_TIMEOUT
	_http.download_file = ""
	_http.request_completed.connect(_on_manifest_completed, CONNECT_ONE_SHOT)
	var url := "%smanifest.json?t=%d" % [UPDATE_BASE_URL, Time.get_unix_time_from_system()]
	var err := _http.request(url)
	if err != OK:
		_fallback_to_cached("无法发起更新请求，使用本地版本进入...")

func _on_manifest_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fallback_to_cached("暂未连上更新源，直接进入本地版本...")
		return

	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_fallback_to_cached("更新清单格式异常，直接进入本地版本...")
		return

	_remote_manifest = parsed as Dictionary
	var min_base := int(_remote_manifest.get("min_base_version", 1))
	if min_base > BASE_ENGINE_VERSION:
		_status_label.text = "检测到引擎大版本升级，请向好友获取新版安装包"
		_detail_label.text = "5 秒后仍以当前版本进入..."
		await get_tree().create_timer(5.0).timeout
		_mount_and_enter(_load_local_manifest())
		return

	var patches: Array = _remote_manifest.get("patches", [])
	_dl_queue.clear()
	_dl_total_bytes = 0
	_dl_done_bytes = 0

	for p in patches:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var fname := str(p.get("file", ""))
		var expected_sha := str(p.get("sha256", "")).to_lower()
		if fname == "":
			continue
		var local_p := PATCH_DIR + "/" + fname
		var need_dl := true
		if FileAccess.file_exists(local_p):
			if expected_sha == "" or _file_sha256(local_p) == expected_sha:
				need_dl = false
		if need_dl:
			_dl_queue.append(p)
			_dl_total_bytes += int(p.get("size", 0))

	if _dl_queue.is_empty():
		_save_local_manifest(_remote_manifest)
		_cleanup_stale_patches(patches)
		_progress_bar.value = 100.0
		_status_label.text = "已是最新版本（v%d），正在进入世界..." % int(_remote_manifest.get("version", 0))
		_detail_label.text = str(_remote_manifest.get("note", ""))
		await get_tree().process_frame
		_mount_and_enter(_remote_manifest)
		return

	_status_label.text = "发现新版本 v%d，正在自动更新..." % int(_remote_manifest.get("version", 0))
	_dl_index = 0
	_download_next_patch()

func _download_next_patch() -> void:
	if _dl_index >= _dl_queue.size():
		_downloading = false
		_save_local_manifest(_remote_manifest)
		_cleanup_stale_patches(_remote_manifest.get("patches", []))
		_progress_bar.value = 100.0
		_status_label.text = "更新完成（v%d），正在进入欧世兰德传奇..." % int(_remote_manifest.get("version", 0))
		_detail_label.text = str(_remote_manifest.get("note", ""))
		await get_tree().create_timer(0.25).timeout
		_mount_and_enter(_remote_manifest)
		return

	var p: Dictionary = _dl_queue[_dl_index]
	var fname := str(p.get("file", ""))
	var rel_url := str(p.get("url", "patches/" + fname))
	var tmp_path := PATCH_DIR + "/" + fname + ".tmp"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	_downloading = true
	_http.timeout = PATCH_TIMEOUT
	_http.download_file = tmp_path
	_http.request_completed.connect(_on_patch_downloaded, CONNECT_ONE_SHOT)
	var full_url := rel_url if rel_url.begins_with("http") else (UPDATE_BASE_URL + rel_url)
	var err := _http.request(full_url)
	if err != OK:
		_downloading = false
		_fallback_to_cached("下载启动失败，使用本地版本进入...")

func _on_patch_downloaded(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_downloading = false
	var p: Dictionary = _dl_queue[_dl_index]
	var fname := str(p.get("file", ""))
	var expected_sha := str(p.get("sha256", "")).to_lower()
	var tmp_path := PATCH_DIR + "/" + fname + ".tmp"
	var final_path := PATCH_DIR + "/" + fname

	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or not FileAccess.file_exists(tmp_path):
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		_fallback_to_cached("补丁下载中断（HTTP %d），使用本地版本进入..." % response_code)
		return

	if expected_sha != "":
		var actual_sha := _file_sha256(tmp_path)
		if actual_sha != expected_sha:
			DirAccess.remove_absolute(tmp_path)
			_fallback_to_cached("补丁校验失败，使用本地版本进入...")
			return

	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_final := ProjectSettings.globalize_path(final_path)
	if FileAccess.file_exists(final_path):
		DirAccess.remove_absolute(abs_final)
	var rerr := DirAccess.rename_absolute(abs_tmp, abs_final)
	if rerr != OK:
		DirAccess.remove_absolute(abs_tmp)
		_fallback_to_cached("写入补丁失败，使用本地版本进入...")
		return

	_dl_done_bytes += int(p.get("size", 0))
	_dl_index += 1
	_download_next_patch()

func _fallback_to_cached(msg: String) -> void:
	_status_label.text = msg
	_detail_label.text = ""
	print("[UPDATER] Fallback: %s" % msg)
	await get_tree().create_timer(0.6).timeout
	_mount_and_enter(_load_local_manifest())

func _mount_and_enter(manifest: Dictionary) -> void:
	var patches: Array = manifest.get("patches", [])
	for p in patches:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var fname := str(p.get("file", ""))
		if fname == "":
			continue
		var pck_path := PATCH_DIR + "/" + fname
		if FileAccess.file_exists(pck_path):
			var abs_pck := ProjectSettings.globalize_path(pck_path)
			var ok := ProjectSettings.load_resource_pack(abs_pck, true)
			print("[UPDATER] Mounted %s -> %s" % [fname, str(ok)])
	print("[UPDATER] Launching main scene...")
	_enter_game()

func _enter_game() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _load_local_manifest() -> Dictionary:
	if not FileAccess.file_exists(LOCAL_MANIFEST_PATH):
		return {"version": 0, "patches": []}
	var f := FileAccess.open(LOCAL_MANIFEST_PATH, FileAccess.READ)
	if f == null:
		return {"version": 0, "patches": []}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {"version": 0, "patches": []}

func _save_local_manifest(manifest: Dictionary) -> void:
	var f := FileAccess.open(LOCAL_MANIFEST_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(manifest, "\t"))
		f.close()

func _cleanup_stale_patches(active_patches: Array) -> void:
	var keep: Dictionary = {"local_manifest.json": true}
	for p in active_patches:
		if typeof(p) == TYPE_DICTIONARY:
			keep[str(p.get("file", ""))] = true
	var d := DirAccess.open(PATCH_DIR)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not d.current_is_dir() and not keep.has(fn):
			d.remove(fn)
		fn = d.get_next()
	d.list_dir_end()

func _file_sha256(path: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	while not f.eof_reached():
		var chunk := f.get_buffer(65536)
		if chunk.size() > 0:
			ctx.update(chunk)
	f.close()
	return ctx.finish().hex_encode().to_lower()

func _fmt_bytes(n: int) -> String:
	if n >= 1048576:
		return "%.2f MB" % (float(n) / 1048576.0)
	if n >= 1024:
		return "%.1f KB" % (float(n) / 1024.0)
	return "%d B" % n
