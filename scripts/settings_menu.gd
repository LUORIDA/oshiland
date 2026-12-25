extends CanvasLayer

const FILE := "user://display_controls.cfg"
const SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const DEFAULTS := {"fullscreen": false, "size": 1, "vsync": true, "dof": true, "weather": 0, "speed": 100, "invert": false}
const WEATHER_LABELS := ["晴朗（默认）", "烟雨", "飞雪", "自动流转"]
const GOLD := Color("#e7c68b")
const PAPER := Color("#ede9d9")
const JADE := Color("#a2d8c9")

var player: CultivatorPlayer
var saved := DEFAULTS.duplicate()
var mode := OptionButton.new()
var resolution := OptionButton.new()
var vsync := Button.new()
var dof := Button.new()
var weather := OptionButton.new()
var sensitivity := HSlider.new()
var percent: Label
var invert := Button.new()
var hall_btn := Button.new()
var status: Label

func setup(hero: CultivatorPlayer) -> void:
	player = hero
	name = "GameSettings"
	layer = 20
	hide()
	_build()
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		for key in DEFAULTS:
			var value = cfg.get_value("client", key, DEFAULTS[key])
			if typeof(value) == typeof(DEFAULTS[key]):
				saved[key] = value
		saved["size"] = clampi(saved["size"], 0, SIZES.size() - 1)
		saved["weather"] = clampi(saved["weather"], 0, WEATHER_LABELS.size() - 1)
		saved.speed = clampi(saved.speed, 25, 200)
		_apply()
	visibility_changed.connect(_on_visibility)

func _on_visibility() -> void:
	if visible:
		var live := saved.duplicate()
		var scene_root := get_tree().current_scene
		if scene_root != null:
			var ws = scene_root.get("weather_system")
			if ws != null:
				live["weather"] = clampi(int(ws.get("mode")), 0, WEATHER_LABELS.size() - 1)
			if scene_root.has_method("is_in_martial_hall"):
				var in_hall := bool(scene_root.is_in_martial_hall())
				hall_btn.visible = in_hall
				hall_btn.text = "离开演武堂（返回青岚）"
		_fill(live)
		mode.grab_focus()

func _fill(values: Dictionary) -> void:
	mode.select(int(values.fullscreen))
	resolution.select(values["size"])
	resolution.disabled = values.fullscreen
	vsync.button_pressed = values.vsync
	dof.button_pressed = values.dof
	weather.select(clampi(int(values.get("weather", 0)), 0, WEATHER_LABELS.size() - 1))
	invert.button_pressed = values.invert
	sensitivity.value = values.speed
	percent.text = "%d%%" % values.speed
	status.text = "Esc  取消更改"

func _save() -> void:
	var values := {"fullscreen": mode.selected == 1, "size": resolution.selected,
		"vsync": vsync.button_pressed, "dof": dof.button_pressed, "weather": weather.selected,
		"speed": int(sensitivity.value), "invert": invert.button_pressed}
	var cfg := ConfigFile.new()
	for key in values:
		cfg.set_value("client", key, values[key])
	if cfg.save(FILE) != OK:
		status.text = "保存失败，请检查目录权限"
		return
	saved = values
	_apply()
	hide()

func _apply() -> void:
	var win := get_window()
	if saved.fullscreen:
		win.mode = Window.MODE_FULLSCREEN
	elif win.mode != Window.MODE_WINDOWED or win.size != SIZES[saved["size"]]:
		win.mode = Window.MODE_WINDOWED
		var area := DisplayServer.screen_get_usable_rect(win.current_screen)
		var requested: Vector2i = SIZES[saved["size"]]
		var scale_factor := minf(1.0, minf(float(area.size.x - 24) / requested.x, float(area.size.y - 52) / requested.y))
		win.size = Vector2i(Vector2(requested) * scale_factor)
		win.position = area.position + (area.size - win.size) / 2
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if saved.vsync else DisplayServer.VSYNC_DISABLED)
	player.cam_attributes.dof_blur_far_enabled = saved.dof
	player.cam_attributes.dof_blur_near_enabled = saved.dof
	player.look_sensitivity = float(saved.speed) / 100.0
	player.invert_look_y = saved.invert
	var scene_root := get_tree().current_scene
	if scene_root != null:
		var ws = scene_root.get("weather_system")
		if ws != null and ws.has_method("set_mode"):
			ws.set_mode(int(saved.get("weather", 0)), false)

func _box(bg: Color, edge: Color, radius: int = 5) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 14
	style.content_margin_right = 14
	return style

func _text(parent: Control, value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(btn: Button, primary := false) -> void:
	btn.custom_minimum_size.y = 40
	btn.add_theme_font_size_override("font_size", 16)
	var normal := _box(Color("#dbbc85"), GOLD) if primary else _box(Color("#1b3538"), Color("#486360"))
	var hover := _box(Color("#f2d8a5"), GOLD) if primary else _box(Color("#264749"), JADE)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", _box(Color("#8bbdae"), JADE) if primary else _box(Color("#265148"), Color("#669889")))
	btn.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, GOLD))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		btn.add_theme_color_override(state, Color("#182728") if primary else PAPER)

func _row(parent: Control, title: String, control: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := _text(row, title, 17, PAPER)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size = Vector2(238, 38)
	row.add_child(control)
	if control is Button:
		_button(control)
		if not control is OptionButton:
			control.toggle_mode = true
			control.text = "关"
			control.toggled.connect(func(on: bool): control.text = "开" if on else "关")

func _section(parent: Control, title: String) -> void:
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 14)
	strip.custom_minimum_size.y = 34
	parent.add_child(strip)
	_text(strip, title, 15, JADE)
	var line := ColorRect.new()
	line.color = Color("#3c5652")
	line.custom_minimum_size.y = 1
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(line)

func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.018, 0.033, 0.045, 0.58)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := _box(Color("#102528fa"), Color("#b49766"), 10)
	style.content_margin_top = 24
	style.content_margin_bottom = 28
	style.content_margin_left = 34
	style.content_margin_right = 34
	style.shadow_color = Color(0,0,0,0.4)
	style.shadow_size = 18
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size.x = 536
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var heading := _text(header, "游戏设置", 27, GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status = _text(header, "", 14, Color("#b0bfb6"))
	_section(body, "画面")
	mode.add_item("窗口")
	mode.add_item("全屏")
	mode.item_selected.connect(func(index: int): resolution.disabled = index == 1)
	_row(body, "显示模式", mode)
	for size in SIZES:
		resolution.add_item("%d × %d" % [size.x, size.y])
	_row(body, "窗口分辨率", resolution)
	_row(body, "垂直同步", vsync)
	_row(body, "景深虚化", dof)
	for label_txt in WEATHER_LABELS:
		weather.add_item(label_txt)
	_row(body, "天时气候（V键切换）", weather)
	_section(body, "镜头")
	var slider_row := HBoxContainer.new()
	_row(body, "右键旋转灵敏度", slider_row)
	sensitivity.min_value = 25
	sensitivity.max_value = 200
	sensitivity.step = 5
	sensitivity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sensitivity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider_row.add_child(sensitivity)
	percent = _text(slider_row, "", 16, JADE)
	percent.custom_minimum_size.x = 58
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sensitivity.value_changed.connect(func(value: float): percent.text = "%d%%" % int(value))
	_row(body, "反转上下视角", invert)
	hall_btn.text = "离开演武堂（返回青岚）"
	hall_btn.visible = false
	_button(hall_btn, false)
	hall_btn.pressed.connect(func():
		hide()
		var sr := get_tree().current_scene
		if sr != null and sr.has_method("exit_martial_hall"):
			sr.exit_martial_hall()
	)
	body.add_child(hall_btn)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	body.add_child(gap)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	body.add_child(footer)
	for title in ["恢复默认", "取消", "保存设置"]:
		var btn := Button.new()
		btn.text = title
		_button(btn, title == "保存设置")
		footer.add_child(btn)
		match title:
			"恢复默认":
				btn.pressed.connect(func(): _fill(DEFAULTS))
				var spacer := Control.new()
				spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				footer.add_child(spacer)
			"取消": btn.pressed.connect(hide)
			"保存设置": btn.pressed.connect(_save)
